//
//  DeckWizardView.swift
//  Lexi
//

import SwiftData
import SwiftUI

/// Makes a deck, one question a page (CLAUDE.md §9), as the whole screen or as
/// the New Deck sheet. At first launch it opens on a welcome page.
struct DeckWizardView: View {
    var showsWelcome = false
    /// Offers a deck file instead, on the first question, where there are no
    /// decks yet.
    var onImport: (() -> Void)?
    /// Set once the user is past the first page.
    var hasStarted: Binding<Bool> = .constant(false)
    var onFinish: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented
    @State private var path: [DeckDraft.Step] = []
    @State private var draft = DeckDraft()
    @State private var voiceSamples = VoiceSamplePlayer()

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if showsWelcome {
                    WelcomePage { path = [.kind] }
                } else {
                    page(.kind)
                        .toolbar {
                            if isPresented {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button(AppStrings.cancelTitle) { dismiss() }
                                }
                            }
                        }
                }
            }
            .navigationDestination(for: DeckDraft.Step.self) { page($0) }
        }
        .onChange(of: path) {
            if !path.isEmpty { hasStarted.wrappedValue = true }
        }
    }

    private func page(_ step: DeckDraft.Step) -> some View {
        DeckWizardPage(
            step: step, isFirstDeck: showsWelcome, onImport: onImport, draft: $draft, player: voiceSamples
        ) {
            if let next = draft.step(after: step) {
                path.append(next)
            } else {
                create()
            }
        }
    }

    private func create() {
        guard (try? LexiDataService.createDeck(
            name: draft.name,
            emoji: draft.emoji,
            voiceLanguageCode: draft.voiceLanguageCode,
            voiceID: draft.voiceID,
            in: modelContext
        )) != nil else { return }
        onFinish()
        // Only the sheet is dismissed: on iPad, dismissing the root closes the window.
        if isPresented { dismiss() }
    }
}

/// A view of its own, holding the draft by binding, so a pushed page follows it.
private struct DeckWizardPage: View {
    let step: DeckDraft.Step
    let isFirstDeck: Bool
    let onImport: (() -> Void)?
    @Binding var draft: DeckDraft
    let player: VoiceSamplePlayer
    let onNext: () -> Void

    /// What the language search field holds.
    @State private var query = ""

    var body: some View {
        content
            // Each page heads itself, close under the bar, which holds only its
            // buttons. The hidden title names the page in the Back button's
            // menu (a long press), which would otherwise be blank.
            .navigationTitle(name)
            .toolbar(removing: .title)
            .navigationBarTitleDisplayMode(.inline)
            .contentMargins(.top, 8, for: .scrollContent)
            .onDisappear { player.stop() }
    }

    private var name: LocalizedStringKey {
        switch step {
        case .kind: AppStrings.wizardKindSubtitle
        case .language: AppStrings.wizardKindLanguage
        case .name: AppStrings.deckNameAndIconSectionTitle
        case .features: AppStrings.wizardFeaturesTitle
        }
    }

