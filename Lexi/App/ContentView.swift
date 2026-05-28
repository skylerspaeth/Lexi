//
//  ContentView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HomeView()
            .task {
                try? AppBootstrapService.ensureDefaultData(in: modelContext)
            }
    }
}

#Preview {
    ContentView()
        .modelContainer(LexiModelContainer.preview)
}
