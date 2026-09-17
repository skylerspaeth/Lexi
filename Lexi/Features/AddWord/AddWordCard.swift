import SwiftData
import SwiftUI

/// Inline form shown on the Home screen in place of the stat grid while
/// the user is adding a word. Kept intentionally minimal — the active
/// deck is already shown elsewhere on Home, so this only asks for what's
/// needed to capture a card as fast as possible.
///
/// Deliberately avoids `.glassEffect` here: its live backdrop sampling
/// doesn't play well with a container that resizes on every keystroke and
/// focus change (vertical `TextField`s, keyboard show/hide), which showed
/// up as background flicker and spurious "Invalid UIScreen coordinate
/// space conversion" console warnings during testing.
struct AddWordCard: View {
    var deck: Deck?
    var onClose: () -> Void

    @Environment(\.modelContext) private var modelContext
    @FocusState private var focusedField: Field?
    @State private var frontText = ""
    @State private var backText = ""
    @State private var noteText = ""
    @State private var didSave = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section(title: AppStrings.addWordFrontSectionTitle) {
                        fieldLabel(AppStrings.frontTextTitle, isRequired: true)

                        TextField(AppStrings.frontTextPrompt, text: $frontText, axis: .vertical)
                            .font(.title3.weight(.semibold))
                            .lineLimit(1...3)
                            .focused($focusedField, equals: .front)
                            .textInputAutocapitalization(.never)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .back }
                    }

                    section(title: AppStrings.addWordBackSectionTitle) {
                        fieldLabel(AppStrings.meaningFieldTitle, isRequired: false)

                        TextField(AppStrings.backTextPrompt, text: $backText, axis: .vertical)
                            .font(.body)
                            .lineLimit(1...4)
                            .focused($focusedField, equals: .back)
                            .textInputAutocapitalization(.sentences)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .note }

                        Divider()

                        fieldLabel(AppStrings.contextFieldTitle, isRequired: false)

                        TextField(AppStrings.contextFieldPrompt, text: $noteText, axis: .vertical)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1...4)
                            .focused($focusedField, equals: .note)
                            .textInputAutocapitalization(.sentences)
                            .submitLabel(.done)
                            .onSubmit(save)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)

            footer
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(.rect(cornerRadius: 24, style: .continuous))
        .task {
            focusedField = .front
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill")
                .font(.title2.weight(.semibold))
                .frame(width: 36, height: 36)
                .background(Color.green.opacity(0.16), in: Circle())
                .foregroundStyle(.green)

            Text(AppStrings.addWordTitle)
                .font(.title3.weight(.semibold))

            Spacer(minLength: 12)

            Button {
                onClose()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppStrings.cancelTitle)
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button(action: save) {
                Label(AppStrings.saveTitle, systemImage: "checkmark.circle.fill")
                    .font(.headline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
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
    }

    private func section<Content: View>(
        title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(14)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func fieldLabel(_ title: LocalizedStringKey, isRequired: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            if isRequired {
                Text(AppStrings.requiredFieldLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var canSave: Bool {
        deck != nil && !frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        guard let deck else { return }

        do {
            try LexiDataService.createCard(front: frontText, back: backText, note: noteText, deck: deck, in: modelContext)
            frontText = ""
            backText = ""
            noteText = ""
            didSave = true
            focusedField = .front
        } catch {
            didSave = false
        }
    }

    private enum Field {
        case front
        case back
        case note
    }
}

#Preview {
    AddWordCard(deck: nil, onClose: {})
        .padding()
        .modelContainer(LexiModelContainer.preview)
}
