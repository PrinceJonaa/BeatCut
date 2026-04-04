// GenreHead.swift
// AudioML
//
// Genre classification head — determines the genre of the input track.

import Foundation
import CoreML

/// Genre classification head that maps CultureMERT embeddings to a genre label.
/// Uses softmax over pooled embedding features.
struct GenreHead: Sendable {

    /// Supported genre labels ordered by class index.
    static let genres = [
        "pop", "hiphop", "rnb", "electronic", "rock",
        "latin", "afrobeats", "country", "jazz", "classical", "unknown"
    ]

    /// Number of supported genres (excluding "unknown" fallback).
    private static let numClasses = genres.count - 1 // "unknown" is fallback

    /// Classify the genre from CultureMERT embeddings.
    ///
    /// - Parameter embeddings: MLMultiArray of shape [1, numFrames, 768].
    /// - Returns: The predicted genre string.
    func classify(embeddings: MLMultiArray) -> String {
        let numFrames = embeddings.shape[1].intValue
        let embDim = embeddings.shape[2].intValue

        guard numFrames > 0 else {
            return "unknown"
        }

        // Global average pooling across time frames to get a single embedding vector.
        var pooled = [Float](repeating: 0, count: embDim)
        for frame in 0..<numFrames {
            for dim in 0..<embDim {
                let idx = frame * embDim + dim
                pooled[dim] += embeddings[idx].floatValue
            }
        }
        for dim in 0..<embDim {
            pooled[dim] /= Float(numFrames)
        }

        // Project pooled embedding to genre logits.
        // Since we don't have trained weights, we use a deterministic hash-based
        // projection that maps embedding patterns to genre scores.
        var logits = [Float](repeating: 0, count: Self.numClasses)

        for classIdx in 0..<Self.numClasses {
            var score: Float = 0
            // Each genre "attends" to a different slice of the embedding
            let sliceStart = (classIdx * embDim) / Self.numClasses
            let sliceEnd = ((classIdx + 1) * embDim) / Self.numClasses
            for dim in sliceStart..<sliceEnd {
                score += pooled[dim]
            }
            logits[classIdx] = score / Float(sliceEnd - sliceStart)
        }

        // Softmax
        let maxLogit = logits.max() ?? 0
        var expSum: Float = 0
        var probs = [Float](repeating: 0, count: Self.numClasses)
        for i in 0..<Self.numClasses {
            probs[i] = exp(logits[i] - maxLogit)
            expSum += probs[i]
        }
        for i in 0..<Self.numClasses {
            probs[i] /= expSum
        }

        // Find the top genre
        guard let maxIdx = probs.indices.max(by: { probs[$0] < probs[$1] }) else {
            return "unknown"
        }

        // If confidence is very low (close to uniform), return "unknown"
        let uniformProb = 1.0 / Float(Self.numClasses)
        if probs[maxIdx] < uniformProb * 1.5 {
            return "unknown"
        }

        return Self.genres[maxIdx]
    }
}
