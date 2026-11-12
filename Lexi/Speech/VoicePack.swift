//
//  VoicePack.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/13/26.
//

import Foundation

/// A neural voice a deck can speak with. Its model is packaged by sherpa-onnx
/// and fetched when a deck needs that voice rather than shipped in the app.
/// A Piper model holds one voice; a Kokoro model holds many (one per speaker),
/// so several voices can share a single download.
nonisolated struct VoicePack: Identifiable, Hashable, Sendable {
    /// How the voice sounds, shown after its name so voices can be told apart.
    enum Gender: Hashable, Sendable {
        case male, female
    }

    /// The kinds of model the engine can run.
    enum Family: Hashable, Sendable {
        case piper
        /// `language` is the code Kokoro's text front end wants ("en-us", "pt-br").
        case kokoro(language: String)
        /// `language` is the code the model is told to read the text as ("ru").
        case supertonic(language: String)
    }

    /// Identifies the voice, e.g. "vits-piper-ru_RU-denis-medium". For a Piper
    /// voice this is also its model's folder name.
    let id: String
    /// The folder name of the model archive this voice comes from, which is
    /// what gets downloaded and installed. Voices of one Kokoro model share it.
    let modelID: String
    let family: Family
    /// The speaker to ask a multi-speaker model for; 0 for a Piper voice.
    let speakerID: Int
    let gender: Gender
    /// The voice's own name. A proper name, so it is never translated.
    let speakerName: String
    /// BCP 47 language tag the voice speaks.
    let languageCode: String
    /// The license the voice's author released it under, for credit.
    let license: String
    /// The size of the model's download, rounded to megabytes.
    let downloadMegabytes: Int

    /// Where Lexi's mirror of the voice models lives. Each is sherpa-onnx's
    /// model repacked as a zip, which iOS can unpack; the Lexi-VoiceModels
    /// repository's `mirror.py` keeps it up to date.
    static let mirrorBaseURL = "https://github.com/skylerspaeth/Lexi-VoiceModels/releases/download/models"

    var archiveURL: URL {
        URL(string: "\(Self.mirrorBaseURL)/\(modelID).zip")!
    }

    /// Whether the voice's model holds several voices, so its name in
    /// Settings is the model's rather than one voice's.
    var isSharedModel: Bool {
        if case .piper = family { false } else { true }
    }

    /// The kind of model, as it is called by its makers: a proper name, so it
    /// is never translated.
    var modelName: String {
        switch family {
        case .piper: "Piper"
        case .kokoro: "Kokoro"
        case .supertonic: "Supertonic"
        }
    }

    /// Where the voice comes from and the terms it is under, as shown to the
    /// user: "Piper (CC0)".
    var sourceAndLicense: String {
        "\(modelName) (\(license))"
    }

    var downloadBytes: Int64 {
        Int64(downloadMegabytes) * 1_000_000
    }

    /// The language without its region: "ru" for "ru-RU". This is what a deck
    /// stores as its voice language.
    var baseLanguage: String {
        String(languageCode.prefix { $0 != "-" })
    }

    /// The region part of the language tag: "BE" for "nl-BE".
    var regionCode: String? {
        languageCode.split(separator: "-").dropFirst().first.map(String.init)
    }

    /// The region's name in the user's own language ("Belgium"), from the
    /// system, so it needs no strings of its own.
    var regionName: String? {
        regionCode.flatMap { Locale.current.localizedString(forRegionCode: $0) }
    }

    /// The language's name in the user's own language ("Russian", "русский"),
    /// from the system, so it needs no strings of its own.
    var languageName: String {
        Self.languageName(for: baseLanguage)
    }

    /// A line that tells this voice apart from its language's others: the
    /// region, when the language has voices from several.
    var detail: String? {
        Self.voices(forLanguage: baseLanguage).contains { $0.regionCode != regionCode } ? regionName : nil
    }

    /// A clip of the voice saying a short greeting in its own language, shipped
    /// in the app so a voice can be heard before it is downloaded. Made by
    /// `scripts/generate-voice-samples.py`.
    var sampleURL: URL? {
        Bundle.main.url(forResource: id, withExtension: "m4a")
    }

    static func languageName(for baseLanguage: String) -> String {
        (Locale.current.localizedString(forLanguageCode: baseLanguage) ?? baseLanguage).localizedCapitalized
    }

    /// The voices a deck can choose from for a language, best first.
    static func voices(forLanguage baseLanguage: String) -> [VoicePack] {
        catalog.filter { $0.baseLanguage == baseLanguage }
    }

    /// The voice a language gets without being asked: its only one. A
    /// language with several leaves the choice to the user, so that picking
    /// the language doesn't download a voice they haven't looked at.
    static func defaultPack(forLanguage baseLanguage: String) -> VoicePack? {
        let voices = voices(forLanguage: baseLanguage)
        return voices.count == 1 ? voices[0] : nil
    }

    /// The voice a deck uses: the one with `voiceID`, if it speaks the deck's
    /// language, and otherwise the language's only voice. Nil when the deck
    /// has no language, or has one with several voices and hasn't chosen.
    static func resolve(languageCode: String?, voiceID: String?) -> VoicePack? {
        guard let languageCode else { return nil }
        if let voiceID, let pack = voices(forLanguage: languageCode).first(where: { $0.id == voiceID }) {
            return pack
        }
        return defaultPack(forLanguage: languageCode)
    }

    /// Every language a voice exists for, as base codes, in the order they
    /// should be listed to the user (by their displayed name).
    static var languages: [String] {
        var seen = Set<String>()
        return catalog.map(\.baseLanguage)
            .filter { seen.insert($0).inserted }
            .sorted { languageName(for: $0).localizedCaseInsensitiveCompare(languageName(for: $1)) == .orderedAscending }
    }

    // MARK: - Catalog

    /// For each language, only the voices of the best quality tier that has any
    /// we can use (Piper's tiers run x_low, low, medium, high). A voice is left
    /// out if its license restricts commercial use, requires derivatives to be
    /// shared alike, is copyleft, or is unstated, or if it is a novelty voice
    /// (a game character, say) rather than a natural one for learning from.
    /// Full-precision models; the int8 and fp16 builds are smaller and could be
    /// tried later.
    private static let otherVoices: [VoicePack] = [
        // Piper voices. Only those whose bundled sample passed a listening test.
        // The aim is at least one male and one female voice per language.
        // Only languages Supertonic does not speak: it is better wherever it can.
        pack("no_NO", "talesyntese", "medium", "CC0", 67, .male),
        pack("sq_AL", "edon", "medium", "CC0", 67, .male),

        // Kokoro-82M voices (one multilingual model, Apache 2.0), for Mandarin,
        // which Supertonic lacks. Speaker IDs are the model's own: see its
        // `id2speaker` metadata. The gender is the second letter of its name.
        kokoro("zh-CN", "zf_xiaoni", 46, "zh"),
        kokoro("zh-CN", "zf_xiaoxiao", 47, "zh"),
        kokoro("zh-CN", "zf_xiaoyi", 48, "zh"),
        kokoro("zh-CN", "zm_yunjian", 49, "zh"),
        kokoro("zh-CN", "zm_yunyang", 52, "zh"),
    ]

    /// The voices of every engine. Supertonic is preferred, so a language it
    /// speaks has only its voices; the others cover what it lacks.
    static let catalog: [VoicePack] = supertonicVoices + otherVoices

    /// Supertonic 3 voices (one multilingual model with ten speakers, F1-F5
    /// and M1-M5, under the OpenRAIL-M license). Any speaker can read any of
    /// its 31 languages, so a voice is a speaker for a language. Only the
    /// languages Lexi supports are listed: see CLAUDE.md for the others.
    private static let supertonicVoices: [VoicePack] = [
        supertonic("ru", "F1"), supertonic("ru", "M1"),
        supertonic("ko", "F1"), supertonic("ko", "M1"),
        supertonic("ar", "F1"), supertonic("ar", "M1"),
        supertonic("tr", "F1"), supertonic("tr", "M1"),
        supertonic("en", "F1"), supertonic("en", "M1"),
        supertonic("de", "F1"), supertonic("de", "M1"),
        supertonic("fr", "F1"), supertonic("fr", "M1"),
        supertonic("es", "F1"), supertonic("es", "M1"),
        supertonic("it", "F1"), supertonic("it", "M1"),
        supertonic("nl", "F1"), supertonic("nl", "M1"),
        supertonic("pt", "F1"), supertonic("pt", "M1"),
        supertonic("sv", "F1"), supertonic("sv", "M1"),
        supertonic("hu", "F1"), supertonic("hu", "M1"),
        supertonic("hi", "F1"), supertonic("hi", "M1"),
        supertonic("ja", "F1"), supertonic("ja", "M1"),
    ]

    /// The multilingual Kokoro model sherpa-onnx ships, shared by all its voices.
    private static let kokoroModelID = "kokoro-multi-lang-v1_0"

    /// The multilingual Supertonic 3 model (int8) sherpa-onnx ships.
    private static let supertonicModelID = "sherpa-onnx-supertonic-3-tts-int8-2026-05-11"

    /// `name` is the model's own speaker name: "F1" to "F5" (speakers 0 to 4,
    /// female) and "M1" to "M5" (5 to 9, male). `language` is a base code.
    private static func supertonic(_ language: String, _ name: String) -> VoicePack {
        let number = Int(name.dropFirst())! - 1
        let isMale = name.first == "M"
        return VoicePack(
            id: "\(supertonicModelID)-\(name)-\(language)",
            modelID: supertonicModelID,
            family: .supertonic(language: language),
            speakerID: number + (isMale ? 5 : 0),
            gender: isMale ? .male : .female,
            speakerName: name,
            languageCode: language,
            license: "OpenRAIL-M",
            downloadMegabytes: 124
        )
    }

    /// `name` is the model's own speaker name ("af_heart"): a language letter,
    /// a gender letter, and the voice's name.
    private static func kokoro(_ languageCode: String, _ name: String, _ speakerID: Int, _ language: String) -> VoicePack {
        VoicePack(
            id: "\(kokoroModelID)-\(name)",
            modelID: kokoroModelID,
            family: .kokoro(language: language),
            speakerID: speakerID,
            gender: name.dropFirst().first == "m" ? .male : .female,
            speakerName: name.drop { $0 != "_" }.dropFirst().capitalized,
            languageCode: languageCode,
            license: "Apache 2.0",
            downloadMegabytes: 345
        )
    }

    /// `locale` is as sherpa-onnx names it ("ru_RU"), the tag we keep is the
    /// BCP 47 form ("ru-RU").
    private static func pack(
        _ locale: String, _ speaker: String, _ tier: String, _ license: String, _ megabytes: Int, _ gender: Gender
    ) -> VoicePack {
        let id = "vits-piper-\(locale)-\(speaker)-\(tier)"
        return VoicePack(
            id: id,
            modelID: id,
            family: .piper,
            speakerID: 0,
            gender: gender,
            speakerName: speaker.split(separator: "_").map { $0.capitalized }.joined(separator: " "),
            languageCode: locale.replacingOccurrences(of: "_", with: "-"),
            license: license,
            downloadMegabytes: megabytes
        )
    }
}
