// ProjectStore.swift
// ARTCUT — Data Layer (WF-008)

import Foundation

// MARK: - Project State FSM

/// Valid lifecycle states: draft → recording → editing → exporting → complete
enum ProjectState: String, Codable, Sendable {
    case draft
    case recording
    case editing
    case exporting
    case complete
}

// MARK: - Project Model

struct Project: Identifiable, Codable, Sendable {
    let id: String
    var title: String
    var state: ProjectState
    var trackURL: URL?
    var createdAt: Date
    var updatedAt: Date
    var takeIds: [String]
    var beatmapJSON: Data?

    init(
        id: String = UUID().uuidString,
        title: String,
        state: ProjectState = .draft,
        trackURL: URL? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        takeIds: [String] = [],
        beatmapJSON: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.state = state
        self.trackURL = trackURL
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.takeIds = takeIds
        self.beatmapJSON = beatmapJSON
    }
}

// MARK: - Recovery Report

struct RecoveryReport: Sendable {
    let recoveredTakes: Int
    let orphanedFiles: [URL]
    let stateBeforeRecovery: ProjectState
    let stateAfterRecovery: ProjectState
}

// MARK: - Errors

enum ProjectStoreError: Error {
    case projectNotFound
    case saveFailed(underlying: Error)
    case recoveryFailed(underlying: Error)
}

// MARK: - ProjectStore

/// Manages project persistence as JSON files in Documents/Projects and provides
/// crash-recovery logic per WF-008.
class ProjectStore {

    // MARK: Internal paths

    private let fileManager = FileManager.default

    /// Root directory: <Documents>/Projects/
    private var projectsDirectory: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Projects", isDirectory: true)
    }

    /// Per-project Takes directory: <Documents>/Projects/<id>/Takes/
    private func takesDirectory(for projectId: String) -> URL {
        projectsDirectory
            .appendingPathComponent(projectId, isDirectory: true)
            .appendingPathComponent("Takes", isDirectory: true)
    }

    /// JSON file path for a project.
    private func jsonURL(for projectId: String) -> URL {
        projectsDirectory
            .appendingPathComponent(projectId, isDirectory: true)
            .appendingPathComponent("project.json")
    }

    // MARK: Directory bootstrapping

    private func ensureDirectoryExists(_ url: URL) throws {
        if !fileManager.fileExists(atPath: url.path) {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    // MARK: Codec helpers

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    // MARK: - CRUD

    func loadProject(id: String) async throws -> Project {
        let url = jsonURL(for: id)
        guard fileManager.fileExists(atPath: url.path) else {
            throw ProjectStoreError.projectNotFound
        }
        do {
            let data = try Data(contentsOf: url)
            return try decoder.decode(Project.self, from: data)
        } catch {
            throw ProjectStoreError.projectNotFound
        }
    }

    func saveProject(_ project: Project) async throws {
        let dir = projectsDirectory.appendingPathComponent(project.id, isDirectory: true)
        do {
            try ensureDirectoryExists(dir)
            try ensureDirectoryExists(takesDirectory(for: project.id))
            let data = try encoder.encode(project)
            try data.write(to: jsonURL(for: project.id), options: .atomic)
        } catch {
            throw ProjectStoreError.saveFailed(underlying: error)
        }
    }

    func listProjects() async throws -> [Project] {
        try ensureDirectoryExists(projectsDirectory)
        let contents = try fileManager.contentsOfDirectory(
            at: projectsDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: .skipsHiddenFiles
        )
        var projects: [Project] = []
        for dir in contents {
            let jsonFile = dir.appendingPathComponent("project.json")
            guard fileManager.fileExists(atPath: jsonFile.path) else { continue }
            if let data = try? Data(contentsOf: jsonFile),
               let project = try? decoder.decode(Project.self, from: data) {
                projects.append(project)
            }
        }
        return projects.sorted { $0.updatedAt > $1.updatedAt }
    }

    func deleteProject(id: String) async throws {
        let dir = projectsDirectory.appendingPathComponent(id, isDirectory: true)
        guard fileManager.fileExists(atPath: dir.path) else {
            throw ProjectStoreError.projectNotFound
        }
        try fileManager.removeItem(at: dir)
    }

    // MARK: - Recovery (WF-008)

    /// Best-effort recovery for a project whose state may be inconsistent after a
    /// crash or interrupted export.
    ///
    /// Recovery steps:
    /// 1. Scan the Takes directory for video files not referenced by `takeIds`.
    /// 2. Verify every referenced take actually has a file on disk; drop missing refs.
    /// 3. Detect partial `.mov` exports (files < 1 KB are treated as incomplete).
    /// 4. Roll state back to the last consistent point.
    ///
    /// Orphaned files are **reported but never auto-deleted** (WF-008 AC-2).
    func recoverInconsistentState(projectId: String) async throws -> RecoveryReport {
        do {
            var project = try await loadProject(id: projectId)
            let stateBefore = project.state

            let takesDir = takesDirectory(for: projectId)
            try ensureDirectoryExists(takesDir)

            // --- 1. Discover files on disk --------------------------------
            let allFiles: [URL]
            if fileManager.fileExists(atPath: takesDir.path) {
                allFiles = (try? fileManager.contentsOfDirectory(
                    at: takesDir,
                    includingPropertiesForKeys: [.fileSizeKey],
                    options: .skipsHiddenFiles
                )) ?? []
            } else {
                allFiles = []
            }

            let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]
            let videoFiles = allFiles.filter { videoExtensions.contains($0.pathExtension.lowercased()) }
            let fileNameSet = Set(videoFiles.map { $0.deletingPathExtension().lastPathComponent })

            // --- 2. Find orphaned files (on disk but not in takeIds) -------
            let referencedSet = Set(project.takeIds)
            let orphanedFiles = videoFiles.filter { file in
                let stem = file.deletingPathExtension().lastPathComponent
                return !referencedSet.contains(stem)
            }

            // --- 3. Prune missing references (in takeIds but not on disk) --
            let validTakeIds = project.takeIds.filter { fileNameSet.contains($0) }
            let recoveredTakes = project.takeIds.count - validTakeIds.count
            project.takeIds = validTakeIds

            // --- 4. Detect interrupted exports (partial .mov < 1 KB) -------
            let partialExports = videoFiles.filter { url in
                guard url.pathExtension.lowercased() == "mov" else { return false }
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                return size < 1024
            }

            // --- 5. Roll back state to last consistent point ---------------
            var stateAfter = stateBefore
            switch stateBefore {
            case .exporting:
                // Interrupted export — roll back to editing if partial exports exist
                // or even if there are none (the export didn't finish).
                stateAfter = .editing
            case .recording:
                // If no takes on disk, revert to draft.
                if validTakeIds.isEmpty {
                    stateAfter = .draft
                }
            case .draft, .editing, .complete:
                // These states are already consistent; keep as-is unless there's
                // evidence of partial exports.
                if !partialExports.isEmpty {
                    stateAfter = .editing
                }
            }

            project.state = stateAfter
            project.updatedAt = Date()
            try await saveProject(project)

            return RecoveryReport(
                recoveredTakes: recoveredTakes,
                orphanedFiles: orphanedFiles,
                stateBeforeRecovery: stateBefore,
                stateAfterRecovery: stateAfter
            )
        } catch let error as ProjectStoreError {
            throw error
        } catch {
            throw ProjectStoreError.recoveryFailed(underlying: error)
        }
    }
}
