# SPEC: WF-005 — Render + Export
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The Metal-based compositor and export pipeline that renders the edit graph to a final HEVC video file with transitions, effects, and optional Liquid Glass compositing.

## Layer
Render

## Dependencies (must be merged before this task starts)
- [ ] WF-004 (EditGraph with composition and transition descriptors)

## Public API Surface
```swift
public class MetalCompositor {
    public init(device: MTLDevice)
    public func composite(frame: CVPixelBuffer, transition: TransitionDescriptor) -> CVPixelBuffer
}

public class ExportPipeline {
    public init(editGraph: EditGraph)
    public func export(to outputURL: URL, quality: ExportQuality) async throws -> ExportResult
}

public enum ExportQuality {
    case high    // 4K HEVC
    case medium  // 1080p HEVC
    case social  // 1080p optimized for social media
}
```

## Input Contract
`EditGraph` from WF-004

## Output Contract
HEVC video file at specified URL

## Acceptance Criteria
- [ ] AC-1: Export produces valid HEVC video playable in QuickTime/Photos
- [ ] AC-2: Transitions render correctly with Metal shaders
- [ ] AC-3: All Metal work happens on a dedicated dispatch queue (never main thread)
- [ ] AC-4: Export progress is reported via async stream

## Failure Modes
- Metal device unavailable → fall back to CPU compositing
- Disk space insufficient → throw ExportError.insufficientStorage
- Export cancelled → clean up partial file

## Privacy Constraints
- Exported video stored locally; cloud upload only if artist explicitly exports to R2

## Notes / Assumptions
- Liquid Glass compositor is iOS 26 specific
- VTFrameProcessor usage for frame interpolation is not confirmed for real-time (see handoff §5.5)
