//
//  DeckVoiceSection.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/16/26.
//

import SwiftUI

/// The optional "voice for generated audio" setting of a deck, shared by the
/// new-deck sheet and the deck's settings page. It is clearly labelled as
/// being for generating audio, and as optional. After a language is chosen,
/// its voices are listed. Every voice has a play button for a sample that
/// ships with the app, so voices can be compared without downloading any.
/// Choosing one downloads it, and the row shows how that is going.
///
/// The owner holds the `VoiceSamplePlayer` and calls its `finish()` when the
/// form goes away, since a row scrolling out of view must not end the hold on
/// the chosen voice.
struct DeckVoiceSection: View {
    /// A base language code like "ru", or nil for none.
    @Binding var languageCode: String?
    /// The chosen voice's ID, or nil for the language's default.
    @Binding var voiceID: String?
    /// The speed generated audio starts at. Nil hides the slider (the
    /// new-deck sheet doesn't offer it).
    var speed: Binding<Double>?
    let player: VoiceSamplePlayer

    private let store = VoicePackStore.shared
    /// The voice that was chosen before the current one, within this language.
    /// Only its row can say "Deleted": voices that share its model (Supertonic's
    /// speakers, say) were not deleted by the user, even if the model went.
    @State private var previousVoiceID: String?

    var body: some View {
        Section {
            Picker(AppStrings.deckVoiceLanguageTitle, selection: Binding(
                get: { languageCode },
                set: { newValue in
                    player.stop()
                    previousVoiceID = nil
                    languageCode = newValue
                    voiceID = nil
                    // The language's default voice starts downloading at once
                    // (until the user picks another). A model that is already held stays, since
                    // the new language's voices may share it (all of
                    // Supertonic's do) and dropping it would delete it and
                    // download it again.
                    if let pack = newValue.flatMap(VoicePack.defaultPack(forLanguage:)) {
                        store.hold(pack)
                    } else if newValue == nil {
                        store.hold(nil)
                    }
                }
            )) {
                Text(AppStrings.deckVoiceNoneTitle).tag(String?.none)
                ForEach(VoicePack.languages, id: \.self) { language in
                    Text(VoicePack.languageName(for: language)).tag(String?.some(language))
                }
            }

            if let languageCode {
                let selected = VoicePack.resolve(languageCode: languageCode, voiceID: voiceID)
                ForEach(VoicePack.voices(forLanguage: languageCode)) { pack in
                    row(for: pack, isSelected: pack.id == selected?.id)
                }
            }
        } header: {
            Text(AppStrings.deckVoiceSectionTitle)
        } footer: {
            Text(AppStrings.deckVoiceFooter)
        }

        if languageCode != nil, let speed {
            Section {
                VStack(alignment: .leading) {
                    HStack {
                        Text(AppStrings.deckVoiceSpeedTitle)
                        Spacer()
                        Text(speed.wrappedValue.formatted(.number.precision(.fractionLength(2))) + "×")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    DefaultMarkedSlider(
                        value: speed,
                        range: GenerateAudioSheet.speedRange,
                        defaultValue: Double(SherpaEngine.Settings().speed)
                    )
                }
            } footer: {
                Text(AppStrings.deckVoiceSpeedFooter)
            }
        }
    }

    private func row(for pack: VoicePack, isSelected: Bool) -> some View {
        HStack {
            Button {
                if !isSelected {
                    previousVoiceID = VoicePack.resolve(languageCode: languageCode, voiceID: voiceID)?.id
                }
                voiceID = pack.id
                store.hold(pack)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(AppStrings.voiceName(speaker: pack.speakerName, gender: pack.gender))
                        detailLine(of: pack, isSelected: isSelected)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    // A button centres wrapped text; the second line should
                    // start where the first does.
                    .multilineTextAlignment(.leading)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(.tint)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.primary)

            Button {
                player.toggle(pack)
            } label: {
                Image(systemName: player.status(of: pack) == .playing ? "stop.circle" : "play.circle")
            }
            .buttonStyle(.borderless)
            .font(.title2)
            .accessibilityLabel(
                player.status(of: pack) == .playing ? AppStrings.deckVoiceStopSampleTitle : AppStrings.deckVoicePlaySampleTitle
            )
        }
    }

    /// Region (when the language has voices from several) and the size of the
    /// download. The license is shown in Settings → Voice Models.
    private func details(of pack: VoicePack) -> String {
        [pack.detail, pack.downloadBytes.formatted(.byteCount(style: .file))]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    /// The details, followed on the same line by what is happening to the
    /// voice's model: an icon and a label, or a progress bar while it
    /// downloads. This is the model's state, so a voice whose model is on the
    /// device for another deck says "Downloaded" too.
    @ViewBuilder
    private func detailLine(of pack: VoicePack, isSelected: Bool) -> some View {
        let details = details(of: pack)

        switch store.state(of: pack) {
        case .installed:
            line(details, "arrow.down.circle.fill", AppStrings.deckVoiceStateDownloaded)
        case .downloading(let fraction):
            HStack(spacing: 4) {
                Text("\(details) ·")
                // Takes whatever width the text and percentage leave.
                ProgressView(value: fraction)
                    .frame(maxWidth: .infinity)
                Text(fraction, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
            }
        case .installing:
            line(details, "shippingbox", AppStrings.generateUnpackingTitle)
        case .failed:
            HStack(spacing: 4) {
                line(details, "exclamationmark.circle", AppStrings.deckVoiceStateFailed, tint: .red)
                Button(AppStrings.deckVoiceStateRetry) {
                    store.retry(pack)
                }
                .buttonStyle(.borderless)
            }
        case .notInstalled:
            if isSelected {
                line(details, "clock", AppStrings.deckVoiceStateWaiting)
            } else if pack.id == previousVoiceID && store.recentlyDeletedIDs.contains(pack.modelID) {
                // The voice that was just switched away from and cleared off
                // the device says so for a moment.
                line(details, "trash", AppStrings.deckVoiceStateDeleted)
            } else {
                Text(details)
            }
        }
    }

    /// The details, " · ", an icon, a space, and a label: the form every
    /// state takes after the details.
    private func line(
        _ details: String,
        _ systemImage: String,
        _ label: LocalizedStringKey,
        tint: Color? = nil
    ) -> Text {
        let status = Text("\(Image(systemName: systemImage)) \(Text(label))")
        return Text("\(details) · \(tint.map { status.foregroundStyle($0) } ?? status)")
    }
}
