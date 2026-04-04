// main.rs
// ARTCUT Federated Aggregation Server

use actix_web::{App, HttpServer, web};
use parking_lot::Mutex;

mod aggregator;
mod endpoints;
mod model_store;
mod privacy;
mod r2_client;

/// Shared application state, wrapped in `web::Data` for Actix-web.
pub struct AppState {
    pub aggregator: Mutex<aggregator::Aggregator>,
    pub model_store: Mutex<model_store::ModelStore>,
    pub privacy_validator: Mutex<privacy::PrivacyValidator>,
    pub r2_client: r2_client::R2Client,
    pub hmac_secret: String,
}

#[actix_web::main]
async fn main() -> std::io::Result<()> {
    tracing_subscriber::fmt::init();

    let bind_addr = std::env::var("BIND_ADDR").unwrap_or_else(|_| "0.0.0.0:8080".to_string());

    // HMAC secret — required for signature validation on gradient uploads.
    // Loaded from environment, never hardcoded.
    let hmac_secret = std::env::var("HMAC_SECRET").unwrap_or_else(|e| {
        tracing::warn!("HMAC_SECRET not set ({}), using empty secret — NOT FOR PRODUCTION", e);
        String::new()
    });

    // R2 client — credentials from environment variables.
    let r2_client = match r2_client::R2Client::from_env() {
        Ok(client) => {
            tracing::info!(
                bucket = %client.bucket(),
                endpoint = %client.endpoint(),
                "R2 client initialized"
            );
            client
        }
        Err(e) => {
            tracing::warn!(
                "R2 client not configured ({}), using placeholder — uploads will no-op",
                e
            );
            r2_client::R2Client::new(
                "https://placeholder.r2.cloudflarestorage.com".to_string(),
                "artcut-models".to_string(),
            )
        }
    };

    let app_state = web::Data::new(AppState {
        aggregator: Mutex::new(aggregator::Aggregator::new()),
        model_store: Mutex::new(model_store::ModelStore::new()),
        privacy_validator: Mutex::new(privacy::PrivacyValidator::default_params()),
        r2_client,
        hmac_secret,
    });

    tracing::info!("Starting ARTCUT aggregation server on {}", bind_addr);

    HttpServer::new(move || {
        App::new()
            .app_data(app_state.clone())
            .configure(endpoints::configure)
    })
    .bind(&bind_addr)?
    .run()
    .await
}
