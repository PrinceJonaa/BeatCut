// model_store.rs
// ARTCUT — Model version management

use std::collections::HashMap;

/// A specific model version with metadata.
#[derive(Debug, Clone)]
pub struct ModelVersion {
    pub version: String,
    pub checksum: String,
    pub r2_key: String,
    pub created_at: i64, // Unix timestamp (UTC), avoids chrono dependency
}

/// Manages model versions and aggregated updates per cohort.
pub struct ModelStore {
    versions: HashMap<String, Vec<ModelVersion>>,
}

impl ModelStore {
    pub fn new() -> Self {
        Self {
            versions: HashMap::new(),
        }
    }

    /// Get the latest model version for a cohort.
    pub fn get_latest(&self, cohort_id: &str) -> Option<&ModelVersion> {
        self.versions
            .get(cohort_id)
            .and_then(|vs| vs.last())
    }

    /// Register a new model version for a cohort.
    pub fn register_version(&mut self, cohort_id: String, version: ModelVersion) {
        self.versions
            .entry(cohort_id)
            .or_default()
            .push(version);
    }

    /// Check if there is a newer model version than `current_version` for the given cohort.
    pub fn has_update(&self, cohort_id: &str, current_version: &str) -> bool {
        match self.get_latest(cohort_id) {
            Some(latest) => latest.version != current_version,
            None => false,
        }
    }

    /// Get a specific model version by cohort and version string.
    pub fn get_version(&self, cohort_id: &str, version: &str) -> Option<&ModelVersion> {
        self.versions
            .get(cohort_id)
            .and_then(|vs| vs.iter().find(|v| v.version == version))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_register_and_get_latest() {
        let mut store = ModelStore::new();
        store.register_version(
            "cohort1".to_string(),
            ModelVersion {
                version: "v1".to_string(),
                checksum: "abc".to_string(),
                r2_key: "models/cohort1/v1.bin".to_string(),
                created_at: 1000,
            },
        );
        store.register_version(
            "cohort1".to_string(),
            ModelVersion {
                version: "v2".to_string(),
                checksum: "def".to_string(),
                r2_key: "models/cohort1/v2.bin".to_string(),
                created_at: 2000,
            },
        );

        let latest = store.get_latest("cohort1").unwrap();
        assert_eq!(latest.version, "v2");
    }

    #[test]
    fn test_has_update() {
        let mut store = ModelStore::new();
        store.register_version(
            "cohort1".to_string(),
            ModelVersion {
                version: "v2".to_string(),
                checksum: "abc".to_string(),
                r2_key: "key".to_string(),
                created_at: 1000,
            },
        );

        assert!(store.has_update("cohort1", "v1"));
        assert!(!store.has_update("cohort1", "v2"));
        assert!(!store.has_update("unknown", "v1"));
    }
}
