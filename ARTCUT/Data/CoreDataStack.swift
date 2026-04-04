// CoreDataStack.swift
// ARTCUT — Data Layer

import Foundation
import CoreData

/// CoreData persistence stack with lightweight migration and error recovery.
///
/// Currently the primary persistence is JSON-file-based (`ProjectStore`), but
/// CoreData is available for richer queries, undo support, and future migration.
class CoreDataStack {

    // MARK: - Singleton

    static let shared = CoreDataStack()

    // MARK: - Model name

    /// The `.xcdatamodeld` bundle name.
    private let modelName = "ARTCUT"

    // MARK: - Persistent Container

    lazy var persistentContainer: NSPersistentContainer = {
        let container = NSPersistentContainer(name: modelName)

        // Enable lightweight (automatic) migration.
        let description = container.persistentStoreDescriptions.first
            ?? NSPersistentStoreDescription()
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]

        container.loadPersistentStores { _, error in
            if let error = error as NSError? {
                // Log but do not crash — callers can invoke destroyAndRebuild().
                NSLog("[CoreDataStack] Failed to load store: %@", error.localizedDescription)
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        return container
    }()

    // MARK: - Convenience accessors

    var viewContext: NSManagedObjectContext {
        persistentContainer.viewContext
    }

    // MARK: - Save

    /// Save the view context if it has pending changes.
    func save() throws {
        let context = viewContext
        guard context.hasChanges else { return }
        try context.save()
    }

    // MARK: - Background work

    /// Perform a throwing block on a background context and return its result.
    func performBackgroundTask<T>(
        _ block: @escaping (NSManagedObjectContext) throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            persistentContainer.performBackgroundTask { context in
                do {
                    let result = try block(context)
                    if context.hasChanges {
                        try context.save()
                    }
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Nuclear recovery

    /// Destroy every persistent store and rebuild the container from scratch.
    /// Use only when the store is unrecoverably corrupted.
    func destroyAndRebuild() throws {
        let coordinator = persistentContainer.persistentStoreCoordinator

        for store in coordinator.persistentStores {
            guard let url = store.url else { continue }
            try coordinator.destroyPersistentStore(at: url, ofType: store.type, options: nil)
        }

        // Reload stores so the container is usable again.
        var loadError: Error?
        persistentContainer.loadPersistentStores { _, error in
            if let error = error {
                loadError = error
            }
        }
        if let error = loadError {
            throw error
        }
    }

    // MARK: - Init

    private init() {}
}
