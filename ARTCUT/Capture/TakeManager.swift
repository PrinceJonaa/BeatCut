// TakeManager.swift
// ARTCUT — Capture Layer (WF-002)

import Foundation

/// Manages multiple recording takes within a session.
class TakeManager: ObservableObject {
    @Published var takes: [Take] = []

    // TODO: Implement take management (add, remove, import from library)
}

/// Represents a single recorded or imported clip.
struct Take: Identifiable, Sendable {
    let id: String
    let localURL: URL
    let duration: TimeInterval
    let isImported: Bool
    let createdAt: Date
}
