//
//  CardFilter.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/6/26.
//

import Foundation
import SwiftUI

/// What the card list can be filtered by. The first group mirrors the
/// practice stats on Home, and uses the same rules as those stats so a
/// tile's count always matches the list it opens.
enum CardFilterKind: String, CaseIterable, Identifiable, Sendable {
    case dueNow
    case laterToday
    case studied
    case new
    case hasAudio
    case hasImage
    case hasAnyMedia

    var id: String { rawValue }

    /// What the filter menu offers. The rest are only reached from the home
    /// stat tiles (Later Today, Cards Studied) or are not offered yet: Has
    /// Image and Has Any Media wait for photo support (see TODO.md).
    static let menuCases: [CardFilterKind] = [.new, .hasAudio]

    var title: LocalizedStringKey {
        switch self {
        case .dueNow: AppStrings.nowTitle
        case .laterToday: AppStrings.laterTodayTitle
        case .studied: AppStrings.cardsStudiedTitle
        case .new: AppStrings.newCardsTitle
        case .hasAudio: AppStrings.hasAudioTitle
        case .hasImage: AppStrings.hasImageTitle
        case .hasAnyMedia: AppStrings.hasAnyMediaTitle
        }
    }

    var systemImage: String {
        switch self {
        case .dueNow: "bolt.circle"
        case .laterToday: "clock"
        case .studied: "graduationcap"
        case .new: "sparkles"
        case .hasAudio: "waveform"
        case .hasImage: "photo"
        case .hasAnyMedia: "paperclip"
        }
    }
}

/// The card list's filter: one condition, and whether cards must match it
/// (include) or must not (exclude). With no `kind` it filters nothing, but
/// the include/exclude choice is kept so it survives switching the filter.
struct CardFilter: Hashable, Sendable {
    var kind: CardFilterKind?
    var isExcluded = false

    var isActive: Bool { kind != nil }

    /// The cards that pass the filter, in their original order. Which cards are
    /// due now comes from the practice queue, which knows today's new cards.
    func apply(
        to cards: [Card],
        statesByCardID: [UUID: ReviewState],
        mediaByCardID: [UUID: Set<CardAssetKind>],
        dueNowCardIDs: Set<UUID>,
        now: Date = .now
    ) -> [Card] {
        guard let kind else { return cards }

        let endOfToday = PracticeQueueService.endOfToday(now: now)
        return cards.filter { card in
            let state = statesByCardID[card.id]
            let media = mediaByCardID[card.id] ?? []
            let matches = switch kind {
            case .dueNow: dueNowCardIDs.contains(card.id)
            case .laterToday: PracticeQueueService.isDueLaterToday(state, now: now, endOfToday: endOfToday)
            case .studied: PracticeStatsService.isStudied(state)
            case .new: !PracticeStatsService.isStudied(state)
            case .hasAudio: media.contains(.audio)
            case .hasImage: media.contains(.image)
            case .hasAnyMedia: !media.isEmpty
            }
            return matches != isExcluded
        }
    }
}