    /// The languages the search matches, by their name here or in their own words.
    private var shownLanguages: [String] {
        let query = query.trimmingCharacters(in: .whitespaces)
        return VoicePack.languages.filter { code in
            query.isEmpty
                || VoicePack.languageName(for: code).localizedStandardContains(query)
                || Locale(identifier: code).localizedString(forLanguageCode: code)?.localizedStandardContains(query) == true
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .kind:
            ScrollView {
                VStack(spacing: 32) {
                    WizardHeading(
                        title: isFirstDeck ? AppStrings.wizardKindFirstTitle : AppStrings.wizardKindTitle,
                        subtitle: Text(AppStrings.wizardKindSubtitle)
                    )
                    HStack(spacing: 16) {
                        kindButton(AppStrings.wizardKindLanguage, systemImage: "bubble.left.and.bubble.right.fill", learnsLanguage: true)
                        kindButton(AppStrings.wizardKindOther, systemImage: "books.vertical.fill", learnsLanguage: false)
                    }
                    // Both as tall as the one whose label needs the most lines.
                    .fixedSize(horizontal: false, vertical: true)
                    // At full size the pair is a little too big.
                    .scaleEffect(0.9)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaBar(edge: .bottom) {
                if let onImport {
                    VStack(spacing: 16) {
                        DeckImportBanners()
                        Button(AppStrings.wizardImport, action: onImport)
                            .padding(.vertical, 8)
                    }
                    .padding(.horizontal)
                }
            }
        case .language:
            List {
                heading(AppStrings.wizardLanguageTitle, subtitle: Text(AppStrings.wizardLanguageSubtitle))
                Section {
                    ForEach(shownLanguages, id: \.self) { code in
                        choice(
                            Text(VoicePack.languageName(for: code)),
                            emoji: DeckDraft.flag(forLanguage: code, deviceRegion: Locale.current.region)
                        ) {
                            draft.chooseLanguage(code)
                        }
                    }
                    // Ends the full list, and is what a search that finds nothing offers.
                    if query.isEmpty || shownLanguages.isEmpty {
                        choice(Text(AppStrings.wizardOtherLanguage), emoji: nil) {
                            draft.chooseLanguage(nil)
                        }
                    }
                }
            }
            .searchable(text: $query)
            // By default searching hides the bar, which moves the heading up.
            .searchPresentationToolbarBehavior(.avoidHidingContent)
        case .name:
            Form {
                heading(AppStrings.wizardNameTitle)
                Section {
                    DeckNameAndIconField(name: $draft.name, emoji: $draft.emoji)
                } footer: {
                    if draft.learnsLanguage == true && draft.languageCode == nil {
                        Text(AppStrings.wizardOtherLanguageNote)
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .dismissesKeyboardOnBackgroundTap()
            .toolbar { nextButton }
        case .features:
            Form {
                heading(
                    AppStrings.wizardFeaturesTitle,
                    // Only languages differ in what they offer.
                    subtitle: Text(draft.learnsLanguage == true
                        ? AppStrings.wizardLanguageFeaturesSubtitle
                        : AppStrings.wizardFeaturesSubtitle)
                )
                Section {
                    Toggle(AppStrings.wizardAudioTitle, isOn: $draft.generatesAudio)
                        .tint(.accentColor)
                } footer: {
                    Text(AppStrings.wizardAudioFooter)
                }
                if draft.generatesAudio {
                    DeckVoiceSection(
                        languageCode: $draft.languageCode, voiceID: $draft.voiceID, player: player,
                        // Something else's language is only a guess.
                        showsLanguagePicker: draft.learnsLanguage == false,
                        // A voice is fetched once its deck exists.
                        pendingLabel: AppStrings.deckVoiceStateAfterCreation
                    )
                }
            }
            .onChange(of: draft.generatesAudio) { player.stop() }
            .toolbar { nextButton }
        }
    }

    /// A page's heading, as a row of its list or form.
    private func heading(_ title: LocalizedStringKey, subtitle: Text? = nil) -> some View {
        Section {
            WizardHeading(title: title, subtitle: subtitle)
                .listRowBackground(Color.clear)
                // The first page's padding, so headings sit at one height.
                .listRowInsets(EdgeInsets(top: 16, leading: 0, bottom: 0, trailing: 0))
        }
    }

    /// One of the two big answers to the first question.
    private func kindButton(_ title: LocalizedStringKey, systemImage: String, learnsLanguage: Bool) -> some View {
        Button {
            draft.chooseKind(learnsLanguage: learnsLanguage)
            onNext()
        } label: {
            VStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(height: 64)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .frame(maxWidth: .infinity, minHeight: 180, maxHeight: .infinity)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 28))
            .contentShape(.rect(cornerRadius: 28))
        }
        .buttonStyle(.plain)
    }

    /// Next, or Create on the last page, which needs the deck's name.
    private var nextButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(draft.step(after: step) == nil ? AppStrings.wizardCreate : AppStrings.nextTitle, action: onNext)
                .disabled(step == .name && draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    /// A row that answers a question and moves on. Without a flag it shows an
    /// ellipsis, which sets "Other" apart from the languages at a glance.
    private func choice(_ title: Text, emoji: String?, choose: @escaping () -> Void) -> some View {
        Button {
            choose()
            onNext()
        } label: {
            HStack(spacing: 12) {
                Group {
                    if let emoji {
                        Text(emoji)
                    } else {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.title2)
                .frame(width: 32)
                .accessibilityHidden(true)
                title
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
    }
}

private struct WizardHeading: View {
    let title: LocalizedStringKey
    var subtitle: Text?

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            subtitle?.foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

private struct WelcomePage: View {
    let onStart: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                WizardHeading(title: AppStrings.welcomeTitle)
                    .padding(.vertical, 16)
                feature("rectangle.stack.fill.badge.plus", AppStrings.welcomeCaptureTitle, AppStrings.welcomeCaptureDetail)
                feature("books.vertical.fill", AppStrings.welcomeSubjectTitle, AppStrings.welcomeSubjectDetail)
                feature("calendar", AppStrings.welcomePracticeTitle, AppStrings.welcomePracticeDetail)
                feature("lock.fill", AppStrings.welcomePrivateTitle, AppStrings.welcomePrivateDetail)
            }
            .padding(32)
        }
        // A system bar: text scrolls on under the button, blurred there, rather
        // than being cut off short of it.
        // Named for the next page's Back menu; it has no buttons, so no bar.
        .navigationTitle(AppStrings.welcomeTitle)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .safeAreaBar(edge: .bottom) {
            Button(action: onStart) {
                Text(AppStrings.welcomeStart)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding(.horizontal, 32)
            .padding(.vertical, 8)
        }
    }

    private func feature(_ systemImage: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.title)
                .foregroundStyle(.tint)
                .frame(width: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    DeckWizardView(showsWelcome: true, onImport: {})
        .environment(DeckImports())
        .modelContainer(LexiModelContainer.preview)
}
