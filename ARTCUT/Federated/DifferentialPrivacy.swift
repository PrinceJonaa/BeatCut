// DifferentialPrivacy.swift
// ARTCUT — Federated Layer (WF-006)

import Foundation

/// Applies differential privacy noise to gradient deltas before upload.
struct DifferentialPrivacy {

    /// Privacy budget parameters for the Gaussian mechanism.
    struct PrivacyBudget: Sendable {
        /// Privacy loss parameter. Lower = more private. Must be > 0.
        var epsilon: Double = 1.0
        /// Probability of privacy breach. Must be in (0, 1).
        var delta: Double = 1e-5
    }

    // MARK: - Gaussian Mechanism

    /// Adds calibrated Gaussian noise to each gradient delta.
    ///
    /// Noise scale (sigma) is derived from the Gaussian mechanism:
    ///   sigma = sensitivity * sqrt(2 * ln(1.25 / delta)) / epsilon
    ///
    /// Sensitivity is assumed to be 1.0 (gradients should be clipped
    /// to unit L2 norm before calling this function).
    static func addNoise(
        to gradients: [GradientDelta],
        budget: PrivacyBudget
    ) -> [GradientDelta] {
        let sensitivity: Double = 1.0
        let sigma = sensitivity * sqrt(2.0 * log(1.25 / budget.delta)) / budget.epsilon

        return gradients.map { delta in
            var noisy = delta
            noisy.values = delta.values.map { value in
                value + Float(gaussianSample(sigma: sigma))
            }
            return noisy
        }
    }

    // MARK: - L2 Norm Clipping

    /// Clips gradient vectors so their L2 norm does not exceed `maxNorm`.
    /// Vectors within the norm bound are left unchanged.
    static func clipL2Norm(
        gradients: [GradientDelta],
        maxNorm: Float
    ) -> [GradientDelta] {
        return gradients.map { delta in
            let norm = computeL2Norm(delta.values)
            guard norm > maxNorm else { return delta }
            let scale = maxNorm / norm
            var clipped = delta
            clipped.values = delta.values.map { $0 * scale }
            return clipped
        }
    }

    /// Computes the L2 (Euclidean) norm of a vector.
    static func computeL2Norm(_ values: [Float]) -> Float {
        let sumOfSquares = values.reduce(Float(0)) { acc, v in acc + v * v }
        return sqrt(sumOfSquares)
    }

    // MARK: - Private Helpers

    /// Generates a sample from N(0, sigma^2) using the Box-Muller transform.
    private static func gaussianSample(sigma: Double) -> Double {
        // Box-Muller transform: two uniform samples -> one Gaussian sample.
        let u1 = Double.random(in: Double.leastNonzeroMagnitude ..< 1.0)
        let u2 = Double.random(in: 0 ..< 2.0 * .pi)
        let z = sqrt(-2.0 * log(u1)) * cos(u2)
        return z * sigma
    }
}
