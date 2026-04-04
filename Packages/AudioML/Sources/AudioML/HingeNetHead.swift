// HingeNetHead.swift
// AudioML
//
// Harmonic-aware analysis head — scores harmonic content at each beat position.

import Foundation
import CoreML

/// Harmonic scoring head that evaluates the harmonic richness at each beat position.
/// Uses CultureMERT embeddings to produce a 0.0–1.0 harmonic score per beat.
struct HingeNetHead: Sendable {

    /// Hop size in seconds between embedding frames.
    private let hopSize: Float = 0.02

    /// Score the harmonic content at each beat position.
    ///
    /// - Parameters:
    ///   - embeddings: MLMultiArray of shape [1, numFrames, 768].
    ///   - beats: Array of beat timestamps in seconds.
    /// - Returns: Array of harmonic scores (0.0–1.0), one per beat.
    func scoreHarmonics(embeddings: MLMultiArray, beats: [Float]) -> [Float] {
        let numFrames = embeddings.shape[1].intValue
        let embDim = embeddings.shape[2].intValue

        guard numFrames > 0, !beats.isEmpty else {
            return []
        }

        // Use the upper half of embedding dimensions (harmonic-sensitive features).
        let harmonicDimStart = embDim / 2
        let harmonicDimEnd = embDim

        // Pre-compute the global max harmonic energy for normalization.
        var globalMax: Float = 1e-6
        for frame in 0..<numFrames {
            var energy: Float = 0
            for dim in harmonicDimStart..<harmonicDimEnd {
                let idx = frame * embDim + dim
                let val = embeddings[idx].floatValue
                energy += val * val
            }
            globalMax = max(globalMax, energy)
        }

        var scores = [Float]()
        scores.reserveCapacity(beats.count)

        for beat in beats {
            let centerFrame = Int(beat / hopSize)
            // Average over a small window around the beat (3 frames)
            let windowStart = max(0, centerFrame - 1)
            let windowEnd = min(numFrames, centerFrame + 2)
            let windowCount = windowEnd - windowStart

            guard windowCount > 0 else {
                scores.append(0.0)
                continue
            }

            var totalEnergy: Float = 0
            for frame in windowStart..<windowEnd {
                var energy: Float = 0
                for dim in harmonicDimStart..<harmonicDimEnd {
                    let idx = frame * embDim + dim
                    let val = embeddings[idx].floatValue
                    energy += val * val
                }
                totalEnergy += energy
            }

            let avgEnergy = totalEnergy / Float(windowCount)
            // Normalize to 0.0–1.0 range
            let score = min(1.0, max(0.0, avgEnergy / globalMax))
            scores.append(score)
        }

        return scores
    }
}
