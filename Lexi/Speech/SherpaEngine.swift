//
//  SherpaEngine.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/13/26.
//

import Foundation
import SherpaOnnxShared

nonisolated enum SherpaEngineError: LocalizedError {
    case missingFile(String)
    case couldNotLoad

    var errorDescription: String? {
        switch self {
        case .missingFile(let name): "The voice pack is missing \(name)."
        case .couldNotLoad: "The voice model couldn't be loaded."
        }
    }
}

/// Runs a downloaded Piper voice through sherpa-onnx. An actor, so loading
/// and synthesis stay off the main thread and never overlap, and the loaded
/// model is kept between calls (loading is the slow part).
actor SherpaEngine {
    static let shared = SherpaEngine()

    private var loadedDirectory: URL?
    private var loadedFamily: VoicePack.Family?
    private var tts: SherpaOnnxOfflineTtsWrapper?

    struct Speech: Sendable {
        let samples: [Float]
        let sampleRate: Int
    }

    /// How the voice sounds.
    struct Settings: Equatable, Sendable {
        /// 1 is the voice's natural pace; below 1 is slower.
        var speed: Float = 1.0
    }

    /// Seconds of silence after an ordinary sentence. An ellipsis gets twice
    /// this, and more dots in the text lengthen it further.
    static let sentencePause = 0.1

    /// Both of the model's randomness settings are held at zero: by ear, any
    /// other value made the voices sound worse.
    private static let noiseScale: Float = 0
    private static let noiseScaleW: Float = 0

    /// Supertonic's denoising steps per sentence (sherpa-onnx defaults to 5).
    /// Measured on repeated renders: below about 8 steps a variable hiss is
    /// left above 8 kHz, and from 8 up the hiss and the voice's clarity match
    /// a 64-step render. 16 is twice that point, so more steps would only cost
    /// time for nothing audible. The sample clips use the same number.
    private static let supertonicSteps = 16

    /// Speaks `text` a sentence at a time, putting silence between sentences
    /// that the model would not.
    func synthesize(_ text: String, using directory: URL, voice: VoicePack, settings: Settings = Settings()) throws -> Speech {
        let tts = try loadedModel(at: directory, family: voice.family)
        let sampleRate = Int(tts.sampleRate)

        let segments = SpeechTextSplitter.segments(from: text)
        var samples: [Float] = []
        for (index, segment) in segments.enumerated() {
            let spoken: [Float]
            if case .supertonic(let language) = voice.family {
                // Supertonic is told the language per request, and which seed
                // to start from (see `bestTake`).
                spoken = Self.bestTake(attempts: Self.supertonicSeedAttempts, sampleRate: sampleRate) { seed in
                    let generation = SherpaOnnxGenerationConfigSwift(
                        speed: settings.speed, sid: voice.speakerID, numSteps: Self.supertonicSteps,
                        extra: ["lang": language, "seed": seed]
                    )
                    return tts.generateWithConfig(text: segment.text, config: generation, callback: nil, arg: nil).samples
                }
            } else {
                spoken = tts.generate(text: segment.text, sid: voice.speakerID, speed: settings.speed).samples
            }
            samples.append(contentsOf: Self.trimmingSilence(of: spoken, sampleRate: sampleRate))

            if index < segments.count - 1 {
                let silence = Int((Double(sampleRate) * Self.sentencePause * segment.pauseUnits).rounded())
                samples.append(contentsOf: repeatElement(0, count: max(0, silence)))
            }
        }
        return Speech(samples: samples, sampleRate: sampleRate)
    }

    /// Supertonic starts every sentence from random noise, and for some of
    /// those draws (the female voices most often: about a quarter of them)
    /// the speech stops while it is still loud, which sounds like a mute
    /// button. No setting, step count or newer version removes it, but a seed
    /// makes a draw repeatable. So seeds are tried in order and the first take
    /// that ends cleanly wins, or if none of them does, the one that ends most
    /// quietly. The same text then always gives the same audio. Measured on
    /// 42 unseen sentences, three seeds left 2% abrupt for the worst voice
    /// (F1) and 0% for F2; five should leave fewer still.
    static let supertonicSeedAttempts = 5

    /// A take that is still louder than this (dB below its peak) when the
    /// speech stops is cut off. The sample script uses the same number.
    private static let cleanEndLevel: Float = -35

    static func bestTake(attempts: Int, sampleRate: Int, render: (Int) -> [Float]) -> [Float] {
        var best: (samples: [Float], level: Float)?
        for seed in 0..<attempts {
            let samples = render(seed)
            let level = endLevel(of: samples, sampleRate: sampleRate)
            if level <= cleanEndLevel { return samples }
            if best == nil || level < best!.level { best = (samples, level) }
        }
        return best?.samples ?? []
    }

    /// How loud the speech still is where it stops: the level, in dB below the
    /// take's peak, of the last 5 ms stretch that is louder than -45 dB (the
    /// noise floor after speech sits below that). Negative infinity if there
    /// is none.
    static func endLevel(of samples: [Float], sampleRate: Int) -> Float {
        let peak = samples.reduce(0) { max($0, abs($1)) }
        let frame = max(1, Int(Double(sampleRate) * 0.005))
        guard peak > 0, samples.count >= frame else { return -.infinity }

        var start = (samples.count / frame - 1) * frame
        while start >= 0 {
            let energy = samples[start..<start + frame].reduce(Float(0)) { $0 + $1 * $1 }
            let level = 20 * log10(max((energy / Float(frame)).squareRoot(), 1e-9) / peak)
            if level > -45 { return level }
            start -= frame
        }
        return -.infinity
    }

    /// Models leave silence around what they say (Supertonic about 0.4 s
    /// before and 0.55 s after each sentence), which would add to the pause
    /// the user chose and make "0 s" far from none. So the silence is cut and
    /// a short fixed margin kept, making the pause between sentences the
    /// chosen one plus `edgeMargin` twice.
    static let edgeMargin = 0.03

    static func trimmingSilence(of samples: [Float], sampleRate: Int) -> ArraySlice<Float> {
        let peak = samples.reduce(0) { max($0, abs($1)) }
        // 0.5% of the peak (-46 dB): quiet enough that nothing audible, such
        // as the fading end of an "s", is cut with the silence.
        let threshold = peak * 0.005
        guard peak > 0,
              let first = samples.firstIndex(where: { abs($0) > threshold }),
              let last = samples.lastIndex(where: { abs($0) > threshold })
        else { return samples[...] }

        let margin = Int((Double(sampleRate) * edgeMargin).rounded())
        return samples[max(0, first - margin)...min(samples.count - 1, last + margin)]
    }

    /// espeak-ng reads its data from the folder it was first given and keeps
    /// using it for the rest of the process, even for other voices. A voice
    /// pack's own copy can be deleted at any moment (when no deck uses the
    /// voice any more), so every voice reads one copy that is kept for good,
    /// made from the first pack that needs it.
    private static func sharedEspeakData(copyingFrom packCopy: URL) throws -> URL {
        let fileManager = FileManager.default
        let folder = URL.applicationSupportDirectory.appendingPathComponent("EspeakData", isDirectory: true)
        let shared = folder.appendingPathComponent("espeak-ng-data", isDirectory: true)
        if fileManager.fileExists(atPath: shared.path) { return shared }

        guard fileManager.fileExists(atPath: packCopy.path) else {
            throw SherpaEngineError.missingFile("espeak-ng-data")
        }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var folderURL = folder
        try? folderURL.setResourceValues(excluded)

        // Copied under another name and then renamed, so an interrupted copy
        // is never mistaken for the real thing.
        let partial = folder.appendingPathComponent("copying-\(UUID().uuidString)", isDirectory: true)
        try fileManager.copyItem(at: packCopy, to: partial)
        try fileManager.moveItem(at: partial, to: shared)
        return shared
    }

    /// Lets go of the loaded model if it is the one at `directory`, because
    /// that folder is about to be (or has been) deleted.
    func unloadModel(at directory: URL) {
        guard loadedDirectory == directory else { return }
        tts = nil
        loadedDirectory = nil
    }

    private func loadedModel(at directory: URL, family: VoicePack.Family) throws -> SherpaOnnxOfflineTtsWrapper {
        if let tts, loadedDirectory == directory, loadedFamily == family { return tts }

        if case .kokoro(let language) = family {
            return try loadKokoro(at: directory, language: language)
        }
        if case .supertonic = family {
            // Its language is chosen per request, so one load serves them all.
            if let tts, loadedDirectory == directory, case .supertonic = loadedFamily { return tts }
            return try loadSupertonic(at: directory, family: family)
        }

        let contents = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        guard let modelName = contents.first(where: { $0.hasSuffix(".onnx") }) else {
            throw SherpaEngineError.missingFile("the model")
        }
        let tokens = directory.appendingPathComponent("tokens.txt")
        guard FileManager.default.fileExists(atPath: tokens.path) else { throw SherpaEngineError.missingFile("tokens.txt") }

        // Most voices turn text into phonemes with espeak-ng. A few (the
        // Mandarin one) ship a lexicon and text-normalisation grammars instead.
        let lexicon = directory.appendingPathComponent("lexicon.txt")
        let usesLexicon = FileManager.default.fileExists(atPath: lexicon.path)
        let espeakData = try usesLexicon ? nil : Self.sharedEspeakData(
            copyingFrom: directory.appendingPathComponent("espeak-ng-data")
        )
        let ruleFSTs = contents.filter { $0.hasSuffix(".fst") }.sorted()
            .map { directory.appendingPathComponent($0).path }
            .joined(separator: ",")

        let vits = sherpaOnnxOfflineTtsVitsModelConfig(
            model: directory.appendingPathComponent(modelName).path,
            lexicon: usesLexicon ? lexicon.path : "",
            tokens: tokens.path,
            dataDir: espeakData?.path ?? "",
            noiseScale: Self.noiseScale,
            noiseScaleW: Self.noiseScaleW
        )
        let model = sherpaOnnxOfflineTtsModelConfig(vits: vits, numThreads: 2, debug: 0, provider: "cpu")
        var config = sherpaOnnxOfflineTtsConfig(model: model, ruleFsts: ruleFSTs)

        let wrapper = SherpaOnnxOfflineTtsWrapper(config: &config)
        guard wrapper.tts != nil else { throw SherpaEngineError.couldNotLoad }

        tts = wrapper
        loadedDirectory = directory
        loadedFamily = .piper
        return wrapper
    }

    /// Kokoro's multilingual model: one network, one table of speakers, and
    /// per-language text front ends (an English lexicon, Mandarin grammars and
    /// dictionary, espeak-ng for the rest). Its language is part of the
    /// configuration, so a voice in another language reloads the model.
    private func loadKokoro(at directory: URL, language: String) throws -> SherpaOnnxOfflineTtsWrapper {
        func file(_ name: String) throws -> String {
            let url = directory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { throw SherpaEngineError.missingFile(name) }
            return url.path
        }

        let espeakData = try Self.sharedEspeakData(copyingFrom: directory.appendingPathComponent("espeak-ng-data"))
        let english = language == "en-gb" ? "lexicon-gb-en.txt" : "lexicon-us-en.txt"
        let ruleFSTs = try ["phone-zh.fst", "date-zh.fst", "number-zh.fst"].map(file).joined(separator: ",")

        let kokoro = sherpaOnnxOfflineTtsKokoroModelConfig(
            model: try file("model.onnx"),
            voices: try file("voices.bin"),
            tokens: try file("tokens.txt"),
            dataDir: espeakData.path,
            dictDir: try file("dict"),
            lexicon: try [english, "lexicon-zh.txt"].map(file).joined(separator: ","),
            // sherpa-onnx has no "en-gb" front end: British English is the
            // English one with the British lexicon.
            lang: language == "en-gb" ? "en-us" : language
        )
        let model = sherpaOnnxOfflineTtsModelConfig(kokoro: kokoro, numThreads: 2, debug: 0, provider: "cpu")
        var config = sherpaOnnxOfflineTtsConfig(model: model, ruleFsts: ruleFSTs)

        let wrapper = SherpaOnnxOfflineTtsWrapper(config: &config)
        guard wrapper.tts != nil else { throw SherpaEngineError.couldNotLoad }

        tts = wrapper
        loadedDirectory = directory
        loadedFamily = .kokoro(language: language)
        return wrapper
    }

    /// Supertonic: four networks (int8), a config, a character table and the
    /// speakers' voice styles. No espeak-ng or lexicon: it reads characters.
    private func loadSupertonic(at directory: URL, family: VoicePack.Family) throws -> SherpaOnnxOfflineTtsWrapper {
        func file(_ name: String) throws -> String {
            let url = directory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { throw SherpaEngineError.missingFile(name) }
            return url.path
        }

        let supertonic = sherpaOnnxOfflineTtsSupertonicModelConfig(
            durationPredictor: try file("duration_predictor.int8.onnx"),
            textEncoder: try file("text_encoder.int8.onnx"),
            vectorEstimator: try file("vector_estimator.int8.onnx"),
            vocoder: try file("vocoder.int8.onnx"),
            ttsJson: try file("tts.json"),
            unicodeIndexer: try file("unicode_indexer.bin"),
            voiceStyle: try file("voice.bin")
        )
        let model = sherpaOnnxOfflineTtsModelConfig(numThreads: 2, debug: 0, provider: "cpu", supertonic: supertonic)
        var config = sherpaOnnxOfflineTtsConfig(model: model)

        let wrapper = SherpaOnnxOfflineTtsWrapper(config: &config)
        guard wrapper.tts != nil else { throw SherpaEngineError.couldNotLoad }

        tts = wrapper
        loadedDirectory = directory
        loadedFamily = family
        return wrapper
    }
}

nonisolated enum WAVEncoder {
    /// 16-bit mono PCM WAV, which `AVAudioPlayer` plays directly.
    static func data(from samples: [Float], sampleRate: Int) -> Data {
        let byteCount = samples.count * 2
        var data = Data(capacity: 44 + byteCount)

        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))  // PCM
        append(UInt16(1))  // mono
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(byteCount))

        for sample in samples {
            append(Int16(max(-1, min(1, sample)) * Float(Int16.max)))
        }
        return data
    }
}
