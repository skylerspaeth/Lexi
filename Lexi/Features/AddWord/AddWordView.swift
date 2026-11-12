import SwiftData
import SwiftUI

/// The Add Card tab: a first-class page for capturing a new card. Kept
/// intentionally minimal — it only asks for what's needed to capture a card as
/// fast as possible, and saves into the active deck.
struct AddWordView: View {
    var deckPicker: DeckPickerController

    @Environment(\.modelContext) private var modelContext
    @Environment(AppNavigation.self) private var navigation
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @State private var frontText = ""
    @State private var backText = ""
    @State private var noteText = ""
    @State private var mediaDraft = CardMediaDraft()
    @State private var audioEditor = CardAudioEditor()
    @State private var isShowingDiscardConfirmation = false
    /// Changing this rebuilds the form, which clears its fields' focus and
    /// puts the cursor back in the front-text field for the next card.
    @State private var formID = UUID()
    @State private var savedCount = 0

    private var activeDeckName: String {
        LexiDataService.activeDeck(from: decks, settings: settings)?.name ?? DeckDisplay.placeholder.name
    }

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

                CardMediaSection(
                    draft: $mediaDraft,
                    speechOptions: .cardFields(front: frontText, back: backText, note: noteText),
                    voice: activeDeck?.voicePack,
                    loadExistingAudioData: { nil },
                    editor: audioEditor
                )
            }
            .id(formID)
            .cardAudioEditor(audioEditor, draft: $mediaDraft)
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnBackgroundTap()
            .navigationTitle(AppStrings.addWordTitle)
            .toolbarTitleDisplayMode(.large)
            .background(NavigationItemSubtitleConfigurator(subtitle: activeDeckName))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ActiveDeckPickerButton(controller: deckPicker)
                }

                // Same icon buttons as Card Info's edit mode: a plain xmark to
                // clear the form, and a `.confirm` checkmark, which the
                // system draws in the accent color, to save.
                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppStrings.cancelTitle, systemImage: "xmark", action: requestCancel)
                        .labelStyle(.iconOnly)
                        .disabled(!hasUnsavedInput)
                }

                ToolbarSpacer(.fixed, placement: .topBarTrailing)

                ToolbarItem(placement: .topBarTrailing) {
                    // The `.confirm` role's prominent capsule doesn't dim when
                    // disabled, so it only gets the role while saving is possible.
                    Button(AppStrings.saveTitle, systemImage: "checkmark", role: canSave ? .confirm : nil, action: save)
                        .labelStyle(.iconOnly)
                        .disabled(!canSave)
                        .animation(.smooth, value: canSave)
                }
            }
            .manageDecksDestination(for: .add, navigation: navigation)
            // Entered text and staged media are equally real, if unsaved,
            // work — clearing the form by accident shouldn't be able to
            // silently lose either.
            .alert(AppStrings.discardChangesTitle, isPresented: $isShowingDiscardConfirmation) {
                Button(AppStrings.discardTitle, role: .destructive, action: discardAndReset)
                Button(AppStrings.cancelTitle, role: .cancel) {}
            } message: {
                Text(AppStrings.discardChangesMessage)
            }
            .sensoryFeedback(.success, trigger: savedCount)
        }
    }

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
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
        activeDeck != nil && !frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func requestCancel() {
        isShowingDiscardConfirmation = true
    }

    private func discardAndReset() {
        if case .replaced(let clip) = mediaDraft.audio {
            try? FileManager.default.removeItem(at: clip.fileURL)
        }
        resetForm()
    }

    private func resetForm() {
        audioEditor.tearDown()
        frontText = ""
        backText = ""
        noteText = ""
        mediaDraft = CardMediaDraft()
        formID = UUID()
    }

    private func save() {
        guard canSave, let deck = activeDeck else { return }

        do {
            try LexiDataService.createCard(
                front: frontText,
                back: backText,
                note: noteText,
                media: mediaDraft,
                deck: deck,
                in: modelContext
            )
            savedCount += 1
            resetForm()
        } catch {
            // Keep the form as it is so the user's input isn't lost.
        }
    }
}

#Preview {
    AddWordView(deckPicker: DeckPickerController())
        .environment(AppNavigation())
        .modelContainer(LexiModelContainer.preview)
}
