//
//  LexiModelContainer.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData

enum LexiModelContainer {
    static let schema = Schema([
        Deck.self,
        Card.self,
        CardAsset.self,
        ReviewEvent.self,
        ReviewState.self,
        AppSettings.self
    ])

    static func make(isStoredInMemoryOnly: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: isStoredInMemoryOnly,
            // A throwaway in-memory store (tests, previews) must never mirror to CloudKit.
            cloudKitDatabase: isStoredInMemoryOnly ? .none : .automatic
        )

        return try ModelContainer(for: schema, configurations: [configuration])
    }

    static var preview: ModelContainer = {
        do {
            let container = try make(isStoredInMemoryOnly: true)
            let context = ModelContext(container)
            try AppBootstrapService.ensureDefaultData(in: context)
            return container
        } catch {
            fatalError("Could not create preview ModelContainer: \(error)")
        }
    }()
}
