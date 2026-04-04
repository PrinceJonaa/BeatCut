// ExportView.swift
// ARTCUT — UI Layer

import SwiftUI

// MARK: - ExportQuality

enum ExportQuality: String, CaseIterable, Identifiable {
    case high = "High"
    case medium = "Medium"
    case social = "Social"

    var id: String { rawValue }

    var resolution: String {
        switch self {
        case .high: return "4K (3840x2160)"
        case .medium: return "1080p (1920x1080)"
        case .social: return "1080p Optimized"
        }
    }

    var icon: String {
        switch self {
        case .high: return "4k.tv.fill"
        case .medium: return "tv.fill"
        case .social: return "iphone"
        }
    }

    var estimatedBitrate: String {
        switch self {
        case .high: return "~50 Mbps HEVC"
        case .medium: return "~20 Mbps HEVC"
        case .social: return "~8 Mbps H.264"
        }
    }

    /// Rough file size estimate in MB per minute of video.
    var mbPerMinute: Double {
        switch self {
        case .high: return 375
        case .medium: return 150
        case .social: return 60
        }
    }
}

// MARK: - ExportState

enum ExportState: Equatable {
    case idle
    case preparing
    case exporting(progress: Double)
    case completed(fileURL: URL)
    case failed(String)

    var isActive: Bool {
        switch self {
        case .preparing, .exporting: return true
        default: return false
        }
    }
}

// MARK: - ExportViewModel

@MainActor
final class ExportViewModel: ObservableObject {
    @Published var quality: ExportQuality = .high
    @Published var exportState: ExportState = .idle
    @Published var showShareSheet = false

    /// Estimated video duration in seconds (would come from the edit graph).
    let estimatedDuration: TimeInterval = 45.0

    /// Estimated file size based on quality and duration.
    var estimatedFileSize: String {
        let minutes = estimatedDuration / 60.0
        let mb = quality.mbPerMinute * minutes
        if mb >= 1000 {
            return String(format: "%.1f GB", mb / 1000)
        }
        return String(format: "%.0f MB", mb)
    }

    /// Current progress value (0.0 - 1.0) during export.
    var progress: Double {
        if case .exporting(let p) = exportState { return p }
        return 0
    }

    /// Whether export has completed.
    var isCompleted: Bool {
        if case .completed = exportState { return true }
        return false
    }

    /// The output file URL after export completes.
    var outputURL: URL? {
        if case .completed(let url) = exportState { return url }
        return nil
    }

    /// Starts the export process (simulated).
    func startExport() async {
        exportState = .preparing

        // Simulate preparation phase
        try? await Task.sleep(nanoseconds: 500_000_000)

        // Simulate export with progress
        for step in 1...20 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            exportState = .exporting(progress: Double(step) / 20.0)
        }

        // Simulate completion
        let outputURL = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ARTCUT_Export_\(Date().timeIntervalSince1970).mov")

        exportState = .completed(fileURL: outputURL)
    }

    /// Resets to allow another export.
    func reset() {
        exportState = .idle
    }
}

// MARK: - ExportView

/// Export configuration and progress view.
struct ExportView: View {
    @StateObject private var viewModel = ExportViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Video preview placeholder
            videoPreview

            // Export configuration or progress
            ScrollView {
                VStack(spacing: 20) {
                    if viewModel.isCompleted {
                        completionSection
                    } else if viewModel.exportState.isActive {
                        progressSection
                    } else {
                        configurationSection
                    }
                }
                .padding(20)
            }

