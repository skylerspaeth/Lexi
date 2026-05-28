//
//  SettingsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI

struct SettingsView: View {
    private let syncStatus = SyncStatusProvider().status

    var body: some View {
        Form {
            Section(AppStrings.iCloudSyncTitle) {
                Toggle(AppStrings.iCloudSyncTitle, isOn: .constant(false))
                    .disabled(true)

                LabeledContent(AppStrings.syncStatusTitle, value: syncStatus.title)
            }
        }
        .navigationTitle(AppStrings.settingsTitle)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
