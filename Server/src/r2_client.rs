// r2_client.rs
// ARTCUT — Cloudflare R2 storage client

use std::fmt;

/// Maximum signed URL expiry: 15 minutes (900 seconds).
const MAX_EXPIRY_SECS: u64 = 900;

#[derive(Debug)]
pub enum R2Error {
    MissingConfig(String),
    ExpiryTooLong { requested: u64, max: u64 },
    UploadFailed(String),
    SigningFailed(String),
}

impl fmt::Display for R2Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            R2Error::MissingConfig(field) => write!(f, "missing R2 config: {}", field),
            R2Error::ExpiryTooLong { requested, max } => {
                write!(f, "expiry {}s exceeds max {}s", requested, max)
            }
            R2Error::UploadFailed(msg) => write!(f, "R2 upload failed: {}", msg),
            R2Error::SigningFailed(msg) => write!(f, "R2 signing failed: {}", msg),
        }
    }
}

/// R2 client for model artifact storage.
/// IMPORTANT: R2 signed URLs must expire within 15 minutes, HTTPS only.
/// Credentials loaded from environment variables, never hardcoded.
pub struct R2Client {
    endpoint: String,
    bucket: String,
}

impl R2Client {
    /// Create a new R2Client from environment variables.
    /// Required env vars: R2_ENDPOINT, R2_BUCKET
    /// Credentials (R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY) are read by the AWS SDK
    /// from standard env vars at request time.
    pub fn from_env() -> Result<Self, R2Error> {
        let endpoint = std::env::var("R2_ENDPOINT")
            .map_err(|_| R2Error::MissingConfig("R2_ENDPOINT".to_string()))?;
        let bucket = std::env::var("R2_BUCKET")
            .map_err(|_| R2Error::MissingConfig("R2_BUCKET".to_string()))?;

        Ok(Self { endpoint, bucket })
    }

    /// Construct with explicit values (for testing).
    pub fn new(endpoint: String, bucket: String) -> Self {
        Self { endpoint, bucket }
    }

    /// Upload a model artifact to R2.
    /// TODO: Wire up real S3-compatible SDK call.
    pub async fn upload_model(&self, key: &str, _data: &[u8]) -> Result<(), R2Error> {
        // TODO: Implement with aws-sdk-s3
        //
        // let config = aws_config::from_env()
        //     .endpoint_url(&self.endpoint)
        //     .load()
        //     .await;
        // let client = aws_sdk_s3::Client::new(&config);
        // client.put_object()
        //     .bucket(&self.bucket)
        //     .key(key)
        //     .body(data.into())
        //     .send()
        //     .await
        //     .map_err(|e| R2Error::UploadFailed(e.to_string()))?;

        tracing::info!(
            bucket = %self.bucket,
            key = %key,
            "R2 upload placeholder — real S3 SDK call not yet wired"
        );

        Ok(())
    }

    /// Generate a signed URL for downloading a model artifact.
    /// Enforces max 900s (15min) expiry and HTTPS only.
    pub fn generate_signed_url(&self, key: &str, expiry_secs: u64) -> Result<String, R2Error> {
        if expiry_secs > MAX_EXPIRY_SECS {
            return Err(R2Error::ExpiryTooLong {
                requested: expiry_secs,
                max: MAX_EXPIRY_SECS,
            });
        }

        // TODO: Use aws-sdk-s3 presigning when wired up.
        // For now, construct a placeholder URL structure.
        //
        // Real implementation:
        // let presigning_config = PresigningConfig::expires_in(Duration::from_secs(expiry_secs))?;
        // let presigned = client.get_object()
        //     .bucket(&self.bucket)
        //     .key(key)
        //     .presigned(presigning_config)
        //     .await?;
        // return Ok(presigned.uri().to_string());

        // Enforce HTTPS in the URL scheme
        let base = if self.endpoint.starts_with("https://") {
            self.endpoint.clone()
        } else {
            self.endpoint.replace("http://", "https://")
        };

        let url = format!(
            "{}/{}/{}?X-Amz-Expires={}",
            base, self.bucket, key, expiry_secs
        );

        Ok(url)
    }

    pub fn bucket(&self) -> &str {
        &self.bucket
    }

    pub fn endpoint(&self) -> &str {
        &self.endpoint
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_expiry_too_long() {
        let client = R2Client::new("https://r2.example.com".to_string(), "bucket".to_string());
        assert!(client.generate_signed_url("key", 901).is_err());
    }

    #[test]
    fn test_signed_url_https() {
        let client = R2Client::new("https://r2.example.com".to_string(), "bucket".to_string());
        let url = client.generate_signed_url("models/v1.bin", 600).unwrap();
        assert!(url.starts_with("https://"));
        assert!(url.contains("X-Amz-Expires=600"));
    }

    #[test]
    fn test_http_upgraded_to_https() {
        let client = R2Client::new("http://r2.example.com".to_string(), "bucket".to_string());
        let url = client.generate_signed_url("key", 300).unwrap();
        assert!(url.starts_with("https://"));
    }
}
