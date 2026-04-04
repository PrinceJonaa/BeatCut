// RecordingView.swift
// ARTCUT — UI Layer

import SwiftUI

// MARK: - RecordingView

/// Persistent camera view with clip tray overlay.
struct RecordingView: View {
    @StateObject private var captureEngine = CaptureEngine()
    @StateObject private var takeManager = TakeManager()

    @State private var recordingTime: TimeInterval = 0
    @State private var recordingTimer: Timer?
    @State private var navigateToReview = false
    @State private var showImportPicker = false
    @State private var currentBeatTime: Double = 0

    // Placeholder beat data (would come from WF-001 analysis)
    private let sampleBeats: [Float] = stride(from: Float(0), to: 180, by: 0.5).map { $0 }
    private let sampleBPM: Float = 120

    var body: some View {
        ZStack {
            // Camera preview (placeholder)
            cameraPreview

            // Beat grid overlay
            BeatGridOverlay(
                beats: sampleBeats,
                bpm: sampleBPM,
                currentTime: currentBeatTime
            )

            // UI overlay
            VStack {
                // Top bar: clip tray and clip count
                topBar

                Spacer()

                // Bottom controls: record button and navigation
                bottomControls
            }
        }
        .navigationTitle("Record")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                clipCountBadge
            }
        }
        .navigationDestination(isPresented: $navigateToReview) {
            CutReviewView()
        }
        .onDisappear {
            stopTimerAndRecording()
        }
    }

    // MARK: - Subviews

    /// Camera preview placeholder (real camera requires AVCaptureVideoPreviewLayer).
    private var cameraPreview: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [.black, Color(white: 0.15)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .ignoresSafeArea()
            .overlay {
                if !captureEngine.isRecording {
                    VStack(spacing: 8) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.white.opacity(0.3))
                        Text("Camera Preview")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.3))
                    }
                }
            }
    }

    /// Top bar with clip tray overlay.
    private var topBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ClipTrayView(
                takes: $takeManager.takes,
                onDelete: { id in
                    takeManager.removeTake(id: id)
                },
                onTapClip: { _ in
                    // Preview clip - would trigger playback
                },
                onAddClip: {
                    showImportPicker = true
                }
            )
            .padding(.horizontal, 12)
            .padding(.top, 8)

            if captureEngine.isRecording {
                recordingTimeBadge
                    .padding(.horizontal, 16)
            }
        }
    }

    /// Recording time display.
    private var recordingTimeBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(.red)
                .frame(width: 8, height: 8)

            Text(formatTime(recordingTime))
                .font(.caption.monospacedDigit().bold())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.black.opacity(0.6), in: Capsule())
    }

    /// Bottom control bar with record button and navigation.
    private var bottomControls: some View {
        HStack(alignment: .bottom) {
            // Import button
            Button {
                showImportPicker = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.title2)
                    Text("Import")
                        .font(.caption2)
                }
                .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .disabled(captureEngine.isRecording)

            // Record button
            recordButton
                .frame(maxWidth: .infinity)

            // Next button
            Button {
                navigateToReview = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title2)
                    Text("Next")
                        .font(.caption2)
                }
                .foregroundStyle(takeManager.takes.isEmpty ? .gray : .white)
            }
            .frame(maxWidth: .infinity)
            .disabled(takeManager.takes.isEmpty)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 30)
    }

    /// Pulsing record button.
    private var recordButton: some View {
        Button {
            toggleRecording()
        } label: {
            ZStack {
                // Outer ring
                Circle()
                    .stroke(.white, lineWidth: 4)
                    .frame(width: 72, height: 72)

                // Inner circle (red when recording, white when idle)
                if captureEngine.isRecording {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.red)
                        .frame(width: 30, height: 30)
                } else {
                    Circle()
                        .fill(.red)
                        .frame(width: 60, height: 60)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: captureEngine.isRecording)
        }
    }

    /// Clip count badge for the toolbar.
    private var clipCountBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "film.stack")
                .font(.caption)
            Text("\(takeManager.takes.count)")
                .font(.caption.bold())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.accent, in: Capsule())
    }

    // MARK: - Actions

    private func toggleRecording() {
        if captureEngine.isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        let outputURL = TakeManager.takesDirectory()
            .appendingPathComponent("\(UUID().uuidString).mov")

        // Ensure directory exists
        try? FileManager.default.createDirectory(
            at: TakeManager.takesDirectory(),
            withIntermediateDirectories: true
        )

        do {
            try captureEngine.startRecording(outputURL: outputURL)
            recordingTime = 0
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                Task { @MainActor in
                    recordingTime += 0.1
                    currentBeatTime += 0.1
                }
            }
        } catch {
            // Handle recording start failure
        }
    }

    private func stopRecording() {
        recordingTimer?.invalidate()
        recordingTimer = nil

        Task {
            if let url = await captureEngine.stopRecording() {
                let take = Take(
                    id: UUID().uuidString,
                    localURL: url,
                    duration: recordingTime,
                    isImported: false,
                    createdAt: Date(),
                    thumbnailURL: nil
                )
                takeManager.addTake(take)
            }
        }
    }

    private func stopTimerAndRecording() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        captureEngine.stopSession()
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        let tenths = Int((time.truncatingRemainder(dividingBy: 1)) * 10)
        return String(format: "%d:%02d.%d", minutes, seconds, tenths)
    }
}
