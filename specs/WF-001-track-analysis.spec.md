# SPEC: WF-001 — Track Analysis
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The AudioML pipeline that takes a music track as input and produces a structured beatmap containing beat positions, downbeats, harmonic scores, genre classification, and song structure segmentation. Implemented as Swift code within the AudioML SPM package.

## Layer
AudioML

## Dependencies (must be merged before this task starts)
- [ ] T-001 (Protobuf contracts — beatmap.proto must exist)

## Public API Surface
```swift
public struct AudioMLPipeline {
    public init(modelPath: URL)
    public func analyze(audioURL: URL) async throws -> Beatmap
}

public struct Beatmap: Sendable {
    public let projectId: String
    public let bpm: Float
    public let confidence: Float
    public let beats: [Float]
    public let downbeats: [Float]
    public let harmonicScores: [Float]
    public let genre: String
    public let sections: [Section]
    public let lowConfidenceFlag: Bool
}

public struct Section: Sendable {
    public let startTime: Float
    public let endTime: Float
    public let type: SectionType // intro|verse|chorus|bridge|outro|drop|unknown
}
```

## Input Contract
Raw audio file URL (WAV, M4A, MP3 via AVAudioFile — but AudioML itself does not import AVFoundation; audio decoding happens at the boundary before calling AudioML)

## Output Contract
`Beatmap` as defined in `contracts/proto/beatmap.proto`

## Acceptance Criteria
- [ ] AC-1: CultureMERT inference completes in < 200ms on A17 Pro (simulator benchmark acceptable for CI)
- [ ] AC-2: Beatmap output contains non-empty beats[], downbeats[], harmonicScores[] arrays
- [ ] AC-3: Low-confidence flag set when confidence < 0.45
- [ ] AC-4: Genre classification returns one of the supported genre strings
- [ ] AC-5: Section segmentation produces at least one section for any input > 5 seconds

## Failure Modes
- Model file not found at expected path → throw AudioMLError.modelNotFound
- Audio file cannot be decoded → throw AudioMLError.invalidAudioFormat
- Inference timeout (>5s) → throw AudioMLError.inferenceTimeout
- Confidence below threshold → set lowConfidenceFlag, do not throw

## Privacy Constraints
- No user/artist/device identifiers in Beatmap output
- Audio data processed entirely on-device; never transmitted

## Notes / Assumptions
- OQ-1 (model bundled vs downloaded) affects initialization path but not pipeline API
- CultureMERT-95M INT8 quantization assumed; model file ~40MB
