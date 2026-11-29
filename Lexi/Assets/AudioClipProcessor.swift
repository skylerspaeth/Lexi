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
    ///
    /// Generated speech (`isGenerated`) is encoded from its own samples at a
    /// higher bitrate than the export preset gives (CLAUDE.md §12).
    @concurrent
    static func trim(
        sourceURL: URL,
        range: ClosedRange<TimeInterval>,
        isGenerated: Bool = false
    ) async throws -> (url: URL, duration: TimeInterval) {
        guard isGenerated else {
            let url = try await export(sourceURL, preset: AVAssetExportPresetAppleM4A, range: range)
            return (url, range.upperBound - range.lowerBound)
        }

        let encoded = try encodeSpeech(sourceURL: sourceURL, range: range)
        defer { try? FileManager.default.removeItem(at: encoded.url) }
        // Copied as is into a new file, without the 30 to 60 KB of empty space
        // `AVAudioFile` reserves in each one, several times a short clip's audio.
        return (try await export(encoded.url, preset: AVAssetExportPresetPassthrough), encoded.duration)
    }

    private static func export(
        _ sourceURL: URL,
        preset: String,
        range: ClosedRange<TimeInterval>? = nil
    ) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw Failure.unsupportedFormat
        }

        let destination = AudioRecorderService.stagingDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("m4a")

        if let range {
            exportSession.timeRange = CMTimeRange(
                start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
                end: CMTime(seconds: range.upperBound, preferredTimescale: 600)
            )
        }

        do {
            try await exportSession.export(to: destination, as: .m4a)
        } catch {
            throw Failure.exportFailed
        }

        return destination
    }

    /// Encodes `range` of an audio file as AAC in an `.m4a`, at 96 kbps, or
    /// the most the encoder takes at the file's sample rate (64 kbps for
    /// 22 and 24 kHz voices).
    private nonisolated static func encodeSpeech(
        sourceURL: URL,
        range: ClosedRange<TimeInterval>
    ) throws -> (url: URL, duration: TimeInterval) {
        let destination = AudioRecorderService.stagingDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("m4a")

        do {
            let source = try AVAudioFile(forReading: sourceURL)
            let format = source.processingFormat
            let rate = format.sampleRate
            let start = min(AVAudioFramePosition(range.lowerBound * rate), source.length)
            let end = min(AVAudioFramePosition((range.upperBound * rate).rounded()), source.length)
            source.framePosition = start

            var settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: rate,
                AVNumberOfChannelsKey: Int(format.channelCount),
                AVEncoderAudioQualityKey: AVAudioQuality.max.rawValue,
            ]
            guard let encoded = AVAudioFormat(settings: settings),
                  let bitRate = AVAudioConverter(from: format, to: encoded)?.applicableEncodeBitRates?
                      .map(\.intValue).filter({ $0 <= 96_000 }).max() else {
                throw Failure.exportFailed
            }
            settings[AVEncoderBitRateKey] = bitRate

            let output = try AVAudioFile(
                forWriting: destination,
                settings: settings,
                commonFormat: format.commonFormat,
                interleaved: format.isInterleaved
            )

            var remaining = end - start
            while remaining > 0 {
                let count = AVAudioFrameCount(min(remaining, 32_768))
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else {
                    throw Failure.exportFailed
                }
                try source.read(into: buffer, frameCount: count)
                guard buffer.frameLength > 0 else { break }
                try output.write(from: buffer)
                remaining -= AVAudioFramePosition(buffer.frameLength)
            }
            // Closing the file (it ends with `output`) finalizes the encoder.
            return (destination, Double(end - start) / rate)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw Failure.exportFailed
        }
    }
}
