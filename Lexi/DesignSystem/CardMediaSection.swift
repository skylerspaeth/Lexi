//
//  CardMediaSection.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The "Media" section of the card form, shared by Add Card and Card Info so
/// both look and behave identically (same reasoning as `CardFieldSections`).
/// Everything happens inline in the form's own rows — an "Add Audio" menu
/// (Record / Choose File), a live recording row, and an expanding trim
/// editor — rather than in a second sheet on top of the form's sheet.
/// Photo is a permanently-disabled placeholder (CLAUDE.md §13).
struct CardMediaSection: View {
    @Binding var draft: CardMediaDraft
    /// Whether the card already has a saved clip. Kept independent of
    /// `existingAudioDuration` on purpose: an asset whose duration wasn't
    /// recorded (e.g. an older import) still has a real clip, and should
    /// never be shown as if there were none just because that one field is
    /// unknown.
    var hasExistingAudio = false
    /// Duration of the card's already-saved clip, if known. Only consulted
    /// while `draft.audio` is `.unchanged`.
    var existingAudioDuration: TimeInterval?
    var isEditable = true
    /// Loads the saved clip's bytes on demand, only when the user actually
    /// plays or trims it.
    var loadExistingAudioData: () -> Data?
    /// Owned by the parent, which also applies `cardAudioEditor(_:draft:)`
    /// to its form for the file picker and alerts.
    var editor: CardAudioEditor

    /// Minimum content height shared by the recording and trimming control
    /// rows, so the form doesn't jump when the editor moves between them.
    /// It's what the recording row's stop button naturally measures.
    @ScaledMetric(relativeTo: .body) private var controlsRowHeight: CGFloat = 26.5

    var body: some View {
        Section {
            switch editor.stage {
            case .recording:
                recordingRows
            case .trimming:
                trimmingRows
            case .idle:
                idleRow
            }

            photoRow
        } header: {
            Text(AppStrings.mediaSectionTitle)
        }
    }

    // MARK: - Idle

    private enum EffectiveClip {
        case none
        case present(duration: TimeInterval?)
    }

    private var effectiveClip: EffectiveClip {
        switch draft.audio {
        case .unchanged:
            hasExistingAudio ? .present(duration: existingAudioDuration) : .none
        case .removed:
            .none
        case .replaced(let clip):
            .present(duration: clip.duration)
        }
    }

