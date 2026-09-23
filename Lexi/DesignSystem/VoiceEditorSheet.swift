//
//  VoiceEditorSheet.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import AVFoundation
import SwiftUI
import UIKit

/// Record, attach, and trim a card's voice clip. Presented as a nested sheet
/// from `CardMediaSection` in both the Add Word and Edit Card flows.
///
/// Nothing here is persisted — `onSave` hands the caller a `StagedAudioClip`
/// (a temp file), which only becomes a real `CardAsset` when the card itself
/// is saved. Cancelling, or dismissing any other way, discards whatever this
/// sheet was holding.
struct VoiceEditorSheet: View {
    var sourceURL: URL?
    var sourceDuration: TimeInterval?
    var sourceIsOwnFormat = false
    var originalFileName: String?
    /// Called when the user explicitly removes the clip they opened this
    /// sheet to look at. Only meaningful when `sourceURL` was non-nil.
    var onRemove: () -> Void = {}
    var onSave: (StagedAudioClip) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var stage: Stage
    @State private var recorder = AudioRecorderService()
    @State private var playback = AudioPlaybackService()

    @State private var currentURL: URL?
    @State private var currentDuration: TimeInterval = 0
    @State private var currentIsOwnFormat: Bool
    @State private var currentOriginalFileName: String?
    @State private var selection: ClosedRange<TimeInterval> = 0...0
    @State private var waveformBins: [Float] = []

    @State private var isProcessing = false
    @State private var isShowingFileImporter = false
    @State private var didSave = false
    @State private var alert: EditorAlert?
    /// `@State` (not a plain `let`) so this is captured once, the first
    /// time this sheet's identity is created, rather than on every body
    /// re-evaluation of this value-type view.
    @State private var presentedAt = Date()

    private let previewID = UUID()

    private enum Stage: Equatable {
        case empty
        case recording
        case editing
    }

    private enum EditorAlert {
        case permissionDenied
        case unsupportedFormat
        case processingFailed
    }

