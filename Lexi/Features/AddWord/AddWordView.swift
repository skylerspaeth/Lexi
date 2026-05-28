import SwiftData
import SwiftUI

struct AddWordView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @FocusState private var focusedField: Field?
    @State private var frontText = ""
    @State private var backText = ""
    @State private var didSave = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                activeDeckBadge

                VStack(alignment: .leading, spacing: 14) {
                    TextField(AppStrings.frontTextPrompt, text: $frontText, axis: .vertical)
                        .font(.title2.weight(.semibold))
                        .lineLimit(1...3)
                        .focused($focusedField, equals: .front)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.next)

                    Divider()

                    TextField(AppStrings.backTextPrompt, text: $backText, axis: .vertical)
                        .font(.body)
                        .lineLimit(1...4)
                        .focused($focusedField, equals: .back)
                        .textInputAutocapitalization(.sentences)
                }
                .padding(18)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                Button {
                    save()
                } label: {
                    Label(AppStrings.saveTitle, systemImage: "checkmark.circle.fill")
                        .font(.headline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)

                if didSave {
                    Label(AppStrings.savedTitle, systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .transition(.opacity)
                }
            }
            .padding(16)
        }
        .navigationTitle(AppStrings.addWordTitle)
        .scrollDismissesKeyboard(.interactively)
        .task {
            focusedField = .front
        }
    }

    private var activeDeckBadge: some View {
        HStack(spacing: 10) {
            Text(activeDeckDisplay.emoji)
                .font(.title2)

            VStack(alignment: .leading, spacing: 2) {
                Text(AppStrings.activeDeckTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(activeDeckDisplay.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(AppStrings.currentDeckAccessibility(activeDeckDisplay.name))
    }

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
    }

    private var activeDeckDisplay: DeckDisplay {
        guard let activeDeck else {
            return .placeholder
        }

        return DeckDisplay(id: activeDeck.id, emoji: activeDeck.emoji, name: activeDeck.name)
    }

    private var canSave: Bool {
        activeDeck != nil && !frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        guard let activeDeck else { return }

        do {
            try LexiDataService.createCard(front: frontText, back: backText, deck: activeDeck, in: modelContext)
            frontText = ""
            backText = ""
            didSave = true
            focusedField = .front
        } catch {
            didSave = false
        }
    }

    private enum Field {
        case front
        case back
    }
}

#Preview {
    NavigationStack {
        AddWordView()
    }
    .modelContainer(LexiModelContainer.preview)
}
