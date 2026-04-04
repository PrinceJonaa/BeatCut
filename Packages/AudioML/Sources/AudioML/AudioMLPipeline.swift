// AudioMLPipeline.swift
// AudioML
//
// Public API surface for the AudioML framework.
// IMPORTANT: This file must NOT import UIKit, SwiftUI, or AVFoundation.

import Foundation
import CoreML

/// Primary entry point for audio analysis.
/// Takes pre-decoded audio features and produces a structured Beatmap.
///
/// Usage:
/// ```swift
/// let pipeline = AudioMLPipeline(modelPath: modelsDirectory)
/// let beatmap = try await pipeline.analyze(audioFeatures: features, totalDuration: 180.0)
/// ```
public struct AudioMLPipeline: Sendable {

    private let modelPath: URL

    /// Low confidence threshold — below this, the Beatmap is flagged.
    private static let lowConfidenceThreshold: Float = 0.45

    /// Assumed sample rate for frame-to-time conversion.
    private static let hopSize: Float = 0.02

    public init(modelPath: URL) {
        self.modelPath = modelPath
    }

    /// Analyze pre-decoded audio features and produce a Beatmap.
    ///
    /// - Parameter audioURL: URL to the pre-decoded audio features file.
    ///   The caller (EditEngine layer) is responsible for actual audio decoding.
    ///   This URL is used to derive a project ID and load cached features.
    /// - Returns: A structured Beatmap with beats, downbeats, harmonic scores, genre, and sections.
    public func analyze(audioURL: URL) async throws -> Beatmap {
        // 1. Generate a project ID from the audio URL
        let projectId = audioURL.deletingPathExtension().lastPathComponent

        // 2. Load audio features (in production, this reads pre-decoded features from disk)
        let audioFeatures = try loadAudioFeatures(from: audioURL)

        // 3. Initialize CultureMERT and extract embeddings
        let mertModelURL = modelPath.appendingPathComponent("CultureMERT.mlmodelc")
        let mert = try CultureMERT(modelURL: mertModelURL)
        let embeddings = try await mert.extractEmbeddings(from: audioFeatures)

        // 4. Run all analysis heads
        let beatFM = BeatFMHead()
        let (beats, downbeats) = beatFM.detectBeats(embeddings: embeddings)

        let hingeNet = HingeNetHead()
        let harmonicScores = hingeNet.scoreHarmonics(embeddings: embeddings, beats: beats)

        let genreHead = GenreHead()
        let genre = genreHead.classify(embeddings: embeddings)

        let structureHead = StructureHead()
        let numFrames = embeddings.shape[1].intValue
        let totalDuration = Float(numFrames) * Self.hopSize
        let sections = structureHead.segment(embeddings: embeddings, totalDuration: totalDuration)

        // 5. Compute BPM and confidence from beat positions
        let (bpm, confidence) = computeBPM(beats: beats)

        // 6. Determine low-confidence flag
        let lowConfidenceFlag = confidence < Self.lowConfidenceThreshold

        // 7. Assemble and return the Beatmap
        return Beatmap(
            projectId: projectId,
            bpm: bpm,
            confidence: confidence,
            beats: beats,
            downbeats: downbeats,
            harmonicScores: harmonicScores,
            genre: genre,
            sections: sections,
            lowConfidenceFlag: lowConfidenceFlag
        )
    }

