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
        .onGeometryChange(for: CGRect.self) { proxy in
            // The toolbar's glass effect scales the button while it is
            // pressed, and `frame(in:)` includes that scale, so the live frame
            // grows on touch down and snaps back on release, which would drag
            // the panel with it. The scale is about the button's centre, and
            // the layout size is unaffected, so the resting frame is the
            // centre with the layout size.
            let frame = proxy.frame(in: .global)
            let size = proxy.size
            return CGRect(
                x: (frame.midX - size.width / 2).rounded(toPlaces: 2),
                y: (frame.midY - size.height / 2).rounded(toPlaces: 2),
                width: size.width.rounded(toPlaces: 2),
                height: size.height.rounded(toPlaces: 2)
            )
        } action: {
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

private extension CGFloat {
    /// Trims floating-point noise so an unchanged frame compares equal.
    func rounded(toPlaces places: Int) -> CGFloat {
        let scale = pow(10, CGFloat(places))
        return (self * scale).rounded() / scale
    }
}