    init(
        sourceURL: URL?,
        sourceDuration: TimeInterval?,
        sourceIsOwnFormat: Bool = false,
        originalFileName: String? = nil,
        onRemove: @escaping () -> Void = {},
        onSave: @escaping (StagedAudioClip) -> Void
    ) {
        self.sourceURL = sourceURL
        self.sourceDuration = sourceDuration
        self.sourceIsOwnFormat = sourceIsOwnFormat
        self.originalFileName = originalFileName
        self.onRemove = onRemove
        self.onSave = onSave

        // A known duration isn't required to open straight into editing —
        // an imported asset's metadata can be missing it (e.g. an older
        // export); `loadWaveform()` re-derives the real duration from the
        // file itself whenever this starts out unknown.
        if let sourceURL {
            _stage = State(initialValue: .editing)
            _currentURL = State(initialValue: sourceURL)
            let duration = sourceDuration ?? 0
            _currentDuration = State(initialValue: duration)
            _selection = State(initialValue: 0...duration)
        } else {
            _stage = State(initialValue: .empty)
        }
        _currentIsOwnFormat = State(initialValue: sourceIsOwnFormat)
        _currentOriginalFileName = State(initialValue: originalFileName)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .empty:
                    emptyStage
                case .recording:
                    recordingStage
                case .editing:
                    editingStage
                }
            }
            .navigationTitle(AppStrings.voiceEditorTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle, action: cancel)
                }
                if stage == .editing {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(AppStrings.doneTitle, action: save)
                            .disabled(isProcessing || waveformBins.isEmpty)
                    }
                }
            }
        }
        // Always on, not just while actively recording/processing — Cancel
        // and Done are always available, and this also rules out a swipe
        // (or anything that behaves like one) as a factor in the sheet
        // occasionally dismissing itself on a very fast first recording
        // attempt right after it appears (see `startRecording`).
        .interactiveDismissDisabled(true)
        .fileImporter(isPresented: $isShowingFileImporter, allowedContentTypes: [.audio], onCompletion: handlePickedFile)
        .alert(alertTitle, isPresented: isShowingAlert, presenting: alert) { alert in
            switch alert {
            case .permissionDenied:
                Button(AppStrings.voiceEditorOpenSettingsTitle, action: openSettings)
                Button(AppStrings.cancelTitle, role: .cancel) {}
            case .unsupportedFormat, .processingFailed:
                Button(AppStrings.okTitle, role: .cancel) {}
            }
        } message: { alert in
            Text(alertMessage(for: alert))
        }
        .onChange(of: recorder.isRecording) { wasRecording, isRecording in
            if wasRecording, !isRecording {
                handleRecordingStopped()
            }
        }
        .onDisappear {
            playback.stop()
            if recorder.isRecording {
                recorder.stop()
            }
            if !didSave, let currentURL {
                try? FileManager.default.removeItem(at: currentURL)
            }
        }
    }

    // MARK: - Stages

    private var emptyStage: some View {
        VStack(spacing: 28) {
            Spacer()

            Button(action: startRecording) {
                Image(systemName: "mic.circle.fill")
                    .font(.system(size: 84))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppStrings.voiceEditorRecordTitle)

            Text(AppStrings.voiceEditorRecordTitle)
                .font(.headline)
                .foregroundStyle(.secondary)

            Button(AppStrings.audioClipChooseFileTitle) {
                isShowingFileImporter = true
            }
            .buttonStyle(.bordered)

            Spacer()
        }
        .padding()
    }

    private var recordingStage: some View {
        VStack(spacing: 24) {
            Spacer()

            WaveformView(bins: recorder.levels, color: .red)
                .frame(height: 100)
                .padding(.horizontal)

            Text(TimeFormatting.clock(recorder.elapsed))
                .font(.title2.monospacedDigit())

            Button(action: recorder.stop) {
                Image(systemName: "stop.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppStrings.voiceEditorStopTitle)

            Text(AppStrings.voiceEditorMaxLengthFooter(formattedDuration: TimeFormatting.clock(AudioClipLimits.maxDuration)))
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding()
    }

    private var editingStage: some View {
        VStack(spacing: 20) {
            if waveformBins.isEmpty {
                ProgressView()
                    .frame(height: 100)
            } else {
                AudioTrimView(bins: waveformBins, duration: currentDuration, selection: $selection)
                    .frame(height: 100)
                    .padding(.horizontal)

                HStack {
                    Text(TimeFormatting.clock(selection.lowerBound))
                    Spacer()
                    Text(TimeFormatting.clock(selection.upperBound - selection.lowerBound))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(TimeFormatting.clock(selection.upperBound))
                }
                .font(.footnote.monospacedDigit())
                .padding(.horizontal)
            }

            HStack(spacing: 32) {
                Button(action: togglePreviewPlayback) {
                    Image(systemName: playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 44))
                }
                .buttonStyle(.plain)
                .disabled(waveformBins.isEmpty)
                .accessibilityLabel(AppStrings.audioClipPlayAccessibility)

                Button(AppStrings.voiceEditorCropTitle, action: crop)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canCrop || isProcessing)
            }

            if isProcessing {
                ProgressView()
            }

            Spacer()

            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    Button(AppStrings.audioClipReRecordTitle, action: resetToEmpty)
                    Button(AppStrings.audioClipChooseFileTitle) {
                        isShowingFileImporter = true
                    }
                }
                .buttonStyle(.bordered)

                Button(AppStrings.audioClipRemoveTitle, role: .destructive, action: remove)
                    .buttonStyle(.bordered)
            }
            .disabled(isProcessing)
        }
        .padding()
        .task(id: currentURL) {
            await loadWaveform()
        }
    }

    // MARK: - Recording

    private func startRecording() {
        Task {
            // Starting the recorder (and, the very first time, showing the
            // system mic-permission prompt) while this sheet's own
            // presentation transition is still settling has intermittently
            // dismissed the whole sheet on a fast first tap. Waiting out
            // whatever's left of a normal sheet-presentation duration
            // avoids racing it; once the sheet's been up a moment, this is
            // a no-op.
            let minimumSettleTime: TimeInterval = 0.4
            let elapsed = Date().timeIntervalSince(presentedAt)
            if elapsed < minimumSettleTime {
                try? await Task.sleep(for: .seconds(minimumSettleTime - elapsed))
            }

            do {
                _ = try await recorder.start()
                stage = .recording
            } catch AudioRecorderService.Failure.permissionDenied {
                alert = .permissionDenied
            } catch {
                alert = .processingFailed
            }
        }
    }

    /// Handles recording ending, from either path: the user tapping Stop,
    /// or the recorder's own auto-stop at `AudioClipLimits.maxDuration`.
    /// Routing both through this one observer (rather than also advancing
    /// the stage directly from the Stop button) means the max-duration case
    /// can't be missed.
    private func handleRecordingStopped() {
        guard stage == .recording else { return }

        guard let url = recorder.currentFileURL else {
            stage = .empty
            return
        }

        currentURL = url
        currentDuration = recorder.elapsed
        currentIsOwnFormat = true
        currentOriginalFileName = nil
        selection = 0...recorder.elapsed
        stage = .editing
    }

    // MARK: - File import

    private func handlePickedFile(_ result: Result<URL, Error>) {
        guard case .success(let pickedURL) = result else { return }

        let previousURL = currentURL
        let pickedName = pickedURL.lastPathComponent
        isProcessing = true

        Task {
            do {
                let imported = try await AudioClipProcessor.importFile(from: pickedURL)
                if let previousURL {
                    try? FileManager.default.removeItem(at: previousURL)
                }
                currentURL = imported.url
                currentDuration = imported.duration
                currentIsOwnFormat = false
                currentOriginalFileName = pickedName
                selection = 0...min(imported.duration, AudioClipLimits.maxDuration)
                waveformBins = []
                stage = .editing
            } catch {
                alert = .unsupportedFormat
            }
            isProcessing = false
        }
    }

    // MARK: - Editing

    private func loadWaveform() async {
        guard stage == .editing, let currentURL else { return }

        if currentDuration <= 0, let duration = try? await AudioClipProcessor.probeDuration(of: currentURL), duration > 0 {
            currentDuration = duration
            selection = 0...duration
        }

        waveformBins = (try? await WaveformAnalyzer.amplitudes(ofAudioAt: currentURL, binCount: 120)) ?? []
    }

    private var canCrop: Bool {
        selection.lowerBound > 0.05 || selection.upperBound < currentDuration - 0.05
    }

    private func crop() {
        guard let currentURL, canCrop else { return }
        isProcessing = true
        let sourceURL = currentURL
        let range = selection

        Task {
            do {
                let result = try await AudioClipProcessor.crop(sourceURL: sourceURL, range: range)
                try? FileManager.default.removeItem(at: sourceURL)
                self.currentURL = result.url
                currentDuration = result.duration
                currentIsOwnFormat = true
                selection = 0...result.duration
            } catch {
                alert = .processingFailed
            }
            isProcessing = false
        }
    }

    private func togglePreviewPlayback() {
        if playback.isPlaying {
            playback.stop()
            return
        }
        guard let currentURL, let data = try? Data(contentsOf: currentURL) else { return }
        playback.playPreview(data, range: selection.lowerBound...selection.upperBound, id: previewID)
    }

    private func resetToEmpty() {
        if let currentURL {
            try? FileManager.default.removeItem(at: currentURL)
        }
        playback.stop()
        self.currentURL = nil
        waveformBins = []
        stage = .empty
    }

    /// Explicitly removes the clip this sheet was opened on — distinct from
    /// Cancel, which leaves an already-saved clip untouched. `currentURL`'s
    /// temp file is left for `onDisappear` to clean up, same as any other
    /// non-saved dismissal.
    private func remove() {
        onRemove()
        dismiss()
    }

    // MARK: - Save / Cancel

    private func save() {
        guard let currentURL else { return }
        isProcessing = true
        let sourceURL = currentURL
        let range = selection
        let skipEncoding = currentIsOwnFormat && !canCrop
        let originalFileName = currentOriginalFileName

        Task {
            do {
                let finalURL: URL
                let finalDuration: TimeInterval
                if skipEncoding {
                    finalURL = sourceURL
                    finalDuration = currentDuration
                } else {
                    let result = try await AudioClipProcessor.crop(sourceURL: sourceURL, range: range)
                    try? FileManager.default.removeItem(at: sourceURL)
                    finalURL = result.url
                    finalDuration = result.duration
                }

                let clip = StagedAudioClip(fileURL: finalURL, duration: finalDuration, originalFileName: originalFileName)
                didSave = true
                isProcessing = false
                onSave(clip)
                dismiss()
            } catch {
                isProcessing = false
                alert = .processingFailed
            }
        }
    }

    private func cancel() {
        dismiss()
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Alerts

    private var isShowingAlert: Binding<Bool> {
        Binding(get: { alert != nil }, set: { if !$0 { alert = nil } })
    }

    private var alertTitle: LocalizedStringKey {
        switch alert {
        case .permissionDenied: AppStrings.voiceEditorPermissionDeniedTitle
        case .unsupportedFormat: AppStrings.voiceEditorUnsupportedFormatTitle
        case .processingFailed: AppStrings.voiceEditorErrorTitle
        case nil: ""
        }
    }

    private func alertMessage(for alert: EditorAlert) -> LocalizedStringKey {
        switch alert {
        case .permissionDenied: AppStrings.voiceEditorPermissionDeniedMessage
        case .unsupportedFormat: AppStrings.voiceEditorUnsupportedFormatMessage
        case .processingFailed: AppStrings.voiceEditorErrorMessage
        }
    }
}

#Preview {
    VoiceEditorSheet(sourceURL: nil, sourceDuration: nil) { _ in }
}
