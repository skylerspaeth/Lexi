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
    /// The toolbar draws a capsule around the button's label, this far outside
    /// it (measured from the capsule's frame in UIKit). The panel opens from
    /// the capsule, not the label, so its edges line up with the other toolbar
    /// capsules.
    private let capsulePadding = CGSize(width: 4.33, height: 4)
    /// The panel's glass rim is drawn slightly outside its layout frame, so at
    /// the capsule's exact position it would sit about a pixel proud of it.
    /// Pulling the panel in by this much lines up the visible edges.
    private let glassRimInset: CGFloat = 0.33

    /// Width of the soft fade at an edge that has more tiles beyond it.
    private static let edgeFadeWidth: CGFloat = 28
    /// How much of the next tile shows past the last full one when the row
    /// overflows, so it's evident there is more to scroll to.
    private static let peekFraction: CGFloat = 0.45

    /// How far a touch outside the panel must travel before it counts as
    /// scrolling rather than a tap, roughly UIKit's tap slop.
    private static let dismissDragDistance: CGFloat = 10

    /// How long a chosen tile stays shaded before the panel acts on it.
    private static let confirmationDelay: Duration = .milliseconds(90)

    private var tracker: DeckPickerTracker { controller.tracker }

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let width = panelWidth(in: proxy.size.width)
            let leading = leadingEdge(in: proxy.size.width, origin: origin, panelWidth: width)
            let top = max(0, controller.buttonFrame.minY - origin.y - capsulePadding.height + glassRimInset)
            let buttonCenter = CGPoint(
                x: controller.buttonFrame.midX - origin.x,
                y: controller.buttonFrame.midY - origin.y
            )

            ZStack(alignment: .topLeading) {
                // A tap outside the panel closes it, as with `Menu`, and so does
                // starting to drag: this layer sits over the screen's content,
                // so without the drag it would swallow an attempt to scroll
                // and leave the panel open.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { controller.close() }
                    .gesture(
                        DragGesture(minimumDistance: Self.dismissDragDistance)
                            .onChanged { _ in controller.close() }
                    )
                    .accessibilityHidden(true)

                // Scaled before it is positioned: the anchor is a point on
                // the panel itself, so it has to be the panel that scales,
                // not the padding that places it on screen.
                panel(width: width, topLeadingRadius: capsuleRadius)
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
        // The same tick for sliding onto a deck and for choosing one, whether
        // by lifting the finger over it or by tapping it.
        .sensoryFeedback(.selection, trigger: tracker.hovered) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: controller.pendingItem) { _, new in new != nil }
    }

    private func panel(width: CGFloat, topLeadingRadius: CGFloat) -> some View {
        ScrollView(.horizontal) {
            EqualHeightRow(spacing: tileSpacing) {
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
        .mask { edgeFade }
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(panelShape(topLeadingRadius: topLeadingRadius))
        .glassEffect(.regular, in: panelShape(topLeadingRadius: topLeadingRadius))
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
    /// space. Once the tiles no longer fit it holds a whole number of them plus
    /// part of the next, so the edge visibly cuts a tile off: a row whose tiles
    /// happen to fit the width exactly gives no hint that it scrolls. The tiles
    /// themselves are always the same size.
    private func panelWidth(in screenWidth: CGFloat) -> CGFloat {
        let tileCount = CGFloat(decks.count + 1)
        let contentWidth = tileCount * tileWidth + (tileCount - 1) * tileSpacing + edgeInset * 2
        let maxWidth = max(0, screenWidth - screenMargin * 2)
        guard contentWidth > maxWidth else { return contentWidth }

        let peekWidth = tileWidth * Self.peekFraction
        let wholeTiles = max(1, ((maxWidth - edgeInset - peekWidth) / (tileWidth + tileSpacing)).rounded(.down))
        return edgeInset + wholeTiles * (tileWidth + tileSpacing) + peekWidth
    }

    private var showsLeadingFade: Bool { scrollMetrics.offset > 1 }
    private var showsTrailingFade: Bool { scrollMetrics.offset < scrollMetrics.maxOffset - 1 }

    /// Fades out whichever edge has more tiles beyond it.
    private var edgeFade: some View {
        HStack(spacing: 0) {
            LinearGradient(
                colors: [showsLeadingFade ? .clear : .black, .black],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: Self.edgeFadeWidth)

            Rectangle()

            LinearGradient(
                colors: [.black, showsTrailingFade ? .clear : .black],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: Self.edgeFadeWidth)
        }
        .animation(.easeOut(duration: 0.2), value: showsLeadingFade)
        .animation(.easeOut(duration: 0.2), value: showsTrailingFade)
    }

    /// The toolbar capsule is fully rounded, so its radius is half its height.
    private var capsuleRadius: CGFloat {
        guard controller.buttonFrame.height > 0 else { return cornerRadius }
        return min(cornerRadius, (controller.buttonFrame.height + capsulePadding.height * 2) / 2)
    }

    /// The corner over the button matches the button's capsule, so the panel
    /// covers it exactly instead of overhanging it; the rest are rounder, to
    /// sit concentric with the tiles.
    private func panelShape(topLeadingRadius: CGFloat) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: topLeadingRadius,
            bottomLeadingRadius: cornerRadius,
            bottomTrailingRadius: cornerRadius,
            topTrailingRadius: cornerRadius,
            style: .continuous
        )
    }

    /// Lines up with the button, shifted left if that would run off the screen.
    private func leadingEdge(in screenWidth: CGFloat, origin: CGPoint, panelWidth: CGFloat) -> CGFloat {
        let buttonLeading = controller.buttonFrame.minX - origin.x - capsulePadding.width + glassRimInset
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

/// A horizontal row whose children are all as tall as the tallest one, each
/// pinned to the top. Unlike an `HStack` it never asks the parent how tall to
/// be: every child is measured on its own (its width is fixed, so a name wraps
/// or not the same way every time), which keeps the row from flipping between
/// heights as the panel is laid out repeatedly during a touch.
private struct EqualHeightRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let height = sizes.map(\.height).max() ?? 0
        var x = bounds.minX

        for (subview, size) in zip(subviews, sizes) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: size.width, height: height)
            )
            x += size.width + spacing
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

                // Wraps by word onto a second line and only truncates at the end
                // of that one.
                name
                    .font(.caption)
                    .foregroundStyle(isActive ? .primary : .secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
            .frame(width: width)
            // Fills the height `EqualHeightRow` gives it (the tallest tile's),
            // content pinned to the top. If some name wraps, every tile grows
            // to match it and the icons stay aligned; if none does, all stay
            // one line tall.
            .frame(maxHeight: .infinity, alignment: .top)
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
