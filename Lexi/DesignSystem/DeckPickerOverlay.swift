//
//  DeckPickerOverlay.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/18/26.
//

import SwiftUI

/// The deck switcher's panel: a horizontally scrolling row of emoji-first deck
/// tiles, ending in a "Manage" tile that opens My Decks, on a Liquid Glass
/// surface that grows out of the toolbar button.
///
/// Attach it as an `.overlay` on the whole screen. It is always in the view
/// hierarchy and only fades and scales, so its hit-testing switches off the
/// instant it closes; a view that is being removed can keep swallowing touches
/// until its transition finishes.
struct DeckPickerOverlay: View {
    var controller: DeckPickerController
    var decks: [DeckPickerEntry]
    var activeDeckID: UUID?
    var onSelect: (UUID) -> Void
    var onManage: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var tileWidth: CGFloat = 88
    @State private var scrollPosition = ScrollPosition()
    @State private var scrollMetrics = ScrollMetrics()
    @State private var panelSize = CGSize.zero

    private let tileSpacing: CGFloat = 4
    private let edgeInset: CGFloat = 10
    /// Gap kept between the panel and the screen edge.
    private let screenMargin: CGFloat = 10
    private let cornerRadius: CGFloat = 32
    /// The button's label sits slightly inside its toolbar capsule; opening a
    /// little above the label lines the panel up with the capsule's edge.
    private let topOverlap: CGFloat = 4

    /// How long a chosen tile stays shaded before the panel acts on it.
    private static let confirmationDelay: Duration = .milliseconds(90)

    private var tracker: DeckPickerTracker { controller.tracker }

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let width = panelWidth(in: proxy.size.width)
            let leading = leadingEdge(in: proxy.size.width, origin: origin, panelWidth: width)
            let top = max(0, controller.buttonFrame.minY - origin.y - topOverlap)
            let buttonCenter = CGPoint(
                x: controller.buttonFrame.midX - origin.x,
                y: controller.buttonFrame.midY - origin.y
            )

            ZStack(alignment: .topLeading) {
                // Taps outside the panel close it, as with `Menu`.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { controller.close() }
                    .accessibilityHidden(true)

                // Scaled before it is positioned: the anchor is a point on
                // the panel itself, so it has to be the panel that scales,
                // not the padding that places it on screen.
                panel(width: width)
                    .scaleEffect(
                        controller.isOpen ? 1 : 0.2,
                        anchor: anchor(forButtonAt: buttonCenter, panelLeading: leading, panelTop: top)
                    )
                    .opacity(controller.isOpen ? 1 : 0)
                    .padding(.leading, leading)
                    .padding(.top, top)
            }
            .allowsHitTesting(controller.isOpen)
            .animation(.spring(duration: 0.38, bounce: 0.18), value: controller.isOpen)
            .accessibilityHidden(!controller.isOpen)
        }
        .ignoresSafeArea()
        .onChange(of: controller.isOpen) { _, isOpen in
            // Always start from the first deck, wherever it was left.
            if isOpen { scrollPosition.scrollTo(x: 0) }
        }
        .task(id: controller.pendingItem) { await performPendingChoice() }
        .task(id: tracker.autoScrollVelocity != 0) { await autoScroll() }
        .sensoryFeedback(.selection, trigger: tracker.hovered) { _, new in new != nil }
    }

    private func panel(width: CGFloat) -> some View {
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
                            action: { controller.choose(.deck(deck.id)) }
                        )
                    }
                }

                tile(for: .manage) {
                    DeckPickerTile(
                        systemImage: "rectangle.stack",
                        name: AppStrings.manageDecksTitle,
                        isHighlighted: isHighlighted(.manage),
                        width: tileWidth,
                        action: { controller.choose(.manage) }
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
        .clipShape(.rect(cornerRadius: cornerRadius))
        .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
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
        .onGeometryChange(for: CGSize.self) { $0.size } action: { panelSize = $0 }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { controller.close() }
    }

    private func tile(for item: DeckPickerTracker.Item, @ViewBuilder content: () -> some View) -> some View {
        content()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                tracker.setFrame($0, for: item)
            }
    }

    private func isHighlighted(_ item: DeckPickerTracker.Item) -> Bool {
        tracker.hovered == item || controller.pendingItem == item
    }

    // MARK: Layout

    /// Shrinks to fit when there are only a few decks so the panel has no dead
    /// space, and stops short of the screen edges so the rest scrolls.
    private func panelWidth(in screenWidth: CGFloat) -> CGFloat {
        let tileCount = CGFloat(decks.count + 1)
        let contentWidth = tileCount * tileWidth + (tileCount - 1) * tileSpacing + edgeInset * 2
        return min(contentWidth, max(0, screenWidth - screenMargin * 2))
    }

    /// Lines up with the button, shifted left if that would run off the screen.
    private func leadingEdge(in screenWidth: CGFloat, origin: CGPoint, panelWidth: CGFloat) -> CGFloat {
        let buttonLeading = controller.buttonFrame.minX - origin.x
        return min(max(buttonLeading, screenMargin), max(screenMargin, screenWidth - panelWidth - screenMargin))
    }

    /// The point on the panel that sits over the button, as a unit point, so
    /// the panel grows out of the button rather than out of its own corner.
    private func anchor(forButtonAt center: CGPoint, panelLeading: CGFloat, panelTop: CGFloat) -> UnitPoint {
        guard panelSize.width > 0, panelSize.height > 0 else { return .topLeading }
        return UnitPoint(
            x: (center.x - panelLeading) / panelSize.width,
            y: (center.y - panelTop) / panelSize.height
        )
    }

    // MARK: Actions

    private func performPendingChoice() async {
        guard let item = controller.pendingItem else { return }

        try? await Task.sleep(for: Self.confirmationDelay)
        // Cancelled if the panel was closed in the meantime.
        guard !Task.isCancelled else { return }

        controller.close()
        switch item {
        case .deck(let id):
            onSelect(id)
        case .manage:
            onManage()
        }
    }

    /// Scrolls while a sliding finger rests near either end of the panel.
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

    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 52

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
/// The active deck is marked with a tinted fill and outline.
///
/// Don't add a gesture to the tiles to track touches yourself: inside the
/// panel's `ScrollView` it takes the touch away from scrolling, so swiping
/// across the tiles would tap one instead of scrolling.
private struct DeckPickerTileButtonStyle: ButtonStyle {
    var isActive: Bool
    var isHovered: Bool

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = configuration.isPressed || isHovered

        configuration.label
            .background { shape.fill(.tint.opacity(isActive ? 0.14 : 0)) }
            .background {
                shape
                    .fill(.primary.opacity(isHighlighted ? 0.12 : 0))
                    .animation(.easeOut(duration: 0.12), value: isHighlighted)
            }
            .overlay {
                if isActive { shape.strokeBorder(.tint, lineWidth: 2) }
            }
            .contentShape(shape)
    }
}
