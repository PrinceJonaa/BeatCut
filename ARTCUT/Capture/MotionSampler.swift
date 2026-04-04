// MotionSampler.swift
// ARTCUT — Capture Layer (WF-002)

import Foundation
import Vision
import CoreMedia

// MARK: - Types

/// A single motion sample captured at a specific point in time.
struct MotionSample: Sendable {
    /// Presentation timestamp of the frame.
    let timestamp: CMTime
    /// Normalised energy score for this frame (0 = still, 1 = max movement).
    let energy: Float
}

/// Errors specific to motion sampling.
enum MotionSamplerError: Error {
    case imageCreationFailed
    case poseDetectionFailed(Error)
}

// MARK: - MotionSampler

/// Samples body pose data during recording for motion energy scoring.
class MotionSampler {

    /// Accumulated samples, ordered by timestamp.
    private(set) var samples: [MotionSample] = []

    /// Keypoints from the previous frame, used to compute inter-frame deltas.
    private var previousKeypoints: [VNHumanBodyPoseObservation.JointName: CGPoint]?

    private let requestHandler = VNSequenceRequestHandler()

    // MARK: - Sampling

    /// Processes a single video frame, detects body pose, and records a motion sample.
    func startSampling(from sampleBuffer: CMSampleBuffer) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

        let request = VNDetectHumanBodyPoseRequest()

        do {
            try requestHandler.perform([request], on: pixelBuffer, orientation: .up)
        } catch {
            return
        }

        guard let observation = request.results?.first else {
            // No body detected — record zero energy
            samples.append(MotionSample(timestamp: timestamp, energy: 0))
            return
        }

        let currentKeypoints = extractKeypoints(from: observation)
        let energy = computeDelta(current: currentKeypoints)
        previousKeypoints = currentKeypoints

        samples.append(MotionSample(timestamp: timestamp, energy: energy))
    }

    // MARK: - Energy Computation

    /// Returns the aggregate motion energy score across all collected samples.
    /// The score is the mean energy, clamped to [0, 1].
    func computeMotionEnergy() -> Float {
        guard !samples.isEmpty else { return 0 }
        let total = samples.reduce(Float(0)) { $0 + $1.energy }
        return min(total / Float(samples.count), 1.0)
    }

    /// Resets all stored samples and previous-frame state.
    func reset() {
        samples.removeAll()
        previousKeypoints = nil
    }

    // MARK: - Private Helpers

    /// Extracts recognised joint positions from a body pose observation.
    private func extractKeypoints(
        from observation: VNHumanBodyPoseObservation
    ) -> [VNHumanBodyPoseObservation.JointName: CGPoint] {
        let jointNames: [VNHumanBodyPoseObservation.JointName] = [
            .nose, .neck,
            .leftShoulder, .rightShoulder,
            .leftElbow, .rightElbow,
            .leftWrist, .rightWrist,
            .leftHip, .rightHip,
            .leftKnee, .rightKnee,
            .leftAnkle, .rightAnkle
        ]

        var keypoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        for joint in jointNames {
            if let point = try? observation.recognizedPoint(joint),
               point.confidence > 0.3 {
                keypoints[joint] = point.location
            }
        }
        return keypoints
    }

    /// Computes the normalised inter-frame delta between the current keypoints and the previous frame.
    private func computeDelta(
        current: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> Float {
        guard let previous = previousKeypoints else { return 0 }

        var totalDelta: CGFloat = 0
        var matchedJoints: Int = 0

        for (joint, currentPoint) in current {
            guard let previousPoint = previous[joint] else { continue }
            let dx = currentPoint.x - previousPoint.x
            let dy = currentPoint.y - previousPoint.y
            totalDelta += sqrt(dx * dx + dy * dy)
            matchedJoints += 1
        }

        guard matchedJoints > 0 else { return 0 }

        // Average displacement per joint.
        // Vision normalised coords are 0-1, so a delta of ~0.05 per joint is moderate movement.
        // Scale so that 0.05 average maps to ~0.5 energy.
        let averageDelta = totalDelta / CGFloat(matchedJoints)
        let scaled = Float(averageDelta / 0.1)
        return min(max(scaled, 0), 1)
    }
}
