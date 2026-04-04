// aggregator.rs
// ARTCUT — FedAvg Implementation

/// Federated Averaging aggregator.
/// Collects gradient deltas from cohort members and produces averaged model update.
///
/// IMPORTANT: MIN_COHORT_SIZE = 10 — never reduce below this value.
/// This is a privacy guarantee, not a performance parameter.
pub const MIN_COHORT_SIZE: usize = 10;

pub struct Aggregator {
    // TODO: Implement FedAvg
    // - Collect gradient deltas per cohort
    // - Validate L2 norm (reject outliers >3sigma)
    // - Aggregate only when cohort reaches MIN_COHORT_SIZE
    // - Produce averaged model update
}
