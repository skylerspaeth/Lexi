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
            Section("iCloud Sync") {
                Toggle("iCloud Sync", isOn: .constant(false))
                    .disabled(true)

                LabeledContent("Status", value: syncStatus.title)
            }
        }
        .navigationTitle("Settings")
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
