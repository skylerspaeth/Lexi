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
    @State private var mediaDraft = CardMediaDraft()
    @State private var audioEditor = CardAudioEditor()
    @State private var detent: PresentationDetent = .medium
    @State private var isShowingDiscardConfirmation = false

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

                CardMediaSection(draft: $mediaDraft, loadExistingAudioData: { nil }, editor: audioEditor)
            }
            .cardAudioEditor(audioEditor, draft: $mediaDraft)
            // The inline recording/trim rows sit below the text fields, so
            // grow to full height while one is active rather than leaving
            // them below the fold on the half-height sheet.
            .onChange(of: audioEditor.stage) { _, stage in
                if stage != .idle { detent = .large }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(AppStrings.addWordTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle, action: requestCancel)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.saveTitle, action: save)
                        .disabled(!canSave)
                }
            }
            // Entered text and staged media are equally real, if unsaved,
            // work — swiping the sheet away by accident shouldn't be able to
            // silently lose either.
            .interactiveDismissDisabled(hasUnsavedInput)
            .alert(AppStrings.discardChangesTitle, isPresented: $isShowingDiscardConfirmation) {
                Button(AppStrings.discardTitle, role: .destructive, action: discardAndDismiss)
                Button(AppStrings.cancelTitle, role: .cancel) {}
            } message: {
                Text(AppStrings.discardChangesMessage)
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
    }

    private var hasStagedMedia: Bool {
        CardMediaService.hasChanges(mediaDraft)
    }

    /// Any populated field counts as unsaved work: text, staged media, or a
    /// recording still being made or trimmed.
    private var hasUnsavedInput: Bool {
        let hasText = [frontText, backText, noteText].contains {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return hasText || hasStagedMedia || audioEditor.stage != .idle
    }

    private var canSave: Bool {
        deck != nil && !frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func requestCancel() {
        if hasUnsavedInput {
            isShowingDiscardConfirmation = true
        } else {
            dismiss()
        }
    }

    private func discardAndDismiss() {
        if case .replaced(let clip) = mediaDraft.audio {
            try? FileManager.default.removeItem(at: clip.fileURL)
        }
        dismiss()
    }

    private func save() {
        guard canSave, let deck else { return }

        do {
            try LexiDataService.createCard(
                front: frontText,
                back: backText,
                note: noteText,
                media: mediaDraft,
                deck: deck,
                in: modelContext
            )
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
