// EditAssembler.swift
// ARTCUT — EditEngine Layer (WF-004)

import Foundation
import AVFoundation

// WARNING: ──────────────────────────────────────────────────────────────────────
// The A/B track interleaving pattern is the ONLY correct architecture for
// AVMutableComposition transitions. Do NOT simplify this pattern.
//
// Two video tracks (A and B) alternate clips so that overlapping regions
// exist where one clip ends and the next begins. Transition instructions
// are placed in those overlap windows. Removing interleaving breaks all
// transitions because AVFoundation requires two separate composition tracks
// to blend between.
// ───────────────────────────────────────────────────────────────────────────────

/// Assembles confirmed cuts into an AVMutableComposition using A/B track interleaving.
class EditAssembler {

    // MARK: - Properties

    private let audioURL: URL
    private var currentGraph: EditGraph?

    // MARK: - Errors

    enum AssemblerError: Error, LocalizedError {
        case noCuts
        case assetTrackMissing(URL)
        case audioTrackMissing
        case insertionFailed(String)
        case invalidIndex(Int)
        case noCurrentGraph

        var errorDescription: String? {
            switch self {
            case .noCuts:
                return "No cuts provided for assembly."
            case .assetTrackMissing(let url):
                return "Video track missing in asset at \(url.lastPathComponent)."
            case .audioTrackMissing:
                return "Audio track missing in audio asset."
            case .insertionFailed(let detail):
                return "Failed to insert time range: \(detail)"
            case .invalidIndex(let idx):
                return "Index \(idx) is out of bounds."
            case .noCurrentGraph:
                return "No edit graph assembled yet. Call assemble(cuts:) first."
            }
        }
    }

    // MARK: - Init

    init(audioURL: URL) {
        self.audioURL = audioURL
    }

    // MARK: - Assemble

    /// Builds an EditGraph from an ordered list of confirmed cuts using A/B track interleaving.
    ///
    /// The algorithm:
    /// 1. Create an AVMutableComposition with two video tracks (A, B) and one audio track.
    /// 2. Walk the cuts in order. Even-indexed clips → Track A, odd-indexed → Track B.
    /// 3. Each clip (except the first) starts *before* the previous clip ends, creating an
    ///    overlap window whose length equals the transition duration.
    /// 4. An AVMutableVideoCompositionInstruction is created for each overlap window,
    ///    describing the outgoing and incoming layer.
    /// 5. Non-overlapping (pass-through) regions get simple single-layer instructions.
    /// 6. The audio track from `audioURL` spans the full timeline.
    func assemble(cuts: [ConfirmedCutInfo]) throws -> EditGraph {
        guard !cuts.isEmpty else { throw AssemblerError.noCuts }

        let composition = AVMutableComposition()

        // ── Create two video tracks for A/B interleaving ──
        guard let trackA = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw AssemblerError.insertionFailed("Could not create Track A") }

