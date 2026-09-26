//
//  AppBootstrapService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

enum AppBootstrapService {
    static func ensureDefaultData(in context: ModelContext) throws {
        try LexiDataService.ensureDefaultData(in: context)
        clearStagedAudio()
    }

    /// Staged recordings and imports never need to survive a relaunch — the
    /// Add Card and Edit Card flows commit them to a `CardAsset` (or clean
    /// up after themselves) well before the app could be backgrounded and
    /// killed mid-edit. This sweep only exists to catch that edge case.
    private static func clearStagedAudio() {
        let directory = AudioRecorderService.stagingDirectory
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        for url in contents {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
