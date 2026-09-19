//
//  DeckPickerPopover.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/18/26.
//

import SwiftUI

struct DeckPickerEntry: Identifiable, Equatable {
    var id: UUID
    var emoji: String
    var name: String
}

/// Content of the home screen's deck switcher: a horizontally scrolling row
/// of emoji-first deck tiles, ending in a "Manage" tile that opens My Decks.
/// Presented with `.popover` so it picks up the system's Liquid Glass
/// treatment and morphs out of the toolbar button like a native menu.
struct DeckPickerPopover: View {
    var decks: [DeckPickerEntry]
    var activeDeckID: UUID?
    /// Widest the popover may be; it hugs its content until it reaches this.
    var maxWidth: CGFloat
    var tracker: DeckPickerTracker
    var onSelect: (UUID) -> Void
    var onManage: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var tileWidth: CGFloat = 84
    @State private var pendingItem: DeckPickerTracker.Item?
    @State private var scrollPosition = ScrollPosition()
    @State private var scrollMetrics = ScrollMetrics()

    private let tileSpacing: CGFloat = 4
    private let edgeInset: CGFloat = 10

    /// How long a tapped tile stays shaded before the popover acts on it —
    /// the same brief confirmation blink `Menu` gives a chosen item.
    private static let confirmationDelay: Duration = .milliseconds(90)

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: tileSpacing) {
                ForEach(decks) { deck in
                    tile(for: .deck(deck.id)) {
                        DeckPickerTile(
                            emoji: deck.emoji,
                            name: deck.name,
                            isActive: deck.id == activeDeckID,
                            isHighlighted: isHighlighted(.deck(deck.id)),
                            width: tileWidth,
                            action: { choose(.deck(deck.id)) }
                        )
                    }
                }

                tile(for: .manage) {
                    DeckPickerTile(
                        systemImage: "rectangle.stack",
                        name: AppStrings.manageDecksTitle,
                        isHighlighted: isHighlighted(.manage),
                        width: tileWidth,
                        action: { choose(.manage) }
                    )
                }
            }
            .padding(edgeInset)
        }
        .scrollPosition($scrollPosition)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .onScrollGeometryChange(for: ScrollMetrics.self) {
            ScrollMetrics(
                offset: $0.contentOffset.x,
                maxOffset: max(0, $0.contentSize.width - $0.containerSize.width)
            )
        } action: { _, metrics in
            scrollMetrics = metrics
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            tracker.setVisibleFrame($0)
        }
        .sensoryFeedback(.selection, trigger: tracker.hovered) { _, new in new != nil }
        .task(id: pendingItem) { await performPendingChoice() }
        .task(id: tracker.autoScrollVelocity != 0) { await autoScroll() }
        .onDisappear {
            tracker.clearLayout()
            tracker.reset()
        }
    }

    private func tile(for item: DeckPickerTracker.Item, @ViewBuilder content: () -> some View) -> some View {
        content()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                tracker.setFrame($0, for: item)
            }
            .onDisappear { tracker.setFrame(nil, for: item) }
    }

    private func isHighlighted(_ item: DeckPickerTracker.Item) -> Bool {
        tracker.hovered == item || pendingItem == item
    }

    // MARK: Sizing

    /// Shrinks to fit when there are only a few decks so the popover has no
    /// dead space, and stops at `maxWidth` so the rest scrolls.
    private var width: CGFloat {
        let tileCount = CGFloat(decks.count + 1)
        let contentWidth = tileCount * tileWidth + (tileCount - 1) * tileSpacing + edgeInset * 2
        return min(contentWidth, maxWidth)
    }

    // MARK: Actions

    private func choose(_ item: DeckPickerTracker.Item) {
        guard pendingItem == nil else { return }
        pendingItem = item
    }

    private func performPendingChoice() async {
        guard let item = pendingItem else { return }

        try? await Task.sleep(for: Self.confirmationDelay)
        // Cancelled if the popover was dismissed in the meantime.
        guard !Task.isCancelled else { return }

        switch item {
        case .deck(let id):
            onSelect(id)
        case .manage:
            onManage()
        }
    }

    /// Scrolls while a sliding finger rests near either end of the popover.
    private func autoScroll() async {
        var offset = scrollMetrics.offset

        while !Task.isCancelled {
            let velocity = tracker.autoScrollVelocity
            guard velocity != 0 else { return }

            offset = min(max(offset + velocity, 0), scrollMetrics.maxOffset)
            scrollPosition.scrollTo(x: offset)
            try? await Task.sleep(for: .milliseconds(16))
        }
    }
}

