// BeatFMHead.swift
// AudioML
//
// Beat tracking head — processes CultureMERT embeddings to detect beats and downbeats.

import Foundation
import CoreML

/// Beat tracking head that processes CultureMERT embeddings to produce
/// beat and downbeat timestamps via peak picking on activation curves.
struct BeatFMHead: Sendable {

    /// Minimum interval between detected beats in seconds (caps at ~240 BPM).
    private let minBeatInterval: Float = 0.25

    /// Minimum interval between downbeats in seconds (caps at ~60 BPM for downbeats).
    private let minDownbeatInterval: Float = 1.0

    /// Hop size in seconds between embedding frames (CultureMERT outputs at ~50Hz).
    private let hopSize: Float = 0.02

    /// Detect beats and downbeats from CultureMERT embeddings.
    ///
    /// - Parameter embeddings: MLMultiArray of shape [1, numFrames, 768].
    /// - Returns: Tuple of beat timestamps and downbeat timestamps in seconds.
    func detectBeats(embeddings: MLMultiArray) -> (beats: [Float], downbeats: [Float]) {
        let numFrames = embeddings.shape[1].intValue
        let embDim = embeddings.shape[2].intValue

        guard numFrames > 0 else {
            return (beats: [], downbeats: [])
        }

        // Compute beat activation curve by summing absolute values across
        // the first quarter of embedding dimensions (rhythm-sensitive features).
        var beatActivation = [Float](repeating: 0, count: numFrames)
        var downbeatActivation = [Float](repeating: 0, count: numFrames)

        let rhythmDimEnd = min(embDim / 4, embDim)
        let downbeatDimStart = embDim / 4
        let downbeatDimEnd = min(embDim / 2, embDim)

        for frame in 0..<numFrames {
            var rhythmSum: Float = 0
            var downbeatSum: Float = 0

            for dim in 0..<rhythmDimEnd {
                let idx = frame * embDim + dim
                let val = embeddings[idx].floatValue
                rhythmSum += abs(val)
            }

            for dim in downbeatDimStart..<downbeatDimEnd {
                let idx = frame * embDim + dim
                let val = embeddings[idx].floatValue
                downbeatSum += abs(val)
            }

            beatActivation[frame] = rhythmSum / Float(rhythmDimEnd)
            downbeatActivation[frame] = downbeatSum / Float(downbeatDimEnd - downbeatDimStart)
        }

        // Peak picking with adaptive threshold
        let beats = pickPeaks(
            activation: beatActivation,
            minInterval: minBeatInterval,
            hopSize: hopSize
        )

        let downbeats = pickPeaks(
            activation: downbeatActivation,
            minInterval: minDownbeatInterval,
            hopSize: hopSize
        )

        return (beats: beats, downbeats: downbeats)
    }

    /// Peak picking algorithm with adaptive threshold.
    ///
    /// A peak is selected when:
    /// 1. The activation exceeds the adaptive threshold (mean + 0.5 * std).
    /// 2. The frame is a local maximum within a window.
    /// 3. Minimum inter-peak interval is respected.
    private func pickPeaks(
        activation: [Float],
        minInterval: Float,
        hopSize: Float
    ) -> [Float] {
        let count = activation.count
        guard count > 2 else { return [] }

        // Compute mean and standard deviation for adaptive threshold
        let mean = activation.reduce(0, +) / Float(count)
        let variance = activation.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(count)
        let std = sqrt(variance)
        let threshold = mean + 0.5 * std

        let minSamples = Int(minInterval / hopSize)
        let windowSize = max(3, minSamples / 2)

        var peaks: [Float] = []
        var lastPeakFrame = -minSamples // Allow first peak at frame 0

        for i in 1..<(count - 1) {
            // Check minimum interval
            guard (i - lastPeakFrame) >= minSamples else { continue }

            // Check threshold
            guard activation[i] > threshold else { continue }

            // Check local maximum within window
            let windowStart = max(0, i - windowSize)
            let windowEnd = min(count, i + windowSize + 1)
            var isMax = true
            for j in windowStart..<windowEnd {
                if j != i && activation[j] > activation[i] {
                    isMax = false
                    break
                }
            }

            if isMax {
                peaks.append(Float(i) * hopSize)
                lastPeakFrame = i
            }
        }

        return peaks
    }
}
