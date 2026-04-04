// EditGraph.swift
// ARTCUT — EditEngine Layer (WF-004)

import Foundation
import AVFoundation

// MARK: - ConfirmedCutInfo (Bridging Type)

/// Bridging struct for cut decisions crossing the AudioML → EditEngine boundary.
/// Uses Protobuf contract types at the boundary; this is the Swift-native form.
struct ConfirmedCutInfo: Sendable {
    let cutId: String
    let timestamp: Float
    let takeLocalURL: URL
    let transitionType: String
    let duration: TimeInterval // clip duration
}

// MARK: - EditNode

/// A single clip placement on the A/B interleaved timeline.
/// Corresponds to `EditNode` in contracts/proto/edit_graph.proto
struct EditNode: Sendable {
    let id: String
    let clipId: String
    let localURL: URL
    let timeRange: CMTimeRange
    /// 0 = Track A, 1 = Track B (A/B interleaving)
    let trackIndex: Int
    let sequenceOrder: Int
}

// MARK: - TransitionDescriptor

/// Describes a transition between two adjacent edit nodes.
/// Corresponds to `TransitionDescriptor` in contracts/proto/edit_graph.proto
struct TransitionDescriptor: Sendable {
    let id: String
    /// One of: hard_cut, blur_push, match_cut, whip_pan, flash, cross_dissolve
    let type: String
    let duration: CMTime
    let fromNodeIndex: Int
    let toNodeIndex: Int
}

// MARK: - EditGraph

/// Non-destructive edit graph representing the assembled composition.
/// Corresponds to `EditGraphProto` in contracts/proto/edit_graph.proto
struct EditGraph {
    /// The assembled AVMutableComposition with A/B interleaved video tracks + audio.
    let composition: AVMutableComposition
    /// Video composition containing transition instructions for the A/B overlap regions.
    let videoComposition: AVMutableVideoComposition
    /// Ordered transition descriptors between adjacent nodes.
    let transitions: [TransitionDescriptor]
    /// Total duration of the assembled timeline.
    let totalDuration: CMTime
    /// Ordered edit nodes placed on the A/B tracks.
    var nodes: [EditNode]
}
