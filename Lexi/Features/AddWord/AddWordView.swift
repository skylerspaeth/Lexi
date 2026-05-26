//
//  AddWordView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI

struct AddWordView: View {
    var body: some View {
        ContentUnavailableView("Add Word", systemImage: "plus.circle")
            .navigationTitle("Add Word")
    }
}

#Preview {
    NavigationStack {
        AddWordView()
    }
}
