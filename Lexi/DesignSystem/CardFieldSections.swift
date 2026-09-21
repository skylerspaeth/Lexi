import SwiftUI
import UIKit

/// The front / translation / context fields of a card, shared by the Add Word
/// sheet and the Card Info page so both look and behave identically. Meant to
/// be placed directly inside a `Form` or `List`.
///
/// When `isEditable` is false the fields stop taking input, and pressing and
/// holding one lifts its row and offers the system Copy menu.
struct CardFieldSections: View {
    @Binding var frontText: String
    @Binding var backText: String
    @Binding var noteText: String
    var isEditable = true
    var focusesFrontOnAppear = false
    /// Called when the user submits the last field from the keyboard.
    var onCommit: () -> Void = {}

    @FocusState private var focusedField: Field?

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
                text: frontText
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
                text: backText
            )

            lockedWhenReadOnly(
                TextField(AppStrings.contextFieldPrompt, text: $noteText, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focusedField, equals: .note)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .onSubmit(onCommit),
                text: noteText
            )
        }
        .onChange(of: isEditable) { _, isEditable in
            if !isEditable { focusedField = nil }
        }
    }

    /// The same `TextField` is used in both modes so switching between them
    /// doesn't swap views (which flickers). Read-only just stops it taking
    /// touches, and hands the row a Copy context menu instead.
    private func lockedWhenReadOnly(_ field: some View, text: String) -> some View {
        field
            .allowsHitTesting(isEditable)
            .contentShape(Rectangle())
            .contextMenu {
                if !isEditable && !text.isEmpty {
                    Button(AppStrings.copyTitle, systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = text
                    }
                }
            }
    }

    private enum Field {
        case front
        case back
        case note
    }
}
