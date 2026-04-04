# SPEC: WF-003 — Cut Decision Engine
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The cut candidate generator and preference ranking system that determines where to place cuts in the video, which take to use at each cut point, and what transition type to apply. Combines audio analysis (beatmap), visual energy scoring, and learned artist preferences.

## Layer
CutDecision

## Dependencies (must be merged before this task starts)
- [ ] WF-001 (Beatmap with beats, downbeats, harmonic scores)
- [ ] WF-002 (Takes with motion data)
- [ ] T-001 (cut.proto contract)

## Public API Surface
```swift
public class CutCandidateGenerator {
    public init(beatmap: Beatmap, takes: [Take])
    public func generateCandidates() -> [CutCandidate]
}

public class PreferenceRanker {
    public init(modelPath: URL)
    public func rank(candidates: [CutCandidate]) -> [ConfirmedCut]
}

public struct CutCandidate {
    public let timestamp: Float
    public let takeId: String
    public let harmonicScore: Float
    public let visualScore: Float
    public let motionEnergy: Float
}

public struct ConfirmedCut: Sendable {
    public let cutId: String
    public let timestamp: Float
    public let takeId: String
    public let takeLocalURL: URL
    public let wasNudged: Bool
    public let nudgeFrames: Int32
    public let transitionType: TransitionType
    public let harmonicScore: Float
    public let visualScore: Float
    public let preferenceScore: Float
}
```

## Input Contract
- `Beatmap` from `contracts/proto/beatmap.proto`
- `Take` records from CoreData

## Output Contract
`ConfirmedCut` as defined in `contracts/proto/cut.proto`

## Acceptance Criteria
- [ ] AC-1: Generates at least one cut candidate per musical section
- [ ] AC-2: Candidates are ranked by combined harmonic + visual + preference scores
- [ ] AC-3: TrainingSignalLogger captures accept/reject/nudge events for federated learning
- [ ] AC-4: Transition type assignment respects harmonic scores (high harmonic → match_cut preferred)

## Failure Modes
- No takes available → return empty candidates list
- PreferenceLSTM model not loaded → fall back to score-only ranking (no learned preferences)
- All candidates below quality threshold → flag for manual review

## Privacy Constraints
- Training signals contain behavioral data only (accept/reject/nudge), no audio features
- No PII in any cut candidate or training signal

## Notes / Assumptions
- PreferenceLSTM is the learnable head trained via federated learning
- Auto-sync priority: motion energy peaks → downbeats → section-aware assignment
