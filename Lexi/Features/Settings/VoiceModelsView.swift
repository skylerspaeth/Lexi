//
//  VoiceModelsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/22/26.
//

import SwiftData
import SwiftUI

/// The voice models on this device. Each opens a page with its details and
/// the decks that cause it to be there. Models can't be deleted from here: they
/// are installed because a deck references them, so removing one means
/// unsetting it in those decks.
struct VoiceModelsView: View {
    private let packStore = VoicePackStore.shared

    var body: some View {
        Form {
            Section {
                if packStore.presentPacks.isEmpty {
                    Text(AppStrings.voiceModelsEmptyTitle)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(packStore.presentPacks) { pack in
                        NavigationLink {
                            VoiceModelDetailView(pack: pack)
                        } label: {
                            LabeledContent {
                                // A Piper model is one voice, so name its language
                                // to tell it from the others; the rest cover many.
                                if case .piper = pack.family {
                                    Text(pack.languageName)
                                } else {
                                    Text(AppStrings.voiceModelsMultiLanguageTitle)
                                }
                            } label: {
                                Text(verbatim: pack.modelName)
                            }
                        }
                    }
                }
            } footer: {
                Text(AppStrings.voiceModelsFooter)
            }
        }
        .navigationTitle(AppStrings.voiceModelsTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One installed voice model: its state, size and license, and the decks using it.
private struct VoiceModelDetailView: View {
    @State private var pack: VoicePack
    @Query(sort: \Deck.name) private var decks: [Deck]
    private let packStore = VoicePackStore.shared
    @State private var diskBytes: Int64?
    @State private var isVisible = false
    @Environment(\.dismiss) private var dismiss

    init(pack: VoicePack) {
        _pack = State(initialValue: pack)
    }

    /// Once no deck uses the model it is removed. A Piper model is one voice,
    /// so a deck that switched to another Piper voice has moved to that model:
    /// follow it, and leave only if no model of the kind is left.
    private func followIfRemoved() {
        let present = packStore.presentPacks
        guard !present.contains(pack) else { return }
        if let successor = present.first(where: { $0.modelName == pack.modelName }) {
            pack = successor
        } else {
            dismiss()
        }
    }

    var body: some View {
        Form {
            Section {
                status
                LabeledContent(AppStrings.voiceModelsLicenseTitle, value: pack.license)
            }

            Section {
                let usingDecks = VoicePackStore.decks(using: pack, in: decks)
                if usingDecks.isEmpty {
                    Text(AppStrings.voiceModelsUnusedTitle)
                        .foregroundStyle(.secondary)
                } else {
                    // To the deck's settings, where its voice can be unset.
                    ForEach(usingDecks) { deck in
                        NavigationLink {
                            DeckCardsView(deck: deck)
                        } label: {
                            Label {
                                Text(deck.name)
                            } icon: {
                                Text(deck.emoji)
                            }
                        }
                    }
                }
            } header: {
                Text(AppStrings.voiceModelsUsedByTitle)
            }
        }
        .navigationTitle(Text(verbatim: pack.modelName))
        .navigationBarTitleDisplayMode(.inline)
        // A deck can switch away from this model from a page pushed on top of
        // this one. Act only while visible, so that page isn't popped too.
        .onAppear {
            isVisible = true
            followIfRemoved()
        }
        .onDisappear { isVisible = false }
        .onChange(of: packStore.presentPacks) {
            if isVisible { followIfRemoved() }
        }
        .task(id: "\(pack.id)\(packStore.state(of: pack) == .installed)") {
            guard let directory = packStore.directory(of: pack) else { return }
            diskBytes = await Task.detached { VoicePackStore.diskBytes(at: directory) }.value
        }
    }

    /// A status row's separator would otherwise start at its first text (the
    /// percentage, after the progress bar); pin it to the row's leading edge.
    private func fullWidthSeparator<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    @ViewBuilder
    private var status: some View {
        switch packStore.state(of: pack) {
        case .installed:
            if let bytes = diskBytes {
                LabeledContent(AppStrings.voiceModelsSizeTitle, value: bytes.formatted(.byteCount(style: .file)))
            }
        case .downloading(let fraction):
            fullWidthSeparator {
                HStack {
                    ProgressView(value: fraction)
                    Text(fraction, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        case .installing:
            fullWidthSeparator {
                HStack {
                    Text(AppStrings.generateUnpackingTitle)
                        .foregroundStyle(.secondary)
                    Spacer()
                    ProgressView()
                }
            }
        case .failed:
            Text(AppStrings.generateDownloadError).foregroundStyle(.red)
            Button(AppStrings.generateVoiceRetryTitle, systemImage: "arrow.clockwise") {
                packStore.retry(pack)
            }
        case .notInstalled:
            EmptyView()
        }
    }
}

#Preview {
    NavigationStack {
        VoiceModelsView()
    }
    .modelContainer(LexiModelContainer.preview)
}
