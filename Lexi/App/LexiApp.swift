//
//  LexiApp.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI
import SwiftData
import UIKit

/// Voice downloads run on a background session. When the system relaunches the
/// app because one finished, it hands over a completion handler here, and the
/// store has to exist by then to hear about the result.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping @MainActor @Sendable () -> Void
    ) {
        VoicePackStore.shared.setBackgroundCompletion(completionHandler)
    }
}

@main
struct LexiApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate

    /// Made before the container, so it hears the container being set up.
    private let syncMonitor = SyncMonitor()

    init() {
        AudioRecorderService.clearStagedAudio()
    }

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
                .environment(syncMonitor)
        }
        .modelContainer(sharedModelContainer)
    }
}
