// StructureHead.swift
// AudioML
//
// Song structure segmentation head — identifies intro, verse, chorus, etc.

import Foundation
import CoreML

/// Structure segmentation head that detects section boundaries and labels them.
/// Minimum section duration is enforced at 4 seconds.
struct StructureHead: Sendable {

    /// Minimum section duration in seconds.
    private static let minSectionDuration: Float = 4.0

    /// Hop size in seconds between embedding frames.
    private let hopSize: Float = 0.02

    /// Section types to consider (ordered by typical song position).
    private static let sectionTypes: [SectionType] = [
        .intro, .verse, .chorus, .verse, .chorus, .bridge, .chorus, .outro
    ]

    /// Segment the track into structural sections.
    ///
    /// - Parameters:
    ///   - embeddings: MLMultiArray of shape [1, numFrames, 768].
    ///   - totalDuration: Total track duration in seconds.
    /// - Returns: Array of Section structs covering the full duration.
    func segment(embeddings: MLMultiArray, totalDuration: Float) -> [Section] {
        let numFrames = embeddings.shape[1].intValue
        let embDim = embeddings.shape[2].intValue

        guard numFrames > 0, totalDuration > 0 else {
            return [Section(startTime: 0, endTime: totalDuration, type: .unknown)]
        }

        // Compute self-similarity novelty curve to find section boundaries.
        // For each frame, compute the cosine distance between the mean embedding
        // of a window before and after.
        let windowFrames = max(1, Int(Self.minSectionDuration / hopSize) / 2)
        var novelty = [Float](repeating: 0, count: numFrames)

        for frame in windowFrames..<(numFrames - windowFrames) {
            // Mean embedding before
            var before = [Float](repeating: 0, count: embDim)
            for f in (frame - windowFrames)..<frame {
                for d in 0..<embDim {
                    before[d] += embeddings[f * embDim + d].floatValue
                }
            }
            // Mean embedding after
            var after = [Float](repeating: 0, count: embDim)
            for f in frame..<(frame + windowFrames) {
                for d in 0..<embDim {
                    after[d] += embeddings[f * embDim + d].floatValue
                }
            }

            // Cosine distance
            var dotProduct: Float = 0
            var normBefore: Float = 0
            var normAfter: Float = 0
            for d in 0..<embDim {
                let b = before[d] / Float(windowFrames)
                let a = after[d] / Float(windowFrames)
                dotProduct += b * a
                normBefore += b * b
                normAfter += a * a
            }

            let denom = sqrt(normBefore) * sqrt(normAfter)
            let cosineSim = denom > 1e-8 ? dotProduct / denom : 1.0
            novelty[frame] = 1.0 - cosineSim
        }

        // Pick boundary peaks from novelty curve
        let boundaries = pickBoundaries(novelty: novelty, totalDuration: totalDuration)

        // Assign section types based on position and repetition pattern
        return assignSectionTypes(boundaries: boundaries, totalDuration: totalDuration)
    }

    /// Pick boundary frames from the novelty curve, enforcing minimum section duration.
    private func pickBoundaries(novelty: [Float], totalDuration: Float) -> [Float] {
        let count = novelty.count
        guard count > 0 else { return [] }

        let mean = novelty.reduce(0, +) / Float(count)
        let variance = novelty.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(count)
        let std = sqrt(variance)
        let threshold = mean + 1.0 * std

        let minFrameGap = Int(Self.minSectionDuration / hopSize)

        var boundaries: [Float] = []
        var lastBoundaryFrame = -minFrameGap

        // Collect peaks above threshold
        for i in 1..<(count - 1) {
            guard (i - lastBoundaryFrame) >= minFrameGap else { continue }
            guard novelty[i] > threshold else { continue }
            guard novelty[i] >= novelty[i - 1] && novelty[i] >= novelty[i + 1] else { continue }

            let time = Float(i) * hopSize
            // Don't place boundaries too close to start or end
            if time > Self.minSectionDuration && time < (totalDuration - Self.minSectionDuration) {
                boundaries.append(time)
                lastBoundaryFrame = i
            }
        }

        return boundaries
    }

    /// Assign section types to the regions between boundaries.
    private func assignSectionTypes(boundaries: [Float], totalDuration: Float) -> [Section] {
        var sections: [Section] = []

        // Build time intervals: [0, b0], [b0, b1], ..., [bN, totalDuration]
        var times: [Float] = [0]
        times.append(contentsOf: boundaries)
        times.append(totalDuration)

        let templateTypes = Self.sectionTypes

        for i in 0..<(times.count - 1) {
            let start = times[i]
            let end = times[i + 1]

            // Skip sections shorter than minimum
            guard (end - start) >= Self.minSectionDuration else {
                // Merge into previous section if possible
                if var last = sections.last {
                    sections.removeLast()
                    sections.append(Section(startTime: last.startTime, endTime: end, type: last.type))
                }
                continue
            }

            // Assign type from template pattern, cycling if needed
            let typeIdx = min(i, templateTypes.count - 1)
            let sectionType = templateTypes[typeIdx]

            sections.append(Section(startTime: start, endTime: end, type: sectionType))
        }

        // Ensure we always return at least one section
        if sections.isEmpty {
            sections.append(Section(startTime: 0, endTime: totalDuration, type: .unknown))
        }

        return sections
    }
}
