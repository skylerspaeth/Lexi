//
//  WaveformAnalyzer.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import AVFoundation

/// Reads an audio file into a fixed number of level bins for drawing a
/// static waveform. Runs off the main actor — decoding and downsampling a
/// 30-second clip is fast, but there's no reason to risk a hitch on the main
/// thread for it.
enum WaveformAnalyzer {
    /// Maps a decibel reading (`AVAudioRecorder`'s roughly -160...0 dB scale)
    /// to a friendlier 0...1 range for drawing, treating anything quieter
    /// than -50dB as silence (below that is mostly just noise-floor hiss, not
    /// signal). Shared by the live recording meter and the finished-clip
    /// waveform so the two look the same.
    nonisolated static func normalizedLevel(fromDecibels decibels: Float) -> Float {
        let minDecibels: Float = -50
        guard decibels.isFinite, decibels > minDecibels else { return 0 }
        return min(1, max(0, (decibels - minDecibels) / -minDecibels)).squareRoot()
    }

    /// RMS level per bin, mapped through `normalizedLevel` (the same way the
    /// live meter reports its average power), always `binCount` entries long
    /// — except for an empty file, which returns `[]`. A file with fewer
    /// sample frames than `binCount` still returns `binCount` entries; the
    /// bins past its last frame are just left at 0.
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

        var sumsOfSquares = [Double](repeating: 0, count: binCount)
        var frameCounts = [Int](repeating: 0, count: binCount)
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
                var sample: Float = 0
                for channel in 0..<channelCount {
                    sample = max(sample, abs(channelData[channel][sampleOffset]))
                }
                // Proportional, so bins span the whole clip evenly and a bin
                // lines up with the same fraction of the duration.
                let binIndex = min(binCount - 1, frameIndex * binCount / totalFrames)
                sumsOfSquares[binIndex] += Double(sample * sample)
                frameCounts[binIndex] += 1
                frameIndex += 1
            }
        }

        return (0..<binCount).map { bin in
            guard frameCounts[bin] > 0 else { return 0 }
            let rms = (sumsOfSquares[bin] / Double(frameCounts[bin])).squareRoot()
            return normalizedLevel(fromDecibels: Float(20 * log10(max(rms, 1e-9))))
        }
    }
}