        guard let trackB = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw AssemblerError.insertionFailed("Could not create Track B") }

        let videoTracks = [trackA, trackB] // index 0 = A, 1 = B

        // ── Create audio track ──
        guard let audioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw AssemblerError.insertionFailed("Could not create audio track") }

        // ── Build nodes and insert clips ──
        var nodes: [EditNode] = []
        var transitions: [TransitionDescriptor] = []
        var cursorTime = CMTime.zero // timeline insert point for next clip

        for (index, cut) in cuts.enumerated() {
            let clipAsset = AVURLAsset(url: cut.takeLocalURL)
            guard let sourceVideoTrack = clipAsset.tracks(withMediaType: .video).first else {
                throw AssemblerError.assetTrackMissing(cut.takeLocalURL)
            }

            let clipDuration = CMTime(seconds: cut.duration, preferredTimescale: 600)
            let sourceRange = CMTimeRange(start: .zero, duration: clipDuration)

            // Determine the transition overlap with the previous clip
            var transitionDuration = CMTime.zero
            if index > 0 {
                transitionDuration = TransitionGrammar.transitionDuration(for: cut.transitionType)
                // Pull the cursor back by the transition duration to create the overlap
                cursorTime = CMTimeSubtract(cursorTime, transitionDuration)
            }

            // A/B interleaving: even clips → Track A (0), odd clips → Track B (1)
            let trackIndex = index % 2
            let destinationTrack = videoTracks[trackIndex]

            do {
                try destinationTrack.insertTimeRange(
                    sourceRange,
                    of: sourceVideoTrack,
                    at: cursorTime
                )
            } catch {
                throw AssemblerError.insertionFailed(error.localizedDescription)
            }

            let nodeTimeRange = CMTimeRange(start: cursorTime, duration: clipDuration)

            let node = EditNode(
                id: UUID().uuidString,
                clipId: cut.cutId,
                localURL: cut.takeLocalURL,
                timeRange: nodeTimeRange,
                trackIndex: trackIndex,
                sequenceOrder: index
            )
            nodes.append(node)

            // Record transition descriptor (between previous node and this node)
            if index > 0 && CMTimeCompare(transitionDuration, .zero) != 0 {
                let descriptor = TransitionDescriptor(
                    id: UUID().uuidString,
                    type: cut.transitionType,
                    duration: transitionDuration,
                    fromNodeIndex: index - 1,
                    toNodeIndex: index
                )
                transitions.append(descriptor)
            }

            // Advance cursor to the end of this clip
            cursorTime = CMTimeAdd(nodeTimeRange.start, clipDuration)
        }

        let totalDuration = cursorTime

        // ── Insert audio spanning full timeline ──
        let audioAsset = AVURLAsset(url: audioURL)
        if let sourceAudioTrack = audioAsset.tracks(withMediaType: .audio).first {
            let audioDuration = min(totalDuration, audioAsset.duration)
            let audioRange = CMTimeRange(start: .zero, duration: audioDuration)
            do {
                try audioTrack.insertTimeRange(audioRange, of: sourceAudioTrack, at: .zero)
            } catch {
                throw AssemblerError.insertionFailed("Audio: \(error.localizedDescription)")
            }
        }

        // ── Build AVMutableVideoComposition with transition instructions ──
        let videoComposition = buildVideoComposition(
            nodes: nodes,
            transitions: transitions,
            totalDuration: totalDuration,
            trackA: trackA,
            trackB: trackB
        )

        let graph = EditGraph(
            composition: composition,
            videoComposition: videoComposition,
            transitions: transitions,
            totalDuration: totalDuration,
            nodes: nodes
        )

        currentGraph = graph
        return graph
    }

    // MARK: - Reorder

    /// Reorders a clip identified by `cutId` to a new position. Requires reassembly of the graph.
    func reorder(cutId: String, toIndex: Int) throws {
        guard var graph = currentGraph else { throw AssemblerError.noCurrentGraph }

        guard let sourceIndex = graph.nodes.firstIndex(where: { $0.clipId == cutId }) else {
            throw AssemblerError.invalidIndex(-1)
        }
        guard toIndex >= 0 && toIndex < graph.nodes.count else {
            throw AssemblerError.invalidIndex(toIndex)
        }

        var reorderedNodes = graph.nodes
        let node = reorderedNodes.remove(at: sourceIndex)
        reorderedNodes.insert(node, at: toIndex)

        // Update sequenceOrder and trackIndex for A/B interleaving
        for i in 0..<reorderedNodes.count {
            let old = reorderedNodes[i]
            reorderedNodes[i] = EditNode(
                id: old.id,
                clipId: old.clipId,
                localURL: old.localURL,
                timeRange: old.timeRange,
                trackIndex: i % 2,
                sequenceOrder: i
            )
        }

        graph.nodes = reorderedNodes
        currentGraph = graph
    }

    // MARK: - Update Transition

    /// Updates the transition type at the given index in the transitions array.
    func updateTransition(at index: Int, type: String) throws {
        guard var graph = currentGraph else { throw AssemblerError.noCurrentGraph }

        guard index >= 0 && index < graph.transitions.count else {
            throw AssemblerError.invalidIndex(index)
        }

        // Rebuild the transition array since TransitionDescriptor is immutable
        var updatedTransitions = graph.transitions
        let old = updatedTransitions[index]
        let newDuration = TransitionGrammar.transitionDuration(for: type)

        updatedTransitions[index] = TransitionDescriptor(
            id: old.id,
            type: type,
            duration: newDuration,
            fromNodeIndex: old.fromNodeIndex,
            toNodeIndex: old.toNodeIndex
        )

        // Reconstruct graph with updated transitions
        let updatedGraph = EditGraph(
            composition: graph.composition,
            videoComposition: graph.videoComposition,
            transitions: updatedTransitions,
            totalDuration: graph.totalDuration,
            nodes: graph.nodes
        )

        currentGraph = updatedGraph
    }

    // MARK: - Video Composition Builder (Private)

    /// Builds an AVMutableVideoComposition with pass-through and transition instructions
    /// for the A/B interleaved tracks.
    private func buildVideoComposition(
        nodes: [EditNode],
        transitions: [TransitionDescriptor],
        totalDuration: CMTime,
        trackA: AVMutableCompositionTrack,
        trackB: AVMutableCompositionTrack
    ) -> AVMutableVideoComposition {

        let videoComposition = AVMutableVideoComposition()
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        videoComposition.renderSize = CGSize(width: 1920, height: 1080)

        var instructions: [AVMutableVideoCompositionInstruction] = []

        // Walk the timeline and create instructions for:
        //   1. Pass-through segments (single track visible)
        //   2. Transition segments (two tracks overlapping)
        for (i, node) in nodes.enumerated() {
            let activeTrack = (node.trackIndex == 0) ? trackA : trackB

            // Find if there's a transition INTO this node (i.e., from the previous node)
            let incomingTransition = transitions.first(where: { $0.toNodeIndex == i })

            if let transition = incomingTransition, i > 0 {
                let prevNode = nodes[i - 1]
                let prevTrack = (prevNode.trackIndex == 0) ? trackA : trackB

                // ── Transition instruction (overlap region) ──
                let overlapStart = node.timeRange.start
                let overlapRange = CMTimeRange(start: overlapStart, duration: transition.duration)

                let transInstruction = AVMutableVideoCompositionInstruction()
                transInstruction.timeRange = overlapRange

                // Outgoing layer (previous clip fading out)
                let fromLayer = AVMutableVideoCompositionLayerInstruction(
                    assetTrack: prevTrack
                )
                fromLayer.setOpacityRamp(
                    fromStartOpacity: 1.0,
                    toEndOpacity: 0.0,
                    timeRange: overlapRange
                )

                // Incoming layer (current clip fading in)
                let toLayer = AVMutableVideoCompositionLayerInstruction(
                    assetTrack: activeTrack
                )
                toLayer.setOpacityRamp(
                    fromStartOpacity: 0.0,
                    toEndOpacity: 1.0,
                    timeRange: overlapRange
                )

                transInstruction.layerInstructions = [fromLayer, toLayer]
                instructions.append(transInstruction)

                // ── Pass-through for the remainder of this clip after the overlap ──
                let passStart = CMTimeAdd(overlapStart, transition.duration)
                let passEnd = CMTimeAdd(node.timeRange.start, node.timeRange.duration)
                let passDuration = CMTimeSubtract(passEnd, passStart)

                if CMTimeCompare(passDuration, .zero) > 0 {
                    let passRange = CMTimeRange(start: passStart, duration: passDuration)
                    let passInstruction = AVMutableVideoCompositionInstruction()
                    passInstruction.timeRange = passRange

                    let layer = AVMutableVideoCompositionLayerInstruction(
                        assetTrack: activeTrack
                    )
                    passInstruction.layerInstructions = [layer]
                    instructions.append(passInstruction)
                }
            } else {
                // ── First clip or hard_cut: pure pass-through ──
                // For the first clip, pass-through is the full clip minus any outgoing overlap.
                // The outgoing overlap (if any) is handled by the transition instruction of the
                // *next* node, so we only need the region before that overlap starts.
                let outgoingTransition = transitions.first(where: { $0.fromNodeIndex == i })
                var passDuration = node.timeRange.duration
                if let outTrans = outgoingTransition {
                    passDuration = CMTimeSubtract(passDuration, outTrans.duration)
                }

                if CMTimeCompare(passDuration, .zero) > 0 {
                    let passRange = CMTimeRange(start: node.timeRange.start, duration: passDuration)
                    let passInstruction = AVMutableVideoCompositionInstruction()
                    passInstruction.timeRange = passRange

                    let layer = AVMutableVideoCompositionLayerInstruction(
                        assetTrack: activeTrack
                    )
                    passInstruction.layerInstructions = [layer]
                    instructions.append(passInstruction)
                }
            }
        }

        videoComposition.instructions = instructions
        return videoComposition
    }
}