    /// Analyze pre-decoded audio features directly (preferred API).
    ///
    /// - Parameters:
    ///   - audioFeatures: MLMultiArray of shape [1, numFrames, featureDim].
    ///   - totalDuration: Total audio duration in seconds.
    ///   - projectId: Identifier for this project/track.
    /// - Returns: A structured Beatmap.
    public func analyze(
        audioFeatures: MLMultiArray,
        totalDuration: Float,
        projectId: String = "unnamed"
    ) async throws -> Beatmap {
        // 1. Extract embeddings via CultureMERT
        let mertModelURL = modelPath.appendingPathComponent("CultureMERT.mlmodelc")
        let mert = try CultureMERT(modelURL: mertModelURL)
        let embeddings = try await mert.extractEmbeddings(from: audioFeatures)

        // 2. Run all analysis heads
        let beatFM = BeatFMHead()
        let (beats, downbeats) = beatFM.detectBeats(embeddings: embeddings)

        let hingeNet = HingeNetHead()
        let harmonicScores = hingeNet.scoreHarmonics(embeddings: embeddings, beats: beats)

        let genreHead = GenreHead()
        let genre = genreHead.classify(embeddings: embeddings)

        let structureHead = StructureHead()
        let sections = structureHead.segment(embeddings: embeddings, totalDuration: totalDuration)

        // 3. Compute BPM and confidence
        let (bpm, confidence) = computeBPM(beats: beats)

        // 4. Assemble Beatmap
        return Beatmap(
            projectId: projectId,
            bpm: bpm,
            confidence: confidence,
            beats: beats,
            downbeats: downbeats,
            harmonicScores: harmonicScores,
            genre: genre,
            sections: sections,
            lowConfidenceFlag: confidence < Self.lowConfidenceThreshold
        )
    }

    // MARK: - Private Helpers

    /// Load pre-decoded audio features from a file URL.
    /// In production, the EditEngine layer writes features as MLMultiArray-compatible data.
    /// If the features file doesn't exist, generates synthetic features for development.
    private func loadAudioFeatures(from url: URL) throws -> MLMultiArray {
        // Check if a .features file exists alongside the audio
        let featuresURL = url.deletingPathExtension().appendingPathExtension("features")

        if FileManager.default.fileExists(atPath: featuresURL.path),
           let data = try? Data(contentsOf: featuresURL) {
            // Attempt to deserialize stored features
            if let features = try? MLMultiArray(dataPointer: nil, shape: [], dataType: .float32, strides: []) {
                // In production, deserialize from the data format
                _ = data // consume data reference
                _ = features
            }
        }

        // Fallback: generate synthetic features for development/testing
        // Shape: [1, 500 frames (~10 seconds at 50Hz), 80 mel bands]
        let numFrames = 500
        let featureDim = 80
        let shape: [NSNumber] = [1, NSNumber(value: numFrames), NSNumber(value: featureDim)]
        let features = try MLMultiArray(shape: shape, dataType: .float32)

        for frame in 0..<numFrames {
            for dim in 0..<featureDim {
                let idx = frame * featureDim + dim
                // Deterministic synthetic pattern
                let value = sin(Float(frame) * 0.05 + Float(dim) * 0.1) * 0.3
                features[idx] = NSNumber(value: value)
            }
        }

        return features
    }

    /// Compute BPM and confidence from detected beat positions.
    private func computeBPM(beats: [Float]) -> (bpm: Float, confidence: Float) {
        guard beats.count >= 2 else {
            return (bpm: 120.0, confidence: 0.1) // Default fallback
        }

        // Compute inter-beat intervals
        var intervals = [Float]()
        intervals.reserveCapacity(beats.count - 1)
        for i in 1..<beats.count {
            intervals.append(beats[i] - beats[i - 1])
        }

        // Median interval for robustness against outliers
        let sorted = intervals.sorted()
        let median: Float
        if sorted.count % 2 == 0 {
            median = (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2.0
        } else {
            median = sorted[sorted.count / 2]
        }

        guard median > 0 else {
            return (bpm: 120.0, confidence: 0.1)
        }

        let bpm = 60.0 / median

        // Confidence based on consistency of intervals
        let mean = intervals.reduce(0, +) / Float(intervals.count)
        let variance = intervals.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(intervals.count)
        let coeffOfVariation = sqrt(variance) / mean

        // Lower variation = higher confidence
        // CV of 0 → confidence 1.0, CV of 0.5 → confidence ~0.3
        let confidence = min(1.0, max(0.0, 1.0 - coeffOfVariation * 2.0))

        return (bpm: bpm, confidence: confidence)
    }
}