    @ViewBuilder
    private var idleRow: some View {
        switch effectiveClip {
        case .none:
            Menu {
                Button(AppStrings.voiceEditorRecordTitle, systemImage: "mic") {
                    editor.startRecording()
                }
                Button(AppStrings.audioClipChooseFileTitle, systemImage: "folder") {
                    editor.isShowingFileImporter = true
                }
            } label: {
                MediaRowLabel(systemImage: "mic.fill", title: AppStrings.mediaVoiceTitle, trailing: nil)
            }
            .disabled(!isEditable || editor.isProcessing)

        case .present(let duration):
            HStack {
                // The icon, label and empty space are one button, so tapping
                // anywhere left of the duration plays the clip. The duration
                // and the menu sit outside it and don't.
                Button {
                    editor.togglePlayback(of: currentAudioData())
                } label: {
                    HStack {
                        Image(systemName: editor.playback.isPlaying ? "pause.fill" : "play.fill")
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 28, height: 28)

                        Text(AppStrings.audioAttachedTitle)
                            .foregroundStyle(.primary)

                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .tint(.primary)
                .accessibilityLabel(AppStrings.audioClipPlayAccessibility)

                if let duration {
                    Text(TimeFormatting.clock(duration))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                if editor.isProcessing {
                    ProgressView()
                } else if isEditable {
                    Menu {
                        Button(AppStrings.audioClipTrimTitle, systemImage: "scissors", action: beginTrimming)
                        Section {
                            Button(role: .destructive) {
                                editor.isConfirmingRemoval = true
                            } label: {
                                Label {
                                    Text(AppStrings.audioClipRemoveTitle)
                                } icon: {
                                    // Menus ignore a SwiftUI style on the icon, so
                                    // hand it a pre-tinted, non-template image.
                                    Image(uiImage: Self.redTrashIcon)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .tint(.secondary)
                    .accessibilityLabel(AppStrings.audioClipMenuAccessibility)
                    // Anchored here, not on the enclosing form: a dialog
                    // presents from the view it's attached to, so a
                    // form-level one shows up far from the row that asked.
                    .confirmationDialog(
                        AppStrings.removeRecordingConfirmTitle,
                        isPresented: Binding(
                            get: { editor.isConfirmingRemoval },
                            set: { editor.isConfirmingRemoval = $0 }
                        ),
                        titleVisibility: .visible
                    ) {
                        Button(AppStrings.removeRecordingConfirmButton, role: .destructive, action: editor.removeClip)
                        Button(AppStrings.cancelTitle, role: .cancel) {}
                    } message: {
                        Text(AppStrings.removeRecordingConfirmMessage)
                    }
                }
            }
        }
    }

    private static let redTrashIcon: UIImage = {
        UIImage(systemName: "trash")?
            .withTintColor(.systemRed, renderingMode: .alwaysOriginal) ?? UIImage()
    }()

    private func currentAudioData() -> Data? {
        switch draft.audio {
        case .unchanged:
            loadExistingAudioData()
        case .replaced(let clip):
            try? Data(contentsOf: clip.fileURL)
        case .removed:
            nil
        }
    }

    private func beginTrimming() {
        switch draft.audio {
        case .replaced(let clip):
            guard let data = try? Data(contentsOf: clip.fileURL) else { return }
            editor.beginTrimming(data: data, duration: clip.duration, originalFileName: clip.originalFileName)
        case .unchanged where hasExistingAudio:
            guard let data = loadExistingAudioData() else { return }
            editor.beginTrimming(data: data, duration: existingAudioDuration, originalFileName: nil)
        default:
            break
        }
    }

    /// The line between a waveform and its controls belongs to one unit, so
    /// it's fainter than the separators between the section's own rows.
    private static let softSeparator = Color(uiColor: .separator).opacity(0.4)

    /// Same icon and title as the default `Label`, with a smaller gap so the
    /// two read as one control.
    private struct TightLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 4) {
                configuration.icon
                    .imageScale(.large)
                configuration.title
            }
        }
    }

    // MARK: - Recording

    @ViewBuilder
    private var recordingRows: some View {
        WaveformView(bins: editor.recorder.levels, color: .red, scrollsToLatest: true)
            .frame(height: 56)
            .padding(.vertical, 4)
            .listRowSeparatorTint(Self.softSeparator)

        HStack {
            (Text(TimeFormatting.clock(editor.recorder.elapsed, isLive: true))
                + Text(" / ").foregroundStyle(.secondary)
                + Text(TimeFormatting.clock(AudioClipLimits.maxDuration)))
                .monospacedDigit()
            Spacer()
            Button {
                editor.recorder.stop()
            } label: {
                Label(AppStrings.voiceEditorDoneTitle, systemImage: "stop.circle.fill")
                    .labelStyle(TightLabelStyle())
                    .fontWeight(.semibold)
                    .foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
        }
        .frame(minHeight: controlsRowHeight)
        .fullWidthRowSeparator()
    }

    // MARK: - Trimming

    @ViewBuilder
    private var trimmingRows: some View {
        if editor.waveformBins.isEmpty {
            HStack {
                Spacer()
                ProgressView()
                Spacer()
            }
            .frame(height: 64)
            .listRowSeparatorTint(Self.softSeparator)
            .task(id: editor.workingURL) { await editor.loadWaveform() }
        } else {
            @Bindable var editor = editor
            AudioTrimView(
                bins: editor.waveformBins,
                duration: editor.workingDuration,
                selection: $editor.selection,
                playback: editor.playback
            )
            .frame(height: 56)
            .padding(.vertical, 4)
            .listRowSeparatorTint(Self.softSeparator)
        }

        HStack {
            Button(AppStrings.cancelTitle, action: editor.cancelTrim)
                .buttonStyle(.borderless)
                .tint(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                editor.togglePreview()
            } label: {
                Label(AppStrings.audioClipPlayAccessibility, systemImage: editor.playback.isPlaying ? "pause.fill" : "play.fill")
                    .labelStyle(.iconOnly)
                    .imageScale(.large)
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.borderless)
            .tint(.primary)
            .disabled(editor.waveformBins.isEmpty)

            HStack(spacing: 8) {
                if editor.isProcessing {
                    ProgressView()
                }
                Button(editor.canTrim ? AppStrings.voiceEditorTrimAndSaveTitle : AppStrings.saveTitle, action: editor.saveTrim)
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
                    .disabled(!editor.canSaveTrim)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(minHeight: controlsRowHeight)
        .fullWidthRowSeparator()
    }

    // MARK: - Photo

    private var photoRow: some View {
        // Photo attachment isn't implemented yet — see CLAUDE.md §13.
        MediaRowLabel(systemImage: "photo", title: AppStrings.mediaPhotoTitle, trailing: nil)
            .disabled(true)
    }
}

private extension View {
    /// A row whose leading content is a borderless button otherwise gets its
    /// separator inset to that button's edge, leaving a short stub of a line.
    /// Pinning the separator guides to the row's own edges makes it run the
    /// full width like the other rows'.
    func fullWidthRowSeparator() -> some View {
        alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
    }
}

/// A plain list-row label. Text and icon are styled explicitly because
/// `Label`/`Menu` otherwise pick up the accent tint; since an explicit style
/// overrides the automatic disabled dimming, it reads `isEnabled` itself so
/// a disabled row (Photo) actually looks disabled.
private struct MediaRowLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    let systemImage: String
    let title: LocalizedStringKey
    let trailing: String?

    var body: some View {
        HStack(spacing: 12) {
            // A fixed-size icon slot (rather than `Label`'s own) keeps the
            // glyph from being clipped while the enclosing Menu animates
            // its label on dismissal.
            Image(systemName: systemImage)
                .foregroundStyle(isEnabled ? Color.accentColor : Color.secondary)
                .frame(width: 28, height: 28)
            Text(title)
                .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Form-level presentations

extension View {
    /// The parts of the inline audio controls that present something (the
    /// file picker and error alerts), plus the wiring from the editor into
    /// the form's `CardMediaDraft`. Apply to the enclosing `Form`/`List` —
    /// not the section — so they aren't torn down when a row is rebuilt.
    func cardAudioEditor(_ editor: CardAudioEditor, draft: Binding<CardMediaDraft>) -> some View {
        modifier(CardAudioEditorPresentations(editor: editor, draft: draft))
    }
}

private struct CardAudioEditorPresentations: ViewModifier {
    @Bindable var editor: CardAudioEditor
    @Binding var draft: CardMediaDraft

    func body(content: Content) -> some View {
        content
            .fileImporter(
                isPresented: $editor.isShowingFileImporter,
                allowedContentTypes: [.audio],
                onCompletion: editor.handlePickedFile
            )
            .alert(alertTitle, isPresented: isShowingAlert, presenting: editor.alert) { alert in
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
            .onAppear {
                editor.commit = { [$draft] newAudio in
                    // The clip being replaced or removed may be a staged temp
                    // file nothing else references anymore.
                    if case .replaced(let old) = $draft.wrappedValue.audio {
                        var keep: URL?
                        if case .replaced(let new) = newAudio { keep = new.fileURL }
                        if old.fileURL != keep {
                            try? FileManager.default.removeItem(at: old.fileURL)
                        }
                    }
                    $draft.wrappedValue.audio = newAudio
                }
            }
            .onDisappear {
                editor.tearDown()
            }
    }

    private var isShowingAlert: Binding<Bool> {
        Binding(get: { editor.alert != nil }, set: { if !$0 { editor.alert = nil } })
    }

    private var alertTitle: LocalizedStringKey {
        switch editor.alert {
        case .permissionDenied: AppStrings.voiceEditorPermissionDeniedTitle
        case .unsupportedFormat: AppStrings.voiceEditorUnsupportedFormatTitle
        case .processingFailed: AppStrings.voiceEditorErrorTitle
        case nil: ""
        }
    }

    private func alertMessage(for alert: CardAudioEditor.Alert) -> LocalizedStringKey {
        switch alert {
        case .permissionDenied: AppStrings.voiceEditorPermissionDeniedMessage
        case .unsupportedFormat: AppStrings.voiceEditorUnsupportedFormatMessage
        case .processingFailed: AppStrings.voiceEditorErrorMessage
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

#Preview {
    @Previewable @State var draft = CardMediaDraft()
    @Previewable @State var editor = CardAudioEditor()
    return Form {
        CardMediaSection(draft: $draft, loadExistingAudioData: { nil }, editor: editor)
    }
    .cardAudioEditor(editor, draft: $draft)
}
