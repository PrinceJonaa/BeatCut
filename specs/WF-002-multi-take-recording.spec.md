# SPEC: WF-002 — Multi-Take Recording
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The capture engine that manages camera recording sessions with beat-synchronized overlay, motion sampling, and multi-take clip management. Records video clips while displaying the beat grid from WF-001 analysis.

## Layer
Capture

## Dependencies (must be merged before this task starts)
- [ ] WF-001 (Beatmap must be available for beat grid overlay)
- [ ] T-001 (clip.proto contract)

## Public API Surface
```swift
public class CaptureEngine: ObservableObject {
    public func startSession() async throws
    public func stopSession()
    public func startRecording(takeId: String) throws
    public func stopRecording() async -> Take
}

public class TakeManager: ObservableObject {
    @Published public var takes: [Take]
    public func addTake(_ take: Take)
    public func removeTake(id: String)
    public func importFromLibrary(url: URL) async throws -> Take
}

public struct Take: Identifiable, Sendable {
    public let id: String
    public let localURL: URL
    public let duration: TimeInterval
    public let isImported: Bool
    public let createdAt: Date
}
```

## Input Contract
Beatmap from WF-001 (for overlay timing)

## Output Contract
`Take` records stored in CoreData, conforming to `contracts/proto/clip.proto`

## Acceptance Criteria
- [ ] AC-1: Camera preview displays at 60fps with beat grid overlay
- [ ] AC-2: Recording produces valid HEVC video file at configured resolution
- [ ] AC-3: Motion sampling captures body pose data via Vision framework
- [ ] AC-4: Multiple takes can be recorded and managed in a single session
- [ ] AC-5: Clips can be imported from photo library

## Failure Modes
- Camera permission denied → present permission request, do not crash
- Disk space insufficient → warn before recording starts
- Beat grid unavailable → record without overlay (graceful degradation)

## Privacy Constraints
- Video data stored locally only
- Motion data used for scoring only, never uploaded

## Notes / Assumptions
- iOS 26 AVCaptureSession with simultaneous MovieFileOutput + AudioDataOutput
- OQ-6 affects whether cinematic mode capture is included
