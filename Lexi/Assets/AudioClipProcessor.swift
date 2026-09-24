//
//  AudioClipProcessor.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import AVFoundation

/// Validates picked audio files and trims clips. Runs off the main actor —
/// decoding/encoding is the one genuinely slow part of this feature.
enum AudioClipProcessor {
    enum Failure: Error {
        /// The file isn't something this app's decoders can play, or has no
        /// audio track (e.g. a document, or an image with an audio-looking
        /// extension).
        case unsupportedFormat
        /// The file was fine, but encoding the trim itself failed (disk
        /// space, an unexpected encoder error, etc).
        case exportFailed
    }

    /// Copies a user-picked file into a private temp location and confirms
    /// it's actually playable audio before it's ever shown in the editor.
    /// Picked files can come from anywhere (iCloud Drive, a share
    /// extension), so this claims security-scoped access itself, the same
    /// way `DecksView.handleImport` does for `.lexideck` files.
    @concurrent
    static func importFile(from sourceURL: URL) async throws -> (url: URL, duration: TimeInterval) {
        let didStartAccessing = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let destination = AudioRecorderService.stagingDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(sourceURL.pathExtension.isEmpty ? "audio" : sourceURL.pathExtension)
        try FileManager.default.copyItem(at: sourceURL, to: destination)

        do {
            let asset = AVURLAsset(url: destination)
            guard try await asset.load(.isPlayable) else {
                throw Failure.unsupportedFormat
            }
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard !tracks.isEmpty else {
                throw Failure.unsupportedFormat
            }
            let duration = try await asset.load(.duration).seconds
            guard duration.isFinite, duration > 0 else {
                throw Failure.unsupportedFormat
            }
            return (destination, duration)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error is Failure ? error : Failure.unsupportedFormat
        }
    }

    /// Reads a file's actual duration — used when the caller's own idea of a
    /// clip's length is missing or unreliable (e.g. an imported asset whose
    /// metadata didn't carry `durationSeconds`), rather than trusting a
    /// stale or absent value.
    @concurrent
    static func probeDuration(of url: URL) async throws -> TimeInterval {
        try await AVURLAsset(url: url).load(.duration).seconds
    }

    /// Encodes only `range` of `sourceURL` to a new `.m4a` file. Used both
    /// for an actual trim (the rest is discarded — trimming is destructive)
    /// and to normalize a non-recording import to our one stored format
    /// even when the user keeps the full selection.
    @concurrent
    static func trim(sourceURL: URL, range: ClosedRange<TimeInterval>) async throws -> (url: URL, duration: TimeInterval) {
        let asset = AVURLAsset(url: sourceURL)
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw Failure.unsupportedFormat
        }

        let destination = AudioRecorderService.stagingDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("m4a")

        exportSession.outputFileType = .m4a
        exportSession.timeRange = CMTimeRange(
            start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
            end: CMTime(seconds: range.upperBound, preferredTimescale: 600)
        )

        do {
            try await exportSession.export(to: destination, as: .m4a)
        } catch {
            throw Failure.exportFailed
        }

        return (destination, range.upperBound - range.lowerBound)
    }
}
