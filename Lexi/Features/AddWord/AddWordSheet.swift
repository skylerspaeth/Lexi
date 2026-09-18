import SwiftData
import SwiftUI

/// Modal presented from Home for capturing a new card. Kept intentionally
/// minimal — it only asks for what's needed to capture a card as fast as
/// possible, and saves into the active deck.
struct AddWordSheet: View {
    var deck: Deck?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @FocusState private var focusedField: Field?
    @State private var frontText = ""
    @State private var backText = ""
    @State private var noteText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(AppStrings.addWordFrontSectionTitle) {
                    TextField(AppStrings.frontTextPrompt, text: $frontText, axis: .vertical)
                        .font(.title3.weight(.semibold))
                        .lineLimit(1...3)
                        .focused($focusedField, equals: .front)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .back }
                }

                Section(AppStrings.addWordBackSectionTitle) {
                    TextField(AppStrings.meaningFieldTitle, text: $backText, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($focusedField, equals: .back)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .note }

                    TextField(AppStrings.contextFieldPrompt, text: $noteText, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($focusedField, equals: .note)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(AppStrings.addWordTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.saveTitle, action: save)
                        .disabled(!canSave)
                }
            }
        }
        .task {
            focusedField = .front
        }
    }

    private var canSave: Bool {
        deck != nil && !frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        guard canSave, let deck else { return }

        do {
            try LexiDataService.createCard(front: frontText, back: backText, note: noteText, deck: deck, in: modelContext)
            dismiss()
        } catch {
            // Stay open so the user's input isn't lost.
        }
    }

    private enum Field {
        case front
        case back
        case note
    }
}

#Preview {
    AddWordSheet(deck: nil)
        .modelContainer(LexiModelContainer.preview)
}
