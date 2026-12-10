//
//  AppStrings.swift
//  Lexi
//
//  Created by Codex on 5/26/26.
//

import Foundation
import SwiftUI

nonisolated enum AppStrings {
    /// "x cards in this deck", pluralised per language in
    /// `Localizable.stringsdict`.
    static func cardCountFooter(_ count: Int) -> String {
        String(format: NSLocalizedString("cards.count.footer", comment: ""), count)
    }

    /// "Downloading <model> voice model"; model names are never translated.
    static func homeVoiceDownloadTitle(_ modelName: String) -> String {
        String(format: localized("home.voiceDownload.title"), modelName)
    }

    static func homeVoiceDownloadOffline(_ modelName: String) -> String {
        String(format: localized("home.voiceDownload.offline"), modelName)
    }

    static func homeVoiceDownloadUnreachable(_ modelName: String) -> String {
        String(format: localized("home.voiceDownload.unreachable"), modelName)
    }

    static let homeVoiceDownloadDismiss: LocalizedStringKey = "home.voiceDownload.dismiss"

    /// "Importing “<deck>”"
    static func homeDeckImportTitle(_ deckName: String) -> String {
        String(format: localized("home.deckImport.title"), deckName)
    }

    static func homeDeckImportSaving(_ deckName: String) -> String {
        String(format: localized("home.deckImport.saving"), deckName)
    }

    /// The deck's name, then the reason.
    static func homeDeckImportFailed(_ deckName: String, _ reason: String) -> String {
        String(format: localized("home.deckImport.failed"), deckName, reason)
    }

    static func deleteDeckConfirmationMessage(deckName: String) -> String {
        String(format: localized("decks.delete.confirmation.message"), deckName)
    }

    /// "Add x cards" in the "Learn More New Cards" confirmation, pluralised per language.
    static func addMoreNewCardsTitle(_ count: Int) -> String {
        String(format: NSLocalizedString("practice.learnMore.add", comment: ""), count)
    }

    /// "x cards left" in Practice, pluralised per language.
    static func practiceRemainingTitle(_ count: Int) -> String {
        String(format: NSLocalizedString("practice.remaining.count", comment: ""), count)
    }

    /// "Delete x cards?", pluralised per language.
    static func deleteCardsConfirmationTitle(_ count: Int) -> String {
        String(format: NSLocalizedString("cards.delete.selected.title", comment: ""), count)
    }

    /// "Showing x of y cards in this deck.", for when a filter narrows the
    /// list. Pluralised on the deck's total in `Localizable.stringsdict`.
    static func filteredCardCountFooter(showing: Int, total: Int) -> String {
        String(format: NSLocalizedString("cards.filtered.footer", comment: ""), showing, total)
    }

    /// The streak tile's label, which sits under a day count, so the noun
    /// has to agree with it ("день" / "дня" / "дней"). Pluralised per
    /// language in `Localizable.stringsdict`.
    static func streakLabel(days: Int) -> String {
        String(format: NSLocalizedString("home.streak.label", comment: ""), days)
    }

    /// Short stat-tile units. The abbreviations differ by language, so the
    /// whole pattern is localized instead of appending an English "m", "h"
    /// or "k".
    static func shortMinutes(_ minutes: Int) -> String {
        String(format: localized("stat.minutes.short"), minutes)
    }

    static func shortHours(_ hours: Int) -> String {
        String(format: localized("stat.hours.short"), hours)
    }

    static func shortHoursAndMinutes(hours: Int, minutes: Int) -> String {
        String(format: localized("stat.hoursMinutes.short"), hours, minutes)
    }

    /// An interval on a rating button or countdown, like "1.5mo".
    static func shortInterval(_ unit: ReviewIntervalFormatter.Unit, _ amount: String) -> String {
        String(format: localized("interval.\(unit.rawValue).short"), amount)
    }

    static func shortThousands(_ formattedNumber: String) -> String {
        String(format: localized("stat.thousands.short"), formattedNumber)
    }

    static let voiceSettingsTitle: LocalizedStringKey = "settings.voice.title"
    static let voiceModelsUsedByTitle: LocalizedStringKey = "voiceModels.usedBy"
    static let voiceModelsMultiLanguageTitle: LocalizedStringKey = "voiceModels.multiLanguage"
    static let voiceModelsTitle: LocalizedStringKey = "voiceModels.title"
    static let voiceModelsFooter: LocalizedStringKey = "voiceModels.footer"
    static let voiceModelsEmptyTitle: LocalizedStringKey = "voiceModels.empty"
    static let voiceModelsUnusedTitle: LocalizedStringKey = "voiceModels.unused"
    static let voiceModelsSizeTitle: LocalizedStringKey = "voiceModels.size"
    static let voiceModelsLicenseTitle: LocalizedStringKey = "voiceModels.license"
    static let deckVoiceStateDownloaded: LocalizedStringKey = "decks.voice.state.downloaded"
    static let deckVoiceStateDeleted: LocalizedStringKey = "decks.voice.state.deleted"
    static let deckVoiceStateDownloading: LocalizedStringKey = "decks.voice.state.downloading"
    static let deckVoiceStateFailed: LocalizedStringKey = "decks.voice.state.failed"
    static let deckVoiceStateRetry: LocalizedStringKey = "decks.voice.state.retry"
    static let deckVoiceStateWaiting: LocalizedStringKey = "decks.voice.state.waiting"
    static let deckVoiceStateAfterCreation: LocalizedStringKey = "decks.voice.state.afterCreation"
    static let deckVoicePlaySampleTitle: LocalizedStringKey = "decks.voice.sample.play"
    static let deckVoiceStopSampleTitle: LocalizedStringKey = "decks.voice.sample.stop"

    /// A voice's name followed by its gender in parentheses: "Michael (Male)".
    /// The gender word agrees with "voice" (masculine in Russian), and the
    /// whole pattern is localized since punctuation and order can vary.
    static func voiceName(speaker: String, gender: VoicePack.Gender) -> String {
        let word = localized(gender == .male ? "decks.voice.gender.male" : "decks.voice.gender.female")
        return String(format: localized("decks.voice.name"), speaker, word)
    }
    static let generateVoiceRetryTitle: LocalizedStringKey = "generate.voice.retry"

    /// Names the deck the deck-specific stats describe. A whole sentence with
    /// a positional placeholder, since word order varies by language.
    static func statsDeckFooter(deckName: String) -> String {
        String(format: localized("stats.section.deck.footer"), deckName)
    }

    static let appName: LocalizedStringKey = "app.name"
    static let homeTab: LocalizedStringKey = "tab.home"
    static let addWordTitle: LocalizedStringKey = "addWord.title"
    static let practiceTitle: LocalizedStringKey = "practice.title"
    static let decksTitle: LocalizedStringKey = "decks.title"
    static let cardsTitle: LocalizedStringKey = "cards.title"
    static let cardInfoTitle: LocalizedStringKey = "cardInfo.title"
    static let reviewHistoryTitle: LocalizedStringKey = "reviewHistory.title"
    static let reviewSummaryTitle: LocalizedStringKey = "reviewSummary.title"
    static let reviewHistoryTimeOnCard: LocalizedStringKey = "reviewHistory.timeOnCard"
    static let reviewHistorySinceLast: LocalizedStringKey = "reviewHistory.sinceLast"
    static let reviewHistoryNextDue: LocalizedStringKey = "reviewHistory.nextDue"
    static let reviewHistoryEmpty: LocalizedStringKey = "reviewHistory.empty"
    /// A history chip read aloud: "Good, 10d" or "Good, 10d, chosen".
    static func reviewHistoryChip(_ rating: String, _ interval: String, isChosen: Bool) -> String {
        String(format: localized(isChosen ? "reviewHistory.chip.chosen" : "reviewHistory.chip"), rating, interval)
    }
    static let editCardTitle: LocalizedStringKey = "editCard.title"
    static let settingsTitle: LocalizedStringKey = "settings.title"
    static let allDecksTitle: LocalizedStringKey = "decks.all.title"
    static let recentDecksTitle: LocalizedStringKey = "decks.recent.title"
    static let deleteDeckTitle: LocalizedStringKey = "decks.delete.title"
    static let deleteDeckConfirmationTitle: LocalizedStringKey = "decks.delete.confirmation.title"
    static let deckNameTitle: LocalizedStringKey = "decks.name.title"
    static let deckEmojiTitle: LocalizedStringKey = "decks.emoji.title"
    static let deckNameAndIconSectionTitle: LocalizedStringKey = "decks.nameAndIcon.title"
    static let importAsSectionTitle: LocalizedStringKey = "decks.importAs.title"
    static let editDeckTitle: LocalizedStringKey = "decks.edit.title"
    static let deleteCardTitle: LocalizedStringKey = "cards.delete.title"
    static let selectCardsTitle: LocalizedStringKey = "cards.select.title"
    static let newCardsPerDayTitle: LocalizedStringKey = "decks.newCardsPerDay.title"
    static let newCardsPerDayFooter: LocalizedStringKey = "decks.newCardsPerDay.footer"
    static let newCardsPerDayPausedFooter: LocalizedStringKey = "decks.newCardsPerDay.footer.paused"
    static let learnMoreTitle: LocalizedStringKey = "practice.learnMore.title"
    static let learnMoreConfirmationTitle: LocalizedStringKey = "practice.learnMore.confirmation.title"
    static let learnMoreConfirmationMessage: LocalizedStringKey = "practice.learnMore.confirmation.message"
    static let deleteCardsConfirmationMessage: LocalizedStringKey = "cards.delete.selected.message"
    static let noCardsTitle: LocalizedStringKey = "cards.empty.title"
    static let noMatchingCardsTitle: LocalizedStringKey = "cards.empty.noMatches.title"
    static let viewCardsTitle: LocalizedStringKey = "cards.view.title"
    static let switchAndViewCardsTitle: LocalizedStringKey = "cards.switchAndView.title"
    static let totalCardsTitle: LocalizedStringKey = "cards.total.title"
    static let cardsWithMediaTitle: LocalizedStringKey = "cards.withMedia.title"
    static let deckManagementTitle: LocalizedStringKey = "decks.management.title"
    static let searchCardsPrompt: LocalizedStringKey = "cards.search.prompt"
    static let filterTitle: LocalizedStringKey = "cards.filter.title"
    static let filterModeTitle: LocalizedStringKey = "cards.filter.mode"
    static let filterIncludeTitle: LocalizedStringKey = "cards.filter.include"
    static let filterExcludeTitle: LocalizedStringKey = "cards.filter.exclude"
    static let filterAllCardsTitle: LocalizedStringKey = "cards.filter.all"
    static let hasAudioTitle: LocalizedStringKey = "cards.filter.hasAudio"
    static let hasImageTitle: LocalizedStringKey = "cards.filter.hasImage"
    static let hasAnyMediaTitle: LocalizedStringKey = "cards.filter.hasAnyMedia"
    static let sortTitle: LocalizedStringKey = "cards.sort.title"
    static let sortAndFilterTitle: LocalizedStringKey = "cards.sortAndFilter.title"
    static let sortAlphabeticalTitle: LocalizedStringKey = "cards.sort.alphabetical.title"
    static let sortLastPracticedTitle: LocalizedStringKey = "cards.sort.lastPracticed.title"
    static let sortDateCreatedTitle: LocalizedStringKey = "cards.sort.dateCreated.title"
    static let totalTitle: LocalizedStringKey = "home.total.title"
    static let laterTodayTitle: LocalizedStringKey = "home.laterToday.title"
    static let nowTitle: LocalizedStringKey = "home.now.title"
    static let streakTitle: LocalizedStringKey = "home.streak.title"
    static let cardsStudiedTitle: LocalizedStringKey = "home.cardsStudied.title"
    static let newCardsTitle: LocalizedStringKey = "home.newCards.title"
    static let deckCompletionTitle: LocalizedStringKey = "home.deckCompletion.title"
    static let timeTodayTitle: LocalizedStringKey = "home.timeToday.title"
    static let timeWeekTitle: LocalizedStringKey = "home.timeWeek.title"
    static let timeAllTimeTitle: LocalizedStringKey = "home.timeAllTime.title"
    static let frontTextTitle: LocalizedStringKey = "addWord.front.title"
    static let frontTextPrompt: LocalizedStringKey = "addWord.front.prompt"
    static let backTextTitle: LocalizedStringKey = "addWord.back.title"
    static let addWordFrontSectionTitle: LocalizedStringKey = "addWord.section.front"
    static let addWordBackSectionTitle: LocalizedStringKey = "addWord.section.back"
    static let meaningFieldTitle: LocalizedStringKey = "addWord.field.meaning"
    static let contextFieldPrompt: LocalizedStringKey = "addWord.back.context.prompt"
    /// "Next card in 10m": the interval comes from `ReviewIntervalFormatter`.
    static func practiceNextCard(in interval: String) -> String {
        String(format: localized("practice.nextCard"), interval)
    }
    static let practiceEmptyTitle: LocalizedStringKey = "practice.empty.title"
    static let practiceCaughtUpTitle: LocalizedStringKey = "practice.caughtUp.title"
    static let practiceEmptyDeckHint: LocalizedStringKey = "practice.empty.hint"
    static let showAnswerTitle: LocalizedStringKey = "practice.showAnswer.title"
    static let noAnswerTitle: LocalizedStringKey = "practice.noAnswer.title"
    static let practicePlayAudioTitle: LocalizedStringKey = "practice.playAudio.title"
    static let saveTitle: LocalizedStringKey = "action.save"
    static let cancelTitle: LocalizedStringKey = "action.cancel"
    static let copyTitle: LocalizedStringKey = "action.copy"
    static let translateTitle: LocalizedStringKey = "action.translate"
    static let editTitle: LocalizedStringKey = "action.edit"
    static let doneTitle: LocalizedStringKey = "action.done"
    static let deleteTitle: LocalizedStringKey = "action.delete"
    static let discardTitle: LocalizedStringKey = "action.discard"
    static let okTitle: LocalizedStringKey = "action.ok"
    static let debugTitle: LocalizedStringKey = "settings.debug.title"
    static let homeScreenSettingsTitle: LocalizedStringKey = "settings.homeScreen.title"
    static let tileStyleTitle: LocalizedStringKey = "tileStyle.title"
    static let tileStyleSampleNote: LocalizedStringKey = "tileStyle.sampleNote"
    static let tileStyleUse: LocalizedStringKey = "tileStyle.use"
    static let tileStyleInUse: LocalizedStringKey = "tileStyle.inUse"
    static let debugModeTitle: LocalizedStringKey = "settings.debugMode.title"
    static let debugModeFooter: LocalizedStringKey = "settings.debugMode.footer"
    static let practiceSettingsTitle: LocalizedStringKey = "settings.practice.title"
    static let showFrontTextOnBackTitle: LocalizedStringKey = "settings.showFrontTextOnBack.title"
    static let showFrontTextOnBackFooter: LocalizedStringKey = "settings.showFrontTextOnBack.footer"
    static let autoPlayAudioTitle: LocalizedStringKey = "settings.autoPlayAudio.title"
    static let autoPlayAudioFooter: LocalizedStringKey = "settings.autoPlayAudio.footer"
    static let dayStartHourTitle: LocalizedStringKey = "settings.dayStartHour.title"
    static let dayStartHourFooter: LocalizedStringKey = "settings.dayStartHour.footer"
    static let cardFontSizeTitle: LocalizedStringKey = "settings.cardFontSize.title"
    static let cardFontSizePrimaryFooter: LocalizedStringKey = "settings.cardFontSize.footer.primary"
    static let cardFontSizeSecondaryFooter: LocalizedStringKey = "settings.cardFontSize.footer.secondary"
    static let primaryCardFontSizeTitle: LocalizedStringKey = "settings.cardFontSize.primary.title"
    static let secondaryCardFontSizeTitle: LocalizedStringKey = "settings.cardFontSize.secondary.title"
    static let iCloudSyncTitle: LocalizedStringKey = "settings.icloudSync.title"
    static let syncStatusTitle: LocalizedStringKey = "settings.syncStatus.title"
    static let iCloudSyncFooter: LocalizedStringKey = "settings.icloudSync.footer"
    static let versionTitle: LocalizedStringKey = "settings.version.title"
    static let aboutTitle: LocalizedStringKey = "settings.about.title"
    static let aboutFooter: LocalizedStringKey = "settings.about.footer"
    static let sourceCodeTitle: LocalizedStringKey = "settings.about.sourceCode"
    static let voiceLicensesTitle: LocalizedStringKey = "settings.about.voiceLicenses"
    static let fsrsPhaseTitle: LocalizedStringKey = "debug.fsrs.phase.title"
    static let fsrsDueTitle: LocalizedStringKey = "debug.fsrs.due.title"
    static let fsrsScheduledDaysTitle: LocalizedStringKey = "debug.fsrs.scheduledDays.title"
    static let fsrsRepsTitle: LocalizedStringKey = "debug.fsrs.reps.title"
    static let fsrsLapsesTitle: LocalizedStringKey = "debug.fsrs.lapses.title"
    static let fsrsStabilityTitle: LocalizedStringKey = "debug.fsrs.stability.title"
    static let fsrsDifficultyTitle: LocalizedStringKey = "debug.fsrs.difficulty.title"
    static let fsrsRetrievabilityTitle: LocalizedStringKey = "debug.fsrs.retrievability.title"
    static let addDeckAccessibility: LocalizedStringKey = "accessibility.addDeck"
    static let renameDeckAccessibility: LocalizedStringKey = "accessibility.renameDeck"
    static let settingsAccessibility: LocalizedStringKey = "accessibility.settings"
    static let switchDeckAccessibility: LocalizedStringKey = "accessibility.switchDeck"
    static let exportDeckTitle: LocalizedStringKey = "decks.export.title"
    static let importDeckTitle: LocalizedStringKey = "decks.import.title"
    static let exportDeckAccessibility: LocalizedStringKey = "accessibility.exportDeck"
    static let importDeckAccessibility: LocalizedStringKey = "accessibility.importDeck"
    static let includeProgressDataTitle: LocalizedStringKey = "decks.includeProgressData.title"
    static let includeProgressDataFooter: LocalizedStringKey = "decks.includeProgressData.footer"
    static let includeAudioTitle: LocalizedStringKey = "decks.includeAudio.title"
    static let pullInProgressDataTitle: LocalizedStringKey = "decks.pullInProgressData.title"
    static let pullInProgressDataFooter: LocalizedStringKey = "decks.pullInProgressData.footer"
    static let pullInAudioTitle: LocalizedStringKey = "decks.pullInAudio.title"
    static let includeAudioFooter: LocalizedStringKey = "decks.includeAudio.footer"
    static let importNoProgress: LocalizedStringKey = "decks.import.noProgress"
    static let importNoAudio: LocalizedStringKey = "decks.import.noAudio"
    static let exportNoAudio: LocalizedStringKey = "decks.export.noAudio"
    static let exportActionTitle: LocalizedStringKey = "action.export"
    static let importActionTitle: LocalizedStringKey = "action.import"
    static let importErrorTitle: LocalizedStringKey = "decks.import.error.title"
    static let importCompleteToast: LocalizedStringKey = "toast.importComplete"
    static let importCardsTitle: LocalizedStringKey = "decks.importCards.title"
    static let importCardsDeckTitle: LocalizedStringKey = "decks.importCards.deck"
    static let importCardsToAddTitle: LocalizedStringKey = "decks.importCards.toAdd"
    static let importCardsSelectHeader: LocalizedStringKey = "decks.importCards.selectHeader"
    static let importCardsGreyedFooter: LocalizedStringKey = "decks.importCards.greyedFooter"
    static let importCardsAccessibility: LocalizedStringKey = "accessibility.importCards"
    static let importCardsSkippedTitle: LocalizedStringKey = "decks.importCards.skipped"
    static let importCardsUnchangedFooter: LocalizedStringKey = "decks.importCards.unchanged"
    static let importCardsSameFront: LocalizedStringKey = "decks.importCards.sameFront"
    static let exportErrorTitle: LocalizedStringKey = "decks.export.error.title"
    static let statsTitle: LocalizedStringKey = "stats.title"
    static let globalStatsTitle: LocalizedStringKey = "stats.global.title"
    static let globalStatsFooter: LocalizedStringKey = "stats.global.footer"
    static let viewDeckStatsTitle: LocalizedStringKey = "stats.deck.title"
    static let totalDecksTitle: LocalizedStringKey = "stats.totalDecks"
    static let totalCardsAllDecksTitle: LocalizedStringKey = "stats.totalCardsAllDecks"
    static let totalReviewsTitle: LocalizedStringKey = "stats.totalReviews"
    static let timeAllDecksTitle: LocalizedStringKey = "stats.timeAllDecks"
    static let rearrangeStatsAccessibility: LocalizedStringKey = "accessibility.rearrangeStats"
    static let cancelEditStatsAccessibility: LocalizedStringKey = "accessibility.cancelEditStats"
    static let saveEditStatsAccessibility: LocalizedStringKey = "accessibility.saveEditStats"
    static let moveStatEarlierAccessibility: LocalizedStringKey = "home.stats.moveEarlier"
    static let moveStatLaterAccessibility: LocalizedStringKey = "home.stats.moveLater"
    static let removeStatAccessibility: LocalizedStringKey = "accessibility.removeStat"
    static let addStatTitle: LocalizedStringKey = "home.addStat.title"
    static let addStatEmptyTitle: LocalizedStringKey = "home.addStat.empty"
    static let addStatAccessibility: LocalizedStringKey = "accessibility.addStat"

    static let audioGenerateTitle: LocalizedStringKey = "media.audioGenerate.title"
    static let generateAudioTitle: LocalizedStringKey = "generate.title"
    static let generateTextToSayTitle: LocalizedStringKey = "generate.textToSay.title"
    static let generateTextPrompt: LocalizedStringKey = "generate.textToSay.prompt"
    static let generateSourceTitle: LocalizedStringKey = "generate.source.title"
    static let generateSourceCustomTitle: LocalizedStringKey = "generate.source.custom"
    static let generateTextPromptNoSources: LocalizedStringKey = "generate.textToSay.promptEmpty"
    static let generateNoVoiceReason: LocalizedStringKey = "generate.unavailable.noVoice"
    static let generateNotDownloadedReason: LocalizedStringKey = "generate.unavailable.notDownloaded"
    static let deckVoiceSectionTitle: LocalizedStringKey = "decks.voice.title"
    static let deckVoiceLanguageTitle: LocalizedStringKey = "decks.voice.language"
    static let deckVoiceNoneTitle: LocalizedStringKey = "decks.voice.none"
    static let deckVoiceSpeedTitle: LocalizedStringKey = "decks.voice.speed"
    static let deckVoiceSpeedFooter: LocalizedStringKey = "decks.voice.speed.footer"
    static let deckVoiceFooter: LocalizedStringKey = "decks.voice.footer"
    static let generateSpeedTitle: LocalizedStringKey = "generate.speed.title"
    static let generatePauseFooter: LocalizedStringKey = "generate.pause.footer"
    static let generateActionTitle: LocalizedStringKey = "generate.action"
    static let generateAgainTitle: LocalizedStringKey = "generate.again"
    static let generateResultTitle: LocalizedStringKey = "generate.result.title"
    static let generateUnpackingTitle: LocalizedStringKey = "generate.voice.unpacking"
    static let generateDownloadError: LocalizedStringKey = "generate.error.download"
    static let generateSynthesisError: LocalizedStringKey = "generate.error.synthesis"
    static let mediaSectionTitle: LocalizedStringKey = "media.section.title"
    static let mediaVoiceTitle: LocalizedStringKey = "media.voice.title"
    static let audioClipPlayAccessibility: LocalizedStringKey = "media.audioClip.play.accessibility"
    static let audioClipMenuAccessibility: LocalizedStringKey = "media.audioClip.menu.accessibility"
    static let audioClipTrimTitle: LocalizedStringKey = "media.audioClip.trim.title"
    static let audioClipReRecordTitle: LocalizedStringKey = "media.audioClip.reRecord.title"
    static let audioClipChooseFileTitle: LocalizedStringKey = "media.audioClip.chooseFile.title"
    static let audioClipRemoveTitle: LocalizedStringKey = "media.audioClip.remove.title"
    static let removeRecordingConfirmTitle: LocalizedStringKey = "media.removeRecording.title"
    static let audioAttachedTitle: LocalizedStringKey = "media.audioAttached.title"
    static let removeRecordingConfirmButton: LocalizedStringKey = "media.removeRecording.confirm"
    static let removeRecordingConfirmMessage: LocalizedStringKey = "media.removeRecording.message"
    static let voiceEditorTitle: LocalizedStringKey = "media.voiceEditor.title"
    static let voiceEditorRecordTitle: LocalizedStringKey = "media.voiceEditor.record.title"
    static let voiceEditorDoneTitle: LocalizedStringKey = "media.voiceEditor.done.title"
    static let voiceEditorTrimAndSaveTitle: LocalizedStringKey = "media.voiceEditor.trimAndSave.title"
    static let voiceEditorPermissionDeniedTitle: LocalizedStringKey = "media.voiceEditor.permissionDenied.title"
    static let voiceEditorPermissionDeniedMessage: LocalizedStringKey = "media.voiceEditor.permissionDenied.message"
    static let voiceEditorOpenSettingsTitle: LocalizedStringKey = "media.voiceEditor.openSettings.title"
    static let voiceEditorUnsupportedFormatTitle: LocalizedStringKey = "media.voiceEditor.unsupportedFormat.title"
    static let voiceEditorUnsupportedFormatMessage: LocalizedStringKey = "media.voiceEditor.unsupportedFormat.message"
    static let voiceEditorErrorTitle: LocalizedStringKey = "media.voiceEditor.error.title"
    static let voiceEditorErrorMessage: LocalizedStringKey = "media.voiceEditor.error.message"
    static let trimStartHandleAccessibility: LocalizedStringKey = "media.trim.startHandle.accessibility"
    static let trimEndHandleAccessibility: LocalizedStringKey = "media.trim.endHandle.accessibility"
    static let discardChangesTitle: LocalizedStringKey = "addWord.discard.title"
    static let discardChangesMessage: LocalizedStringKey = "addWord.discard.message"
    static let welcomeTitle: LocalizedStringKey = "onboarding.welcome.title"
    static let welcomeCaptureTitle: LocalizedStringKey = "onboarding.capture.title"
    static let welcomeCaptureDetail: LocalizedStringKey = "onboarding.capture.detail"
    static let welcomePracticeTitle: LocalizedStringKey = "onboarding.practice.title"
    static let welcomePracticeDetail: LocalizedStringKey = "onboarding.practice.detail"
    static let welcomePrivateTitle: LocalizedStringKey = "onboarding.private.title"
    static let welcomePrivateDetail: LocalizedStringKey = "onboarding.private.detail"
    static let welcomeStart: LocalizedStringKey = "onboarding.start"
    static let wizardImport: LocalizedStringKey = "wizard.import"
    static let fetchingTitle: LocalizedStringKey = "onboarding.fetching.title"
    static let fetchingMessage: LocalizedStringKey = "onboarding.fetching.message"
    static let fetchingSkip: LocalizedStringKey = "onboarding.fetching.skip"
    static let arrivedDecksTitle: LocalizedStringKey = "onboarding.arrived.title"
    static let arrivedDecksMessage: LocalizedStringKey = "onboarding.arrived.message"
    static let arrivedDecksGo: LocalizedStringKey = "onboarding.arrived.go"
    static let arrivedDecksKeep: LocalizedStringKey = "onboarding.arrived.keep"
    static let wizardKindTitle: LocalizedStringKey = "wizard.kind.title"
    static let wizardKindLanguage: LocalizedStringKey = "wizard.kind.language"
    static let wizardKindOther: LocalizedStringKey = "wizard.kind.other"
    static let wizardLanguageTitle: LocalizedStringKey = "wizard.language.title"
    static let wizardLanguageSubtitle: LocalizedStringKey = "wizard.language.subtitle"
    static let wizardOtherLanguage: LocalizedStringKey = "wizard.language.other"
    static let wizardOtherLanguageNote: LocalizedStringKey = "wizard.language.other.note"
    static let wizardFeaturesTitle: LocalizedStringKey = "wizard.features.title"
    static let wizardAudioTitle: LocalizedStringKey = "wizard.features.audio"
    static let wizardAudioFooter: LocalizedStringKey = "wizard.features.audio.footer"
    static let wizardFeaturesSubtitle: LocalizedStringKey = "wizard.features.subtitle"
    static let wizardLanguageFeaturesSubtitle: LocalizedStringKey = "wizard.features.subtitle.language"
    static let wizardCreate: LocalizedStringKey = "wizard.create"
    static let nextTitle: LocalizedStringKey = "action.next"
    static let welcomeSubjectTitle: LocalizedStringKey = "onboarding.subject.title"
    static let welcomeSubjectDetail: LocalizedStringKey = "onboarding.subject.detail"
    static let wizardKindFirstTitle: LocalizedStringKey = "wizard.kind.title.first"
    static let wizardKindSubtitle: LocalizedStringKey = "wizard.kind.subtitle"
    static let wizardNameTitle: LocalizedStringKey = "wizard.name.title"

    nonisolated static func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    static func voiceEditorMaxLengthFooter(formattedDuration: String) -> String {
        String(format: localized("media.voiceEditor.maxLength.footer"), formattedDuration)
    }

    static func importVoiceFooter(size: String) -> String {
        String(format: localized("decks.import.voice.footer"), size)
    }


    static func importErrorMessage(for error: DeckImportError) -> String {
        switch error {
        case .unsupportedSpecVersion:
            localized("decks.import.error.unsupportedVersion")
        case .malformedFile:
            localized("decks.import.error.malformed")
        case .noDecksInFile:
            localized("decks.import.error.noDecks")
        case .noCardsInFile:
            localized("decks.import.error.noCards")
        case .tooLarge:
            localized("decks.import.error.tooLarge")
        }
    }

}
