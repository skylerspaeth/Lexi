//
//  DeckPickerButton.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/18/26.
//

import SwiftUI

/// The toolbar button that opens the deck switcher.
///
/// Like `Menu`, it works two ways: tap to open the panel and then tap a deck,
/// or press, slide onto a deck and release.
///
/// The panel opens the moment the finger lands, as `Menu` does. That touch
/// then stays owned by this button's gesture; `DeckPickerTracker` follows it
/// across the tiles. A finger that hasn't slid never counts as choosing
/// anything, so the panel appearing under it can't pick a tile by accident.
struct DeckPickerButton: View {
    var controller: DeckPickerController
    var currentDeck: DeckDisplay

    @GestureState private var isTouching = false

    var body: some View {
        Button {
            // Also the path for VoiceOver, Voice Control and keyboard, which
            // activate the button without the touch gesture below.
            controller.open()
        } label: {
            CurrentDeckBadge(deck: currentDeck)
        }
        .accessibilityLabel(AppStrings.switchDeckAccessibility)
        .accessibilityValue(currentDeck.name)
        .simultaneousGesture(slideGesture)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            controller.buttonFrame = $0
        }
        .onChange(of: isTouching) { _, isTouching in
            // Backstop for a touch that is cancelled instead of ending.
            if !isTouching { controller.tracker.reset() }
        }
    }

    private var slideGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, isTouching, _ in
                isTouching = true
            }
            .onChanged { value in
                let tracker = controller.tracker
                if !tracker.isTracking {
                    tracker.begin()
                    controller.open()
                }
                tracker.move(to: value.location, from: value.startLocation)
            }
            .onEnded { _ in
                switch controller.tracker.end() {
                case .tap:
                    break
                case .select(let item):
                    controller.choose(item)
                case .dismiss:
                    controller.close()
                }
            }
    }
}
