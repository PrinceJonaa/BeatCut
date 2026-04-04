// TransitionGrammar.swift
// ARTCUT — EditEngine Layer (WF-004)

import Foundation
import AVFoundation

/// Rules for transition type selection based on harmonic, visual, and motion scores.
/// Types: hard_cut | blur_push | match_cut | whip_pan | flash | cross_dissolve
struct TransitionGrammar {

    // MARK: - All Known Types

    static let allTransitionTypes: [String] = [
        "hard_cut",
        "blur_push",
        "match_cut",
        "whip_pan",
        "flash",
        "cross_dissolve"
    ]

    // MARK: - Selection Logic

    /// Selects the best transition type given analysis scores and the musical section.
    ///
    /// Rules:
    ///   - chorus / drop → energetic transitions (whip_pan, flash)
    ///   - verse / intro  → subtle transitions (cross_dissolve, hard_cut)
    ///   - high harmonic score (≥ 0.75) → match_cut (regardless of section)
    ///   - high motion energy (≥ 0.8) in energetic sections → flash
    ///   - otherwise fall back to section-based defaults
    static func selectTransition(
        harmonicScore: Float,
        visualScore: Float,
        motionEnergy: Float,
        sectionType: String
    ) -> String {
        // High harmonic similarity overrides section: use match_cut
        if harmonicScore >= 0.75 {
            return "match_cut"
        }

        let section = sectionType.lowercased()

        switch section {
        case "chorus", "drop":
            // Energetic sections
            if motionEnergy >= 0.8 {
                return "flash"
            }
            if visualScore >= 0.6 {
                return "whip_pan"
            }
            return "blur_push"

        case "verse", "intro":
            // Subtle sections
            if visualScore >= 0.7 {
                return "cross_dissolve"
            }
            return "hard_cut"

        case "bridge":
            // Bridge is transitional; moderate energy
            if motionEnergy >= 0.6 {
                return "blur_push"
            }
            return "cross_dissolve"

        case "outro":
            return "cross_dissolve"

        default:
            // Unknown section — conservative default
            return "hard_cut"
        }
    }

    // MARK: - Duration per Type

    /// Returns the appropriate transition duration for a given type.
    /// hard_cut has zero duration; energetic transitions are short; dissolves are longer.
    static func transitionDuration(for type: String) -> CMTime {
        switch type {
        case "hard_cut":
            return CMTime.zero
        case "flash":
            return CMTime(seconds: 0.15, preferredTimescale: 600)
        case "whip_pan":
            return CMTime(seconds: 0.25, preferredTimescale: 600)
        case "blur_push":
            return CMTime(seconds: 0.35, preferredTimescale: 600)
        case "match_cut":
            return CMTime(seconds: 0.20, preferredTimescale: 600)
        case "cross_dissolve":
            return CMTime(seconds: 0.50, preferredTimescale: 600)
        default:
            return CMTime.zero
        }
    }
}
