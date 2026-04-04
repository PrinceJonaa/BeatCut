// privacy.rs
// ARTCUT — Differential Privacy noise injection and validation

use sha2::{Sha256, Digest};
use std::fmt;

use crate::aggregator::GradientDelta;

/// Server-side DP validation.
/// Verifies gradient uploads meet privacy requirements.
///
/// Parameters:
/// - epsilon: 1.0 (default)
/// - delta: 1e-5 (default)
/// - L2 norm threshold: 3sigma (outlier rejection)
pub struct PrivacyValidator {
    pub epsilon: f64,
    pub delta: f64,
    pub l2_threshold: f64,
}

#[derive(Debug)]
pub enum PrivacyError {
    L2NormExceeded { norm: f64, threshold: f64 },
    ChecksumMismatch,
    EmptyGradient,
}

impl fmt::Display for PrivacyError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            PrivacyError::L2NormExceeded { norm, threshold } => {
                write!(f, "L2 norm {:.4} exceeds threshold {:.4}", norm, threshold)
            }
            PrivacyError::ChecksumMismatch => write!(f, "payload checksum mismatch"),
            PrivacyError::EmptyGradient => write!(f, "gradient deltas are empty"),
        }
    }
}

impl PrivacyValidator {
    pub fn new(epsilon: f64, delta: f64, l2_threshold: f64) -> Self {
        Self {
            epsilon,
            delta,
            l2_threshold,
        }
    }

    /// Create a validator with default parameters.
    /// epsilon=1.0, delta=1e-5, l2_threshold=100.0 (reasonable default for 3-sigma)
    pub fn default_params() -> Self {
        Self::new(1.0, 1e-5, 100.0)
    }

    /// Validate a gradient delta meets privacy requirements.
    /// Checks L2 norm bounds and verifies SHA-256 checksum.
    pub fn validate_gradient(&self, delta: &GradientDelta) -> Result<(), PrivacyError> {
        if delta.deltas.is_empty() {
            return Err(PrivacyError::EmptyGradient);
        }

        // Verify checksum first (cheap integrity check)
        if !verify_checksum(delta) {
            return Err(PrivacyError::ChecksumMismatch);
        }

        // Validate L2 norm for each layer's gradient
        for values in delta.deltas.values() {
            let norm = compute_l2_norm(values);
            if !validate_l2_norm(norm, self.l2_threshold) {
                return Err(PrivacyError::L2NormExceeded {
                    norm,
                    threshold: self.l2_threshold,
                });
            }
        }

        Ok(())
    }
}

/// Compute the L2 norm (Euclidean norm) of a slice of f32 values.
pub fn compute_l2_norm(values: &[f32]) -> f64 {
    let sum_sq: f64 = values.iter().map(|v| (*v as f64) * (*v as f64)).sum();
    sum_sq.sqrt()
}

/// Validate that the L2 norm is within the allowed threshold (3 sigma).
fn validate_l2_norm(norm: f64, threshold: f64) -> bool {
    norm <= threshold
}

/// Verify the SHA-256 checksum of a gradient delta.
/// The checksum covers all gradient values concatenated in sorted key order.
fn verify_checksum(delta: &GradientDelta) -> bool {
    let mut hasher = Sha256::new();

    // Sort keys for deterministic ordering
    let mut keys: Vec<&String> = delta.deltas.keys().collect();
    keys.sort();

    for key in keys {
        if let Some(values) = delta.deltas.get(key) {
            for v in values {
                hasher.update(v.to_le_bytes());
            }
        }
    }

    let result = hex::encode(hasher.finalize());
    result == delta.checksum
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    fn make_checksum(deltas: &HashMap<String, Vec<f32>>) -> String {
        let mut hasher = Sha256::new();
        let mut keys: Vec<&String> = deltas.keys().collect();
        keys.sort();
        for key in keys {
            if let Some(values) = deltas.get(key) {
                for v in values {
                    hasher.update(v.to_le_bytes());
                }
            }
        }
        hex::encode(hasher.finalize())
    }

    #[test]
    fn test_l2_norm() {
        let values = vec![3.0f32, 4.0];
        assert!((compute_l2_norm(&values) - 5.0).abs() < 1e-10);
    }

    #[test]
    fn test_valid_gradient() {
        let mut deltas = HashMap::new();
        deltas.insert("layer1".to_string(), vec![0.1f32, 0.2, 0.3]);
        let checksum = make_checksum(&deltas);

        let delta = GradientDelta {
            cohort_id: "cohort1".to_string(),
            model_version: "v1".to_string(),
            deltas,
            checksum,
        };

        let validator = PrivacyValidator::default_params();
        assert!(validator.validate_gradient(&delta).is_ok());
    }
}
