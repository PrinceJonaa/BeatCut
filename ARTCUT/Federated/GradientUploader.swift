// GradientUploader.swift
// ARTCUT — Federated Layer (WF-006)
//
// PRIVACY INVARIANT: This type must NEVER contain or transmit
// artist_id, user_id, device_id, or any PII. CI-enforced.

import Foundation
import CryptoKit

/// Uploads DP-noised gradient deltas to the Rust aggregation server.
/// Only cohort_id (genre hash) identifies the upload — no PII.
class GradientUploader {

    // MARK: - Types

    /// The payload sent to the aggregation server.
    /// Contains NO artist_id, user_id, device_id, or any PII.
    struct UploadPayload: Codable, Sendable {
        let cohortId: String
        let modelVersion: String
        let deltaCount: Int
        let gradientDeltas: [String: [Float]]
        let payloadChecksum: String
    }

    /// Result returned from a successful upload.
    struct UploadResult: Sendable {
        let ok: Bool
        let uploadId: String
        let queuePosition: Int
    }

    /// Errors that can occur during upload.
    enum UploaderError: Error {
        case networkError(underlying: Error)
        case serverError(statusCode: Int, message: String)
        case invalidResponse
        case missingServerURL
        case missingSigningKey
    }

    // MARK: - Properties

    private let serverURL: URL
    private let signingKey: SymmetricKey
    private let session: URLSession
    private let maxRetries = 3

    // MARK: - Init

    /// Initialises the uploader. The server URL is read from the
    /// `ARTCUT_AGGREGATION_URL` environment variable or the app bundle's
    /// Info.plist key `AggregationServerURL`. It is NEVER hardcoded.
    /// The HMAC signing key is read from `ARTCUT_SIGNING_KEY`.
    init() throws {
        // Resolve server URL from environment or bundle config.
        let urlString: String? =
            ProcessInfo.processInfo.environment["ARTCUT_AGGREGATION_URL"]
            ?? Bundle.main.object(forInfoDictionaryKey: "AggregationServerURL") as? String

        guard let urlString, let url = URL(string: urlString) else {
            throw UploaderError.missingServerURL
        }
        self.serverURL = url

        // Resolve HMAC signing key from environment.
        guard let keyHex = ProcessInfo.processInfo.environment["ARTCUT_SIGNING_KEY"],
              let keyData = keyHex.data(using: .utf8) else {
            throw UploaderError.missingSigningKey
        }
        self.signingKey = SymmetricKey(data: keyData)

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
    }

    // MARK: - Upload

    /// Uploads gradient deltas for a cohort. Retries up to 3 times with
    /// exponential backoff on transient failures.
    ///
    /// - Parameters:
    ///   - deltas: DP-noised gradient deltas to upload.
    ///   - cohortId: Genre-hash cohort identifier (NOT a user identifier).
    ///   - modelVersion: Semantic version of the local model.
    /// - Returns: An `UploadResult` on success.
    func upload(
        deltas: [GradientDelta],
        cohortId: String,
        modelVersion: String
    ) async throws -> UploadResult {
        // Build the gradient dictionary keyed by layer name.
        var gradientDict: [String: [Float]] = [:]
        for delta in deltas {
            gradientDict[delta.layerName] = delta.values
        }

        // Compute SHA-256 checksum over the gradient data.
        let checksum = computeChecksum(gradientDict)

        let payload = UploadPayload(
            cohortId: cohortId,
            modelVersion: modelVersion,
            deltaCount: deltas.count,
            gradientDeltas: gradientDict,
            payloadChecksum: checksum
        )

        let bodyData = try JSONEncoder().encode(payload)

        // Compute HMAC-SHA256 signature for the request body.
        let signature = computeSignature(data: bodyData)

        // Build the request.
        let uploadURL = serverURL.appendingPathComponent("/api/v1/gradients")
        var request = URLRequest(url: uploadURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(signature, forHTTPHeaderField: "X-Signature")
        request.httpBody = bodyData

        // Retry loop with exponential backoff.
        var lastError: Error = UploaderError.invalidResponse
        for attempt in 0 ..< maxRetries {
            do {
                let (data, response) = try await session.data(for: request)

                guard let httpResponse = response as? HTTPURLResponse else {
                    throw UploaderError.invalidResponse
                }

                switch httpResponse.statusCode {
                case 200 ..< 300:
                    return try parseUploadResponse(data)
                case 500 ..< 600:
                    // Server error — retryable.
                    lastError = UploaderError.serverError(
                        statusCode: httpResponse.statusCode,
                        message: String(data: data, encoding: .utf8) ?? "unknown"
                    )
                default:
                    // Client error — not retryable.
                    throw UploaderError.serverError(
                        statusCode: httpResponse.statusCode,
                        message: String(data: data, encoding: .utf8) ?? "unknown"
                    )
                }
            } catch let error as UploaderError {
                lastError = error
            } catch {
                lastError = UploaderError.networkError(underlying: error)
            }

            // Exponential backoff: 1s, 2s, 4s …
            if attempt < maxRetries - 1 {
                let delay = UInt64(pow(2.0, Double(attempt))) * 1_000_000_000
                try await Task.sleep(nanoseconds: delay)
            }
        }

        throw lastError
    }

    // MARK: - Private Helpers

    /// Parses the JSON response from the aggregation server.
    private func parseUploadResponse(_ data: Data) throws -> UploadResult {
        struct ServerResponse: Decodable {
            let ok: Bool
            let uploadId: String
            let queuePosition: Int

            enum CodingKeys: String, CodingKey {
                case ok
                case uploadId = "upload_id"
                case queuePosition = "queue_position"
            }
        }

        let decoded = try JSONDecoder().decode(ServerResponse.self, from: data)
        return UploadResult(
            ok: decoded.ok,
            uploadId: decoded.uploadId,
            queuePosition: decoded.queuePosition
        )
    }

    /// Computes a SHA-256 hex digest over the gradient dictionary values.
    private func computeChecksum(_ gradients: [String: [Float]]) -> String {
        var hasher = SHA256()
        // Sort keys for deterministic ordering.
        for key in gradients.keys.sorted() {
            if let values = gradients[key] {
                hasher.update(data: Data(key.utf8))
                for value in values {
                    withUnsafeBytes(of: value) { buffer in
                        hasher.update(bufferPointer: buffer)
                    }
                }
            }
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Computes an HMAC-SHA256 hex signature for the given data.
    private func computeSignature(data: Data) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: data, using: signingKey)
        return Data(mac).map { String(format: "%02x", $0) }.joined()
    }
}
