// FederatedTrainer.swift
// ARTCUT — Federated Layer (WF-006)

import Foundation

/// Configuration for on-device federated training.
struct TrainingConfig: Sendable {
    var learningRate: Float = 0.001
    var epochs: Int = 5
    var batchSize: Int = 32
    var privacyBudget: DifferentialPrivacy.PrivacyBudget = .init()
}

/// A single training sample with feature vector and label.
struct TrainingSignalData: Sendable {
    let features: [Float]
    let label: Float
}

/// Represents the gradient delta for a single model layer.
struct GradientDelta: Sendable {
    let layerName: String
    var values: [Float]
}

/// On-device federated training using simulated gradient computation.
/// No real CoreML training occurs — gradient deltas are computed from
/// the training signals to simulate the forward/backward pass.
class FederatedTrainer {
    private let modelPath: URL
    private let config: TrainingConfig
    private var consumedEpsilon: Double = 0.0

    /// The per-epoch privacy cost. Each epoch consumes a fraction of the
    /// total budget so that full training stays within (epsilon, delta).
    private var perEpochEpsilon: Double {
        config.privacyBudget.epsilon / Double(config.epochs)
    }

    init(modelPath: URL, config: TrainingConfig = TrainingConfig()) {
        self.modelPath = modelPath
        self.config = config
    }

    /// Remaining privacy budget after training rounds.
    var remainingEpsilon: Double {
        max(0, config.privacyBudget.epsilon - consumedEpsilon)
    }

    // MARK: - Training

    /// Runs simulated on-device training on the provided signals and
    /// returns clipped gradient deltas ready for DP noise injection.
    func train(on signals: [TrainingSignalData]) async throws -> [GradientDelta] {
        guard !signals.isEmpty else {
            throw TrainerError.noTrainingData
        }

        // Simulated layer names matching a small LSTM model structure.
        let layerNames = ["lstm_input", "lstm_hidden", "dense_output"]

        // Determine feature dimension from the first sample.
        let featureDim = signals[0].features.count

        // Layer sizes (simulated weight counts).
        let layerSizes = [
            featureDim * 64,  // input -> hidden
            64 * 64,          // hidden -> hidden
            64                 // hidden -> output
        ]

        // Accumulate gradient deltas across epochs.
        var accumulatedDeltas: [[Float]] = layerSizes.map { size in
            [Float](repeating: 0.0, count: size)
        }

        for epoch in 0 ..< config.epochs {
            // Check that we have not exhausted the privacy budget.
            guard consumedEpsilon + perEpochEpsilon <= config.privacyBudget.epsilon + 1e-9 else {
                break
            }

            // Process signals in batches.
            let batches = stride(from: 0, to: signals.count, by: config.batchSize)
            for batchStart in batches {
                let batchEnd = min(batchStart + config.batchSize, signals.count)
                let batch = Array(signals[batchStart ..< batchEnd])
                let batchScale = 1.0 / Float(batch.count)

                for (layerIdx, size) in layerSizes.enumerated() {
                    var layerGrad = [Float](repeating: 0.0, count: size)
                    for sample in batch {
                        // Simulate gradient: use feature statistics to produce
                        // deterministic-ish per-sample gradients.
                        let seed = simulatedGradient(
                            features: sample.features,
                            label: sample.label,
                            layerIndex: layerIdx,
                            size: size,
                            epoch: epoch
                        )
                        for i in 0 ..< size {
                            layerGrad[i] += seed[i]
                        }
                    }
                    // Average over the batch and apply learning rate.
                    for i in 0 ..< size {
                        accumulatedDeltas[layerIdx][i] +=
                            layerGrad[i] * batchScale * config.learningRate
                    }
                }
            }

            consumedEpsilon += perEpochEpsilon
        }

        // Build gradient deltas and clip norms.
        var deltas: [GradientDelta] = zip(layerNames, accumulatedDeltas).map { name, vals in
            GradientDelta(layerName: name, values: vals)
        }

        // Clip L2 norms before returning (pre-DP step).
        let maxNorm: Float = 1.0
        deltas = DifferentialPrivacy.clipL2Norm(gradients: deltas, maxNorm: maxNorm)

        return deltas
    }

    // MARK: - Helpers

    /// Produces a simulated per-sample gradient vector of the given size.
    /// This is a placeholder for the real backward pass.
    private func simulatedGradient(
        features: [Float],
        label: Float,
        layerIndex: Int,
        size: Int,
        epoch: Int
    ) -> [Float] {
        var result = [Float](repeating: 0.0, count: size)
        // Derive a pseudo-gradient from the features and label.
        let featureSum = features.reduce(0, +)
        let error = label - featureSum
        let scale = error * 0.01 / Float(1 + epoch)

        for i in 0 ..< size {
            // Mix in feature values cyclically so different samples
            // produce different gradients.
            let featureVal = features.isEmpty ? 0 : features[i % features.count]
            result[i] = scale * (featureVal + Float(layerIndex) * 0.1)
        }
        return result
    }

    // MARK: - Errors

    enum TrainerError: Error {
        case noTrainingData
        case privacyBudgetExhausted
        case modelLoadFailed
    }
}
