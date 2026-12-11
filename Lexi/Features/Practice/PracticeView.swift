//
//  PracticeView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI

struct PracticeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SyncMonitor.self) private var syncMonitor
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    /// With `reviewStates`, watched for changes to the card on screen.
    @Query private var cards: [Card]
    @Query private var reviewStates: [ReviewState]

    @State private var queue: [PracticeQueueItem] = []
    /// Shuffles the queue the same way for as long as this screen is open.
    @State private var shuffleSeed = Int.random(in: .min ... .max)
    @State private var isFlipped = false
    @State private var hasRevealedAnswer = false
    @State private var isAdvancing = false
    @State private var cardOffset: CGFloat = 0
    @State private var cardOpacity = 1.0
    @State private var errorMessage: String?
    @State private var ratingIntervals: [ReviewRating: String] = [:]
    @State private var ratingPreviewedAt: Date?
    /// The card open in the edit sheet. The sheet keeps hold of it, so it never
    /// switches to another card under the user's edits.
    @State private var editedItem: PracticeQueueItem?
    /// The review history sheet, opened by swiping up from the rating buttons.
    /// The history sheet's resting height: the rating buttons and what is above them.
    @State private var ratingsHeight: CGFloat = 120
    @State private var historyDetent: PresentationDetent = .height(120)
    /// False from the moment this screen starts to be popped, so its sheet leaves with it.
    @State private var isOnScreen = true
    /// When the next card becomes available, while there is nothing to practice.
    @State private var nextCardDate: Date?
    /// Whether the deck has any cards, to tell "nothing to practice" from "all done".
    @State private var deckHasCards = false
    /// New cards today's limit is holding back, while there is nothing to practice.
    @State private var heldBackNewCards = 0
    @State private var isConfirmingMoreNewCards = false
    /// How many "Learn More New Cards" lets in at a time.
    private static let moreNewCards = 10
    @State private var audioPlayback = AudioPlaybackService()
    /// The current card's clip bytes, if it has one — loaded once per card
    /// so the speaker button doesn't need to re-fetch on every tap.
    @State private var currentClipData: Data?

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)

            if let currentItem = currentItem {
                FlippableCardView(
                    isFlipped: $isFlipped,
                    item: currentItem,
                    showsFrontTextOnBack: showsFrontTextOnBack,
                    primaryFontSize: primaryFontSize,
                    secondaryFontSize: secondaryFontSize
                )
                    .id(currentItem.cardID)
                    .onChange(of: isFlipped) { _, newValue in
                        if newValue {
                            hasRevealedAnswer = true
                        }
                    }
                    .offset(x: cardOffset)
                    .opacity(cardOpacity)
                    .allowsHitTesting(!isAdvancing)

            } else {
                ContentUnavailableView {
                    Label {
                        // Matches "No Cards": the system's gap under the icon is a little wide.
                        Text(deckHasCards ? AppStrings.practiceCaughtUpTitle : AppStrings.practiceEmptyTitle)
                            .padding(.top, -8)
                    } icon: {
                        Image(systemName: "checkmark.circle")
                    }
                } description: {
                    if !deckHasCards {
                        Text(AppStrings.practiceEmptyDeckHint)
                    } else if let nextCardDate {
                        // Re-evaluated exactly when the whole minute left changes.
                        TimelineView(.explicit(ReviewIntervalFormatter.countdownTicks(from: .now, to: nextCardDate))) { timeline in
                            if let interval = ReviewIntervalFormatter.string(from: timeline.date, to: nextCardDate, roundsUp: true) {
                                Text(AppStrings.practiceNextCard(in: interval))
                            }
                        }
                    }
                } actions: {
                    if heldBackNewCards > 0 {
                        learnMoreButton
                    }
                }
            }

            Spacer(minLength: 0)

            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(AppStrings.practiceTitle)
        // The cards ready now, counting the one on screen.
        .navigationSubtitle(queue.isEmpty ? "" : AppStrings.practiceRemainingTitle(queue.count))
        .navigationBarTitleDisplayMode(.inline)
        // Practice is a focused session; the tab bar would only crowd the
        // rating buttons.
        .toolbar(.hidden, for: .tabBar)
        .task(id: activeDeckID) {
            loadQueue()
        }
        .onChange(of: shownCard) { old, new in
            // The same card, changed by something other than rating it here.
            guard old.cardID == new.cardID, !isAdvancing else { return }
            followChange(rescheduled: old.schedule != new.schedule)
        }
        // A clip can arrive from another device after the card it belongs to.
        .onChange(of: syncMonitor.importGeneration) { refreshClip() }
        .task(id: currentItem?.cardID) {
            await loadCurrentClip()
        }
        .task(id: currentItem == nil) {
            await reloadWhenNextCardIsDue()
        }
        .toolbar {
            if currentItem != nil {
                if currentClipData != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(
                            AppStrings.practicePlayAudioTitle,
                            systemImage: audioPlayback.isPlaying ? "speaker.wave.2.fill" : "speaker.wave.2"
                        ) {
                            playCurrentClip()
                        }
                        .labelStyle(.iconOnly)
                        .disabled(isAdvancing)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppStrings.editTitle, systemImage: "pencil") {
                        editedItem = currentItem
                    }
                    .labelStyle(.iconOnly)
                    .disabled(isAdvancing)
                }
            }
        }
        .onChange(of: isFlipped) { _, isFlipped in
            // Flipping back to the front replays the clip too. Advancing to
            // the next card also sets `isFlipped = false`, but resets
            // `hasRevealedAnswer` in the same transaction — a real
            // flip-back leaves it true — so this only fires for the
            // user's own flip and never doubles up with `loadCurrentClip`.
            guard !isFlipped, hasRevealedAnswer else { return }
            Task { await autoPlayAfterFlipBack() }
        }
        .onChange(of: isEditingCard) { _, isEditingCard in
            if isEditingCard {
                audioPlayback.stop()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                audioPlayback.stop()
            }
        }
        .onDisappear {
            audioPlayback.stop()
        }
        .sheet(item: editSheetItem(inHistory: false)) { editSheet($0) }
        .sheet(isPresented: .constant(showsHistory && isOnScreen)) { historySheet }
        .background(AppearanceWatcher { isOnScreen = $0 })
        .safeAreaInset(edge: .bottom) {
            // Room for the rating buttons, which sit at the top of the sheet below.
            if currentItem != nil { Color.clear.frame(height: ratingsHeight) }
        }
    }

    // MARK: - History Sheet

    /// The sheet is up from the moment the answer is shown. It rests with only the
    /// rating buttons showing; dragging it up scrolls into the card's review history.
    private var showsHistory: Bool {
        currentItem != nil && hasRevealedAnswer
    }

    private static let restSpace: CGFloat = 48

    private static let sheetUIColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.07, alpha: 1) : .secondarySystemBackground }
    private static let sheetColor = Color(sheetUIColor)

    private var atRest: Bool { historyDetent == peekDetent }

    private var peekDetent: PresentationDetent {
        .height(ratingsHeight)
    }

    private var historySheet: some View {
        VStack(spacing: 0) {
            ratingButtons(for: currentItem)
                .padding(.horizontal, 8)
                .padding(.top, 24)
                .opacity(isAdvancing ? 0 : 1)
                .allowsHitTesting(!isAdvancing)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    // Compared before the height changes, so a sheet resting at the old height follows.
                    let wasAtRest = atRest
                    ratingsHeight = $0 + Self.restSpace
                    if wasAtRest { historyDetent = .height(ratingsHeight) }
                }
                // Free room under the buttons while the bar rests; given back to the history once pulled up.
                .padding(.bottom, atRest ? Self.restSpace : 24)

            if let cardID = currentItem?.cardID {
                ReviewHistoryList(cardID: cardID, dayStartHour: dayStartHour, topMargin: atRest ? 40 : 0)
            }
        }
        .presentationDetents([peekDetent, .large], selection: $historyDetent)
        // Square, so the sheet reads as a bar under the card, and as a plain screen once pulled up.
        .presentationCornerRadius(0)
        .presentationBackgroundInteraction(.enabled(upThrough: peekDetent))
        // The bar color the buttons used to sit on, since the sheet's default glass lights
        // up under every touch (a material would pick up the dimmed card behind it).
        .presentationBackground(Self.sheetColor)
        .background(SheetGapFill(color: Self.sheetUIColor))
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled()
        // A sheet can't present another while one is up, so while the history is
        // showing, the edit sheet comes from here.
        .sheet(item: editSheetItem(inHistory: true)) { editSheet($0) }
    }

    private func editSheetItem(inHistory: Bool) -> Binding<PracticeQueueItem?> {
        Binding(get: { showsHistory == inHistory ? editedItem : nil }, set: { editedItem = $0 })
    }

    private func editSheet(_ item: PracticeQueueItem) -> some View {
        NavigationStack {
            CardDetailView(card: item.card, isModal: true)
                .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var dayStartHour: Int {
        settings.sorted { $0.createdAt < $1.createdAt }.first?.dayStartHour ?? FSRSSchedulerService.defaultDayStartHour
    }

    private var learnMoreButton: some View {
        Button {
            isConfirmingMoreNewCards = true
        } label: {
            Text(AppStrings.learnMoreTitle)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glass)
        // The dialog points at the view it is attached to, so this keeps its
        // arrow off the button.
        .padding(8)
        .confirmationDialog(
            AppStrings.learnMoreConfirmationTitle,
            isPresented: $isConfirmingMoreNewCards,
            titleVisibility: .visible
        ) {
            Button(AppStrings.addMoreNewCardsTitle(min(Self.moreNewCards, heldBackNewCards))) {
                learnMore()
            }
            Button(AppStrings.cancelTitle, role: .cancel) {}
        } message: {
            Text(AppStrings.learnMoreConfirmationMessage)
        }
        // The dialog opens upward and covers what is above the button. With
        // this space the heading is hidden whole, not left half showing.
        .padding(.top, 16)
    }

    // MARK: - Flip Card

    private struct FlippableCardView: View {
        @Binding var isFlipped: Bool
        let item: PracticeQueueItem
        let showsFrontTextOnBack: Bool
        let primaryFontSize: Double
        let secondaryFontSize: Double
        @State private var displayAngle: Double = 0
        @State private var isBack = false
        @State private var isRotating = false
        @Environment(\.colorScheme) private var colorScheme

        private var cardShape: RoundedRectangle {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
        }

        var body: some View {
            ZStack {
                if isRotating {
                    cardShape
                        .fill(cardSurfaceColor)
                } else {
                    cardShape
                        .fill(cardSurfaceColor)
                        .glassEffect(.regular, in: cardShape)
                }

                if isBack {
                    backContent
                } else {
                    HyphenatingText(
                        text: item.card.frontText,
                        fontSize: primaryFontSize,
                        weight: .regular,
                        color: cardTextColor
                    )
                    .frame(maxWidth: .infinity)
                    .padding(16)
                }
            }
            .frame(width: 300, height: 400)
            .rotation3DEffect(.degrees(displayAngle), axis: (x: 0, y: 1, z: 0))
            .contentShape(cardShape)
            .onTapGesture {
                // Ignore taps that land mid-flip: a fast double-tap could otherwise fire a
                // second flip before the first one's animation completion handlers have run,
                // producing two overlapping animation chains that fight each other.
                guard !isRotating else { return }
                isFlipped.toggle()
            }
            .onChange(of: isFlipped) { _, newValue in
                flip(toBack: newValue)
            }
        }

        private static let flipHalfDuration: TimeInterval = 0.1
        private static let flipEdgeAngle: Double = 89.9999

        private func flip(toBack: Bool) {
            isRotating = true
            let edgeAngle = toBack ? Self.flipEdgeAngle : -Self.flipEdgeAngle

            // A believable 180° flip is done in two halves: rotate to the edge-on angle
            // (where the card is invisibly thin face-on to the viewer), swap the displayed
            // content at that instant, then continue from the mirrored edge angle back to
            // flat. Animating straight back to 0 from wherever the first half landed (as
            // opposed to jumping to the mirror angle first) just retraces the same path in
            // reverse, which reads as the card bouncing back instead of completing the flip.
            withAnimation(.easeIn(duration: Self.flipHalfDuration)) {
                displayAngle = edgeAngle
            } completion: {
                isBack = toBack

                var noAnimation = Transaction()
                noAnimation.disablesAnimations = true
                withTransaction(noAnimation) {
                    displayAngle = -edgeAngle
                }

                withAnimation(.easeOut(duration: Self.flipHalfDuration)) {
                    displayAngle = 0
                } completion: {
                    isRotating = false
                }
            }
        }

        @ViewBuilder
        private var backContent: some View {
            VStack(spacing: 12) {
                if showsFrontTextOnBack {
                    HyphenatingText(
                        text: item.card.frontText,
                        fontSize: secondaryFontSize,
                        weight: .regular,
                        color: cardTextColor.opacity(0.7)
                    )
                    .frame(maxWidth: .infinity)

                    Divider()
                }

                HyphenatingText(
                    text: backText,
                    fontSize: primaryFontSize,
                    weight: .regular,
                    color: cardTextColor
                )
                .frame(maxWidth: .infinity)

                if let note {
                    HyphenatingText(
                        text: note,
                        fontSize: secondaryFontSize,
                        weight: .regular,
                        color: cardTextColor.opacity(0.7)
                    )
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(16)
        }

        private var backText: String {
            item.card.backText ?? AppStrings.localized("practice.noAnswer.title")
        }

        private var note: String? {
            let trimmed = item.card.note.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        private var cardSurfaceColor: Color {
            colorScheme == .dark
                ? Color(red: 0.12, green: 0.12, blue: 0.11)
                : Color(red: 0.93, green: 0.93, blue: 0.92)
        }

        private var cardTextColor: Color {
            colorScheme == .dark ? .white : .black
        }
    }

    // MARK: - Rating Buttons

    private func ratingButtons(for item: PracticeQueueItem?) -> some View {
        HStack(spacing: 8) {
            ForEach(ReviewRating.allCases, id: \.self) { rating in
                Button {
                    if let item {
                        rate(item, rating: rating)
                    }
                } label: {
                    VStack(spacing: 3) {
                        Text(rating.title)
                            .font(.subheadline.weight(.semibold))

                        if let interval = ratingIntervals[rating] {
                            Text(interval)
                                .font(.caption.weight(.medium))
                        }
                    }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .foregroundStyle(rating.foregroundColor)
                        .background(
                            rating.backgroundColor,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Data

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
    }

    private var activeDeckID: UUID? {
        activeDeck?.id
    }

    private var showsFrontTextOnBack: Bool {
        settings.sorted { $0.createdAt < $1.createdAt }.first?.showsFrontTextOnCardBack ?? true
    }

    private var autoPlaysAudio: Bool {
        settings.sorted { $0.createdAt < $1.createdAt }.first?.autoPlaysAudio ?? true
    }

    private var primaryFontSize: Double {
        settings.sorted { $0.createdAt < $1.createdAt }.first?.primaryCardFontSize ?? CardTypography.primaryDefaultSize
    }

    private var secondaryFontSize: Double {
        settings.sorted { $0.createdAt < $1.createdAt }.first?.secondaryCardFontSize ?? CardTypography.secondaryDefaultSize
    }

    private var currentItem: PracticeQueueItem? {
        queue.first
    }

    private var isEditingCard: Bool {
        editedItem != nil
    }

    private struct ShownCard: Equatable {
        var cardID: UUID?
        var editedAt: Date?
        var schedule: ReviewStateSnapshot?
    }

    private var shownCard: ShownCard {
        let cardID = currentItem?.cardID
        let state = reviewStates
            .filter { $0.cardID == cardID && $0.deletedAt == nil }
            .min(by: ReviewState.isCanonical)
        return ShownCard(cardID: cardID, editedAt: cards.first { $0.id == cardID }?.updatedAt, schedule: state?.snapshot)
    }

    /// The card on screen was edited, here or on another device, or reviewed on
    /// another device. It is brought up to date where it is. The one exception:
    /// reviewed elsewhere and no longer due while only its front has been seen,
    /// it makes way for the next one. Once the answer is up it stays, since
    /// swapping cards under a finger could rate the wrong one, and a card being
    /// edited stays too.
    private func followChange(rescheduled: Bool) {
        guard let item = currentItem,
              let fresh = try? PracticeQueueService.queue(for: activeDeck, in: modelContext) else { return }
        let stillDue = fresh.first { $0.cardID == item.cardID }

        guard !rescheduled || stillDue != nil || hasRevealedAnswer || isEditingCard else {
            advance(past: item)
            return
        }

        if let stillDue { queue[0] = stillDue }
        // The card has been on screen all along: keep timing it from then.
        let shownAt = ratingPreviewedAt
        updateRatingPreviews()
        ratingPreviewedAt = shownAt
        refreshClip()
    }

    /// With nothing left to practice, waits for the next card's step (or due
    /// date) to arrive and reloads, so it appears without leaving and returning.
    private func reloadWhenNextCardIsDue() async {
        while currentItem == nil, !Task.isCancelled,
              let next = try? PracticeQueueService.nextAvailableDate(for: activeDeck, in: modelContext) {
            try? await Task.sleep(for: .seconds(max(next.timeIntervalSinceNow, 0) + 0.5))
            guard !Task.isCancelled else { return }
            loadQueue()
        }
    }

    /// What the empty screen shows: when the next card is due, and whether new
    /// ones are waiting on today's limit.
    private func updateEmptyState() {
        nextCardDate = queue.isEmpty
            ? try? PracticeQueueService.nextAvailableDate(for: activeDeck, in: modelContext)
            : nil
        deckHasCards = !LexiDataService.activeCards(in: cards, for: activeDeck).isEmpty
        heldBackNewCards = queue.isEmpty
            ? (try? PracticeQueueService.heldBackNewCardCount(for: activeDeck, in: modelContext)) ?? 0
            : 0
    }

    private func learnMore() {
        guard let deck = activeDeck else { return }
        do {
            try LexiDataService.allowMoreNewCards(Self.moreNewCards, for: deck, in: modelContext)
            loadQueue()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadQueue() {
        do {
            queue = try PracticeQueueService.queue(for: activeDeck, in: modelContext, shuffleSeed: shuffleSeed)
            updateEmptyState()
            updateRatingPreviews()
            isFlipped = false
            hasRevealedAnswer = false
            isAdvancing = false
            cardOffset = 0
            cardOpacity = 1
            errorMessage = nil
        } catch {
            queue = []
            ratingIntervals = [:]
            ratingPreviewedAt = nil
            errorMessage = error.localizedDescription
        }
    }

    /// Loads the current card's clip, if it has one, and — when auto-play is
    /// on and the card isn't being edited — plays it. Runs once per card
    /// (`.task(id: currentItem?.cardID)`), so a rapid rating or leaving the
    /// screen cancels it via structured concurrency rather than needing
    /// explicit bookkeeping here.
    private func loadCurrentClip() async {
        audioPlayback.stop()

        guard let cardID = currentItem?.cardID else {
            currentClipData = nil
            return
        }

        let data = try? CardMediaService.activeAudio(for: cardID, in: modelContext)?.data
        currentClipData = data

        guard autoPlaysAudio, data != nil, !isEditingCard else { return }

        // `rate(_:rating:)` advances `currentItem` about 0.18s before the
        // new card is actually visible — a short delay here lines the sound
        // up with the card sliding into place instead of anticipating it.
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled, let data, currentItem?.cardID == cardID else { return }
        audioPlayback.play(data, id: cardID)
    }

    /// Reads the card's clip again after it may have changed, without playing it.
    private func refreshClip() {
        guard let cardID = currentItem?.cardID else { return }
        let data = try? CardMediaService.activeAudio(for: cardID, in: modelContext)?.data
        guard data != currentClipData else { return }
        // Only if playing: stopping releases the audio session the edit sheet may be using.
        if audioPlayback.isPlaying { audioPlayback.stop() }
        currentClipData = data
    }

    private func autoPlayAfterFlipBack() async {
        guard autoPlaysAudio, !isEditingCard, let cardID = currentItem?.cardID else { return }

        // Let the flip's two 0.1s halves finish so the sound lands with the
        // front actually showing.
        try? await Task.sleep(for: .milliseconds(250))
        guard !isFlipped, !isEditingCard, currentItem?.cardID == cardID, let data = currentClipData else { return }
        audioPlayback.play(data, id: cardID)
    }

    private func playCurrentClip() {
        guard let cardID = currentItem?.cardID, let data = currentClipData else { return }
        audioPlayback.play(data, id: cardID)
    }

    private func updateRatingPreviews() {
        guard let item = currentItem else {
            ratingIntervals = [:]
            ratingPreviewedAt = nil
            return
        }

        let reviewedAt = Date()
        ratingIntervals = ReviewHistoryService.intervals(
            deckID: item.deckID,
            cardID: item.cardID,
            state: item.reviewState?.snapshot,
            at: reviewedAt,
            using: FSRSSchedulerService(dayStartHour: dayStartHour)
        )
        ratingPreviewedAt = reviewedAt
    }

    /// Slides the card away and brings in whatever is next.
    private func advance(past item: PracticeQueueItem) {
        withAnimation(.easeOut(duration: 0.18)) {
            isAdvancing = true
            cardOffset = -1_000
            cardOpacity = 0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            var transaction = Transaction()
            transaction.animation = nil
            withTransaction(transaction) {
                // Re-query rather than drop the card: an Again card whose
                // step has already elapsed must come back in this session.
                queue = (try? PracticeQueueService.queue(for: activeDeck, in: modelContext, shuffleSeed: shuffleSeed))
                    ?? queue.filter { $0.cardID != item.cardID }
                updateEmptyState()

                updateRatingPreviews()

                isFlipped = false
                hasRevealedAnswer = false
                cardOffset = 1_000
                cardOpacity = 0
            }

            withAnimation(.easeIn(duration: 0.18)) {
                isAdvancing = false
                cardOffset = 0
                cardOpacity = 1
            }
        }
    }

    private func rate(_ item: PracticeQueueItem, rating: ReviewRating) {
        do {
            // The review is stamped with the moment of the rating, not the
            // moment the card appeared: otherwise a card thought about for
            // longer than its step (Again is 1m) is already overdue when
            // saved and comes straight back.
            let shownAt = ratingPreviewedAt ?? Date()
            try ReviewSessionService.recordReview(
                card: item.card,
                reviewState: item.reviewState,
                rating: rating,
                duration: Date().timeIntervalSince(shownAt),
                in: modelContext
            )

            advance(past: item)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack {
        PracticeView()
    }
    .modelContainer(LexiModelContainer.preview)
    .environment(SyncMonitor())
}


/// Reports when the screen holding it starts to appear or disappear, which SwiftUI's
/// `onDisappear` only does once a pop has finished.
private struct AppearanceWatcher: UIViewControllerRepresentable {
    let onChange: (Bool) -> Void

    func makeUIViewController(context: Context) -> Watcher { Watcher() }

    func updateUIViewController(_ controller: Watcher, context: Context) {
        controller.onChange = onChange
    }

    final class Watcher: UIViewController {
        var onChange: (Bool) -> Void = { _ in }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            onChange(true)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            onChange(false)
        }
    }
}


/// A partial-height sheet floats 8 points off the screen's edges. This paints that margin
/// in the sheet's color from inside the sheet's own container, so it moves with the sheet.
private struct SheetGapFill: UIViewRepresentable {
    let color: UIColor

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        DispatchQueue.main.async {
            // The sheet's container, which moves as a whole and doesn't clip what it holds.
            var container = view.superview
            while let c = container, String(describing: type(of: c)) != "UIDropShadowView" { container = c.superview }
            guard let container else { return }
            let tag = 0x1E71
            let fill = container.viewWithTag(tag) ?? {
                let v = UIView()
                v.tag = tag
                v.isUserInteractionEnabled = false
                v.translatesAutoresizingMaskIntoConstraints = false
                container.insertSubview(v, at: 0)
                NSLayoutConstraint.activate([
                    v.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: -8),
                    v.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 8),
                    v.topAnchor.constraint(equalTo: container.topAnchor),
                    v.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: 8),
                ])
                return v
            }()
            fill.backgroundColor = color
        }
    }
}
