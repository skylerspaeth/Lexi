//
//  WaveformAnalyzer.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import AVFoundation

/// Reads an audio file into a fixed number of peak-amplitude bins for
/// drawing a static waveform. Runs off the main actor — decoding and
/// downsampling a 30-second clip is fast, but there's no reason to risk a
/// hitch on the main thread for it.
enum WaveformAnalyzer {
    /// Peak amplitude per bin, normalized to 0...1, always `binCount`
    /// entries long — except for an empty file, which returns `[]`. A file
    /// with fewer sample frames than `binCount` still returns `binCount`
    /// entries; the bins past its last frame are just left at 0.
    @concurrent
    static func amplitudes(ofAudioAt url: URL, binCount: Int) async throws -> [Float] {
        guard binCount > 0 else { return [] }

        let file = try AVAudioFile(forReading: url)
        let totalFrames = Int(file.length)
        guard totalFrames > 0 else { return [] }

        let format = file.processingFormat
        let channelCount = Int(format.channelCount)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_768) else {
            return []
        }

        let framesPerBin = max(1, totalFrames / binCount)
        var bins = [Float](repeating: 0, count: binCount)
        var frameIndex = 0
        // Stop as soon as every frame has been consumed, rather than
        // relying on a trailing zero-length read to signal EOF — calling
        // `read(into:)` again once the file is already fully read throws
        // `_GenericObjCError.nilError` (the file returns failure without
        // populating the error, so Swift's bridging layer synthesizes a
        // generic one) rather than returning an empty read.
        var framesRemaining = totalFrames

        while framesRemaining > 0 {
            try file.read(into: buffer)
            let readCount = Int(buffer.frameLength)
            guard readCount > 0 else { break }
            framesRemaining -= readCount
            guard let channelData = buffer.floatChannelData else { break }

            for sampleOffset in 0..<readCount {
                var peak: Float = 0
                for channel in 0..<channelCount {
                    peak = max(peak, abs(channelData[channel][sampleOffset]))
                }
                let binIndex = min(binCount - 1, frameIndex / framesPerBin)
                bins[binIndex] = max(bins[binIndex], peak)
                frameIndex += 1
            }
        }

        return bins
    }
}
