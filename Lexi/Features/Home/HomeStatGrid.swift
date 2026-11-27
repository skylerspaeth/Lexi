//
//  HomeStatGrid.swift
//  Lexi
//
//  The home screen's grid of stat tiles. While it is being edited, tiles can be
//  removed, added, and dragged into a new order.
//
//  Dragging is the app's own, not the system's drag and drop (whose lifted
//  preview, drop animation and missing "drag ended" callback can't be
//  controlled) nor iOS 27's reordering (not on iOS 26, and glitchy). The tile
//  under the finger is a copy drawn over the grid, while the real one stays,
//  invisible, in the slot it would land in. So the grid only ever lays out and
//  animates ordinary tiles, and the copy only ever follows the finger.
//

import SwiftUI

struct HomeStatGrid<Tile: View>: View {
    /// The tiles to show, in order.
    let items: [HomeStatItem]
    /// The order being edited; dragging and removing change it.
    @Binding var editedOrder: [HomeStatKind]
    let isEditing: Bool
    let onAdd: () -> Void
    /// A tile outside edit mode, where tapping it goes somewhere.
    @ViewBuilder let tile: (HomeStatItem) -> Tile

    @State private var drag: StatTileDrag?
    /// Where each tile is laid out, in the grid's coordinates.
    @State private var frames: [HomeStatKind: CGRect] = [:]
    @State private var showsAddPlaceholder = false
    /// Counts the times the held tile changed slots, for haptics.
    @State private var moveCount = 0

    private static var space: NamedCoordinateSpace { .named("homeStatGrid") }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
            ForEach(items, id: \.kind) { item in
                cell(for: item)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: Self.space) } action: { frames[item.kind] = $0 }
                    .transition(.scale.combined(with: .opacity))
            }

            // The count check is repeated here, outside the animated state,
            // so the placeholder leaves in the same update as the sixth tile
            // arrives. Waiting for the separate update would briefly lay out
            // a seventh cell and a fourth row.
            if showsAddPlaceholder && editedOrder.count < HomeStatKind.maxVisibleCount {
                addPlaceholder
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .coordinateSpace(Self.space)
        .overlay(alignment: .topLeading) { heldTile }
        // The placeholder is the one thing that should animate on entering or
        // leaving edit mode, but Home strips the animation from anything that
        // changes along with `isEditing`. So its visibility is its own state,
        // flipped in a separate animated update.
        .onChange(of: isEditing && editedOrder.count < HomeStatKind.maxVisibleCount) { _, wants in
            withAnimation(.easeInOut(duration: 0.25)) {
                showsAddPlaceholder = wants
            }
        }
        // Leaving edit mode, or removing a tile with another finger, ends a
        // drag at once: the slots it was measured against are gone.
        .onChange(of: isEditing) { drag = nil }
        .onChange(of: editedOrder.count) { drag = nil }
        .onDisappear { drag = nil }
        .sensoryFeedback(.impact, trigger: drag?.kind) { _, kind in kind != nil }
        .sensoryFeedback(.selection, trigger: moveCount)
    }

    @ViewBuilder
    private func cell(for item: HomeStatItem) -> some View {
        if isEditing {
            // While a copy of the tile is being dragged, this one only holds
            // its place.
            let isHeld = drag?.kind == item.kind
            // Not interactive: the glass would stretch after the finger under
            // the drag.
            statTile(for: item, isInteractive: false)
                .opacity(isHeld ? 0 : 1)
                .gesture(HoldToDrag { translation in
                    hold(item.kind, translation: translation)
                } onRelease: {
                    drop(item.kind)
                })
                // One tile at a time.
                .allowsHitTesting(drag == nil || drag?.isDropping == true || isHeld)
                .accessibilityElement(children: .combine)
                .accessibilityActions { moveActions(for: item.kind) }
                .overlay(alignment: .topLeading) {
                    // Centered just inside the tile's corner.
                    Color.clear
                        .frame(width: 0, height: 0)
                        .overlay { removeBadge(for: item.kind) }
                        .offset(x: 4, y: 4)
                        // Gone at once on pick-up, so it never shows under the
                        // lifted tile; eases back in after the drop.
                        .opacity(isHeld ? 0 : 1)
                        .animation(isHeld ? nil : .easeOut(duration: 0.15), value: isHeld)
                }
        } else {
            tile(item)
        }
    }

    private func statTile(for item: HomeStatItem, isInteractive: Bool) -> StatTile {
        StatTile(
            title: item.title,
            value: item.value,
            symbol: item.symbol,
            gradient: item.gradient,
            valueStyle: item.valueStyle,
            isInteractive: isInteractive
        )
    }

    @ViewBuilder
    private var heldTile: some View {
        if let drag, let item = items.first(where: { $0.kind == drag.kind }) {
            statTile(for: item, isInteractive: false)
                .frame(width: drag.size.width, height: drag.size.height)
                .scaleEffect(drag.isLifted ? 1.06 : 1)
                .shadow(color: .black.opacity(drag.isLifted ? 0.25 : 0), radius: 12, y: 6)
                .offset(x: drag.origin.x, y: drag.origin.y)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                // A new drag gets a new view, so it never animates from where
                // the last one was.
                .id(drag.id)
                .onAppear {
                    withAnimation(.snappy(duration: 0.2)) { self.drag?.isLifted = true }
                }
        }
    }

    // MARK: - Dragging

    private func hold(_ kind: HomeStatKind, translation: CGSize) {
        if drag?.kind != kind || drag?.isDropping == true {
            // One tile at a time; a second finger waits its turn.
            guard drag == nil || drag?.isDropping == true, let frame = frames[kind] else { return }
            // The slots stay put for the whole drag, only their tiles change.
            let slots = editedOrder.compactMap { frames[$0] }
            guard slots.count == editedOrder.count else { return }
            drag = StatTileDrag(kind: kind, slots: slots, start: frame)
        }
        guard var held = drag, let index = editedOrder.firstIndex(of: kind) else { return }

        held.translation = translation
        drag = held

        let target = StatTileDrag.slot(at: held.center, in: held.slots, current: index)
        guard target != index else { return }
        moveCount += 1
        withAnimation(.snappy(duration: 0.25)) {
            editedOrder.move(fromOffsets: [index], toOffset: target > index ? target + 1 : target)
        }
    }

    /// Glides the copy into the slot the tile ended up in, then swaps it for
    /// the real tile.
    private func drop(_ kind: HomeStatKind) {
        guard let held = drag, held.kind == kind, !held.isDropping,
              let index = editedOrder.firstIndex(of: held.kind), held.slots.indices.contains(index) else { return }

        withAnimation(.snappy(duration: 0.25)) {
            drag?.isDropping = true
            drag?.isLifted = false
            drag?.translation = CGSize(
                width: held.slots[index].minX - held.start.minX,
                height: held.slots[index].minY - held.start.minY
            )
        } completion: {
            // Another drag may have started meanwhile.
            if drag?.id == held.id { drag = nil }
        }
    }

    // MARK: - Editing

    @ViewBuilder
    private func moveActions(for kind: HomeStatKind) -> some View {
        if let index = editedOrder.firstIndex(of: kind) {
            if index > 0 {
                Button(AppStrings.moveStatEarlierAccessibility) {
                    withAnimation { editedOrder.swapAt(index, index - 1) }
                }
            }
            if index < editedOrder.count - 1 {
                Button(AppStrings.moveStatLaterAccessibility) {
                    withAnimation { editedOrder.swapAt(index, index + 1) }
                }
            }
        }
    }

    private func removeBadge(for kind: HomeStatKind) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                editedOrder.removeAll { $0 == kind }
            }
        } label: {
            Image(systemName: "minus.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .red)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppStrings.removeStatAccessibility)
    }

    private var addPlaceholder: some View {
        Button(action: onAdd) {
            VStack(alignment: .leading, spacing: StatTile.labelGap) {
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: StatTile.iconSlotSize, height: StatTile.iconSlotSize)

                Text(AppStrings.addStatAccessibility)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(StatTile.contentSpacing)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
                    .foregroundStyle(Color.secondary.opacity(0.4))
            )
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }
}

