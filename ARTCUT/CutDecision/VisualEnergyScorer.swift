// VisualEnergyScorer.swift
// ARTCUT — CutDecision Layer (WF-003)

import Foundation

/// Motion sample data bridged from the Capture layer.
/// Local struct to avoid importing Capture types directly (tier separation).
struct MotionSampleInfo: Sendable {
    let timestamp: Float
    let energy: Float
}

/// Scores visual energy at each potential cut point using motion data.
class VisualEnergyScorer {

    /// Half-width of the scoring window in seconds.
    /// Samples within ±windowRadius of the query timestamp contribute to the score.
    private let windowRadius: Float

    init(windowRadius: Float = 0.15) {
        self.windowRadius = max(windowRadius, 0.01)
    }

    /// Compute a 0.0–1.0 visual energy score at `timestamp` by averaging
    /// motion energy in a window around it and normalising against the
    /// global maximum energy across all samples.
    ///
    /// - Parameters:
    ///   - timestamp: The time (in seconds) of the candidate cut point.
    ///   - motionSamples: All available motion samples, sorted by timestamp.
    /// - Returns: Normalised energy score clamped to [0, 1].
    func scoreVisualEnergy(at timestamp: Float, motionSamples: [MotionSampleInfo]) -> Float {
        guard !motionSamples.isEmpty else { return 0.0 }

        // Global max for normalisation
        let globalMax = motionSamples.map(\.energy).max() ?? 1.0
        guard globalMax > 0 else { return 0.0 }

        // Gather samples inside the window
        let windowStart = timestamp - windowRadius
        let windowEnd = timestamp + windowRadius

        var sum: Float = 0.0
        var count: Int = 0
        for sample in motionSamples {
            if sample.timestamp >= windowStart && sample.timestamp <= windowEnd {
                sum += sample.energy
                count += 1
            }
        }

        guard count > 0 else {
            // No samples in window — find the nearest sample and use its energy
            let nearest = motionSamples.min(by: {
                abs($0.timestamp - timestamp) < abs($1.timestamp - timestamp)
            })
            guard let nearest = nearest else { return 0.0 }
            return min(max(nearest.energy / globalMax, 0.0), 1.0)
        }

        let avg = sum / Float(count)
        return min(max(avg / globalMax, 0.0), 1.0)
    }
}
