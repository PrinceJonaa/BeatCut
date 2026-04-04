// ModelUpdater.swift
// ARTCUT — Federated Layer (WF-007)

import Foundation
import CryptoKit

/// Downloads and applies model updates from the aggregation server.
/// Uses SHA-256 integrity checks and atomic file swaps with rollback.
class ModelUpdater {

    // MARK: - Types

    /// Describes an available model update.
    struct ModelUpdateInfo: Sendable {
        let version: String
        let downloadURL: URL
        let checksum: String   // SHA-256 hex digest
        let sizeBytes: Int64
    }

    /// Errors that can occur during model update.
    enum ModelUpdateError: Error {
        case checksumMismatch(expected: String, actual: String)
        case downloadFailed(underlying: Error)
        case applyFailed(reason: String)
        case rollbackFailed(reason: String)
    }

    // MARK: - Properties

    private let currentModelPath: URL
    private let session: URLSession
    private let fileManager = FileManager.default

    /// Path to the file that records the current model's checksum.
    private var checksumFilePath: URL {
        currentModelPath
            .deletingLastPathComponent()
            .appendingPathComponent(".model_checksum")
    }

    // MARK: - Init

    init(currentModelPath: URL) {
        self.currentModelPath = currentModelPath

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: config)
    }

    // MARK: - Check for Update

    /// Queries the aggregation server for a newer model version.
    /// Returns `nil` when the current version is already up to date.
    func checkForUpdate(
        serverURL: URL,
        cohortId: String,
        currentVersion: String
    ) async throws -> ModelUpdateInfo? {
        var components = URLComponents(
            url: serverURL.appendingPathComponent("/api/v1/model/latest"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "cohort_id", value: cohortId),
            URLQueryItem(name: "current_version", value: currentVersion)
        ]

        guard let requestURL = components?.url else {
            throw ModelUpdateError.applyFailed(reason: "Invalid URL components")
        }

        var request = URLRequest(url: requestURL)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ModelUpdateError.downloadFailed(
                underlying: NSError(
                    domain: "ModelUpdater",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Invalid HTTP response"]
                )
            )
        }

        // 204 No Content means no update available.
        if httpResponse.statusCode == 204 {
            return nil
        }

        guard (200 ..< 300).contains(httpResponse.statusCode) else {
            throw ModelUpdateError.downloadFailed(
                underlying: NSError(
                    domain: "ModelUpdater",
                    code: httpResponse.statusCode,
                    userInfo: [NSLocalizedDescriptionKey: "Server returned \(httpResponse.statusCode)"]
                )
            )
        }

        struct UpdateResponse: Decodable {
            let version: String
            let downloadUrl: String
            let checksum: String
            let sizeBytes: Int64

            enum CodingKeys: String, CodingKey {
                case version
                case downloadUrl = "download_url"
                case checksum
                case sizeBytes = "size_bytes"
            }
        }

        let decoded = try JSONDecoder().decode(UpdateResponse.self, from: data)

        guard let downloadURL = URL(string: decoded.downloadUrl) else {
            throw ModelUpdateError.applyFailed(reason: "Invalid download URL in response")
        }

        // If the server returns the same version, no update needed.
        if decoded.version == currentVersion {
            return nil
        }

        return ModelUpdateInfo(
            version: decoded.version,
            downloadURL: downloadURL,
            checksum: decoded.checksum,
            sizeBytes: decoded.sizeBytes
        )
    }

    // MARK: - Download and Apply

    /// Downloads the model file, verifies its SHA-256 checksum, and
    /// atomically swaps it into place. On failure the previous model
    /// is restored.
    func downloadAndApply(update: ModelUpdateInfo) async throws {
        let tempDir = fileManager.temporaryDirectory
        let tempModelPath = tempDir.appendingPathComponent("model_update_\(update.version).mlmodelc")
        let backupPath = currentModelPath
            .deletingLastPathComponent()
            .appendingPathComponent("model_backup.mlmodelc")

        // 1. Download to a temp location.
        do {
            let (localURL, response) = try await session.download(from: update.downloadURL)

            guard let httpResponse = response as? HTTPURLResponse,
                  (200 ..< 300).contains(httpResponse.statusCode) else {
                throw ModelUpdateError.downloadFailed(
                    underlying: NSError(
                        domain: "ModelUpdater",
                        code: -2,
                        userInfo: [NSLocalizedDescriptionKey: "Download returned non-2xx status"]
                    )
                )
            }

            // Move downloaded file to our known temp path.
            if fileManager.fileExists(atPath: tempModelPath.path) {
                try fileManager.removeItem(at: tempModelPath)
            }
            try fileManager.moveItem(at: localURL, to: tempModelPath)
        } catch let error as ModelUpdateError {
            throw error
        } catch {
            throw ModelUpdateError.downloadFailed(underlying: error)
        }

        // 2. Verify SHA-256 checksum.
        let actualChecksum = try computeSHA256(of: tempModelPath)
        guard actualChecksum == update.checksum else {
            // Clean up the temp file.
            try? fileManager.removeItem(at: tempModelPath)
            throw ModelUpdateError.checksumMismatch(
                expected: update.checksum,
                actual: actualChecksum
            )
        }

        // 3. Back up the current model.
        do {
            if fileManager.fileExists(atPath: backupPath.path) {
                try fileManager.removeItem(at: backupPath)
            }
            if fileManager.fileExists(atPath: currentModelPath.path) {
                try fileManager.copyItem(at: currentModelPath, to: backupPath)
            }
        } catch {
            throw ModelUpdateError.applyFailed(
                reason: "Failed to create backup: \(error.localizedDescription)"
            )
        }

        // 4. Atomic swap: remove current, move temp into place.
        do {
            if fileManager.fileExists(atPath: currentModelPath.path) {
                try fileManager.removeItem(at: currentModelPath)
            }
            try fileManager.moveItem(at: tempModelPath, to: currentModelPath)

            // 5. Persist the new checksum.
            try update.checksum.write(to: checksumFilePath, atomically: true, encoding: .utf8)
        } catch {
            // Rollback: restore backup.
            do {
                if fileManager.fileExists(atPath: backupPath.path) {
                    if fileManager.fileExists(atPath: currentModelPath.path) {
                        try fileManager.removeItem(at: currentModelPath)
                    }
                    try fileManager.moveItem(at: backupPath, to: currentModelPath)
                }
            } catch let rollbackError {
                throw ModelUpdateError.rollbackFailed(
                    reason: "Swap failed (\(error.localizedDescription)) and rollback also failed (\(rollbackError.localizedDescription))"
                )
            }
            throw ModelUpdateError.applyFailed(
                reason: "Failed to swap model: \(error.localizedDescription)"
            )
        }

        // 6. Clean up backup on success (optional — keeping it is fine too).
        try? fileManager.removeItem(at: backupPath)
    }

    // MARK: - Private Helpers

    /// Computes the SHA-256 hex digest of a file at the given path.
    private func computeSHA256(of url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
