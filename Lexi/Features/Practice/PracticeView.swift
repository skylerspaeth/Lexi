//
//  PracticeView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI

struct PracticeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @State private var queue: [PracticeQueueItem] = []
    @State private var isAnswerRevealed = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let currentItem {
                    reviewCard(for: currentItem)
                } else {
                    ContentUnavailableView(AppStrings.practiceEmptyTitle, systemImage: "checkmark.circle")
                        .padding(.top, 48)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
        }
        .navigationTitle(AppStrings.practiceTitle)
        .task(id: activeDeckID) {
            loadQueue()
        }
        .safeAreaInset(edge: .bottom) {
            if isAnswerRevealed, let item = currentItem {
                ratingButtons(for: item)
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                    .padding(.bottom, 48)
                    .background(.bar)
            }
        }
    }

    @ViewBuilder
    private func reviewCard(for item: PracticeQueueItem) -> some View {
        let cornerRadius: CGFloat = 24

        ZStack {
            // Front face
            Text(item.card.frontText)
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(18)
                .opacity(isAnswerRevealed ? 0 : 1)

            // Back face: shows the original word on top, separator, and answer on bottom
            VStack(alignment: .leading, spacing: 12) {
                Text(item.card.frontText)
                    .font(.title3.weight(.semibold))

                Spacer(minLength: 0)

                Divider()

                Text(item.card.backText ?? AppStrings.localized("practice.noAnswer.title"))
                    .font(.body)
                    .foregroundStyle(item.card.backText == nil ? .secondary : .primary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(18)
            .opacity(isAnswerRevealed ? 1 : 0)
            // Counter-rotate the back content so it's readable when the container flips
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit) // make it a square flashcard
        .background(
            .regularMaterial,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .rotation3DEffect(.degrees(isAnswerRevealed ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .onTapGesture {
            withAnimation(.snappy) {
                isAnswerRevealed.toggle()
            }
        }
    }

    private func ratingButtons(for item: PracticeQueueItem) -> some View {
        HStack(spacing: 8) {
            ForEach(ReviewRating.allCases, id: \.self) { rating in
                Button {
                    rate(item, rating: rating)
                } label: {
                    Text(rating.title)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36) // effectively the height of each button
                        .foregroundStyle(rating.foregroundColor)
                        .background(
                            rating.backgroundColor,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
    }

    private var activeDeckID: UUID? {
        activeDeck?.id
    }

    private var currentItem: PracticeQueueItem? {
        queue.first
    }

    private func loadQueue() {
        do {
            queue = try PracticeQueueService.queue(for: activeDeck, in: modelContext)
            isAnswerRevealed = false
            errorMessage = nil
        } catch {
            queue = []
            errorMessage = error.localizedDescription
        }
    }

    private func rate(_ item: PracticeQueueItem, rating: ReviewRating) {
        do {
            try ReviewSessionService.recordReview(
                card: item.card,
                reviewState: item.reviewState,
                rating: rating,
                in: modelContext
            )

            withAnimation(.snappy) {
                if queue.first?.cardID == item.cardID {
                    queue.removeFirst()
                } else {
                    queue.removeAll { $0.cardID == item.cardID }
                }
                isAnswerRevealed = false
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack {
        PracticeView()
    }
    .modelContainer(LexiModelContainer.preview)
}
