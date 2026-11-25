//
//  HomeStatGridTests.swift
//  LexiTests
//
//  Where a dragged home screen tile belongs. The gesture itself needs a screen;
//  this is the choice it makes as the tile moves.
//

import Testing
import CoreGraphics
@testable import Lexi_Languages

struct HomeStatGridTests {
    /// Two columns and three rows of 180 by 90 tiles, 8 apart.
    private let slots = (0..<6).map { index in
        CGRect(x: Double(index % 2) * 188, y: Double(index / 2) * 98, width: 180, height: 90)
    }

    private func center(_ index: Int) -> CGPoint {
        CGPoint(x: slots[index].midX, y: slots[index].midY)
    }

    @Test func aTileBelongsInTheSlotItIsOver() {
        for current in slots.indices {
            for target in slots.indices {
                #expect(StatTileDrag.slot(at: center(target), in: slots, current: current) == target)
            }
        }
    }

    @Test func itStaysPutUntilAnotherSlotIsClearlyNearer() {
        let halfway = (center(0).x + center(1).x) / 2
        #expect(StatTileDrag.slot(at: CGPoint(x: halfway, y: center(0).y), in: slots, current: 0) == 0)
        #expect(StatTileDrag.slot(at: CGPoint(x: halfway, y: center(0).y), in: slots, current: 1) == 1)
        #expect(StatTileDrag.slot(at: CGPoint(x: halfway + 3, y: center(0).y), in: slots, current: 0) == 0)
        #expect(StatTileDrag.slot(at: CGPoint(x: halfway + 20, y: center(0).y), in: slots, current: 0) == 1)
    }

    @Test func beyondTheGridItGoesToTheNearestSlot() {
        #expect(StatTileDrag.slot(at: CGPoint(x: 300, y: 900), in: slots, current: 0) == 5)
        #expect(StatTileDrag.slot(at: CGPoint(x: -200, y: 900), in: slots, current: 0) == 4)
        #expect(StatTileDrag.slot(at: CGPoint(x: -200, y: -300), in: slots, current: 5) == 0)
    }

    @Test func onlyFilledSlotsAreOffered() {
        // Three tiles: over the empty fourth position (the add button), the
        // tile goes to the nearest one that has a tile, the one above.
        #expect(StatTileDrag.slot(at: center(3), in: Array(slots.prefix(3)), current: 0) == 1)
    }

    @Test func anUnknownCurrentPositionIsLeftAlone() {
        #expect(StatTileDrag.slot(at: center(1), in: [], current: 0) == 0)
        #expect(StatTileDrag.slot(at: center(1), in: slots, current: 9) == 9)
    }

    @Test func theCopyFollowsTheFingerFromWhereItWasPickedUp() {
        var drag = StatTileDrag(kind: .dueNow, slots: slots, start: slots[2])
        drag.translation = CGSize(width: 40, height: -10)
        #expect(drag.origin == CGPoint(x: slots[2].minX + 40, y: slots[2].minY - 10))
        #expect(drag.center == CGPoint(x: slots[2].midX + 40, y: slots[2].midY - 10))
        #expect(drag.size == slots[2].size)
    }

    @Test func theCopyBarelyLeavesTheTiles() {
        var drag = StatTileDrag(kind: .dueNow, slots: slots, start: slots[2])
        drag.translation = CGSize(width: -500, height: -500)
        #expect(drag.origin == CGPoint(x: -6, y: -6))
        drag.translation = CGSize(width: 500, height: 500)
        #expect(drag.origin == CGPoint(x: slots[5].maxX + 6 - 180, y: slots[5].maxY + 6 - 90))
        // So it is still dropped in the corner it is held against.
        #expect(StatTileDrag.slot(at: drag.center, in: slots, current: 2) == 5)
    }
}
