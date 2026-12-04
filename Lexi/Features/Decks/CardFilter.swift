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
    case laterToday
    case new
    case hasAudio
    case hasImage
    case hasAnyMedia

    var id: String { rawValue }

    /// What the filter menu offers. Has Image and Has Any Media wait for photo
    /// support (see TODO.md). There is no Due Now: Practice shows those, and
    /// Cards Studied is New Cards with Hide Matching.
    static let menuCases: [CardFilterKind] = [.laterToday, .new, .hasAudio]

    var title: LocalizedStringKey {
        switch self {
        case .laterToday: AppStrings.laterTodayTitle
        case .new: AppStrings.newCardsTitle
        case .hasAudio: AppStrings.hasAudioTitle
        case .hasImage: AppStrings.hasImageTitle
        case .hasAnyMedia: AppStrings.hasAnyMediaTitle
        }
    }

    var systemImage: String {
        switch self {
        case .laterToday: "clock"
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

    /// The cards that pass the filter, in their original order.
    func apply(
        to cards: [Card],
        statesByCardID: [UUID: ReviewState],
        mediaByCardID: [UUID: Set<CardAssetKind>],
        now: Date = .now
    ) -> [Card] {
        guard let kind else { return cards }

        let endOfToday = PracticeQueueService.endOfToday(now: now)
        return cards.filter { card in
            let state = statesByCardID[card.id]
            let media = mediaByCardID[card.id] ?? []
            let matches = switch kind {
            case .laterToday: PracticeQueueService.isDueLaterToday(state, now: now, endOfToday: endOfToday)
            case .new: !PracticeStatsService.isStudied(state)
            case .hasAudio: media.contains(.audio)
            case .hasImage: media.contains(.image)
            case .hasAnyMedia: !media.isEmpty
            }
            return matches != isExcluded
        }
    }
}
