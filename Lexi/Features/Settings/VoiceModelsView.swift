//
//  VoiceModelsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/22/26.
//

import SwiftData
import SwiftUI

/// The voice models on this device and the decks that cause each to be there.
/// Models can't be deleted from here: they are installed because a deck
/// references them, so removing one means unsetting it in those decks.
struct VoiceModelsView: View {
    @Query(sort: \Deck.name) private var decks: [Deck]
    private let packStore = VoicePackStore.shared
    @State private var diskBytes: [String: Int64] = [:]

    var body: some View {
        Form {
            if packStore.presentPacks.isEmpty {
                Section {
                    Text(AppStrings.voiceModelsEmptyTitle)
                        .foregroundStyle(.secondary)
                } footer: {
                    Text(AppStrings.voiceModelsFooter)
                }
            } else {
                ForEach(packStore.presentPacks) { pack in
                    section(for: pack, isLast: pack.id == packStore.presentPacks.last?.id)
                }
            }
        }
        .navigationTitle(AppStrings.voiceModelsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: sizeTaskID) {
            await loadSizes()
        }
    }

    private func section(for pack: VoicePack, isLast: Bool) -> some View {
        let usingDecks = VoicePackStore.decks(using: pack, in: decks)

        return Section {
            status(of: pack)
            LabeledContent(AppStrings.voiceModelsLicenseTitle, value: pack.sourceAndLicense)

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
            if pack.isSharedModel {
                // One model for many voices and languages: named for itself.
                Text(verbatim: pack.modelName)
            } else {
                Text(AppStrings.voiceModelName(language: pack.languageName, speaker: pack.speakerName))
            }
        } footer: {
            if isLast { Text(AppStrings.voiceModelsFooter) }
        }
    }

    @ViewBuilder
    private func status(of pack: VoicePack) -> some View {
        switch packStore.state(of: pack) {
        case .installed:
            if let bytes = diskBytes[pack.id] {
                LabeledContent(AppStrings.voiceModelsSizeTitle, value: bytes.formatted(.byteCount(style: .file)))
            }
        case .downloading(let fraction):
            HStack {
                ProgressView(value: fraction)
                Text(fraction, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        case .installing:
            Label(AppStrings.generateUnpackingTitle, systemImage: "shippingbox")
                .foregroundStyle(.secondary)
        case .failed:
            Text(AppStrings.generateDownloadError).foregroundStyle(.red)
            Button(AppStrings.generateVoiceRetryTitle, systemImage: "arrow.clockwise") {
                packStore.retry(pack)
            }
        case .notInstalled:
            EmptyView()
        }
    }

    /// Changes whenever a model appears, disappears or finishes installing,
    /// which is when its size needs measuring again.
    private var sizeTaskID: [String] {
        packStore.presentPacks.map { "\($0.id)-\(packStore.state(of: $0) == .installed)" }
    }

    private func loadSizes() async {
        var sizes: [String: Int64] = [:]
        for pack in packStore.presentPacks {
            guard let directory = packStore.directory(of: pack) else { continue }
            sizes[pack.id] = await Task.detached { VoicePackStore.diskBytes(at: directory) }.value
        }
        diskBytes = sizes
    }
}

#Preview {
    NavigationStack {
        VoiceModelsView()
    }
    .modelContainer(LexiModelContainer.preview)
}
