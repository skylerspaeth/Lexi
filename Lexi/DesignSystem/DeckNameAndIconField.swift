//
//  DeckNameAndIconField.swift
//  Lexi
//

import SwiftUI

/// The paired emoji + name "pill" editor used to set a deck's icon and name.
struct DeckNameAndIconField: View {
    @Binding var name: String
    @Binding var emoji: String
    var onNameChange: ((String) -> Void)?
    var onEmojiChange: ((String) -> Void)?
    /// Called when the user is done with the name: they pressed return or
    /// moved out of the field.
    var onNameCommit: ((String) -> Void)?

    @State private var isEmojiFieldFocused = false
    @FocusState private var isNameFieldFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            EmojiTextField(text: $emoji, font: .systemFont(ofSize: 32), isFocused: $isEmojiFieldFocused)
                .frame(width: 56, height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemFill))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .opacity(isEmojiFieldFocused ? 1 : 0)
                )
                .accessibilityLabel(AppStrings.deckEmojiTitle)
                .onChange(of: emoji) { _, newValue in
                    onEmojiChange?(newValue)
                }

            HStack(spacing: 6) {
                TextField(AppStrings.deckNameTitle, text: $name)
                    .focused($isNameFieldFocused)
                    .submitLabel(.done)
                    .onSubmit { onNameCommit?(name) }
                    .onChange(of: name) { _, newValue in
                        onNameChange?(newValue)
                    }
                    .onChange(of: isNameFieldFocused) { _, isFocused in
                        if !isFocused { onNameCommit?(name) }
                    }

                if !name.isEmpty {
                    Button {
                        name = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.tertiarySystemFill))
            )
        }
    }
}
