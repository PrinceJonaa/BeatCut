// TrainingSignalLogger.swift
// ARTCUT — CutDecision Layer (WF-003)

import Foundation

// MARK: - Types

/// The kind of artist interaction captured for federated learning.
enum SignalType: String, Sendable {
    case accept
    case reject
    case nudge
}

/// A single training signal recording an artist's decision on a cut.
/// Contains **behavioral data only** — no audio features, no PII.
struct TrainingSignal: Sendable {
    let signalId: String
    let cutId: String
    let signalType: SignalType
    let nudgeFrames: Int
    let timestamp: Date
}

// MARK: - Logger

/// Captures artist accept/reject/nudge signals for federated learning.
/// Signals contain behavioral data only — no audio features, no PII.
class TrainingSignalLogger {

    /// Accumulated signals since last export.
    private(set) var signals: [TrainingSignal] = []

    private let lock = NSLock()

    // MARK: - Logging

    /// Record that the artist accepted a suggested cut.
    func logAccept(cutId: String) {
        appendSignal(cutId: cutId, type: .accept, nudgeFrames: 0)
    }

    /// Record that the artist rejected a suggested cut.
    func logReject(cutId: String) {
        appendSignal(cutId: cutId, type: .reject, nudgeFrames: 0)
    }

    /// Record that the artist nudged a cut by the given number of frames.
    func logNudge(cutId: String, frames: Int) {
        appendSignal(cutId: cutId, type: .nudge, nudgeFrames: frames)
    }

    // MARK: - Export

    /// Returns all accumulated signals and clears the internal buffer.
    /// Intended for federated learning upload cycles.
    func exportSignals() -> [TrainingSignal] {
        lock.lock()
        defer { lock.unlock() }
        let exported = signals
        signals = []
        return exported
    }

    // MARK: - Internal

    private func appendSignal(cutId: String, type: SignalType, nudgeFrames: Int) {
        let signal = TrainingSignal(
            signalId: UUID().uuidString,
            cutId: cutId,
            signalType: type,
            nudgeFrames: nudgeFrames,
            timestamp: Date()
        )
        lock.lock()
        signals.append(signal)
        lock.unlock()
    }
}
