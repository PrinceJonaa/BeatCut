// ExportPipeline.swift
// ARTCUT — Render Layer (WF-005)

import Foundation
import AVFoundation

/// Renders the edit graph to a final HEVC video file.
class ExportPipeline {

    // MARK: - Types

    enum ExportQuality {
        case high    // 4K  — 3840×2160, 50 Mbps
        case medium  // 1080p — 1920×1080, 20 Mbps
        case social  // 1080p optimized — 1920×1080, 8 Mbps (smaller file)

        var resolution: CGSize {
            switch self {
            case .high:   return CGSize(width: 3840, height: 2160)
            case .medium: return CGSize(width: 1920, height: 1080)
            case .social: return CGSize(width: 1920, height: 1080)
            }
        }

        var videoBitRate: Int {
            switch self {
            case .high:   return 50_000_000
            case .medium: return 20_000_000
            case .social: return  8_000_000
            }
        }

        var audioBitRate: Int {
            switch self {
            case .high:   return 320_000
            case .medium: return 256_000
            case .social: return 128_000
            }
        }

        var fileType: AVFileType {
            return .mov
        }

        var presetName: String {
            switch self {
            case .high:   return AVAssetExportPresetHEVC3840x2160
            case .medium: return AVAssetExportPresetHEVC1920x1080
            case .social: return AVAssetExportPresetHEVC1920x1080
            }
        }
    }

    struct ExportProgress: Sendable {
        let progress: Double  // 0.0 … 1.0
        let phase: String     // e.g., "preparing", "encoding", "finalizing"
    }

    enum ExportError: Error, LocalizedError {
        case insufficientStorage
        case cancelled
        case encodingFailed(String)
        case invalidComposition

        var errorDescription: String? {
            switch self {
            case .insufficientStorage:
                return "Not enough storage space to complete the export."
            case .cancelled:
                return "Export was cancelled."
            case .encodingFailed(let detail):
                return "Encoding failed: \(detail)"
            case .invalidComposition:
                return "The composition is invalid or empty."
            }
        }
    }

    // MARK: - Properties

    private let composition: AVMutableComposition
    private let videoComposition: AVMutableVideoComposition
    private var exportSession: AVAssetExportSession?
    private var isCancelled = false

    // MARK: - Init

    init(composition: AVMutableComposition, videoComposition: AVMutableVideoComposition) {
        self.composition = composition
        self.videoComposition = videoComposition
    }

    // MARK: - Export

    /// Exports the composition to the given URL with the specified quality.
    /// Returns an `AsyncThrowingStream` that yields progress updates and
    /// completes when the export finishes.
    func export(
        to outputURL: URL,
        quality: ExportQuality
    ) -> AsyncThrowingStream<ExportProgress, Error> {
        AsyncThrowingStream { continuation in
            Task { [weak self] in
                guard let self else {
                    continuation.finish(throwing: ExportError.encodingFailed("Pipeline deallocated"))
                    return
                }

                do {
                    try await self.performExport(
                        to: outputURL,
                        quality: quality,
                        continuation: continuation
                    )
                } catch {
                    // Clean up partial file on failure
                    self.cleanupPartialFile(at: outputURL)
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Cancels the in-progress export and cleans up.
    func cancel() {
        isCancelled = true
        exportSession?.cancelExport()
    }

    // MARK: - Private

    private func performExport(
        to outputURL: URL,
        quality: ExportQuality,
        continuation: AsyncThrowingStream<ExportProgress, Error>.Continuation
    ) async throws {
        // Validate composition has tracks
        guard !composition.tracks.isEmpty else {
            throw ExportError.invalidComposition
        }

        // Check available storage
        try checkAvailableStorage(for: outputURL)

        // Remove existing file at output URL if present
        cleanupPartialFile(at: outputURL)

        // Phase: Preparing
        continuation.yield(ExportProgress(progress: 0.0, phase: "preparing"))

        guard let session = AVAssetExportSession(
            asset: composition,
            presetName: quality.presetName
        ) else {
            throw ExportError.encodingFailed("Could not create export session with preset \(quality.presetName)")
        }

        session.outputURL = outputURL
        session.outputFileType = quality.fileType
        session.videoComposition = videoComposition
        session.shouldOptimizeForNetworkUse = (quality == .social)

        // Store reference for cancellation
        self.exportSession = session

        // Phase: Encoding — poll progress
        continuation.yield(ExportProgress(progress: 0.0, phase: "encoding"))

        // Start the export
        await withCheckedContinuation { (exportContinuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously {
                exportContinuation.resume()
            }

            // Poll progress on a background task
            Task { [weak self] in
                while session.status == .exporting || session.status == .waiting {
                    if self?.isCancelled == true {
                        break
                    }
                    let currentProgress = Double(session.progress)
                    continuation.yield(ExportProgress(
                        progress: currentProgress,
                        phase: "encoding"
                    ))
                    try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
                }
            }
        }

        // Handle result
        switch session.status {
        case .completed:
            continuation.yield(ExportProgress(progress: 1.0, phase: "finalizing"))
            continuation.finish()

        case .cancelled:
            cleanupPartialFile(at: outputURL)
            throw ExportError.cancelled

        case .failed:
            let detail = session.error?.localizedDescription ?? "Unknown error"
            cleanupPartialFile(at: outputURL)
            throw ExportError.encodingFailed(detail)

        default:
            cleanupPartialFile(at: outputURL)
            throw ExportError.encodingFailed("Export ended with unexpected status: \(session.status.rawValue)")
        }
    }

    private func checkAvailableStorage(for url: URL) throws {
        let directory = url.deletingLastPathComponent()
        if let attrs = try? FileManager.default.attributesOfFileSystem(
            forPath: directory.path
        ),
           let freeSpace = attrs[.systemFreeSize] as? Int64 {
            // Require at least 100 MB of free space
            let minimumBytes: Int64 = 100 * 1024 * 1024
            if freeSpace < minimumBytes {
                throw ExportError.insufficientStorage
            }
        }
    }

    private func cleanupPartialFile(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
