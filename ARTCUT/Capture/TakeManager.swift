// TakeManager.swift
// ARTCUT — Capture Layer (WF-002)

import Foundation
import AVFoundation
import Photos
import UIKit

// MARK: - Error Types

enum TakeManagerError: Error, LocalizedError {
    case photoLibraryAccessDenied
    case importFailed(String)
    case fileNotFound(URL)
    case thumbnailGenerationFailed

    var errorDescription: String? {
        switch self {
        case .photoLibraryAccessDenied:
            return "Photo library access was denied."
        case .importFailed(let reason):
            return "Import failed: \(reason)"
        case .fileNotFound(let url):
            return "File not found at \(url.path)."
        case .thumbnailGenerationFailed:
            return "Failed to generate thumbnail."
        }
    }
}

// MARK: - Take Model

/// Represents a single recorded or imported clip.
struct Take: Identifiable, Sendable {
    let id: String
    let localURL: URL
    let duration: TimeInterval
    let isImported: Bool
    let createdAt: Date
    let thumbnailURL: URL?
}

// MARK: - TakeManager

/// Manages multiple recording takes within a session.
@MainActor
class TakeManager: ObservableObject {

    @Published var takes: [Take] = []

    // MARK: - Take CRUD

    /// Appends a new take to the list.
    func addTake(_ take: Take) {
        takes.append(take)
    }

    /// Removes the take with the given identifier.
    func removeTake(id: String) {
        takes.removeAll { $0.id == id }
    }

    /// Reorders takes (intended for use with `List`/`ForEach` `onMove`).
    func reorderTake(from source: IndexSet, to destination: Int) {
        takes.move(fromOffsets: source, toOffset: destination)
    }

    // MARK: - Import

    /// Imports a video from the photo library (given its local file URL) into the takes list.
    /// Copies the file into the app's documents directory and reads its duration.
    func importFromLibrary(url: URL) async throws -> Take {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else {
            throw TakeManagerError.fileNotFound(url)
        }

        let takesDir = Self.takesDirectory()
        try fileManager.createDirectory(at: takesDir, withIntermediateDirectories: true)

        let takeID = UUID().uuidString
        let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
        let destURL = takesDir.appendingPathComponent("\(takeID).\(ext)")

        try fileManager.copyItem(at: url, to: destURL)

        // Read duration
        let asset = AVURLAsset(url: destURL)
        let duration: TimeInterval = await {
            let cmDuration = try? await asset.load(.duration)
            return cmDuration.map { CMTimeGetSeconds($0) } ?? 0
        }()

        // Generate thumbnail
        let thumbnailURL = try? await Self.generateThumbnail(for: destURL, takeID: takeID)

        let take = Take(
            id: takeID,
            localURL: destURL,
            duration: duration,
            isImported: true,
            createdAt: Date(),
            thumbnailURL: thumbnailURL
        )

        addTake(take)
        return take
    }

    // MARK: - Helpers

    /// Returns the app-local directory for storing take files.
    static func takesDirectory() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Takes", isDirectory: true)
    }

    /// Generates a JPEG thumbnail for the given video and writes it to disk.
    private static func generateThumbnail(for videoURL: URL, takeID: String) async throws -> URL {
        let asset = AVURLAsset(url: videoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 320)

        let cgImage: CGImage
        do {
            let (image, _) = try await generator.image(at: .zero)
            cgImage = image
        } catch {
            throw TakeManagerError.thumbnailGenerationFailed
        }

        let uiImage = UIImage(cgImage: cgImage)
        guard let data = uiImage.jpegData(compressionQuality: 0.7) else {
            throw TakeManagerError.thumbnailGenerationFailed
        }

        let thumbDir = takesDirectory().appendingPathComponent("Thumbnails", isDirectory: true)
        try FileManager.default.createDirectory(at: thumbDir, withIntermediateDirectories: true)
        let thumbURL = thumbDir.appendingPathComponent("\(takeID).jpg")
        try data.write(to: thumbURL)

        return thumbURL
    }
}
