// main.rs
// ARTCUT Federated Aggregation Server

use actix_web::{App, HttpServer, web};

mod aggregator;
mod endpoints;
mod privacy;
mod model_store;
mod r2_client;

#[actix_web::main]
async fn main() -> std::io::Result<()> {
    tracing_subscriber::init();

    let bind_addr = std::env::var("BIND_ADDR").unwrap_or_else(|_| "0.0.0.0:8080".to_string());

    tracing::info!("Starting ARTCUT aggregation server on {}", bind_addr);

    HttpServer::new(|| {
        App::new()
            .configure(endpoints::configure)
    })
    .bind(&bind_addr)?
    .run()
    .await
}
