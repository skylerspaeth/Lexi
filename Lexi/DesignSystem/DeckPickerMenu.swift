//
//  DeckPickerMenu.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/18/26.
//

import SwiftUI

/// The toolbar button that opens the deck switcher.
///
/// Like `Menu`, it works two ways: tap to open the popover and then tap a
/// deck, or press, slide onto a deck and release.
///
/// - A tap opens the popover when the finger lifts, like any button. Nothing
///   is presented mid-touch, so a quick tap can't be disturbed by the popover
///   appearing under the finger.
/// - Holding opens it after `holdToOpenDelay`, and sliding opens it
///   immediately; the same touch then keeps driving the popover. See
///   `DeckPickerTracker` for how the slide is followed.
///
/// The per-touch state is driven by the gesture's own lifecycle
/// (`isTouching` resets by itself if a touch is cancelled), so an interrupted
/// touch can't leave the button stuck ignoring the next tap.
///
/// This owns all of its presentation state on purpose. Keeping it out of the
/// parent means opening, hovering and dismissing the popover never
/// re-evaluates the parent's body (which would also churn the navigation bar
/// the popover is anchored to).
struct DeckPickerMenu: View {
    var currentDeck: DeckDisplay
    /// Ordered as they should appear, first tile first.
    var decks: [DeckPickerEntry]
    /// Width the popover may use, i.e. the screen's content width. It stops
    /// `edgeMargin` short of it on both sides.
    var availableWidth: CGFloat
    var onSelect: (UUID) -> Void
    var onManage: () -> Void

    @State private var isPresented = false
    @State private var tracker = DeckPickerTracker()
    @GestureState private var isTouching = false
    /// A touch during the dismissal asked for the popover; open it again as
    /// soon as the dismissal finishes.
    @State private var reopenAfterDismissal = false
    /// Manage was chosen; navigate once the popover has finished leaving.
    /// Pushing a screen while the popover is still being dismissed can leave
    /// the popover stuck on top of the new screen.
    @State private var manageAfterDismissal = false

    /// Gap the system keeps between a popover and the screen edge.
    private static let edgeMargin: CGFloat = 10
    private static let fallbackMaxWidth: CGFloat = 320
    private static let holdToOpenDelay: Duration = .milliseconds(250)
    /// Safety cap on a queued reopen. On iPhone the popover covers this
    /// button, so a touch that reaches it while `isPresented` is still `true`
    /// can only be during the dismissal, which takes about a second on iOS 27
    /// (a third of that on iOS 26). The cap just makes sure a request can
    /// never linger and reopen the popover long after the user closed it.
    private static let reopenWindow: Duration = .seconds(5)

    var body: some View {
        Button {
            // Also the path for VoiceOver, Voice Control and keyboard, which
            // activate the button without the touch gesture below.
            requestOpen(touchBeganDuringDismissal: false)
        } label: {
            CurrentDeckBadge(deck: currentDeck)
        }
        .accessibilityLabel(AppStrings.switchDeckAccessibility)
        .accessibilityValue(currentDeck.name)
        .simultaneousGesture(slideGesture)
        .task(id: isTouching) { await openAfterHold() }
        .task(id: reopenAfterDismissal) { await expireReopenRequest() }
        .onChange(of: isPresented) { _, isPresented in
            guard !isPresented else { return }

            if manageAfterDismissal {
                manageAfterDismissal = false
                reopenAfterDismissal = false
                onManage()
            } else if reopenAfterDismissal {
                reopenAfterDismissal = false
                self.isPresented = true
            }
        }
        .onChange(of: isTouching) { _, isTouching in
            // Backstop for a touch that is cancelled instead of ending: drop
            // its tracking so it can't leak into the next one.
            if !isTouching { tracker.reset() }
        }
        .popover(isPresented: $isPresented) {
            DeckPickerPopover(
                decks: decks,
                activeDeckID: currentDeck.id,
                maxWidth: maxPopoverWidth,
                tracker: tracker,
                onSelect: select,
                onManage: manage
            )
            .presentationCompactAdaptation(.popover)
        }
    }

    private var maxPopoverWidth: CGFloat {
        availableWidth > 0 ? availableWidth - Self.edgeMargin * 2 : Self.fallbackMaxWidth
    }

    private var slideGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, isTouching, _ in
                isTouching = true
            }
            .onChanged { value in
                // The first event of a touch. `isPresented` is still `true` if
                // the previous popover hasn't finished animating away.
                if !tracker.isTracking { tracker.begin(whilePresented: isPresented) }

                tracker.move(to: value.location, from: value.startLocation)
                if tracker.hasSlid { requestOpen(touchBeganDuringDismissal: tracker.beganWhilePresented) }
            }
            .onEnded { _ in
                // `end()` resets the tracker, so read this first.
                let beganDuringDismissal = tracker.beganWhilePresented
                switch tracker.end() {
                case .tap:
                    requestOpen(touchBeganDuringDismissal: beganDuringDismissal)
                case .select(.deck(let id)):
                    select(id)
                case .select(.manage):
                    manage()
                case .dismiss:
                    isPresented = false
                }
            }
    }

    /// Runs for as long as a touch lasts (SwiftUI cancels it when `isTouching`
    /// flips back), so a tap that lifts within the delay never gets here.
    private func openAfterHold() async {
        guard isTouching else { return }

        try? await Task.sleep(for: Self.holdToOpenDelay)
        guard !Task.isCancelled else { return }
        requestOpen(touchBeganDuringDismissal: tracker.beganWhilePresented)
    }

    /// Opens the popover, or, if this touch started while a previous popover
    /// was still animating away, queues it to open once that has finished.
    ///
    /// `isPresented` stays `true` until the dismissal animation completes, so
    /// simply setting it again would do nothing and the tap would be lost.
    private func requestOpen(touchBeganDuringDismissal: Bool) {
        if !isPresented {
            isPresented = true
        } else if touchBeganDuringDismissal {
            reopenAfterDismissal = true
        }
    }

    private func expireReopenRequest() async {
        guard reopenAfterDismissal else { return }

        try? await Task.sleep(for: Self.reopenWindow)
        guard !Task.isCancelled else { return }
        reopenAfterDismissal = false
    }

    private func select(_ id: UUID) {
        isPresented = false
        onSelect(id)
    }

    private func manage() {
        guard isPresented else {
            onManage()
            return
        }
        manageAfterDismissal = true
        isPresented = false
    }
}
