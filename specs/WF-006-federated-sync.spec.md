# SPEC: WF-006 — Federated Sync
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The on-device federated training pipeline that trains the PreferenceLSTM on local behavioral data, applies differential privacy noise, and uploads gradient deltas to the Rust aggregation server.

## Layer
Federated

## Dependencies (must be merged before this task starts)
- [ ] WF-003 (TrainingSignalLogger producing training data)
- [ ] T-103 (Rust aggregation server endpoints)
- [ ] T-001 (gradient_upload.proto contract)

## Public API Surface
```swift
public class FederatedTrainer {
    public init(modelPath: URL, privacyBudget: PrivacyBudget)
    public func train(on signals: [TrainingSignal]) async throws -> GradientDelta
}

public class GradientUploader {
    public init(serverURL: URL)
    public func upload(delta: GradientDelta, cohortId: String) async throws -> UploadResult
}

public struct PrivacyBudget {
    public let epsilon: Double  // default 1.0
    public let delta: Double    // default 1e-5
}
```

## Input Contract
Training signals from WF-003 TrainingSignalLogger

## Output Contract
`GradientUploadRequest` as defined in `contracts/proto/gradient_upload.proto`

## Acceptance Criteria
- [ ] AC-1: Training completes within BGProcessingTask time window
- [ ] AC-2: DP noise satisfies (epsilon=1.0, delta=1e-5) — verified by unit test
- [ ] AC-3: GradientUploadRequest contains ZERO PII fields (CI-enforced)
- [ ] AC-4: Upload includes SHA-256 payload checksum
- [ ] AC-5: Gradient L2 norm outliers (>3sigma) are clipped before upload

## Failure Modes
- Insufficient training data → skip training cycle, log
- Server unreachable → queue for retry on next BGProcessingTask
- Privacy budget exhausted → stop training until budget resets

## Privacy Constraints
- **CRITICAL**: GradientUploadRequest must NEVER contain artist_id, user_id, device_id
- Only cohort_id (genre hash) identifies the upload
- Gradient deltas are DP-noised before leaving device

## Notes / Assumptions
- OQ-3 affects whether epsilon is configurable
- OQ-7 affects whether full LSTM retraining is feasible in background
- MIN_COHORT_SIZE = 10 enforced server-side
