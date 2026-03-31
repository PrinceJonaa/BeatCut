// GradientUploader.swift
// ARTCUT — Federated Layer (WF-006)
//
// PRIVACY INVARIANT: This type must NEVER contain or transmit
// artist_id, user_id, device_id, or any PII. CI-enforced.

import Foundation

/// Uploads DP-noised gradient deltas to the Rust aggregation server.
class GradientUploader {
    // TODO: Implement gradient upload with HMAC-SHA256 signing
    // Only cohort_id (genre hash) identifies the upload — no PII
    // Server URL loaded from environment, never hardcoded
}
