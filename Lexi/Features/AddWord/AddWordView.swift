//
//  AddWordView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI

struct AddWordView: View {
    var body: some View {
        ContentUnavailableView(AppStrings.addWordTitle, systemImage: "plus.circle")
            .navigationTitle(AppStrings.addWordTitle)
    }
}

#Preview {
    NavigationStack {
        AddWordView()
    }
}
