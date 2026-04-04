# SPEC: WF-007 — Model Update
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The model distribution pipeline that downloads aggregated model updates from the server, verifies integrity, and performs atomic model swap on device.

## Layer
Federated

## Dependencies (must be merged before this task starts)
- [ ] WF-006 (Federated sync must be working for aggregation to produce updates)
- [ ] T-103 (Server model distribution endpoint)
- [ ] T-001 (model_update.proto contract)

## Public API Surface
```swift
public class ModelUpdater {
    public init(currentModelPath: URL)
    public func checkForUpdate(serverURL: URL) async throws -> ModelUpdateInfo?
    public func downloadAndApply(update: ModelUpdateInfo) async throws
}

public struct ModelUpdateInfo {
    public let version: String
    public let downloadURL: URL
    public let checksum: String  // SHA-256
    public let size: Int64
}
```

## Input Contract
`ModelUpdateResponse` from server (as defined in `contracts/proto/model_update.proto`)

## Output Contract
Updated `.mlpackage` file on device, atomically swapped

## Acceptance Criteria
- [ ] AC-1: SHA-256 integrity check on every downloaded model
- [ ] AC-2: Atomic model swap — app never uses partially downloaded model
- [ ] AC-3: Rollback to previous model if new model fails inference test
- [ ] AC-4: Model checksum stored in Keychain with correct accessibility

## Failure Modes
- Download interrupted → resume or retry on next BGProcessingTask
- Checksum mismatch → reject update, log security event
- New model fails inference → rollback to previous version

## Privacy Constraints
- Model download authenticated by cohort, not by individual artist
- No PII in model update requests

## Notes / Assumptions
- Silent APNs trigger model check
- R2 signed URLs expire after 15 minutes (HTTPS only)
