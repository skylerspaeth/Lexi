//
//  DeckPickerTracker.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/18/26.
//

import CoreGraphics
import Foundation
import Observation

/// Bridges one touch that starts on the deck button to the tiles inside the
/// popover it opens, giving press, slide, release-to-select behavior like
/// `Menu`.
///
/// That touch stays owned by the button's gesture, so the popover's own
/// buttons never see it. Instead the popover reports where its tiles are, and
/// the button feeds the finger's position in here. All positions are in
/// global (window) coordinates.
///
/// The popover can open while the finger is still down (after a hold, or as
/// the slide starts) and lands *under* it, so a finger that hasn't really
/// moved must never count as hovering or selecting a tile — otherwise
/// pressing the button would pick whatever tile happened to appear beneath it.
/// Nothing is hit-tested until the touch has travelled `slideThreshold`.
@MainActor
@Observable
final class DeckPickerTracker {
    enum Item: Hashable {
        case deck(UUID)
        case manage
    }

    enum Outcome: Equatable {
        /// The finger never slid: a plain tap (or hold), so leave the popover open.
        case tap
        case select(Item)
        /// The finger slid and was released over nothing.
        case dismiss
    }

    /// Roughly UIKit's tap slop: below this, finger jitter is still a tap.
    static let slideThreshold: CGFloat = 12

    private static let autoScrollEdgeWidth: CGFloat = 40
    private static let autoScrollMaxSpeed: CGFloat = 7

    private(set) var isTracking = false
    /// Whether the current touch has travelled far enough to count as a slide
    /// rather than a tap or a hold.
    private(set) var hasSlid = false
    /// Whether the popover was still on screen (i.e. on its way out, since it
    /// covers the button) when this touch landed. Recorded at the touch's
    /// first event: view state driven by the gesture arrives too late to tell
    /// for a quick tap.
    private(set) var beganWhilePresented = false
    private var touchPoint: CGPoint?
    private var frames: [Item: CGRect] = [:]
    private var visibleFrame: CGRect = .zero

    // MARK: Touch (driven by the deck button)

    func begin(whilePresented: Bool = false) {
        isTracking = true
        hasSlid = false
        beganWhilePresented = whilePresented
        touchPoint = nil
    }

    func move(to point: CGPoint, from start: CGPoint) {
        guard isTracking else { return }

        if !hasSlid {
            hasSlid = hypot(point.x - start.x, point.y - start.y) > Self.slideThreshold
        }
        if hasSlid {
            touchPoint = point
        }
    }

    /// Finishes the touch and reports what releasing here should do.
    func end() -> Outcome {
        defer { reset() }

        guard hasSlid else { return .tap }
        return hovered.map(Outcome.select) ?? .dismiss
    }

    /// Drops any in-flight touch without producing an outcome (gesture
    /// cancelled, popover went away).
    func reset() {
        isTracking = false
        hasSlid = false
        beganWhilePresented = false
        touchPoint = nil
    }

    // MARK: Layout (reported by the popover)

    func setFrame(_ frame: CGRect?, for item: Item) {
        frames[item] = frame
    }

    func setVisibleFrame(_ frame: CGRect) {
        visibleFrame = frame
    }

    func clearLayout() {
        frames.removeAll()
        visibleFrame = .zero
    }

    // MARK: Derived state

    /// The tile under the finger. A whole vertical column counts, so the
    /// finger doesn't have to stay inside a tile's visible outline. Derived
    /// from the live layout, so it stays correct while tiles animate in or
    /// the row scrolls under a stationary finger.
    var hovered: Item? {
        guard let point = touchPoint, visibleFrame.contains(point) else { return nil }

        let nearest = frames.min { abs($0.value.midX - point.x) < abs($1.value.midX - point.x) }
        guard let nearest, abs(nearest.value.midX - point.x) <= nearest.value.width / 2 + 2 else { return nil }
        return nearest.key
    }

    /// Points to scroll per tick while the finger is held near either end of
    /// the popover (negative = toward the start). Without this, decks past the
    /// visible ones couldn't be reached during a slide.
    var autoScrollVelocity: CGFloat {
        guard let point = touchPoint,
              point.y >= visibleFrame.minY, point.y <= visibleFrame.maxY else { return 0 }

        let edge = Self.autoScrollEdgeWidth
        let intoLeading = (visibleFrame.minX + edge - point.x) / edge
        let intoTrailing = (point.x - (visibleFrame.maxX - edge)) / edge

        if intoLeading > 0 { return -min(intoLeading, 1) * Self.autoScrollMaxSpeed }
        if intoTrailing > 0 { return min(intoTrailing, 1) * Self.autoScrollMaxSpeed }
        return 0
    }
}
