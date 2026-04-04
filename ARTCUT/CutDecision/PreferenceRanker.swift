// PreferenceRanker.swift
// ARTCUT — CutDecision Layer (WF-003)

import Foundation

// MARK: - Transition type (matches cut.proto transition_type values)

enum TransitionType: String, Sendable, CaseIterable {
    case hardCut = "hard_cut"
    case blurPush = "blur_push"
    case matchCut = "match_cut"
    case whipPan = "whip_pan"
    case flash = "flash"
    case crossDissolve = "cross_dissolve"
}

// MARK: - Output type (mirrors cut.proto ConfirmedCut)

struct ConfirmedCut: Sendable {
    let cutId: String
    let timestamp: Float
    let takeId: String
    let takeLocalURL: URL
    let wasNudged: Bool
    let nudgeFrames: Int32
    let transitionType: TransitionType
    let harmonicScore: Float
    let visualScore: Float
    let preferenceScore: Float
}

// MARK: - Ranker

/// Ranks cut candidates using combined harmonic, visual, motion, and
/// learned preference scores. Falls back to score-only ranking when no
/// preference model is available.
class PreferenceRanker {

    // Default blending weights
    private let harmonicWeight: Float
    private let visualWeight: Float
    private let motionWeight: Float

    /// How much to blend learned preferences into the final score (0 = ignore, 1 = fully replace).
    private let preferenceBlend: Float

    /// Optional per-candidate preference scores keyed by candidate id.
    /// Supplied by the PreferenceLSTM inference head when a model is loaded.
    private let preferenceScores: [String: Float]?

    /// - Parameters:
    ///   - preferenceScores: Per-candidate id → preference score from the LSTM.
    ///     Pass `nil` when the model hasn't been loaded yet.
    ///   - harmonicWeight: Weight for harmonic score (default 0.3).
    ///   - visualWeight: Weight for visual score (default 0.4).
    ///   - motionWeight: Weight for motion energy (default 0.3).
    ///   - preferenceBlend: Blend factor for learned preferences (default 0.25).
    init(
        preferenceScores: [String: Float]? = nil,
        harmonicWeight: Float = 0.3,
        visualWeight: Float = 0.4,
        motionWeight: Float = 0.3,
        preferenceBlend: Float = 0.25
    ) {
        self.preferenceScores = preferenceScores
        self.harmonicWeight = harmonicWeight
        self.visualWeight = visualWeight
        self.motionWeight = motionWeight
        self.preferenceBlend = preferenceBlend
    }

    // MARK: - Public API

    /// Rank candidates by combined score and return them as `ConfirmedCut`s
    /// sorted descending by final score.
    func rank(candidates: [CutCandidate]) -> [ConfirmedCut] {
        let scored: [(ConfirmedCut, Float)] = candidates.map { candidate in
            let baseScore =
                harmonicWeight * candidate.harmonicScore +
                visualWeight * candidate.visualScore +
                motionWeight * candidate.motionEnergy

            var prefScore: Float = 0.0
            var finalScore = baseScore

            if let prefs = preferenceScores, let pref = prefs[candidate.id] {
                prefScore = pref
                // Blend: (1 - blend) * base + blend * pref
                finalScore = (1.0 - preferenceBlend) * baseScore + preferenceBlend * pref
            }

            let transition = assignTransition(harmonicScore: candidate.harmonicScore)

            let confirmed = ConfirmedCut(
                cutId: candidate.id,
                timestamp: candidate.timestamp,
                takeId: candidate.takeId,
                takeLocalURL: candidate.takeLocalURL,
                wasNudged: false,
                nudgeFrames: 0,
                transitionType: transition,
                harmonicScore: candidate.harmonicScore,
                visualScore: candidate.visualScore,
                preferenceScore: prefScore
            )
            return (confirmed, finalScore)
        }

        // Sort descending by final score
        return scored
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    // MARK: - Transition assignment

    /// Assign a transition type based on harmonic score thresholds.
    /// High harmonic → matchCut, low → hardCut, medium → crossDissolve.
    private func assignTransition(harmonicScore: Float) -> TransitionType {
        if harmonicScore >= 0.7 {
            return .matchCut
        } else if harmonicScore <= 0.3 {
            return .hardCut
        } else {
            return .crossDissolve
        }
    }
}
