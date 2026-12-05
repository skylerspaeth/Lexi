//
//  LexiModelContainer.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import CoreData
import OSLog
import SwiftData

enum LexiModelContainer {
    static let modelTypes: [any PersistentModel.Type] = [
        Deck.self,
        Card.self,
        CardAsset.self,
        ReviewEvent.self,
        ReviewState.self,
        AppSettings.self
    ]

    static let schema = Schema(modelTypes)

    /// The CloudKit container the store mirrors to (the one in `Lexi.entitlements`).
    /// Its identifier can never change once the app ships.
    nonisolated static let cloudKitContainerID = "iCloud.Lexi"

    static func make(isStoredInMemoryOnly: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: isStoredInMemoryOnly,
            // A throwaway in-memory store (tests, previews) must never mirror to CloudKit.
            cloudKitDatabase: isStoredInMemoryOnly ? .none : .private(cloudKitContainerID)
        )

        #if DEBUG
        if !isStoredInMemoryOnly, ProcessInfo.processInfo.arguments.contains("-initialize-cloudkit-schema") {
            initializeCloudKitSchema(storeURL: configuration.url)
        }
        #endif

        let container = try ModelContainer(for: schema, configurations: [configuration])
        container.mainContext.author = SyncReconciler.localAuthor
        return container
    }

    #if DEBUG
    /// Creates every record type and field in CloudKit's Development schema,
    /// ready to deploy to Production (README, "CloudKit schema"). Using the app
    /// isn't enough: that only creates the fields it has saved a value in.
    private static func initializeCloudKitSchema(storeURL: URL) {
        let log = Logger(subsystem: "net.skyspa.Lexi", category: "sync")
        do {
            // Apple's approach: a Core Data container on the same store, gone
            // before SwiftData opens it, so the two never both sync it.
            try autoreleasepool {
                let description = NSPersistentStoreDescription(url: storeURL)
                description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: cloudKitContainerID)
                description.shouldAddStoreAsynchronously = false
                let container = NSPersistentCloudKitContainer(
                    name: "Lexi",
                    managedObjectModel: NSManagedObjectModel.makeManagedObjectModel(for: modelTypes)!
                )
                container.persistentStoreDescriptions = [description]
                var loadError: Error?
                container.loadPersistentStores { loadError = $1 }
                if let loadError { throw loadError }
                let coordinator = container.persistentStoreCoordinator
                defer { coordinator.persistentStores.forEach { try? coordinator.remove($0) } }
                try container.initializeCloudKitSchema()
            }
            log.notice("CloudKit schema initialized")
        } catch {
            log.error("CloudKit schema initialization failed: \(error, privacy: .public)")
        }
    }
    #endif

    static var preview: ModelContainer = {
        do {
            let container = try make(isStoredInMemoryOnly: true)
            let context = ModelContext(container)
            try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
            return container
        } catch {
            fatalError("Could not create preview ModelContainer: \(error)")
        }
    }()
}
