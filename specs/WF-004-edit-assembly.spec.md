# SPEC: WF-004 — Edit Assembly
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The non-destructive edit graph that assembles confirmed cuts into an AVMutableComposition. Manages clip ordering, transition placement, and the A/B track interleaving pattern required for AVFoundation transitions.

## Layer
EditEngine

## Dependencies (must be merged before this task starts)
- [ ] WF-003 (ConfirmedCuts with transition types)
- [ ] T-001 (edit_graph.proto contract)

## Public API Surface
```swift
public class EditAssembler {
    public init(cuts: [ConfirmedCut], audioURL: URL)
    public func assemble() throws -> EditGraph
    public func reorder(cutId: String, toIndex: Int) throws
    public func updateTransition(at index: Int, type: TransitionType) throws
}

public struct EditGraph {
    public let composition: AVMutableComposition
    public let videoComposition: AVMutableVideoComposition
    public let transitions: [TransitionDescriptor]
}
```

## Input Contract
`ConfirmedCut[]` from `contracts/proto/cut.proto`

## Output Contract
`EditGraph` as defined in `contracts/proto/edit_graph.proto`

## Acceptance Criteria
- [ ] AC-1: Edit graph produces a valid AVMutableComposition that can be played
- [ ] AC-2: A/B track interleaving pattern is correctly implemented for transitions
- [ ] AC-3: Clips can be reordered without rebuilding the entire composition
- [ ] AC-4: Transition types from cut.proto are applied at junction points

## Failure Modes
- Clip file missing at localURL → throw EditError.clipNotFound
- Invalid transition overlap → adjust to minimum valid duration
- Composition exceeds memory limits → stream assembly for long edits

## Privacy Constraints
- No network access from EditEngine layer
- All composition data stays on device

## Notes / Assumptions
- A/B track interleaving is the ONLY correct approach for AVMutableComposition transitions — do not simplify
- OQ-4 affects TimelineView implementation but not EditAssembler
