// ClipTrayView.swift
// ARTCUT — UI Layer

import SwiftUI

// MARK: - ClipTrayView

/// Horizontal clip tray overlay on camera view (upper-left).
/// Shows thumbnails with + button at second position.
struct ClipTrayView: View {
    @Binding var takes: [Take]
    var onDelete: (String) -> Void
    var onTapClip: (Take) -> Void
    var onAddClip: () -> Void

    /// Track which clip is being swiped for delete.
    @State private var swipedClipID: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
                // First clip (if exists)
                if let first = takes.first {
                    clipThumbnail(for: first, index: 0)
                }

                // Add button always at second position
                addButton

                // Remaining clips
                ForEach(Array(takes.dropFirst().enumerated()), id: \.element.id) { index, take in
                    clipThumbnail(for: take, index: index + 1)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
        }
        .frame(height: 80)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Subviews

    /// Thumbnail view for a single clip.
    private func clipThumbnail(for take: Take, index: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            // Thumbnail or placeholder
            thumbnailContent(for: take)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(swipedClipID == take.id ? .red : .white.opacity(0.3), lineWidth: 1)
                )

            // Source indicator icon
            sourceIcon(isImported: take.isImported)

            // Duration label at bottom
            durationLabel(duration: take.duration)
        }
        .offset(x: swipedClipID == take.id ? -20 : 0)
        .animation(.spring(duration: 0.3), value: swipedClipID)
        .onTapGesture {
            if swipedClipID == take.id {
                // Delete on second tap when swiped
                withAnimation { onDelete(take.id) }
                swipedClipID = nil
            } else {
                onTapClip(take)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.translation.height < -30 {
                        // Swipe up to reveal delete
                        swipedClipID = take.id
                    } else if value.translation.height > 30 {
                        // Swipe down to cancel
                        swipedClipID = nil
                    }
                }
        )
        .overlay(alignment: .top) {
            if swipedClipID == take.id {
                deleteIndicator
            }
        }
    }

    /// Thumbnail image or colored placeholder.
    @ViewBuilder
    private func thumbnailContent(for take: Take) -> some View {
        if let thumbURL = take.thumbnailURL,
           let uiImage = UIImage(contentsOfFile: thumbURL.path) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
        } else {
            // Colored placeholder based on clip position
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [.blue.opacity(0.6), .purple.opacity(0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    Image(systemName: "film")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
        }
    }

    /// Icon indicating recorded-in-app vs imported.
    private func sourceIcon(isImported: Bool) -> some View {
        Image(systemName: isImported ? "square.and.arrow.down.fill" : "camera.fill")
            .font(.system(size: 8))
            .foregroundStyle(.white)
            .padding(3)
            .background(.black.opacity(0.6), in: Circle())
            .offset(x: -2, y: 2)
    }

    /// Duration label at bottom of thumbnail.
    private func durationLabel(duration: TimeInterval) -> some View {
        VStack {
            Spacer()
            Text(formatClipDuration(duration))
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(.black.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .padding(3)
        }
        .frame(width: 60, height: 60, alignment: .bottom)
    }

    /// Add clip button (gray, blank placeholder at second position).
    private var addButton: some View {
        Button(action: onAddClip) {
            RoundedRectangle(cornerRadius: 8)
                .fill(.gray.opacity(0.3))
                .frame(width: 60, height: 60)
                .overlay {
                    Image(systemName: "plus")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                        .foregroundStyle(.white.opacity(0.3))
                )
        }
    }

    /// Delete indicator shown above swiped clip.
    private var deleteIndicator: some View {
        Image(systemName: "trash.fill")
            .font(.caption2)
            .foregroundStyle(.red)
            .offset(y: -12)
            .transition(.scale.combined(with: .opacity))
    }

    // MARK: - Helpers

    private func formatClipDuration(_ duration: TimeInterval) -> String {
        let seconds = Int(duration)
        let tenths = Int((duration.truncatingRemainder(dividingBy: 1)) * 10)
        if seconds >= 60 {
            return String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
        return String(format: "%d.%ds", seconds, tenths)
    }
}

// MARK: - Clip Count Badge

/// Standalone clip count badge for use outside ClipTrayView.
struct ClipCountBadge: View {
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "film.stack.fill")
                .font(.caption2)
            Text("\(count)")
                .font(.caption.bold().monospacedDigit())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.accent, in: Capsule())
    }
}
