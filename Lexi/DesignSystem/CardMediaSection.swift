//
//  CardMediaSection.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import SwiftUI

/// The "Media" section of the card form, shared by Add Word and Card Info so
/// both look and behave identically (same reasoning as `CardFieldSections`).
/// Two plain rows, like the rest of the app's lists — Voice, and a
/// permanently-disabled Photo (reserved for CLAUDE.md §13).
struct CardMediaSection: View {
    @Binding var draft: CardMediaDraft
    /// Whether the card already has a saved clip. Kept independent of
    /// `existingAudioDuration` on purpose: an asset whose duration wasn't
    /// recorded (e.g. an older import) still has a real clip, and should
    /// never be shown as if there were none just because that one field is
    /// unknown.
    var hasExistingAudio = false
    /// Duration of the card's already-saved clip, if known. Only consulted
    /// while `draft.audio` is `.unchanged` — once the user stages a change,
    /// `draft` alone determines what's shown.
    var existingAudioDuration: TimeInterval?
    var isEditable = true
    /// Loads the saved clip's bytes on demand. Only called when the user
    /// actually taps the row, so a card with unchanged audio never needs to
    /// hold its bytes just to render this section.
    var loadExistingAudioData: () -> Data?

    @State private var playback = AudioPlaybackService()
    @State private var editorRequest: VoiceEditorRequest?

    private let playbackID = UUID()

    var body: some View {
        Section {
            voiceRow
            photoRow
        } header: {
            Text(AppStrings.mediaSectionTitle)
        }
        .onChange(of: isEditable) { _, isEditable in
            if !isEditable { playback.stop() }
        }
        .onDisappear { playback.stop() }
        .sheet(item: $editorRequest) { request in
            VoiceEditorSheet(
                sourceURL: request.sourceURL,
                sourceDuration: request.sourceDuration,
                sourceIsOwnFormat: request.sourceIsOwnFormat,
                originalFileName: request.originalFileName,
                onRemove: {
                    playback.stop()
                    draft.audio = .removed
                }
            ) { clip in
                playback.stop()
                draft.audio = .replaced(clip)
            }
        }
    }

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
    private var voiceRow: some View {
        switch effectiveClip {
        case .none:
            Button(action: beginAddingVoice) {
                rowLabel(systemImage: "mic.fill", title: AppStrings.mediaVoiceTitle, trailing: nil)
            }
            .buttonStyle(.plain)
            .disabled(!isEditable)

        case .present(let duration):
            Button(action: voiceRowTapped) {
                rowLabel(
                    systemImage: playback.isPlaying ? "waveform" : "mic.fill",
                    title: AppStrings.mediaAudioTitle,
                    trailing: duration.map(TimeFormatting.clock)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var photoRow: some View {
        Button {
            // Photo attachment isn't implemented yet — see CLAUDE.md §13.
        } label: {
            rowLabel(systemImage: "photo", title: AppStrings.mediaPhotoTitle, trailing: nil)
        }
        .buttonStyle(.plain)
        .disabled(true)
    }

    private func rowLabel(systemImage: String, title: LocalizedStringKey, trailing: String?) -> some View {
        MediaRowLabel(systemImage: systemImage, title: title, trailing: trailing)
    }

    private func beginAddingVoice() {
        editorRequest = VoiceEditorRequest()
    }

    /// Editable: opens the clip for trimming/replacing (or, with none yet,
    /// straight to Record/Choose File). Read-only: just plays it — editing
    /// isn't offered outside edit mode (§25 read-only rule).
    private func voiceRowTapped() {
        guard isEditable else {
            togglePlayback()
            return
        }
        beginEditingCurrentClip()
    }

    private func togglePlayback() {
        if playback.isPlaying {
            playback.stop()
            return
        }
        guard let data = currentAudioData() else { return }
        playback.play(data, id: playbackID)
    }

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

    private func beginEditingCurrentClip() {
        switch draft.audio {
        case .replaced(let clip):
            editorRequest = VoiceEditorRequest(
                sourceURL: clip.fileURL,
                sourceDuration: clip.duration,
                sourceIsOwnFormat: true,
                originalFileName: clip.originalFileName
            )

        case .unchanged where hasExistingAudio:
            // The trim editor operates on a file URL, but a saved clip's
            // bytes only exist in SwiftData — write a disposable copy into
            // the same staging directory recordings use. The database copy
            // is untouched until (and unless) the user actually saves. If
            // `existingAudioDuration` is unknown, the sheet re-derives it
            // from the file itself rather than needing it up front.
            guard let data = loadExistingAudioData() else { return }
            let url = AudioRecorderService.stagingDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            do {
                try data.write(to: url)
                editorRequest = VoiceEditorRequest(
                    sourceURL: url,
                    sourceDuration: existingAudioDuration,
                    sourceIsOwnFormat: true,
                    originalFileName: nil
                )
            } catch {
                // Trim just won't open — the saved clip itself is unaffected.
            }

        default:
            editorRequest = VoiceEditorRequest()
        }
    }
}

/// A plain list-row label. The icon is styled explicitly because `Label`
/// icons otherwise pick up the accent tint, and — since an explicit style
/// overrides the automatic disabled dimming — it reads `isEnabled` itself
/// so a disabled row (Photo) actually looks disabled.
private struct MediaRowLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    let systemImage: String
    let title: LocalizedStringKey
    let trailing: String?

    var body: some View {
        HStack {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
            }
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

/// Identifies one presentation of `VoiceEditorSheet`. A `nil` `sourceURL`
/// opens it empty (Record / Choose File); a non-nil one opens straight into
/// editing that file.
struct VoiceEditorRequest: Identifiable {
    let id = UUID()
    var sourceURL: URL?
    var sourceDuration: TimeInterval?
    var sourceIsOwnFormat = false
    var originalFileName: String?
}

#Preview {
    @Previewable @State var draft = CardMediaDraft()
    return Form {
        CardMediaSection(draft: $draft, loadExistingAudioData: { nil })
    }
}
