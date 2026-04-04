// CaptureEngine.swift
// ARTCUT — Capture Layer (WF-002)

import Foundation
import AVFoundation
import UIKit

// MARK: - Error Types

enum CaptureEngineError: Error, LocalizedError {
    case cameraUnavailable
    case microphoneUnavailable
    case permissionDenied(mediaType: AVMediaType)
    case sessionConfigurationFailed(String)
    case alreadyRecording
    case notRecording

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable:
            return "No camera device available."
        case .microphoneUnavailable:
            return "No microphone device available."
        case .permissionDenied(let mediaType):
            return "Permission denied for \(mediaType == .video ? "camera" : "microphone")."
        case .sessionConfigurationFailed(let reason):
            return "Session configuration failed: \(reason)"
        case .alreadyRecording:
            return "A recording is already in progress."
        case .notRecording:
            return "No recording is in progress."
        }
    }
}

// MARK: - CaptureEngine

/// Manages camera recording sessions with beat-synchronized overlay.
@MainActor
class CaptureEngine: NSObject, ObservableObject {

    @Published var isRecording: Bool = false
    @Published var previewLayer: AVCaptureVideoPreviewLayer?

    private let session = AVCaptureSession()
    private let movieOutput = AVCaptureMovieFileOutput()
    private var recordingContinuation: CheckedContinuation<URL?, Never>?

    // MARK: - Session Lifecycle

    /// Configures and starts the AVCaptureSession with video + audio inputs and MovieFileOutput.
    func startSession() async throws {
        // Request camera permission
        let videoGranted = await AVCaptureDevice.requestAccess(for: .video)
        guard videoGranted else { throw CaptureEngineError.permissionDenied(mediaType: .video) }

        // Request microphone permission
        let audioGranted = await AVCaptureDevice.requestAccess(for: .audio)
        guard audioGranted else { throw CaptureEngineError.permissionDenied(mediaType: .audio) }

        // Configure session on a background queue, then publish results on main
        let layer = try await Task.detached { [session = self.session, movieOutput = self.movieOutput] in
            session.beginConfiguration()
            defer { session.commitConfiguration() }

            session.sessionPreset = .high

            // Video input — default back camera
            guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                throw CaptureEngineError.cameraUnavailable
            }
            let videoInput = try AVCaptureDeviceInput(device: videoDevice)
            guard session.canAddInput(videoInput) else {
                throw CaptureEngineError.sessionConfigurationFailed("Cannot add video input.")
            }
            session.addInput(videoInput)

            // Audio input
            guard let audioDevice = AVCaptureDevice.default(for: .audio) else {
                throw CaptureEngineError.microphoneUnavailable
            }
            let audioInput = try AVCaptureDeviceInput(device: audioDevice)
            guard session.canAddInput(audioInput) else {
                throw CaptureEngineError.sessionConfigurationFailed("Cannot add audio input.")
            }
            session.addInput(audioInput)

            // Movie file output
            guard session.canAddOutput(movieOutput) else {
                throw CaptureEngineError.sessionConfigurationFailed("Cannot add movie output.")
            }
            session.addOutput(movieOutput)

            // Start running
            session.startRunning()

            // Build preview layer (must be created on the thread that owns the session)
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            return preview
        }.value

        self.previewLayer = layer
    }

    /// Tears down the capture session and releases the preview layer.
    func stopSession() {
        Task.detached { [session = self.session] in
            session.stopRunning()
        }
        previewLayer = nil
        isRecording = false
    }

    // MARK: - Recording

    /// Begins recording video + audio to the given file URL.
    func startRecording(outputURL: URL) throws {
        guard !isRecording else { throw CaptureEngineError.alreadyRecording }
        movieOutput.startRecording(to: outputURL, recordingDelegate: self)
        isRecording = true
    }

    /// Stops recording and returns the URL of the finished file, or nil on failure.
    func stopRecording() async -> URL? {
        guard isRecording else { return nil }
        return await withCheckedContinuation { continuation in
            self.recordingContinuation = continuation
            self.movieOutput.stopRecording()
        }
    }
}

// MARK: - AVCaptureFileOutputRecordingDelegate

extension CaptureEngine: AVCaptureFileOutputRecordingDelegate {

    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        let url: URL? = (error == nil) ? outputFileURL : nil
        Task { @MainActor in
            self.isRecording = false
            self.recordingContinuation?.resume(returning: url)
            self.recordingContinuation = nil
        }
    }
}
