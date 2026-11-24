import SwiftUI
import Translation
import UIKit

/// The front / translation / context fields of a card, shared by the Add Card
/// sheet and the Card Info page so both look and behave identically. Meant to
/// be placed directly inside a `Form` or `List`.
///
/// When `isEditable` is false the fields stop taking input, and pressing and
/// holding one lifts its row and offers Copy and Translate (the system translation popover).
struct CardFieldSections: View {
    @Binding var frontText: String
    @Binding var backText: String
    @Binding var noteText: String
    var isEditable = true
    var focusesFrontOnAppear = false
    /// Called when the user submits the last field from the keyboard.
    var onCommit: () -> Void = {}

    @FocusState private var focusedField: Field?
    @State private var translatingField: Field?

    var body: some View {
        Section(AppStrings.addWordFrontSectionTitle) {
            lockedWhenReadOnly(
                TextField(AppStrings.frontTextPrompt, text: $frontText, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1...3)
                    .focused($focusedField, equals: .front)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .back },
                text: frontText, id: .front
            )
        }
        .task {
            if isEditable && focusesFrontOnAppear {
                focusedField = .front
            }
        }

        Section(AppStrings.addWordBackSectionTitle) {
            lockedWhenReadOnly(
                TextField(AppStrings.meaningFieldTitle, text: $backText, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focusedField, equals: .back)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .note },
                text: backText, id: .back
            )

            lockedWhenReadOnly(
                TextField(AppStrings.contextFieldPrompt, text: $noteText, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focusedField, equals: .note)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .onSubmit(onCommit),
                text: noteText, id: .note
            )
        }
        .onChange(of: isEditable) { _, isEditable in
            if !isEditable { focusedField = nil }
        }
    }

    /// The same `TextField` is used in both modes so switching between them
    /// doesn't swap views (which flickers). Read-only just stops it taking
    /// touches, and hands the row a Copy and Translate context menu instead.
    private func lockedWhenReadOnly(_ field: some View, text: String, id: Field) -> some View {
        field
            .allowsHitTesting(isEditable)
            .contentShape(Rectangle())
            // Only while read-only: a context menu with no items, which is what `contextMenu(menuItems:)` gives while editing,
            // still swallows a long press on an unfocused field, so the field never took focus or showed the system edit menu
            // (Paste, Select). The optional form is what lets it go away without swapping the field for another view.
            .contextMenu(isEditable || text.isEmpty ? nil : ContextMenu {
                Button(AppStrings.copyTitle, systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = text
                }
                Button(AppStrings.translateTitle, systemImage: "translate") {
                    translatingField = id
                }
            })
            .translationPresentation(
                isPresented: Binding(get: { translatingField == id }, set: { if !$0 { translatingField = nil } }),
                text: text
            )
    }

    private enum Field {
        case front
        case back
        case note
    }
}
