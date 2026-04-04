// BEASTHead.swift
// AudioML
//
// Streaming beat tracking head (Phase 2).
// Provides real-time beat detection during recording.

import Foundation
import CoreML

/// Protocol for streaming beat detection during live recording.
/// Phase 2: Will consume audio chunks in real-time and emit beat events.
protocol BEASTHeadProtocol: Sendable {
    /// Process a chunk of audio features and return any detected beat timestamps.
    /// - Parameter chunk: MLMultiArray of shape [1, chunkFrames, featureDim].
    /// - Returns: Beat timestamps (relative to chunk start) detected in this chunk.
    func processChunk(_ chunk: MLMultiArray) async throws -> [Float]

    /// Reset internal state (e.g., between recordings).
    func reset()
}

/// Placeholder implementation for Phase 2 streaming beat detection.
/// Currently returns no beats — will be implemented when streaming pipeline is ready.
struct BEASTHead: BEASTHeadProtocol, Sendable {

    // TODO: Phase 2 — implement streaming beat detection
    // - Maintain ring buffer of recent embeddings
    // - Run causal (non-lookahead) peak picking
    // - Target latency: <50ms from audio input to beat event
    // - See spec WF-002 for streaming requirements

    func processChunk(_ chunk: MLMultiArray) async throws -> [Float] {
        // Phase 2 stub — no beats detected
        return []
    }

    func reset() {
        // Phase 2 stub — no state to reset
    }
}