            // Bottom action
            actionBar
        }
        .navigationTitle("Export")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Subviews

    /// Video preview placeholder.
    private var videoPreview: some View {
        Rectangle()
            .fill(Color.black)
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                ZStack {
                    // Gradient background
                    LinearGradient(
                        colors: [.purple.opacity(0.3), .blue.opacity(0.3)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    VStack(spacing: 8) {
                        Image(systemName: previewIcon)
                            .font(.system(size: 44))
                            .foregroundStyle(.white.opacity(0.5))
                            .symbolEffect(.pulse, isActive: viewModel.exportState.isActive)

                        if viewModel.isCompleted {
                            Text("Export Complete")
                                .font(.caption)
                                .foregroundStyle(.green)
                        } else if viewModel.exportState.isActive {
                            Text("Rendering...")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.5))
                        } else {
                            Text("Preview")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.3))
                        }
                    }
                }
            }
    }

    private var previewIcon: String {
        switch viewModel.exportState {
        case .completed: return "checkmark.circle.fill"
        case .exporting, .preparing: return "gearshape.2.fill"
        default: return "play.rectangle.fill"
        }
    }

    /// Quality selection and configuration.
    private var configurationSection: some View {
        VStack(spacing: 20) {
            // Quality picker
            VStack(alignment: .leading, spacing: 10) {
                Text("Quality")
                    .font(.headline)

                ForEach(ExportQuality.allCases) { quality in
                    QualityOptionRow(
                        quality: quality,
                        isSelected: viewModel.quality == quality
                    ) {
                        withAnimation { viewModel.quality = quality }
                    }
                }
            }

            Divider()

            // File size estimate
            VStack(spacing: 12) {
                DetailRow(
                    icon: "doc.fill",
                    label: "Estimated Size",
                    value: viewModel.estimatedFileSize
                )

                DetailRow(
                    icon: "clock.fill",
                    label: "Duration",
                    value: formatDuration(viewModel.estimatedDuration)
                )

                DetailRow(
                    icon: "video.fill",
                    label: "Codec",
                    value: viewModel.quality.estimatedBitrate
                )
            }
        }
    }

    /// Export progress display.
    private var progressSection: some View {
        VStack(spacing: 16) {
            // Progress bar
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(progressLabel)
                        .font(.subheadline.bold())
                    Spacer()
                    Text("\(Int(viewModel.progress * 100))%")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                ProgressView(value: viewModel.progress)
                    .tint(.accent)
                    .scaleEffect(y: 2)
            }

            // Quality info
            HStack {
                Image(systemName: viewModel.quality.icon)
                    .foregroundStyle(.secondary)
                Text(viewModel.quality.resolution)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(viewModel.estimatedFileSize)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var progressLabel: String {
        switch viewModel.exportState {
        case .preparing: return "Preparing..."
        case .exporting: return "Exporting..."
        default: return ""
        }
    }

    /// Completion section with share options.
    private var completionSection: some View {
        VStack(spacing: 16) {
            // Success banner
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.green)

                Text("Export Complete!")
                    .font(.title3.bold())

                Text(viewModel.estimatedFileSize)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 12)

            // Quality details
            HStack {
                Image(systemName: viewModel.quality.icon)
                    .foregroundStyle(.secondary)
                Text(viewModel.quality.resolution)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Bottom action bar.
    private var actionBar: some View {
        VStack(spacing: 10) {
            if viewModel.isCompleted {
                // Share and done buttons
                HStack(spacing: 12) {
                    Button {
                        viewModel.showShareSheet = true
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            } else if viewModel.exportState.isActive {
                // Cancel button during export
                Button(role: .destructive) {
                    viewModel.reset()
                } label: {
                    Text("Cancel Export")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else {
                // Start export
                Button {
                    Task { await viewModel.startExport() }
                } label: {
                    Label("Export Video", systemImage: "square.and.arrow.up.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: - Helpers

    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - QualityOptionRow

/// Selectable row for export quality options.
private struct QualityOptionRow: View {
    let quality: ExportQuality
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 14) {
                Image(systemName: quality.icon)
                    .font(.title3)
                    .foregroundStyle(isSelected ? .accent : .secondary)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(quality.rawValue)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(quality.resolution)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.accent)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.accentColor.opacity(0.1) : Color(uiColor: .tertiarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - DetailRow

/// Simple key-value detail row with icon.
private struct DetailRow: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.bold())
        }
    }
}
