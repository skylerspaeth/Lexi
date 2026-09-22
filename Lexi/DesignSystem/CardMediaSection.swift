//
//  CardMediaSection.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import SwiftUI

/// The "Media" section of the card form, shared by Add Word and Card Info so
/// both look and behave identically (same reasoning as `CardFieldSections`).
/// Shows a Voice button (and a permanently-disabled Photo button, reserved
/// for CLAUDE.md §13) when the card has no clip, or a play/menu row once it
/// does.
struct CardMediaSection: View {
    @Binding var draft: CardMediaDraft
    /// Duration of the card's already-saved clip, if it has one. Only
    /// consulted while `draft.audio` is `.unchanged` — once the user stages
    /// a change, `draft` alone determines what's shown.
    var existingAudioDuration: TimeInterval?
    var isEditable = true
    /// Loads the saved clip's bytes on demand. Only called when the user
    /// actually taps Play or Trim, so a card with unchanged audio never
    /// needs to hold its bytes just to render this section.
    var loadExistingAudioData: () -> Data?

    @State private var playback = AudioPlaybackService()
    @State private var editorRequest: VoiceEditorRequest?

    private let playbackID = UUID()

    var body: some View {
        Section {
            switch effectiveClip {
            case .none:
                mediaButtonsRow
            case .existing(let duration), .staged(_, let duration):
                clipRow(duration: duration)
            }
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
                originalFileName: request.originalFileName
            ) { clip in
                playback.stop()
                draft.audio = .replaced(clip)
            }
        }
    }

    private enum EffectiveClip {
        case none
        case existing(duration: TimeInterval)
        case staged(StagedAudioClip, duration: TimeInterval)
    }

    private var effectiveClip: EffectiveClip {
        switch draft.audio {
        case .unchanged:
            if let existingAudioDuration {
                return .existing(duration: existingAudioDuration)
            }
            return .none
        case .removed:
            return .none
        case .replaced(let clip):
            return .staged(clip, duration: clip.duration)
        }
    }

    @ViewBuilder
    private var mediaButtonsRow: some View {
        HStack(spacing: 12) {
            Button {
                editorRequest = VoiceEditorRequest()
            } label: {
                Label(AppStrings.mediaVoiceTitle, systemImage: "mic.fill")
            }
            .disabled(!isEditable)

            photoPlaceholderButton
        }
        .buttonStyle(.bordered)
    }

    private func clipRow(duration: TimeInterval) -> some View {
        HStack(spacing: 12) {
            Button(action: togglePlayback) {
                Image(systemName: playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppStrings.audioClipPlayAccessibility)

            Text(TimeFormatting.clock(duration))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)

            Spacer()

            if isEditable {
                Menu {
                    Button(AppStrings.audioClipTrimTitle, systemImage: "scissors") {
                        beginTrimmingCurrentClip(duration: duration)
                    }
                    Button(AppStrings.audioClipReRecordTitle, systemImage: "arrow.triangle.2.circlepath") {
                        editorRequest = VoiceEditorRequest()
                    }
                    Button(AppStrings.audioClipRemoveTitle, systemImage: "trash", role: .destructive) {
                        playback.stop()
                        draft.audio = .removed
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel(AppStrings.audioClipMenuAccessibility)

                photoPlaceholderButton
                    .buttonStyle(.bordered)
            }
        }
    }

    private var photoPlaceholderButton: some View {
        Button {
            // Photo attachment isn't implemented yet — see CLAUDE.md §13.
        } label: {
            Label(AppStrings.mediaPhotoTitle, systemImage: "photo")
        }
        .disabled(true)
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

    private func beginTrimmingCurrentClip(duration: TimeInterval) {
        switch draft.audio {
        case .replaced(let clip):
            editorRequest = VoiceEditorRequest(
                sourceURL: clip.fileURL,
                sourceDuration: clip.duration,
                sourceIsOwnFormat: true,
                originalFileName: clip.originalFileName
            )

        case .unchanged:
            // The trim editor operates on a file URL, but a saved clip's
            // bytes only exist in SwiftData — write a disposable copy into
            // the same staging directory recordings use. The database copy
            // is untouched until (and unless) the user actually saves.
            guard let data = loadExistingAudioData() else { return }
            let url = AudioRecorderService.stagingDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            do {
                try data.write(to: url)
                editorRequest = VoiceEditorRequest(
                    sourceURL: url,
                    sourceDuration: duration,
                    sourceIsOwnFormat: true,
                    originalFileName: nil
                )
            } catch {
                // Trim just won't open — the saved clip itself is unaffected.
            }

        case .removed:
            break
        }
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
