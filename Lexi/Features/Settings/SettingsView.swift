//
//  SettingsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]
    private let syncStatus = SyncStatusProvider().status

    var body: some View {
        Form {
            Section {
                Toggle(AppStrings.showFrontTextOnBackTitle, isOn: showFrontTextOnBackBinding)
            } header: {
                Text(AppStrings.practiceSettingsTitle)
            } footer: {
                Text(AppStrings.showFrontTextOnBackFooter)
            }

            Section(AppStrings.debugTitle) {
                Toggle(AppStrings.debugModeTitle, isOn: debugModeBinding)
            }

            Section(AppStrings.iCloudSyncTitle) {
                Toggle(AppStrings.iCloudSyncTitle, isOn: .constant(false))
                    .disabled(true)

                LabeledContent(AppStrings.syncStatusTitle, value: syncStatus.title)
            }
        }
        .navigationTitle(AppStrings.settingsTitle)
    }

    private var debugModeBinding: Binding<Bool> {
        Binding {
            currentSettings?.isDebugModeEnabled ?? false
        } set: { isEnabled in
            try? LexiDataService.setDebugModeEnabled(isEnabled, in: modelContext)
        }
    }

    private var showFrontTextOnBackBinding: Binding<Bool> {
        Binding {
            currentSettings?.showsFrontTextOnCardBack ?? false
        } set: { isEnabled in
            try? LexiDataService.setShowsFrontTextOnCardBack(isEnabled, in: modelContext)
        }
    }

    private var currentSettings: AppSettings? {
        settings.sorted { $0.createdAt < $1.createdAt }.first
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .modelContainer(LexiModelContainer.preview)
}