/// Picks a view up after a short hold, then reports how far it is dragged.
///
/// This is UIKit's recognizer because it shares touches with the scroll view
/// properly: a swipe that starts on the view scrolls, and once a hold is
/// recognized the scroll view leaves the touch alone. SwiftUI's long press
/// followed by a drag blocked such swipes. It also always reports how a drag
/// ends, including when the system cancels it.
private struct HoldToDrag: UIGestureRecognizerRepresentable {
    let onDrag: (CGSize) -> Void
    let onRelease: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator {
        var start = CGPoint.zero
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.2
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        // In the window, since the view itself moves as the tiles reorder.
        let location = recognizer.location(in: nil)
        switch recognizer.state {
        case .began:
            context.coordinator.start = location
            onDrag(.zero)
        case .changed:
            let start = context.coordinator.start
            onDrag(CGSize(width: location.x - start.x, height: location.y - start.y))
        case .ended, .cancelled, .failed:
            onRelease()
        default:
            break
        }
    }
}

/// A stat tile being dragged.
nonisolated struct StatTileDrag: Equatable {
    let id = UUID()
    let kind: HomeStatKind
    /// The frame of each position in the grid.
    let slots: [CGRect]
    /// Where the tile was picked up.
    let start: CGRect
    var translation = CGSize.zero
    var isLifted = false
    /// The finger is gone and the tile is on its way into its slot.
    var isDropping = false

    var size: CGSize { start.size }

    /// Where the copy is: it follows the finger, but only barely leaves the
    /// tiles, since beyond them it would slide under the title or the buttons.
    var origin: CGPoint {
        let area = slots.reduce(start) { $0.union($1) }.insetBy(dx: -6, dy: -6)
        return CGPoint(
            x: min(max(start.minX + translation.width, area.minX), area.maxX - size.width),
            y: min(max(start.minY + translation.height, area.minY), area.maxY - size.height)
        )
    }

    var center: CGPoint { CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2) }

    /// The position a tile centered at `point` belongs in: the nearest slot,
    /// so it has one even when held in a gap or beyond the grid. It leaves
    /// `current` only once another is clearly nearer, so a finger resting
    /// halfway between two doesn't make the tiles flicker back and forth.
    static func slot(at point: CGPoint, in slots: [CGRect], current: Int) -> Int {
        func distance(_ index: Int) -> CGFloat {
            hypot(point.x - slots[index].midX, point.y - slots[index].midY)
        }
        guard slots.indices.contains(current),
              let nearest = slots.indices.min(by: { distance($0) < distance($1) }),
              distance(nearest) + 8 < distance(current) else { return current }
        return nearest
    }
}
