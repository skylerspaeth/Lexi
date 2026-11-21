//
//  GenerateAudioSheet.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/15/26.
//

import AVFoundation
import SwiftUI

/// One of a card's text fields, offered as something to say.
struct SpeechTextOption: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let text: String

    /// Whether there is anything in the field to say.
    var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

extension Array where Element == SpeechTextOption {
    /// The card form's three fields, labelled as the form labels them.
    static func cardFields(front: String, back: String, note: String) -> [SpeechTextOption] {
        [
            SpeechTextOption(id: "front", title: AppStrings.frontTextTitle, text: front),
            SpeechTextOption(id: "back", title: AppStrings.meaningFieldTitle, text: back),
            SpeechTextOption(id: "note", title: AppStrings.contextFieldPrompt, text: note),
        ]
    }
}

/// Generates a pronunciation clip for a card from its text with the deck's
/// neural voice, then hands the result to the same trim step a recording
/// gets. The clip is attached just like a recorded or imported one; the only
/// difference is that it is marked as generated.
struct GenerateAudioSheet: View {
    let options: [SpeechTextOption]
    /// The deck's voice.
    let voice: VoicePack
    /// Receives the finished clip. The sheet closes itself afterwards.
    var onSave: (CardAudioDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    /// Its own editor, separate from the card form's: the form behind the
    /// sheet stays as it was while a take is being adjusted here.
    @State private var editor = CardAudioEditor()
    /// The voice is downloaded by the app because this deck uses it, not by
    /// this sheet; the sheet only reports how that is going.
    private let packStore = VoicePackStore.shared
    @State private var text: String
    /// The field the text came from; nil is custom text.
    @State private var selectedOptionID: String?
    @State private var settings = SherpaEngine.Settings()
    @State private var isGenerating = false
    @State private var didFailToSynthesize = false

    private static let defaultSettings = SherpaEngine.Settings()
    static let speedRange = 0.5...1.5

    init(options: [SpeechTextOption], voice: VoicePack, speed: Double = 1, onSave: @escaping (CardAudioDraft) -> Void) {
        self.options = options
        self.voice = voice
        self.onSave = onSave
        _settings = State(initialValue: SherpaEngine.Settings(speed: Float(speed)))

        // The word or phrase itself (the card's front) is what to say unless
        // it hasn't been written yet.
        let front = options.first { $0.id == "front" && $0.hasText }
        _selectedOptionID = State(initialValue: front?.id)
        _text = State(initialValue: front?.text ?? "")
    }

    /// Fields with nothing in them have nothing to say.
    private var availableOptions: [SpeechTextOption] {
        options.filter(\.hasText)
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isBusy: Bool {
        isGenerating || editor.isProcessing
    }

    var body: some View {
        NavigationStack {
            Form {
                textSection
                tuningSection
                generateSection

                if editor.stage == .trimming {
                    Section(AppStrings.generateResultTitle) {
                        AudioTrimRows(editor: editor)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnBackgroundTap()
            .navigationTitle(AppStrings.generateAudioTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(AppStrings.cancelTitle, systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
            .alert(
                AppStrings.voiceEditorErrorTitle,
                isPresented: Binding(get: { editor.alert != nil }, set: { if !$0 { editor.alert = nil } })
            ) {
                Button(AppStrings.okTitle, role: .cancel) {}
            } message: {
                Text(AppStrings.voiceEditorErrorMessage)
            }
            .onAppear {
                editor.commit = { audio in
                    onSave(audio)
                    dismiss()
                }
            }
            .onDisappear { editor.tearDown() }
        }
        .presentationDragIndicator(.visible)
    }

    // MARK: - Sections

    private var textSection: some View {
        Section(AppStrings.generateTextToSayTitle) {
            // Always openable; a field with nothing in it is greyed out, so
            // it is clear that a choice exists and why it can't be made.
            Picker(AppStrings.generateSourceTitle, selection: $selectedOptionID) {
                Text(AppStrings.generateSourceCustomTitle).tag(String?.none)
                ForEach(options) { option in
                    Text(option.title)
                        .tag(Optional(option.id))
                        .disabled(!option.hasText)
                }
            }
            .onChange(of: selectedOptionID) { _, id in
                // Picking a field copies its text in; going back to
                // custom text leaves what's there to be edited.
                if let option = availableOptions.first(where: { $0.id == id }) { text = option.text }
            }

            TextField(
                availableOptions.isEmpty ? AppStrings.generateTextPromptNoSources : AppStrings.generateTextPrompt,
                text: $text,
                axis: .vertical
            )
            .lineLimit(3...8)
        }
    }

    private var tuningSection: some View {
        Section {
            slider(
                AppStrings.generateSpeedTitle,
                value: Binding(get: { Double(settings.speed) }, set: { settings.speed = Float($0) }),
                in: Self.speedRange,
                defaultValue: Double(Self.defaultSettings.speed),
                display: { $0.formatted(.number.precision(.fractionLength(2))) + "×" }
            )
            slider(
                AppStrings.generatePauseTitle,
                value: $settings.pause,
                in: 0...2,
                defaultValue: Self.defaultSettings.pause,
                display: {
                    Measurement(value: $0, unit: UnitDuration.seconds)
                        .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(2))))
                }
            )
        } footer: {
            Text(AppStrings.generatePauseFooter)
        }
    }

    private func slider(
        _ title: LocalizedStringKey,
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        defaultValue: Double,
        display: (Double) -> String
    ) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text(display(value.wrappedValue))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            DefaultMarkedSlider(value: value, range: range, defaultValue: defaultValue)
        }
    }

    private var generateSection: some View {
        Section {
            Button(action: generate) {
                HStack {
                    Label(
                        editor.stage == .trimming ? AppStrings.generateAgainTitle : AppStrings.generateActionTitle,
                        systemImage: "sparkles"
                    )
                    Spacer()
                    if isGenerating { ProgressView() }
                }
            }
            .disabled(trimmedText.isEmpty || isBusy || packStore.state(of: voice) != .installed)

            switch packStore.state(of: voice) {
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
                    packStore.retry(voice)
                }
            case .notInstalled:
                Button(AppStrings.generateVoiceRetryTitle, systemImage: "arrow.down.circle") {
                    packStore.retry(voice)
                }
            case .installed:
                EmptyView()
            }

            if didFailToSynthesize {
                Text(AppStrings.generateSynthesisError).foregroundStyle(.red)
            }
        } footer: {
            if packStore.state(of: voice) != .installed {
                Text(AppStrings.generateVoiceDownloadFooter(
                    size: voice.downloadBytes.formatted(.byteCount(style: .file))
                ))
            }
        }
    }

    // MARK: - Actions

    private func generate() {
        let pack = voice
        let text = trimmedText
        let settings = settings
        guard !text.isEmpty else { return }

        guard let directory = packStore.directory(of: pack) else { return }

        didFailToSynthesize = false
        isGenerating = true
        editor.playback.stop()

        Task {
            defer { isGenerating = false }

            do {
                let speech = try await SherpaEngine.shared.synthesize(text, using: directory, voice: pack, settings: settings)
                guard !speech.samples.isEmpty else {
                    didFailToSynthesize = true
                    return
                }

                let url = AudioRecorderService.stagingDirectory
                    .appendingPathComponent(UUID().uuidString)
                    .appendingPathExtension("wav")
                try WAVEncoder.data(from: speech.samples, sampleRate: speech.sampleRate).write(to: url)

                editor.beginGenerated(url: url, duration: Double(speech.samples.count) / Double(speech.sampleRate))
            } catch {
                didFailToSynthesize = true
            }
        }
    }
}

#Preview {
    GenerateAudioSheet(
        options: [
            SpeechTextOption(id: "front", title: "Word or phrase", text: "привет"),
            SpeechTextOption(id: "back", title: "Meaning", text: "hello"),
        ],
        voice: VoicePack.catalog[0],
        onSave: { _ in }
    )
}
