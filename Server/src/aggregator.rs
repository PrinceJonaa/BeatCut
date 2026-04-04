// aggregator.rs
// ARTCUT — FedAvg Implementation

use std::collections::HashMap;
use std::fmt;

/// Federated Averaging aggregator.
/// Collects gradient deltas from cohort members and produces averaged model update.
///
/// IMPORTANT: MIN_COHORT_SIZE = 10 — never reduce below this value.
/// This is a privacy guarantee, not a performance parameter.
pub const MIN_COHORT_SIZE: usize = 10;

/// A single gradient delta submission from a cohort member.
#[derive(Debug, Clone)]
pub struct GradientDelta {
    pub cohort_id: String,
    pub model_version: String,
    pub deltas: HashMap<String, Vec<f32>>,
    pub checksum: String,
}

/// Queue position returned after successful submission.
#[derive(Debug)]
pub struct QueuePosition {
    pub position: usize,
    pub cohort_size: usize,
    pub needed: usize,
}

/// Aggregated model produced by FedAvg.
#[derive(Debug)]
pub struct AggregatedModel {
    pub cohort_id: String,
    pub model_version: String,
    pub averaged_deltas: HashMap<String, Vec<f32>>,
    pub contributor_count: usize,
}

#[derive(Debug)]
pub enum AggregatorError {
    CohortIdEmpty,
    ModelVersionEmpty,
    EmptyDeltas,
}

impl fmt::Display for AggregatorError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            AggregatorError::CohortIdEmpty => write!(f, "cohort_id must not be empty"),
            AggregatorError::ModelVersionEmpty => write!(f, "model_version must not be empty"),
            AggregatorError::EmptyDeltas => write!(f, "gradient deltas must not be empty"),
        }
    }
}

/// Stores pending gradient deltas per cohort and runs FedAvg when
/// a cohort reaches MIN_COHORT_SIZE.
pub struct Aggregator {
    pending: HashMap<String, Vec<GradientDelta>>,
}

impl Aggregator {
    pub fn new() -> Self {
        Self {
            pending: HashMap::new(),
        }
    }

    /// Accept a gradient delta into the pending queue for its cohort.
    pub fn submit(&mut self, delta: GradientDelta) -> Result<QueuePosition, AggregatorError> {
        if delta.cohort_id.is_empty() {
            return Err(AggregatorError::CohortIdEmpty);
        }
        if delta.model_version.is_empty() {
            return Err(AggregatorError::ModelVersionEmpty);
        }
        if delta.deltas.is_empty() {
            return Err(AggregatorError::EmptyDeltas);
        }

        let cohort_deltas = self.pending.entry(delta.cohort_id.clone()).or_default();
        cohort_deltas.push(delta);

        let current_size = cohort_deltas.len();
        let needed = if current_size >= MIN_COHORT_SIZE {
            0
        } else {
            MIN_COHORT_SIZE - current_size
        };

        Ok(QueuePosition {
            position: current_size,
            cohort_size: current_size,
            needed,
        })
    }

    /// If the cohort has >= MIN_COHORT_SIZE deltas, compute FedAvg
    /// (element-wise mean of all gradient vectors) and return the aggregated model.
    /// Drains the pending deltas for that cohort on success.
    pub fn try_aggregate(&mut self, cohort_id: &str) -> Option<AggregatedModel> {
        let deltas = self.pending.get(cohort_id)?;

        if deltas.len() < MIN_COHORT_SIZE {
            return None;
        }

        // Remove deltas from pending — we are consuming them
        let deltas = self.pending.remove(cohort_id)?;
        let count = deltas.len();

        // Collect all layer keys from all deltas
        let mut all_keys: Vec<String> = deltas
            .iter()
            .flat_map(|d| d.deltas.keys().cloned())
            .collect();
        all_keys.sort();
        all_keys.dedup();

        // FedAvg: element-wise mean across all contributions
        let mut averaged: HashMap<String, Vec<f32>> = HashMap::new();

        for key in &all_keys {
            // Find the max length for this layer across all deltas
            let max_len = deltas
                .iter()
                .filter_map(|d| d.deltas.get(key))
                .map(|v| v.len())
                .max()
                .unwrap_or(0);

            let mut summed = vec![0.0f64; max_len];
            let mut counts = vec![0usize; max_len];

            for delta in &deltas {
                if let Some(values) = delta.deltas.get(key) {
                    for (i, v) in values.iter().enumerate() {
                        summed[i] += *v as f64;
                        counts[i] += 1;
                    }
                }
            }

            let mean: Vec<f32> = summed
                .iter()
                .zip(counts.iter())
                .map(|(s, c)| {
                    if *c > 0 {
                        (*s / *c as f64) as f32
                    } else {
                        0.0
                    }
                })
                .collect();

            averaged.insert(key.clone(), mean);
        }

        // Use the model version from the first delta (all should match for a valid cohort)
        let model_version = deltas
            .first()
            .map(|d| d.model_version.clone())
            .unwrap_or_default();

        Some(AggregatedModel {
            cohort_id: cohort_id.to_string(),
            model_version,
            averaged_deltas: averaged,
            contributor_count: count,
        })
    }

    /// Get the current pending count for a cohort.
    pub fn pending_count(&self, cohort_id: &str) -> usize {
        self.pending.get(cohort_id).map(|v| v.len()).unwrap_or(0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn make_delta(cohort: &str, layer: &str, values: Vec<f32>) -> GradientDelta {
        let mut deltas = HashMap::new();
        deltas.insert(layer.to_string(), values);
        GradientDelta {
            cohort_id: cohort.to_string(),
            model_version: "v1".to_string(),
            deltas,
            checksum: "test".to_string(),
        }
    }

    #[test]
    fn test_min_cohort_enforced() {
        let mut agg = Aggregator::new();
        for i in 0..9 {
            let delta = make_delta("c1", "layer1", vec![i as f32]);
            agg.submit(delta).unwrap();
        }
        assert!(agg.try_aggregate("c1").is_none());
    }

    #[test]
    fn test_fedavg_computes_mean() {
        let mut agg = Aggregator::new();
        for i in 0..10 {
            let delta = make_delta("c1", "layer1", vec![i as f32 * 2.0]);
            agg.submit(delta).unwrap();
        }
        let result = agg.try_aggregate("c1").unwrap();
        // Mean of 0, 2, 4, 6, 8, 10, 12, 14, 16, 18 = 9.0
        assert!((result.averaged_deltas["layer1"][0] - 9.0).abs() < 1e-5);
        assert_eq!(result.contributor_count, 10);
    }
}
