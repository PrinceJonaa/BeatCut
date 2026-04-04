// TrackPickerView.swift
// ARTCUT — UI Layer

import SwiftUI
import UniformTypeIdentifiers

// MARK: - Track Model

/// Represents a selected audio track for analysis.
struct SelectedTrack: Identifiable {
    let id = UUID()
    let name: String
    let artist: String
    let duration: TimeInterval
    let fileURL: URL

    var formattedDuration: String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - AnalysisState

enum AnalysisState: Equatable {
    case idle
    case analyzing(progress: Double)
    case completed
    case failed(String)
}

// MARK: - TrackPickerViewModel

@MainActor
final class TrackPickerViewModel: ObservableObject {
    @Published var selectedTrack: SelectedTrack?
    @Published var analysisState: AnalysisState = .idle
    @Published var showFileImporter = false
    @Published var showMusicLibrary = false
    @Published var errorMessage: String?

    /// Whether analysis is actively running.
    var isAnalyzing: Bool {
        if case .analyzing = analysisState { return true }
        return false
    }

    /// Whether analysis finished and user can proceed.
    var analysisCompleted: Bool {
        analysisState == .completed
    }

    /// Simulates WF-001 audio analysis pipeline.
    func analyzeTrack() async {
        guard selectedTrack != nil else { return }
        analysisState = .analyzing(progress: 0.0)

        // Simulate analysis progress (WF-001: beat detection, section analysis, energy mapping)
        for step in 1...10 {
            try? await Task.sleep(nanoseconds: 300_000_000)
            analysisState = .analyzing(progress: Double(step) / 10.0)
        }

        analysisState = .completed
    }

    /// Handles a file selected from the document picker.
    func handleFileImport(result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            guard url.startAccessingSecurityScopedResource() else {
                errorMessage = "Unable to access the selected file."
                return
            }
            defer { url.stopAccessingSecurityScopedResource() }

            let name = url.deletingPathExtension().lastPathComponent
            // Duration would come from AVAsset in production; using placeholder here
            selectedTrack = SelectedTrack(
                name: name,
                artist: "Unknown Artist",
                duration: 0,
                fileURL: url
            )
            analysisState = .idle

        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - TrackPickerView

/// Track selection view — first screen in the creation flow.
/// Track is selected FIRST, before recording or importing.
struct TrackPickerView: View {
    @StateObject private var viewModel = TrackPickerViewModel()
    @State private var navigateToRecording = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                headerSection
                Spacer()
                trackDisplaySection
                Spacer()
                importButtonsSection
                analyzeSection
            }
            .padding()
            .navigationTitle("Select Track")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(isPresented: $navigateToRecording) {
                RecordingView()
            }
            .fileImporter(
                isPresented: $viewModel.showFileImporter,
                allowedContentTypes: [.audio, .mp3, .wav, .aiff],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    viewModel.handleFileImport(result: .success(url))
                } else if case .failure(let error) = result {
                    viewModel.handleFileImport(result: .failure(error))
                }
            }
            .alert("Error", isPresented: .init(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    // MARK: - Subviews

    private var headerSection: some View {
        VStack(spacing: 8) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.accent)
                .symbolEffect(.pulse, options: .repeating,
                              isActive: viewModel.isAnalyzing)

            Text("ARTCUT")
                .font(.title2.bold())
                .foregroundStyle(.primary)

            Text("Choose a track to begin")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 20)
    }

    private var trackDisplaySection: some View {
        Group {
            if let track = viewModel.selectedTrack {
                TrackInfoCard(track: track, analysisState: viewModel.analysisState)
                    .transition(.scale.combined(with: .opacity))
            } else {
                emptyTrackPlaceholder
            }
        }
        .animation(.spring(duration: 0.4), value: viewModel.selectedTrack?.id)
    }

    private var emptyTrackPlaceholder: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(.quaternary)
            .frame(height: 120)
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.title)
                        .foregroundStyle(.tertiary)
                    Text("No track selected")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }
            }
    }

    private var importButtonsSection: some View {
        VStack(spacing: 12) {
            Button {
                viewModel.showFileImporter = true
            } label: {
                Label("Import from Files", systemImage: "folder.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(viewModel.isAnalyzing)

            Button {
                viewModel.showMusicLibrary = true
            } label: {
                Label("Music Library", systemImage: "music.note.list")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(viewModel.isAnalyzing)
        }
        .padding(.bottom, 16)
    }

    private var analyzeSection: some View {
        VStack(spacing: 12) {
            if viewModel.analysisCompleted {
                Button {
                    navigateToRecording = true
                } label: {
                    Label("Continue to Recording", systemImage: "arrow.right.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Button {
                    Task { await viewModel.analyzeTrack() }
                } label: {
                    Label("Analyze Track", systemImage: "waveform.badge.magnifyingglass")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(viewModel.selectedTrack == nil || viewModel.isAnalyzing)
            }
        }
        .animation(.easeInOut, value: viewModel.analysisCompleted)
        .padding(.bottom, 8)
    }
}

// MARK: - TrackInfoCard

/// Displays track metadata and analysis progress.
private struct TrackInfoCard: View {
    let track: SelectedTrack
    let analysisState: AnalysisState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "music.quarternote.3")
                    .font(.title2)
                    .foregroundStyle(.accent)
                    .frame(width: 48, height: 48)
                    .background(.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 4) {
                    Text(track.name)
                        .font(.headline)
                        .lineLimit(1)

                    Text(track.artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if track.duration > 0 {
                    Text(track.formattedDuration)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.quaternary, in: Capsule())
                }
            }

            // Analysis progress
            switch analysisState {
            case .analyzing(let progress):
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress)
                        .tint(.accent)
                    Text("Analyzing beats and sections...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

            case .completed:
                Label("Analysis complete", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)

            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)

            case .idle:
                EmptyView()
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
