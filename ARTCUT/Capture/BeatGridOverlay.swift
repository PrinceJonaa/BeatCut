// BeatGridOverlay.swift
// ARTCUT — Capture Layer (WF-002)

import SwiftUI

/// Displays beat grid overlay on camera preview during recording.
struct BeatGridOverlay: View {

    /// Beat timestamps in seconds, sorted ascending.
    let beats: [Float]
    /// Beats per minute of the current track.
    let bpm: Float
    /// Current playback / recording time in seconds.
    let currentTime: Double

    /// How many seconds of beats are visible on screen at once.
    private let visibleWindow: Double = 4.0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            beatCanvas
            bpmBadge
        }
        .allowsHitTesting(false)
    }

    // MARK: - Sub-views

    /// Efficient Canvas-based beat marker rendering.
    private var beatCanvas: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height

            let windowStart = currentTime - visibleWindow / 2
            let windowEnd = currentTime + visibleWindow / 2

            // Draw each beat marker within the visible window
            for beat in beats {
                let beatTime = Double(beat)
                guard beatTime >= windowStart, beatTime <= windowEnd else { continue }

                let normalizedX = (beatTime - windowStart) / visibleWindow
                let x = CGFloat(normalizedX) * width

                let isCurrent = abs(beatTime - currentTime) < (0.5 * 60.0 / Double(max(bpm, 1)))
                let lineWidth: CGFloat = isCurrent ? 3.0 : 1.0
                let opacity: Double = isCurrent ? 1.0 : 0.4

                var path = Path()
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: height))

                context.stroke(
                    path,
                    with: .color(isCurrent ? .yellow : .white.opacity(opacity)),
                    lineWidth: lineWidth
                )

                // Draw a small diamond at center for the current beat
                if isCurrent {
                    let center = CGPoint(x: x, y: height / 2)
                    let diamond = Path { p in
                        let s: CGFloat = 8
                        p.move(to: CGPoint(x: center.x, y: center.y - s))
                        p.addLine(to: CGPoint(x: center.x + s, y: center.y))
                        p.addLine(to: CGPoint(x: center.x, y: center.y + s))
                        p.addLine(to: CGPoint(x: center.x - s, y: center.y))
                        p.closeSubpath()
                    }
                    context.fill(diamond, with: .color(.yellow))
                }
            }

            // Center playhead line
            let centerX = width / 2
            var playhead = Path()
            playhead.move(to: CGPoint(x: centerX, y: 0))
            playhead.addLine(to: CGPoint(x: centerX, y: height))
            context.stroke(playhead, with: .color(.red), lineWidth: 2.0)
        }
    }

    /// BPM indicator badge in the top-right corner.
    private var bpmBadge: some View {
        Text("\(Int(bpm)) BPM")
            .font(.caption.monospacedDigit().bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 6))
            .padding(12)
    }
}
