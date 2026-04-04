// PreferenceLSTM.swift
// AudioML
//
// On-device learnable head trained via federated learning.
// Learns artist-specific cut preferences over time.

import Foundation
import CoreML

/// Learnable preference model that scores cut candidates based on
/// harmonic, visual, and motion features. Trained via federated learning
/// (WF-006) and updated via model distribution (WF-007).
///
/// Graceful degradation: if no trained model is available, returns
/// uniform scores so the pipeline still functions.
struct PreferenceLSTM: @unchecked Sendable {

    /// The trained CoreML model, if available.
    private let model: MLModel?

    /// Whether a trained model is loaded.
    var isModelLoaded: Bool { model != nil }

    /// Initialize with an optional model URL.
    /// If the URL is nil or the file doesn't exist, the model operates
    /// in fallback mode with uniform scoring.
    ///
    /// - Parameter modelURL: Optional URL to the .mlmodelc directory.
    init(modelURL: URL?) throws {
        guard let url = modelURL,
              FileManager.default.fileExists(atPath: url.path) else {
            self.model = nil
            return
        }

        let config = MLModelConfiguration()
        config.computeUnits = .cpuOnly // LSTM runs best on CPU
        do {
            self.model = try MLModel(contentsOf: url, configuration: config)
        } catch {
            // Non-fatal: fall back to uniform scoring
            self.model = nil
        }
    }

    /// Score a set of cut candidates.
    ///
    /// Each candidate has three features:
    /// - `harmonicScore`: How harmonically rich the beat position is (0–1).
    /// - `visualScore`: Visual saliency at this point (0–1).
    /// - `motionEnergy`: Amount of motion/movement at this point (0–1).
    ///
    /// - Parameter candidates: Array of candidate feature tuples.
    /// - Returns: Array of preference scores (0–1), one per candidate.
    ///   Higher scores indicate better cut points according to learned preferences.
    func score(
        candidates: [(harmonicScore: Float, visualScore: Float, motionEnergy: Float)]
    ) -> [Float] {
        guard !candidates.isEmpty else { return [] }

        // If no model is loaded, return uniform scores (graceful degradation).
        guard let model = self.model else {
            let uniformScore = 1.0 / Float(candidates.count)
            return [Float](repeating: uniformScore, count: candidates.count)
        }

        // Run each candidate through the model.
        return candidates.map { candidate in
            do {
                let input = try MLMultiArray(shape: [1, 3], dataType: .float32)
                input[0] = NSNumber(value: candidate.harmonicScore)
                input[1] = NSNumber(value: candidate.visualScore)
                input[2] = NSNumber(value: candidate.motionEnergy)

                let features = try MLDictionaryFeatureProvider(
                    dictionary: ["features": MLFeatureValue(multiArray: input)]
                )
                let result = try model.prediction(from: features)

                if let scoreArray = result.featureValue(for: "score")?.multiArrayValue {
                    return min(1.0, max(0.0, scoreArray[0].floatValue))
                }
            } catch {
                // Inference failed for this candidate — return neutral score
            }
            return 1.0 / Float(candidates.count)
        }
    }
}
