// TimelineView.swift
// ARTCUT — UI Layer

import SwiftUI

// MARK: - TimelineClip Model

/// Represents a clip in the timeline view.
struct TimelineClip: Identifiable, Equatable {
    let id: String
    var name: String
    var duration: TimeInterval
    var color: Color
    var startTime: TimeInterval

    /// Formatted duration string.
    var formattedDuration: String {
        let seconds = Int(duration)
        let tenths = Int((duration.truncatingRemainder(dividingBy: 1)) * 10)
        if seconds >= 60 {
            return String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
        return String(format: "%d.%ds", seconds, tenths)
    }
}

// MARK: - TransitionJunction

/// A tappable junction point between two clips.
struct TransitionJunction: Identifiable {
    let id: String
    let leftClipID: String
    let rightClipID: String
    var transitionType: TransitionType

    enum TransitionType: String, CaseIterable {
        case cut = "Cut"
        case crossDissolve = "Dissolve"
        case wipe = "Wipe"
        case push = "Push"
    }
}

// MARK: - TimelineViewModel

@MainActor
final class TimelineViewModel: ObservableObject {
    @Published var clips: [TimelineClip]
    @Published var junctions: [TransitionJunction] = []
    @Published var currentPlaybackTime: TimeInterval = 0
    @Published var isPlaying: Bool = false
    @Published var zoomScale: CGFloat = 1.0
    @Published var selectedJunctionID: String?
    @Published var draggedClipID: String?
    @Published var navigateToExport = false

    /// Pixels per second at base zoom level.
    let basePixelsPerSecond: CGFloat = 80

    /// Effective pixels per second accounting for zoom.
    var pixelsPerSecond: CGFloat {
        basePixelsPerSecond * zoomScale
    }

    /// Total timeline duration.
    var totalDuration: TimeInterval {
        clips.reduce(0) { $0 + $1.duration }
    }

    init(clips: [TimelineClip] = []) {
        self.clips = clips
        rebuildJunctions()
    }

    /// Creates sample data for preview/testing.
    static func sampleViewModel() -> TimelineViewModel {
        let colors: [Color] = [.blue, .purple, .orange, .green, .pink, .cyan, .red, .indigo]
        let sampleClips = (0..<6).map { i in
            let duration = TimeInterval.random(in: 2.0...8.0)
            return TimelineClip(
                id: "clip-\(i)",
                name: "Clip \(i + 1)",
                duration: duration,
                color: colors[i % colors.count],
                startTime: 0
            )
        }
        let vm = TimelineViewModel(clips: sampleClips)
        vm.recalculateStartTimes()
        return vm
    }

    /// Recalculates start times based on clip order.
    func recalculateStartTimes() {
        var time: TimeInterval = 0
        for i in clips.indices {
            clips[i].startTime = time
            time += clips[i].duration
        }
    }

    /// Rebuilds transition junctions between adjacent clips.
    func rebuildJunctions() {
        var newJunctions: [TransitionJunction] = []
        for i in 0..<max(0, clips.count - 1) {
            newJunctions.append(TransitionJunction(
                id: "junction-\(clips[i].id)-\(clips[i + 1].id)",
                leftClipID: clips[i].id,
                rightClipID: clips[i + 1].id,
                transitionType: .cut
            ))
        }
        junctions = newJunctions
    }

    /// Moves a clip from one position to another.
    func moveClip(from source: IndexSet, to destination: Int) {
        clips.move(fromOffsets: source, toOffset: destination)
        recalculateStartTimes()
        rebuildJunctions()
    }

    /// Toggles playback simulation.
    func togglePlayback() {
        isPlaying.toggle()
    }
}

// MARK: - TimelineView

/// Final Cut-style timeline: clips in sequence, reorderable, trimmable.
/// Transition junction points are tappable.
struct TimelineView: View {
    @StateObject private var viewModel = TimelineViewModel.sampleViewModel()
    @State private var playbackTimer: Timer?

