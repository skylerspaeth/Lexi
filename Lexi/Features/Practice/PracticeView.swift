//
//  PracticeView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI

struct PracticeView: View {
    var body: some View {
        VStack(spacing: 24) {
            ContentUnavailableView(AppStrings.practiceTitle, systemImage: "rectangle.stack")

            HStack(spacing: 8) {
                ForEach(ReviewRating.allCases, id: \.self) { rating in
                    Text(rating.title)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding()
        .navigationTitle(AppStrings.practiceTitle)
    }
}

#Preview {
    NavigationStack {
        PracticeView()
    }
}
