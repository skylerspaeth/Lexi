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

    /// The kind of model, as it is called by its makers: a proper name, so it
    /// is never translated.
    var modelName: String {
        switch family {
        case .piper: "Piper"
        case .kokoro: "Kokoro"
        case .supertonic: "Supertonic"
        }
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

    /// Languages whose varieties are really separate languages (Mandarin and
    /// Cantonese), so the name says which one ("Chinese (Mandarin)"). Dialects
    /// of one language (Arabic) are not named. Norwegian is, as an exception:
    /// its voice is Bokmål only and may not read Nynorsk (see TODO.md).
    /// Whole names are localized in the string packs, since the system has none.
    private static let variantLanguages: Set<String> = ["zh", "no"]

    static func languageName(for baseLanguage: String) -> String {
        if variantLanguages.contains(baseLanguage) {
            return AppStrings.localized("language.name.\(baseLanguage)")
        }
        return (Locale.current.localizedString(forLanguageCode: baseLanguage) ?? baseLanguage).localizedCapitalized
    }

    /// The voices a deck can choose from for a language: its default voice
    /// first, then the rest in catalog order.
    static func voices(forLanguage baseLanguage: String) -> [VoicePack] {
        let all = catalog.filter { $0.baseLanguage == baseLanguage }
        guard let first = defaultVoiceIDs[baseLanguage], let index = all.firstIndex(where: { $0.id == first }) else {
            return all
        }
        return [all[index]] + all[..<index] + all[(index + 1)...]
    }

    /// The voice a language gets without being asked. This is the single place
    /// to rank voices (a per-language "first class" voice): name one here, and
    /// everything that falls back to the default follows. A language not named
    /// gets the first voice listed for it.
    private static let defaultVoiceIDs = ["en": "\(kokoroModelID)-af_heart"]

    static func defaultPack(forLanguage baseLanguage: String) -> VoicePack? {
        voices(forLanguage: baseLanguage).first
    }

    /// The voice a deck uses: the one with `voiceID`, if it speaks the deck's
    /// language, and otherwise the language's default voice. Nil when the deck
    /// has no language.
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
        pack("no_NO", "talesyntese", "medium", "CC0", 67, .male, displayName: "Ola"),
        pack("sq_AL", "edon", "medium", "CC0", 67, .male),

        // Kokoro-82M voices (one multilingual model, Apache 2.0): Mandarin,
        // which Supertonic lacks, and two English voices that beat Supertonic's
        // by ear. Speaker IDs are the model's own: see its `id2speaker`
        // metadata. The gender is the second letter of its name.
        kokoro("en", "af_heart", 3, "en-us", displayName: "Amelia"),
        kokoro("en", "am_michael", 16, "en-us", displayName: "Michael"),
        kokoro("zh-CN", "zf_xiaoni", 46, "zh"),
        kokoro("zh-CN", "zf_xiaoxiao", 47, "zh"),
        kokoro("zh-CN", "zf_xiaoyi", 48, "zh"),
        kokoro("zh-CN", "zm_yunjian", 49, "zh"),
        kokoro("zh-CN", "zm_yunyang", 52, "zh"),
    ]

    /// The voices of every engine. Supertonic is preferred, so a language it
    /// speaks has only its voices, except English, where Kokoro's two are
    /// better and listed first (so they are English's default).
    static let catalog: [VoicePack] = otherVoices + supertonicVoices

    /// Supertonic 3 voices (one multilingual model with ten speakers, F1-F5
    /// and M1-M5, under the OpenRAIL-M license). Any speaker can read any of
    /// its 31 languages, so a voice is a speaker for a language. Only the
    /// languages Lexi supports are listed: see CLAUDE.md for the others.
    private static let supertonicVoices: [VoicePack] = [
        supertonic("ru", "F1", "Anastasia"), supertonic("ru", "M1", "Dmitry"),
        supertonic("ko", "F1", "Seo-yeon"), supertonic("ko", "M1", "Min-jun"),
        supertonic("ar", "F1", "Fatima"), supertonic("ar", "M1", "Abdullah"),
        supertonic("tr", "F1", "Elif"), supertonic("tr", "M1", "Mehmet"),
        supertonic("en", "F1", "Olivia"), supertonic("en", "M1", "Oliver"),
        supertonic("de", "F1", "Hannah"), supertonic("de", "M1", "Lukas"),
        supertonic("fr", "F1", "Léa"), supertonic("fr", "M1", "Louis"),
        supertonic("es", "F1", "Lucía"), supertonic("es", "M1", "Pablo"),
        supertonic("it", "F1", "Giulia"), supertonic("it", "M1", "Marco"),
        supertonic("nl", "F1", "Emma"), supertonic("nl", "M1", "Daan"),
        supertonic("pt", "F1", "Inês"), supertonic("pt", "M1", "João"),
        supertonic("sv", "F1", "Astrid"), supertonic("sv", "M1", "Erik"),
        supertonic("hu", "F1", "Zsófia"), supertonic("hu", "M1", "Bence"),
        supertonic("hi", "F1", "Priya"), supertonic("hi", "M1", "Arjun"),
        supertonic("ja", "F1", "Yui"), supertonic("ja", "M1", "Haruto"),
    ]

    /// The multilingual Kokoro model sherpa-onnx ships, shared by all its voices.
    private static let kokoroModelID = "kokoro-multi-lang-v1_0"

    /// The multilingual Supertonic 3 model (int8) sherpa-onnx ships.
    private static let supertonicModelID = "sherpa-onnx-supertonic-3-tts-int8-2026-05-11"

    /// `name` is the model's own speaker name: "F1" to "F5" (speakers 0 to 4,
    /// female) and "M1" to "M5" (5 to 9, male). `language` is a base code.
    /// `displayName` is a given name of the matching gender from the country
    /// where the language originated, which is what the user sees.
    private static func supertonic(_ language: String, _ name: String, _ displayName: String) -> VoicePack {
        let number = Int(name.dropFirst())! - 1
        let isMale = name.first == "M"
        return VoicePack(
            id: "\(supertonicModelID)-\(name)-\(language)",
            modelID: supertonicModelID,
            family: .supertonic(language: language),
            speakerID: number + (isMale ? 5 : 0),
            gender: isMale ? .male : .female,
            speakerName: displayName,
            languageCode: language,
            license: "OpenRAIL-M",
            downloadMegabytes: 124
        )
    }

    /// `name` is the model's own speaker name ("af_heart"): a language letter,
    /// a gender letter, and the voice's name.
    private static func kokoro(
        _ languageCode: String, _ name: String, _ speakerID: Int, _ language: String, displayName: String? = nil
    ) -> VoicePack {
        VoicePack(
            id: "\(kokoroModelID)-\(name)",
            modelID: kokoroModelID,
            family: .kokoro(language: language),
            speakerID: speakerID,
            gender: name.dropFirst().first == "m" ? .male : .female,
            speakerName: displayName ?? name.drop { $0 != "_" }.dropFirst().capitalized,
            languageCode: languageCode,
            license: "Apache 2.0",
            downloadMegabytes: 345
        )
    }

    /// `locale` is as sherpa-onnx names it ("ru_RU"), the tag we keep is the
    /// BCP 47 form ("ru-RU").
    private static func pack(
        _ locale: String, _ speaker: String, _ tier: String, _ license: String, _ megabytes: Int, _ gender: Gender,
        displayName: String? = nil
    ) -> VoicePack {
        let id = "vits-piper-\(locale)-\(speaker)-\(tier)"
        return VoicePack(
            id: id,
            modelID: id,
            family: .piper,
            speakerID: 0,
            gender: gender,
            speakerName: displayName ?? speaker.split(separator: "_").map { $0.capitalized }.joined(separator: " "),
            languageCode: locale.replacingOccurrences(of: "_", with: "-"),
            license: license,
            downloadMegabytes: megabytes
        )
    }
}
