// CutCandidateGenerator.swift
// ARTCUT — CutDecision Layer (WF-003)

import Foundation

// MARK: - Bridging types (layer-separation: no AudioML imports)

/// Mirrors `Section` from beatmap.proto without importing AudioML.
struct SectionInfo: Sendable {
    let startTime: Float
    let endTime: Float
    let type: String // intro|verse|chorus|bridge|outro|drop|unknown
}

/// Minimal take descriptor bridged from the Capture layer.
struct TakeInfo: Sendable {
    let takeId: String
    let startTime: Float
    let endTime: Float
    let localURL: URL
}

// MARK: - Output type

/// A single cut candidate ready for ranking.
struct CutCandidate: Sendable {
    let id: String
    let timestamp: Float
    let takeId: String
    let takeLocalURL: URL
    let harmonicScore: Float
    let visualScore: Float
    let motionEnergy: Float
    let suggestedTransition: TransitionType
}

// MARK: - Generator

/// Generates cut candidates based on beatmap and motion data.
/// Priority: motion energy peaks → downbeats → section-aware assignment.
class CutCandidateGenerator {

    private let beats: [Float]
    private let downbeats: [Float]
    private let harmonicScores: [Float]
    private let sections: [SectionInfo]

    private let visualScorer = VisualEnergyScorer()

    init(beats: [Float], downbeats: [Float], harmonicScores: [Float], sections: [SectionInfo]) {
        self.beats = beats.sorted()
        self.downbeats = Set(downbeats).sorted()
        self.harmonicScores = harmonicScores
        self.sections = sections.sorted { $0.startTime < $1.startTime }
    }

    // MARK: - Public API

    /// Generate cut candidates by evaluating every beat position, scoring
    /// each one, then guaranteeing at least one candidate per section.
    func generateCandidates(takes: [TakeInfo], motionSamples: [MotionSampleInfo]) -> [CutCandidate] {
        guard !takes.isEmpty else { return [] }
        guard !beats.isEmpty else { return [] }

        let downbeatSet = Set(downbeats)

        var candidates: [CutCandidate] = []

        // --- Step 1: Create a candidate for every beat position ---
        for (beatIndex, beatTime) in beats.enumerated() {
            guard let bestTake = bestTake(for: beatTime, from: takes) else { continue }

            let harmonic = harmonicScore(for: beatIndex)
            let visual = visualScorer.scoreVisualEnergy(at: beatTime, motionSamples: motionSamples)
            let motion = motionEnergyAt(beatTime, samples: motionSamples)
            let isDownbeat = downbeatSet.contains(beatTime)

            // Boost score for downbeats
            let downbeatBonus: Float = isDownbeat ? 0.15 : 0.0
            let combinedScore = harmonic + visual + motion + downbeatBonus

            let transition = suggestTransition(harmonicScore: harmonic)

            let candidate = CutCandidate(
                id: UUID().uuidString,
                timestamp: beatTime,
                takeId: bestTake.takeId,
                takeLocalURL: bestTake.localURL,
                harmonicScore: harmonic,
                visualScore: visual,
                motionEnergy: motion,
                suggestedTransition: transition
            )
            candidates.append(candidate)
            _ = combinedScore // used conceptually; ranking happens in PreferenceRanker
        }

        // --- Step 2: Guarantee at least one candidate per section ---
        candidates = ensureSectionCoverage(candidates: candidates, takes: takes, motionSamples: motionSamples)

        return candidates
    }

    // MARK: - Helpers

    /// Find the take whose time range best covers the given timestamp.
    /// Falls back to the take whose midpoint is closest.
    private func bestTake(for timestamp: Float, from takes: [TakeInfo]) -> TakeInfo? {
        // Prefer takes that actually cover the timestamp
        let covering = takes.filter { timestamp >= $0.startTime && timestamp <= $0.endTime }
        if let best = covering.min(by: {
            abs(midpoint($0) - timestamp) < abs(midpoint($1) - timestamp)
        }) {
            return best
        }
        // Fallback: closest take by midpoint
        return takes.min(by: {
            abs(midpoint($0) - timestamp) < abs(midpoint($1) - timestamp)
        })
    }

    private func midpoint(_ take: TakeInfo) -> Float {
        (take.startTime + take.endTime) / 2.0
    }

    /// Return the harmonic score aligned to the beat index, or 0 if out of range.
    private func harmonicScore(for beatIndex: Int) -> Float {
        guard beatIndex >= 0 && beatIndex < harmonicScores.count else { return 0.0 }
        return harmonicScores[beatIndex]
    }

    /// Raw motion energy at a specific timestamp (nearest sample).
    private func motionEnergyAt(_ timestamp: Float, samples: [MotionSampleInfo]) -> Float {
        guard let nearest = samples.min(by: {
            abs($0.timestamp - timestamp) < abs($1.timestamp - timestamp)
        }) else { return 0.0 }
        // Normalise against global max
        let globalMax = samples.map(\.energy).max() ?? 1.0
        guard globalMax > 0 else { return 0.0 }
        return min(max(nearest.energy / globalMax, 0.0), 1.0)
    }

    /// Suggest a transition type based on harmonic score.
    private func suggestTransition(harmonicScore: Float) -> TransitionType {
        if harmonicScore >= 0.7 {
            return .matchCut
        } else if harmonicScore <= 0.3 {
            return .hardCut
        } else {
            return .crossDissolve
        }
    }

    /// Ensure every section has at least one candidate.
    /// If a section has none, insert one at the section midpoint.
    private func ensureSectionCoverage(
        candidates: [CutCandidate],
        takes: [TakeInfo],
        motionSamples: [MotionSampleInfo]
    ) -> [CutCandidate] {
        var result = candidates

        for section in sections {
            let hasCandidate = result.contains {
                $0.timestamp >= section.startTime && $0.timestamp <= section.endTime
            }
            guard !hasCandidate else { continue }

            let sectionMid = (section.startTime + section.endTime) / 2.0
            guard let take = bestTake(for: sectionMid, from: takes) else { continue }

            let visual = visualScorer.scoreVisualEnergy(at: sectionMid, motionSamples: motionSamples)
            let motion = motionEnergyAt(sectionMid, samples: motionSamples)

            let candidate = CutCandidate(
                id: UUID().uuidString,
                timestamp: sectionMid,
                takeId: take.takeId,
                takeLocalURL: take.localURL,
                harmonicScore: 0.0,
                visualScore: visual,
                motionEnergy: motion,
                suggestedTransition: .hardCut
            )
            result.append(candidate)
        }

        return result
    }
}
