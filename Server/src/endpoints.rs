// endpoints.rs
// ARTCUT — Actix-web route configuration

use actix_web::{web, HttpRequest, HttpResponse};
use hmac::{Hmac, Mac};
use serde::{Deserialize, Serialize};
use sha2::Sha256;
use std::collections::HashMap;

use crate::aggregator::GradientDelta;
use crate::AppState;

// ---------------------------------------------------------------------------
// Request / Response types
// ---------------------------------------------------------------------------

/// Gradient upload request.
/// NOTE: No artist_id, user_id, device_id — CI enforced (privacy invariant).
#[derive(Deserialize)]
pub struct GradientUploadRequest {
    pub cohort_id: String,
    pub model_version: String,
    pub delta_count: u32,
    pub gradient_deltas: HashMap<String, Vec<f32>>,
    pub payload_checksum: String,
    // NOTE: No artist_id, user_id, device_id — CI enforced
}

#[derive(Serialize)]
pub struct GradientUploadResponse {
    pub ok: bool,
    pub upload_id: String,
    pub queue_position: i64,
}

#[derive(Serialize)]
struct ErrorResponse {
    pub ok: bool,
    pub error: String,
}

#[derive(Deserialize)]
pub struct ModelCheckQuery {
    pub cohort_id: String,
    pub current_version: String,
}

#[derive(Serialize)]
pub struct ModelCheckResponse {
    pub update_available: bool,
    pub latest_version: Option<String>,
}

#[derive(Deserialize)]
pub struct ModelDownloadQuery {
    pub version: String,
    pub cohort_id: Option<String>,
}

#[derive(Serialize)]
pub struct ModelDownloadResponse {
    pub ok: bool,
    pub download_url: String,
}

#[derive(Deserialize)]
pub struct ModelAckRequest {
    pub cohort_id: String,
    pub version: String,
}

#[derive(Serialize)]
pub struct ModelAckResponse {
    pub ok: bool,
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

fn error_json(status: actix_web::http::StatusCode, msg: &str) -> HttpResponse {
    HttpResponse::build(status).json(ErrorResponse {
        ok: false,
        error: msg.to_string(),
    })
}

/// Verify HMAC-SHA256 signature from the X-Signature header.
/// Signature is hex-encoded HMAC of the raw request body.
fn verify_hmac(secret: &[u8], body: &[u8], signature_hex: &str) -> bool {
    type HmacSha256 = Hmac<Sha256>;

    let Ok(mut mac) = HmacSha256::new_from_slice(secret) else {
        return false;
    };
    mac.update(body);

    let Ok(expected) = hex::decode(signature_hex) else {
        return false;
    };

    mac.verify_slice(&expected).is_ok()
}

// ---------------------------------------------------------------------------
// Route handlers
// ---------------------------------------------------------------------------

/// POST /api/v1/gradient — receive a DP gradient upload
async fn upload_gradient(
    req: HttpRequest,
    body: web::Bytes,
    state: web::Data<AppState>,
) -> HttpResponse {
    // HMAC signature validation
    let signature = match req.headers().get("X-Signature") {
        Some(val) => match val.to_str() {
            Ok(s) => s.to_string(),
            Err(_) => return error_json(actix_web::http::StatusCode::BAD_REQUEST, "invalid signature header"),
        },
        None => return error_json(actix_web::http::StatusCode::UNAUTHORIZED, "missing X-Signature header"),
    };

    if !verify_hmac(state.hmac_secret.as_bytes(), &body, &signature) {
        return error_json(actix_web::http::StatusCode::UNAUTHORIZED, "invalid signature");
    }

    // Parse request body
    let request: GradientUploadRequest = match serde_json::from_slice(&body) {
        Ok(r) => r,
        Err(e) => {
            tracing::warn!("invalid gradient upload payload: {}", e);
            return error_json(actix_web::http::StatusCode::BAD_REQUEST, "invalid request body");
        }
    };

    // Privacy validation
    let delta = GradientDelta {
        cohort_id: request.cohort_id,
        model_version: request.model_version,
        deltas: request.gradient_deltas,
        checksum: request.payload_checksum,
    };

    {
        let validator = state.privacy_validator.lock();
        if let Err(e) = validator.validate_gradient(&delta) {
            tracing::warn!("privacy validation failed: {}", e);
            return error_json(actix_web::http::StatusCode::UNPROCESSABLE_ENTITY, "privacy validation failed");
        }
    }

    // Submit to aggregator
    let upload_id = uuid::Uuid::new_v4().to_string();
    let queue_position = {
        let mut aggregator = state.aggregator.lock();
        match aggregator.submit(delta) {
            Ok(pos) => pos,
            Err(e) => {
                tracing::warn!("aggregator rejected delta: {}", e);
                return error_json(actix_web::http::StatusCode::BAD_REQUEST, &e.to_string());
            }
        }
    };

    HttpResponse::Ok().json(GradientUploadResponse {
        ok: true,
        upload_id,
        queue_position: queue_position.position as i64,
    })
}

/// GET /api/v1/model?cohort_id=X&current_version=Y — check for model update
async fn check_model_update(
    query: web::Query<ModelCheckQuery>,
    state: web::Data<AppState>,
) -> HttpResponse {
    let store = state.model_store.lock();
    let has_update = store.has_update(&query.cohort_id, &query.current_version);
    let latest_version = store
        .get_latest(&query.cohort_id)
        .map(|v| v.version.clone());

    HttpResponse::Ok().json(ModelCheckResponse {
        update_available: has_update,
        latest_version,
    })
}

/// GET /api/v1/model/download?version=X&cohort_id=Y — return signed R2 URL
async fn download_model(
    query: web::Query<ModelDownloadQuery>,
    state: web::Data<AppState>,
) -> HttpResponse {
    let cohort_id = match &query.cohort_id {
        Some(c) => c.as_str(),
        None => return error_json(actix_web::http::StatusCode::BAD_REQUEST, "cohort_id is required"),
    };

    let store = state.model_store.lock();
    let version = match store.get_version(cohort_id, &query.version) {
        Some(v) => v,
        None => return error_json(actix_web::http::StatusCode::NOT_FOUND, "model version not found"),
    };

    let r2_key = version.r2_key.clone();
    drop(store);

    match state.r2_client.generate_signed_url(&r2_key, 900) {
        Ok(url) => HttpResponse::Ok().json(ModelDownloadResponse {
            ok: true,
            download_url: url,
        }),
        Err(e) => {
            tracing::error!("failed to generate signed URL: {}", e);
            error_json(
                actix_web::http::StatusCode::INTERNAL_SERVER_ERROR,
                "failed to generate download URL",
            )
        }
    }
}

/// POST /api/v1/model/ack — acknowledge model update applied
async fn ack_model_update(
    payload: web::Json<ModelAckRequest>,
) -> HttpResponse {
    // Log acknowledgment for audit purposes
    tracing::info!(
        cohort_id = %payload.cohort_id,
        version = %payload.version,
        "model update acknowledged"
    );

    HttpResponse::Ok().json(ModelAckResponse { ok: true })
}

// ---------------------------------------------------------------------------
// Route configuration
// ---------------------------------------------------------------------------

/// Configure all server endpoints.
pub fn configure(cfg: &mut web::ServiceConfig) {
    cfg.service(
        web::scope("/api/v1")
            .route("/gradient", web::post().to(upload_gradient))
            .route("/model", web::get().to(check_model_update))
            .route("/model/download", web::get().to(download_model))
            .route("/model/ack", web::post().to(ack_model_update)),
    );
}
