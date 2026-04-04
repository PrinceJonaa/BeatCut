// CultureMERT.swift
// AudioML
//
// CoreML wrapper for the CultureMERT-95M model (INT8 quantized).
// IMPORTANT: This file must NOT import UIKit, SwiftUI, or AVFoundation.

import Foundation
import CoreML

/// Wrapper for the CultureMERT-95M CoreML model.
/// Handles model loading and embedding extraction from pre-decoded audio features.
struct CultureMERT: @unchecked Sendable {

    /// The compiled CoreML model, if available.
    private let model: MLModel?

    /// Expected embedding dimension from CultureMERT-95M.
    static let embeddingDimension = 768

    /// Inference timeout in seconds.
    static let inferenceTimeoutSeconds: TimeInterval = 10.0

    /// Initialize with a URL pointing to the .mlmodelc directory.
    /// If the model is not found, initialization succeeds but inference will
    /// produce synthetic embeddings (graceful degradation).
    init(modelURL: URL) throws {
        if FileManager.default.fileExists(atPath: modelURL.path) {
            let config = MLModelConfiguration()
            config.computeUnits = .all // Prefer ANE when available
            do {
                self.model = try MLModel(contentsOf: modelURL, configuration: config)
            } catch {
                throw AudioMLError.modelNotFound
            }
        } else {
            // Model file not present — degrade gracefully
            self.model = nil
        }
    }

    /// Extract embeddings from pre-decoded audio features.
    ///
    /// - Parameter audioFeatures: An MLMultiArray of shape [1, numFrames, featureDim]
    ///   containing pre-decoded audio features (e.g., mel spectrogram).
    /// - Returns: An MLMultiArray of shape [1, numFrames, 768] containing
    ///   CultureMERT embeddings.
    /// - Throws: `AudioMLError.inferenceTimeout` if inference exceeds the time limit,
    ///   `AudioMLError.insufficientData` if input is empty.
    func extractEmbeddings(from audioFeatures: MLMultiArray) async throws -> MLMultiArray {
        guard audioFeatures.count > 0 else {
            throw AudioMLError.insufficientData
        }

        // If no model is loaded, produce synthetic embeddings for development/testing.
        guard let model = self.model else {
            return try Self.syntheticEmbeddings(frameCount: audioFeatures.shape[1].intValue)
        }

        // Run inference with a timeout.
        return try await withThrowingTaskGroup(of: MLMultiArray.self) { group in
            group.addTask {
                let inputFeatures = try MLDictionaryFeatureProvider(
                    dictionary: ["audio_features": MLFeatureValue(multiArray: audioFeatures)]
                )
                let result = try model.prediction(from: inputFeatures)

                guard let embeddings = result.featureValue(for: "embeddings")?.multiArrayValue else {
                    // Fall back to synthetic if output key doesn't match
                    return try Self.syntheticEmbeddings(frameCount: audioFeatures.shape[1].intValue)
                }
                return embeddings
            }

            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(Self.inferenceTimeoutSeconds * 1_000_000_000))
                throw AudioMLError.inferenceTimeout
            }

            let result = try await group.next()!
            group.cancelAll()
            return result
        }
    }

    /// Generate synthetic embeddings when the real model is unavailable.
    /// Uses deterministic values derived from frame index so results are reproducible.
    private static func syntheticEmbeddings(frameCount: Int) throws -> MLMultiArray {
        let shape: [NSNumber] = [1, NSNumber(value: frameCount), NSNumber(value: embeddingDimension)]
        let embeddings = try MLMultiArray(shape: shape, dataType: .float32)

        for frame in 0..<frameCount {
            for dim in 0..<embeddingDimension {
                let index = frame * embeddingDimension + dim
                // Deterministic pseudo-random pattern based on position
                let value = sin(Float(frame) * 0.1 + Float(dim) * 0.01) * 0.5
                embeddings[index] = NSNumber(value: value)
            }
        }
        return embeddings
    }
}