    var body: some View {
        VStack(spacing: 0) {
            // Preview area
            previewArea

            Divider()

            // Time ruler
            timeRuler

            // Timeline clip strip
            timelineStrip

            Divider()

            // Transport controls
            transportControls
        }
        .navigationTitle("Timeline")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    viewModel.navigateToExport = true
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
            }
        }
        .navigationDestination(isPresented: $viewModel.navigateToExport) {
            ExportView()
        }
        .gesture(
            MagnifyGesture()
                .onChanged { value in
                    let newScale = viewModel.zoomScale * value.magnification
                    viewModel.zoomScale = min(max(newScale, 0.25), 4.0)
                }
        )
        .onChange(of: viewModel.isPlaying) { _, playing in
            if playing {
                startPlaybackTimer()
            } else {
                stopPlaybackTimer()
            }
        }
        .onDisappear {
            stopPlaybackTimer()
        }
    }

    // MARK: - Subviews

    /// Video preview placeholder.
    private var previewArea: some View {
        Rectangle()
            .fill(Color.black)
            .frame(height: 200)
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.white.opacity(0.3))
                    Text(formatTime(viewModel.currentPlaybackTime))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
    }

    /// Time ruler showing seconds/minutes.
    private var timeRuler: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Canvas { context, size in
                let pps = viewModel.pixelsPerSecond
                let totalWidth = CGFloat(viewModel.totalDuration) * pps
                let interval = rulerInterval(for: viewModel.zoomScale)

                var time: TimeInterval = 0
                while CGFloat(time) * pps <= max(totalWidth, size.width) {
                    let x = CGFloat(time) * pps
                    let isMajor = time.truncatingRemainder(dividingBy: interval * 5) < 0.01

                    // Tick mark
                    var tick = Path()
                    tick.move(to: CGPoint(x: x, y: isMajor ? 0 : 10))
                    tick.addLine(to: CGPoint(x: x, y: 20))
                    context.stroke(tick, with: .color(.gray), lineWidth: isMajor ? 1 : 0.5)

                    // Time label at major ticks
                    if isMajor {
                        let label = formatTimeShort(time)
                        context.draw(
                            Text(label)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.gray),
                            at: CGPoint(x: x, y: 28),
                            anchor: .top
                        )
                    }

                    time += interval
                }
            }
            .frame(
                width: max(CGFloat(viewModel.totalDuration) * viewModel.pixelsPerSecond, 300),
                height: 36
            )
        }
        .background(Color(uiColor: .systemBackground).opacity(0.95))
    }

    /// Main clip strip with horizontal scroll.
    private var timelineStrip: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            ZStack(alignment: .leading) {
                // Clips
                LazyHStack(spacing: 0) {
                    ForEach(Array(viewModel.clips.enumerated()), id: \.element.id) { index, clip in
                        clipCell(clip: clip, index: index)

                        // Junction point between clips
                        if index < viewModel.clips.count - 1 {
                            junctionPoint(at: index)
                        }
                    }
                }

                // Playback position indicator
                playbackIndicator
            }
            .frame(height: 80)
            .padding(.vertical, 8)
        }
        .frame(height: 96)
        .background(Color(uiColor: .secondarySystemBackground))
    }

    /// Single clip cell in the timeline.
    private func clipCell(clip: TimelineClip, index: Int) -> some View {
        let width = max(clip.duration * viewModel.pixelsPerSecond, 40)

        return RoundedRectangle(cornerRadius: 6)
            .fill(clip.color.gradient)
            .frame(width: width, height: 60)
            .overlay {
                VStack(spacing: 2) {
                    Text(clip.name)
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(clip.formattedDuration)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(.horizontal, 4)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(.white.opacity(0.2), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
            .draggable(clip.id) {
                // Drag preview
                RoundedRectangle(cornerRadius: 6)
                    .fill(clip.color.opacity(0.8))
                    .frame(width: 60, height: 40)
                    .overlay {
                        Text(clip.name)
                            .font(.caption2)
                            .foregroundStyle(.white)
                    }
            }
    }

    /// Tappable junction point between clips.
    private func junctionPoint(at index: Int) -> some View {
        let junction = index < viewModel.junctions.count ? viewModel.junctions[index] : nil
        let isSelected = junction.map { viewModel.selectedJunctionID == $0.id } ?? false

        return Button {
            if let j = junction {
                viewModel.selectedJunctionID = isSelected ? nil : j.id
            }
        } label: {
            ZStack {
                Circle()
                    .fill(isSelected ? Color.accent : Color(uiColor: .tertiarySystemBackground))
                    .frame(width: 24, height: 24)

                Image(systemName: junctionIcon(for: junction?.transitionType ?? .cut))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isSelected ? .white : .secondary)
            }
        }
        .frame(width: 28)
    }

    /// Current playback position indicator (red vertical line).
    private var playbackIndicator: some View {
        let xPosition = CGFloat(viewModel.currentPlaybackTime) * viewModel.pixelsPerSecond

        return Rectangle()
            .fill(.red)
            .frame(width: 2, height: 80)
            .overlay(alignment: .top) {
                // Playhead handle
                Triangle()
                    .fill(.red)
                    .frame(width: 12, height: 8)
                    .offset(y: -8)
            }
            .offset(x: xPosition)
            .animation(.linear(duration: 0.1), value: viewModel.currentPlaybackTime)
    }

    /// Transport controls (play, scrub, zoom info).
    private var transportControls: some View {
        HStack(spacing: 20) {
            // Jump to start
            Button {
                viewModel.currentPlaybackTime = 0
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.title3)
            }

            // Play/Pause
            Button {
                viewModel.togglePlayback()
            } label: {
                Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
            }
            .tint(.primary)

            // Jump to end
            Button {
                viewModel.currentPlaybackTime = viewModel.totalDuration
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.title3)
            }

            Spacer()

            // Time display
            Text(formatTime(viewModel.currentPlaybackTime))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            Text("/")
                .font(.caption)
                .foregroundStyle(.quaternary)

            Text(formatTime(viewModel.totalDuration))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            Spacer()

            // Zoom indicator
            Text("×\(viewModel.zoomScale, specifier: "%.1f")")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary, in: Capsule())

            // Export button
            Button {
                viewModel.navigateToExport = true
            } label: {
                Label("Export", systemImage: "square.and.arrow.up.fill")
                    .font(.subheadline.bold())
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Helpers

    private func startPlaybackTimer() {
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { _ in
            Task { @MainActor in
                if viewModel.currentPlaybackTime >= viewModel.totalDuration {
                    viewModel.isPlaying = false
                    viewModel.currentPlaybackTime = 0
                } else {
                    viewModel.currentPlaybackTime += 1.0 / 30.0
                }
            }
        }
    }

    private func stopPlaybackTimer() {
        playbackTimer?.invalidate()
        playbackTimer = nil
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        let frames = Int((time.truncatingRemainder(dividingBy: 1)) * 30)
        return String(format: "%d:%02d:%02d", minutes, seconds, frames)
    }

    private func formatTimeShort(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        if minutes > 0 {
            return String(format: "%d:%02d", minutes, seconds)
        }
        return String(format: "%ds", seconds)
    }

    private func rulerInterval(for zoom: CGFloat) -> TimeInterval {
        if zoom > 2.0 { return 0.5 }
        if zoom > 1.0 { return 1.0 }
        if zoom > 0.5 { return 2.0 }
        return 5.0
    }

    private func junctionIcon(for type: TransitionJunction.TransitionType) -> String {
        switch type {
        case .cut: return "scissors"
        case .crossDissolve: return "circle.lefthalf.filled"
        case .wipe: return "rectangle.righthalf.inset.filled.arrow.right"
        case .push: return "arrow.right.square"
        }
    }
}

// MARK: - Triangle Shape

/// Simple triangle shape for the playhead handle.
private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.closeSubpath()
        }
    }
}
