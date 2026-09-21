import SwiftData
import SwiftUI

/// Modal presented from Home for capturing a new card. Kept intentionally
/// minimal — it only asks for what's needed to capture a card as fast as
/// possible, and saves into the active deck.
struct AddWordSheet: View {
    var deck: Deck?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var frontText = ""
    @State private var backText = ""
    @State private var noteText = ""

    var body: some View {
        NavigationStack {
            Form {
                CardFieldSections(
                    frontText: $frontText,
                    backText: $backText,
                    noteText: $noteText,
                    focusesFrontOnAppear: true,
                    onCommit: save
                )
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
}

#Preview {
    AddWordSheet(deck: nil)
        .modelContainer(LexiModelContainer.preview)
}