private struct ScrollMetrics: Equatable {
    var offset: CGFloat = 0
    var maxOffset: CGFloat = 0
}

private struct DeckPickerTile: View {
    private enum Icon {
        case emoji(String)
        case symbol(String)
    }

    private let icon: Icon
    private let name: Text
    private let isActive: Bool
    private let isHighlighted: Bool
    private let width: CGFloat
    private let action: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 44

    init(emoji: String, name: String, isActive: Bool, isHighlighted: Bool, width: CGFloat, action: @escaping () -> Void) {
        icon = .emoji(emoji)
        self.name = Text(verbatim: name)
        self.isActive = isActive
        self.isHighlighted = isHighlighted
        self.width = width
        self.action = action
    }

    init(systemImage: String, name: LocalizedStringKey, isHighlighted: Bool, width: CGFloat, action: @escaping () -> Void) {
        icon = .symbol(systemImage)
        self.name = Text(name)
        isActive = false
        self.isHighlighted = isHighlighted
        self.width = width
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                iconView
                    .frame(height: iconSize * 1.15)
                    .accessibilityHidden(true)

                name
                    .font(.caption)
                    .foregroundStyle(isActive ? .primary : .secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
            .frame(width: width)
        }
        .buttonStyle(DeckPickerTileButtonStyle(isActive: isActive, isHovered: isHighlighted))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private var iconView: some View {
        switch icon {
        case .emoji(let emoji):
            Text(emoji)
                .font(.system(size: iconSize))
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: iconSize * 0.62, weight: .regular))
                .foregroundStyle(.secondary)
        }
    }
}

/// Draws a tile's chrome so a finger resting on it (`isPressed`) and a finger
/// sliding over it from the deck button (`isHovered`) get the same shading.
///
/// Don't add a gesture to the tiles to track touches yourself: inside the
/// popover's `ScrollView` it takes the touch away from scrolling, so swiping
/// across the tiles would tap one instead of scrolling.
/// The active deck is marked with a tinted fill and outline.
private struct DeckPickerTileButtonStyle: ButtonStyle {
    var isActive: Bool
    var isHovered: Bool

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = configuration.isPressed || isHovered

        configuration.label
            .background {
                shape
                    .fill(.tint.opacity(isActive ? 0.14 : 0))
            }
            .background {
                shape
                    .fill(.primary.opacity(isHighlighted ? 0.12 : 0))
                    .animation(.easeOut(duration: 0.12), value: isHighlighted)
            }
            .overlay {
                if isActive {
                    shape.strokeBorder(.tint, lineWidth: 2)
                }
            }
            .contentShape(shape)
    }
}

#Preview {
    DeckPickerPopover(
        decks: [
            DeckPickerEntry(id: UUID(), emoji: "🌎", name: "My Words"),
            DeckPickerEntry(id: UUID(), emoji: "🇷🇺", name: "Russian"),
            DeckPickerEntry(id: UUID(), emoji: "🍜", name: "Food"),
            DeckPickerEntry(id: UUID(), emoji: "✈️", name: "Travel"),
        ],
        activeDeckID: nil,
        maxWidth: 360,
        tracker: DeckPickerTracker(),
        onSelect: { _ in },
        onManage: {}
    )
}
