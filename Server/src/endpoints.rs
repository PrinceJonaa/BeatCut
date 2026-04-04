// endpoints.rs
// ARTCUT — Actix-web route configuration

use actix_web::web;

/// Configure all server endpoints.
pub fn configure(cfg: &mut web::ServiceConfig) {
    cfg.service(
        web::scope("/api/v1")
            // TODO: Implement endpoints
            // POST /gradient  — receive DP gradient upload
            // GET  /model     — check for model update
            // GET  /model/download — download model artifact (R2 signed URL)
            // POST /model/ack — acknowledge model update applied
    );
}
