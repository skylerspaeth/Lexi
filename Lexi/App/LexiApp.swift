//
//  LexiApp.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI
import SwiftData

@main
struct LexiApp: App {
    var sharedModelContainer: ModelContainer = {
        do {
            return try LexiModelContainer.make()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
