//
//  AudioTrimRows.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/15/26.
//

import SwiftUI

/// The waveform, trim handles and Cancel / Play / Save controls shown for a
/// clip being worked on: a just-finished recording, an imported file, or
/// freshly generated speech. Rows for a `Form` or `List`, shared by the card
/// form's Media section and the audio generation sheet so the two look and
/// behave identically.
struct AudioTrimRows: View {
    var editor: CardAudioEditor

    /// Minimum content height shared by the recording and trimming control
    /// rows, so the form doesn't jump when the editor moves between them.
    /// It's what the recording row's stop button naturally measures.
    @ScaledMetric(relativeTo: .body) private var controlsRowHeight: CGFloat = 26.5

    var body: some View {
        if editor.waveformBins.isEmpty {
            HStack {
                Spacer()
                ProgressView()
                Spacer()
            }
            .frame(height: 64)
            .listRowSeparatorTint(CardMediaSection.softSeparator)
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
            .listRowSeparatorTint(CardMediaSection.softSeparator)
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
}
