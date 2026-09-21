//
//  DeckPickerController.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/18/26.
//

import CoreGraphics
import Foundation
import Observation

struct DeckPickerEntry: Identifiable, Equatable {
    var id: UUID
    var emoji: String
    var name: String
}

/// State shared by the deck button (in the toolbar) and the deck panel (drawn
/// over the whole screen, since a toolbar item can't draw outside its own
/// bounds).
///
/// The panel is a plain view, not a system presentation, so opening and
/// closing are a single boolean that flips instantly. There is no dismissal
/// animation the system still owns, which is what made the previous popover
/// swallow taps right after it closed.
@MainActor
@Observable
final class DeckPickerController {
    private(set) var isOpen = false
    /// The button's frame in global coordinates; the panel opens from it.
    var buttonFrame: CGRect = .zero
    /// The tile that was just chosen. It stays shaded for a beat before the
    /// panel acts on it, like the confirmation blink `Menu` gives a chosen
    /// item.
    private(set) var pendingItem: DeckPickerTracker.Item?
    let tracker = DeckPickerTracker()

    func open() {
        isOpen = true
    }

    func close() {
        isOpen = false
        pendingItem = nil
        tracker.reset()
    }

    func choose(_ item: DeckPickerTracker.Item) {
        guard isOpen, pendingItem == nil else { return }
        pendingItem = item
    }
}
