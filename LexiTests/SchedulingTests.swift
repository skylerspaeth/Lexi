//
//  SchedulingTests.swift
//  LexiTests
//
//  The spaced-repetition core: FSRS scheduling, the learning/relearning steps,
//  the day boundary, the review history and the practice queue. The numbers in
//  `goldenSequencesMatchReferenceImplementations` were produced by ts-fsrs 6.0
//  and py-fsrs 6.3 (and agree with Anki's behaviour for the same settings).
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct SchedulingTests {
    private static let utc = TimeZone(identifier: "UTC")!
    private static let pacific = TimeZone(identifier: "America/Los_Angeles")!
    /// 2026-11-02 12:00 UTC: far from the 04:00 day change.
    private let noon = Date(timeIntervalSince1970: 1_793_620_800)
    /// Noon in the device's time zone, for tests that use the scheduler's default zone.
    private var localNoon: Date { Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12)) ?? noon }
    private let minute: TimeInterval = 60
    private let day: TimeInterval = 86_400

    private var scheduler: FSRSSchedulerService { FSRSSchedulerService(timeZone: Self.utc) }

    // MARK: - Helpers

    private func review(
        _ state: ReviewStateSnapshot?,
        _ rating: ReviewRating,
        at date: Date,
        using scheduler: FSRSSchedulerService? = nil
    ) throws -> ReviewStateSnapshot {
        try (scheduler ?? self.scheduler).scheduleReview(
            input: ReviewSchedulingInput(deckID: UUID(), cardID: UUID(), currentState: state, reviewedAt: date),
            rating: rating
        ).nextState
    }

    /// Reviews with each rating in turn, every time at the previous due date
    /// (plus `delay`), and returns the state after each.
    private func play(
        _ ratings: [ReviewRating],
        from start: Date? = nil,
        delay: TimeInterval = 0
    ) throws -> [(at: Date, state: ReviewStateSnapshot)] {
        var state: ReviewStateSnapshot?
        var at = start ?? noon
        var steps: [(Date, ReviewStateSnapshot)] = []
        for rating in ratings {
            if let due = state?.dueAt { at = due.addingTimeInterval(delay) }
            let next = try review(state, rating, at: at)
            steps.append((at, next))
            state = next
        }
        return steps
    }

    private func interval(_ state: ReviewStateSnapshot, from date: Date) -> TimeInterval {
        (state.dueAt ?? date).timeIntervalSince(date)
    }

    /// A card that has graduated: stability 10 days, reviewed 10 days before `noon`.
    private func matureCard(stability: Double = 10, difficulty: Double = 5) -> ReviewStateSnapshot {
        ReviewStateSnapshot(
            phase: .review,
            dueAt: noon,
            stability: stability,
            difficulty: difficulty,
            elapsedDays: Int(stability),
            scheduledDays: Int(stability),
            reps: 5,
            lastReviewedAt: noon.addingTimeInterval(-stability.rounded() * day)
        )
    }

    // MARK: - First review: the buttons a new card shows

    @Test func newCardButtonsMatchAnkiDefaults() throws {
        // Anki's defaults: learning steps 1m 10m. Again 1m, Hard between the two
        // steps (Anki 5.5m, rounded up to 6m here), Good the next step, Easy
        // graduates straight away at FSRS-6's initial Easy stability (8.3 days).
        let again = try review(nil, .again, at: noon)
        let hard = try review(nil, .hard, at: noon)
        let good = try review(nil, .good, at: noon)
        let easy = try review(nil, .easy, at: noon)

        #expect(interval(again, from: noon) == 1 * minute)
        #expect((5.5 * minute ... 6 * minute).contains(interval(hard, from: noon)))
        #expect(interval(good, from: noon) == 10 * minute)
        #expect(interval(easy, from: noon) == 8 * day)

        #expect([again.phase, hard.phase, good.phase] == [.learning, .learning, .learning])
        #expect(easy.phase == .review)
        #expect([again, hard, good, easy].map(\.reps) == [1, 1, 1, 1])
        #expect([again, hard, good, easy].map(\.lapses) == [0, 0, 0, 0])
    }

    @Test func firstReviewUsesTheFSRS6DefaultParameters() throws {
        // FSRS-6's default w0...w3 are the initial stabilities of Again...Easy.
        let stabilities = try ReviewRating.allCases.map { try #require(review(nil, $0, at: noon).stability) }
        #expect(stabilities == [0.212, 1.2931, 2.3065, 8.2956])
        // And the default initial difficulty for Good is w4 - e^(2*w5) + 1.
        let difficulty = try #require(review(nil, .good, at: noon).difficulty)
        #expect(abs(difficulty - 2.1181) < 0.001)
    }

    @Test func intervalLabelsFollowAnki() {
        func label(_ seconds: TimeInterval) -> String? {
            ReviewIntervalFormatter.string(from: noon, to: noon.addingTimeInterval(seconds))
        }
        func text(_ unit: ReviewIntervalFormatter.Unit, _ amount: String) -> String {
            AppStrings.shortInterval(unit, amount)
        }
        let day: TimeInterval = 86_400
        #expect(label(60 - 1e-7) == text(.minutes, "1"))
        #expect(label(30) == text(.minutes, "1"))
        #expect(label(360) == text(.minutes, "6"))
        #expect(label(5400) == text(.hours, "1.5"))
        #expect(label(10 * day) == text(.days, "10"))
        #expect(label(14 * day) == text(.days, "14"))
        #expect(label(27 * day) == text(.days, "27"))
        #expect(label(45 * day) == text(.months, "1.5"))
        #expect(label(365 * day) == text(.years, "1"))
        #expect(label(365 * day * 1.5) == text(.years, "1.5"))
        // Rounding up to the next unit says the next unit.
        #expect(label(3580) == text(.hours, "1"))
        #expect(label(86_300) == text(.days, "1"))
        #expect(label(364 * day) == text(.years, "1"))
        #expect(label(0) == nil)
    }

    @Test func intervalsWellInsideAUnitStayInThatUnit() {
        func label(_ seconds: TimeInterval) -> String? {
            ReviewIntervalFormatter.string(from: noon, to: noon.addingTimeInterval(seconds))
        }
        let day: TimeInterval = 86_400
        #expect(label(45 * 60) == AppStrings.shortInterval(.minutes, "45"))
        #expect(label(12 * 3600) == AppStrings.shortInterval(.hours, "12"))
        #expect(label(20 * day) == AppStrings.shortInterval(.days, "20"))
        #expect(label(180 * day) == AppStrings.shortInterval(.months, "5.9"))
        #expect(label(3 * 365 * day) == AppStrings.shortInterval(.years, "3"))
    }

    @Test func countdownChangesExactlyOnWholeMinutes() {
        func label(_ seconds: TimeInterval) -> String? {
            ReviewIntervalFormatter.string(from: noon, to: noon.addingTimeInterval(seconds), roundsUp: true)
        }
        func exact(_ seconds: TimeInterval) -> String? {
            ReviewIntervalFormatter.string(from: noon, to: noon.addingTimeInterval(seconds))
        }
        // Hours round up to a whole hour too.
        #expect(label(4000) == AppStrings.shortInterval(.hours, "2"))
        #expect(label(3600) == AppStrings.shortInterval(.hours, "1"))
        #expect(label(3599) == AppStrings.shortInterval(.hours, "1"))
        #expect(label(360) == exact(360))
        #expect(label(301) == exact(360))
        #expect(label(300) == exact(300))
        #expect(label(120) == exact(120))
        #expect(label(61) == exact(120))
        #expect(label(60) == exact(60))
        #expect(label(1) == exact(60))
        let due = noon.addingTimeInterval(360)
        let ticks = ReviewIntervalFormatter.countdownTicks(from: noon, to: due)
        #expect(ticks.contains(noon.addingTimeInterval(300)))
        #expect(ticks.contains(noon.addingTimeInterval(60)))
        #expect(!ticks.contains(noon.addingTimeInterval(61)))
    }

    @Test func aCardNeverComesBackSoonerThanOneMinute() throws {
        // Regression guard for the "0m" Again button: walk every reachable
        // state (reviewed on time and three days late) and check that no
        // rating of any of them is due in under a minute or is labelled "0…".
        var previews = 0

        func walk(_ state: ReviewStateSnapshot?, _ now: Date, depth: Int) throws {
            guard depth > 0 else { return }
            for rating in ReviewRating.allCases {
                let next = try review(state, rating, at: now)
                let dueAt = try #require(next.dueAt)
                let label = ReviewIntervalFormatter.string(from: now, to: dueAt)

                previews += 1
                #expect(dueAt.timeIntervalSince(now) >= minute, "\(rating) from \(String(describing: state?.phase))")
                #expect(label != nil && label?.hasPrefix("0") == false)

                for late in [0, 3 * day] {
                    try walk(next, dueAt.addingTimeInterval(late), depth: depth - 1)
                }
            }
        }

        try walk(nil, noon, depth: 4)
        #expect(previews > 2_000)
    }

    // MARK: - Learning, graduating and lapsing

    @Test func goodTwiceGraduatesAfterTwoDays() throws {
        let steps = try play([.good, .good])

        #expect(steps[0].state.phase == .learning)
        #expect(steps[0].state.learningStepIndex == 1)
        #expect(steps[1].state.phase == .review)
        #expect(steps[1].state.learningStepIndex == 0)
        #expect(interval(steps[1].state, from: steps[1].at) == 2 * day)
        #expect(steps[1].state.scheduledDays == 2)
    }

    @Test func againInLearningRestartsTheSteps() throws {
        let steps = try play([.good, .again])

        #expect(steps[1].state.phase == .learning)
        #expect(steps[1].state.learningStepIndex == 0)
        #expect(interval(steps[1].state, from: steps[1].at) == 1 * minute)
    }

    @Test func hardInLearningRepeatsTheCurrentStep() throws {
        let steps = try play([.good, .hard])

        #expect(steps[1].state.phase == .learning)
        #expect(steps[1].state.learningStepIndex == 1)
        #expect((5.5 * minute ... 6 * minute).contains(interval(steps[1].state, from: steps[1].at)))
    }

    @Test func easyInLearningGraduates() throws {
        let steps = try play([.again, .easy])

        #expect(steps[1].state.phase == .review)
        // After an Again the memory is weak (S 0.2), so the first interval is short.
        #expect(interval(steps[1].state, from: steps[1].at) >= day)
        #expect(try interval(review(nil, .easy, at: noon), from: noon) == 8 * day)
    }

    @Test func goodAndEasyNeverOfferTheSameIntervalWhenGraduating() throws {
        // A card that has just been Again'd, or Good'd to the last step: Good and Easy both graduate it,
        // and used to both come out as "1d".
        for history: [ReviewRating] in [[.again], [.good], [.again, .good], [.hard, .good], [.good, .hard]] {
            let steps = try play(history)
            let last = steps[steps.count - 1]
            let good = try review(last.state, .good, at: last.state.dueAt!)
            let easy = try review(last.state, .easy, at: last.state.dueAt!)
            let goodDays = interval(good, from: last.state.dueAt!) / day
            let easyDays = interval(easy, from: last.state.dueAt!) / day
            if good.phase == .review {
                #expect(easyDays > goodDays, "\(history)")
            }
        }
    }

    @Test func lapseSendsAReviewCardToRelearning() throws {
        let before = matureCard()
        let after = try review(before, .again, at: noon)

        #expect(after.phase == .relearning)
        #expect(after.lapses == before.lapses + 1)
        #expect(after.reps == before.reps + 1)
        #expect(interval(after, from: noon) == 10 * minute)
        #expect((after.stability ?? .nan) < before.stability!)
        #expect((after.difficulty ?? .nan) > before.difficulty!)
    }

    @Test func relearningStepsLeadBackToReview() throws {
        var state = try review(matureCard(), .again, at: noon)
        let lapses = state.lapses

        // Again while relearning stays in relearning and is not a second lapse.
        let stillRelearning = try review(state, .again, at: noon.addingTimeInterval(10 * minute))
        #expect(stillRelearning.phase == .relearning)
        #expect(stillRelearning.lapses == lapses)
        #expect(interval(stillRelearning, from: noon.addingTimeInterval(10 * minute)) == 10 * minute)

        // Good ends the only relearning step and returns to review, a day or more out.
        let reviewedAt = try #require(state.dueAt)
        state = try review(state, .good, at: reviewedAt)
        #expect(state.phase == .review)
        #expect(state.lapses == lapses)
        #expect(interval(state, from: reviewedAt) >= day)
    }

    // MARK: - Review buttons

    @Test func reviewButtonsAreOrderedAndAtLeastADay() throws {
        for stability in [0.5, 1, 2.3, 5, 10, 40, 200, 3_000] {
            for difficulty in [1.0, 5, 10] {
                for lateDays in [0.0, 1, 10] {
                    var card = matureCard(stability: stability, difficulty: difficulty)
                    let now = noon.addingTimeInterval(lateDays * day)
                    card.dueAt = noon

                    let again = try review(card, .again, at: now)
                    let hard = try review(card, .hard, at: now)
                    let good = try review(card, .good, at: now)
                    let easy = try review(card, .easy, at: now)
                    let days = [hard, good, easy].map { interval($0, from: now) / day }
                    let context = "S=\(stability) D=\(difficulty) late=\(lateDays)"

                    #expect(days[0] >= 1, "\(context)")
                    #expect(days[0] < days[1] && days[1] < days[2], "\(context): \(days)")
                    #expect(interval(again, from: now) < interval(hard, from: now), "\(context)")
                    #expect([hard, good, easy].allSatisfy { $0.phase == .review }, "\(context)")
                    // Hard ≤ Good ≤ Easy in how much memory they credit.
                    let s = [hard, good, easy].map { $0.stability! }
                    #expect(s[0] <= s[1] && s[1] <= s[2], "\(context): \(s)")
                    // Difficulty moves the right way: Again/Hard harder, Good steady-ish, Easy easier.
                    #expect(again.difficulty! >= card.difficulty! || difficulty == 10, "\(context)")
                    #expect(easy.difficulty! <= card.difficulty! || difficulty == 1, "\(context)")
                }
            }
        }
    }

    @Test func rememberingGrowsStabilityAndForgettingShrinksIt() throws {
        let before = matureCard(stability: 10)

        #expect(try (review(before, .good, at: noon).stability ?? .nan) > 10)
        #expect(try (review(before, .easy, at: noon).stability ?? .nan) > 10)
        #expect(try (review(before, .again, at: noon).stability ?? .nan) < 10)
    }

    @Test func lateReviewEarnsMoreStabilityThanOnTime() throws {
        // Recalling after a longer gap is a stronger signal; FSRS credits it.
        let card = matureCard(stability: 10)
        let onTime = try review(card, .good, at: noon)
        let late = try review(card, .good, at: noon.addingTimeInterval(10 * day))

        #expect((late.stability ?? .nan) > onTime.stability!)
        #expect(late.difficulty == onTime.difficulty)
    }

    // MARK: - Invariants over random histories

    @Test func randomHistoriesKeepEveryInvariant() throws {
        // A small deterministic generator, so a failure is reproducible.
        var seed: UInt64 = 0x1EB1
        func random(_ range: Range<Int>) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return range.lowerBound + Int((seed >> 33) % UInt64(range.count))
        }

        for card in 0..<150 {
            var state: ReviewStateSnapshot?
            var at = noon.addingTimeInterval(Double(random(0..<86_400)))

            for index in 0..<30 {
                if let due = state?.dueAt {
                    // Mostly on time, sometimes late, sometimes a quick repeat.
                    switch random(0..<10) {
                    case 0..<6: at = max(at, due)
                    case 6..<9: at = max(at, due.addingTimeInterval(Double(random(0..<(20 * 86_400)))))
                    default: at = at.addingTimeInterval(Double(random(0..<600)))
                    }
                }
                let rating = ReviewRating.allCases[random(0..<4)]
                let previous = state
                let next = try review(state, rating, at: at)
                let context = "card \(card) review \(index) \(rating) from \(String(describing: previous?.phase))"

                #expect(next.phase != .new, "\(context)")
                #expect(next.reps == (previous?.reps ?? 0) + 1, "\(context)")
                #expect(next.lastReviewedAt == at, "\(context)")
                #expect((1...10).contains(next.difficulty ?? .nan), "\(context)")
                #expect((0.001...36_500).contains(next.stability ?? .nan), "\(context)")
                #expect(interval(next, from: at) >= minute, "\(context)")

                let expectedLapses = (previous?.phase == .review && rating == .again) ? 1 : 0
                #expect(next.lapses == (previous?.lapses ?? 0) + expectedLapses, "\(context)")
                if previous?.phase == .review {
                    #expect(next.phase == (rating == .again ? .relearning : .review), "\(context)")
                }
                if next.phase == .review {
                    #expect(next.learningStepIndex == 0, "\(context)")
                    #expect(next.dueAt!.timeIntervalSince(at) >= day, "\(context)")
                }
                state = next
            }
        }
    }

    // MARK: - Reference values

    private struct Row {
        let rating: ReviewRating
        let phase: ReviewPhase
        let dueIn: TimeInterval
        let stability: Double
        let difficulty: Double
    }

    @Test func goldenSequencesMatchReferenceImplementations() throws {
        let sequences: [[Row]] = [
            [
                Row(rating: .good, phase: .learning, dueIn: 600, stability: 2.3065, difficulty: 2.11810397),
                Row(rating: .good, phase: .review, dueIn: 172_800, stability: 2.3065, difficulty: 2.11121424),
                Row(rating: .good, phase: .review, dueIn: 950_400, stability: 10.97104786, difficulty: 2.1043314),
                Row(rating: .good, phase: .review, dueIn: 3_974_400, stability: 46.31685657, difficulty: 2.09745544),
                Row(rating: .easy, phase: .review, dueIn: 22_896_000, stability: 264.85236864, difficulty: 1),
                Row(rating: .again, phase: .relearning, dueIn: 600, stability: 5.84223421, difficulty: 7.02698957),
                Row(rating: .good, phase: .review, dueIn: 518_400, stability: 5.84223421, difficulty: 7.01519095),
                Row(rating: .good, phase: .review, dueIn: 1_296_000, stability: 15.36840992, difficulty: 7.00340413),
                Row(rating: .good, phase: .review, dueIn: 3_110_400, stability: 35.99716192, difficulty: 6.9916291),
            ],
            [
                Row(rating: .again, phase: .learning, dueIn: 60, stability: 0.212, difficulty: 6.4133),
                Row(rating: .again, phase: .learning, dueIn: 60, stability: 0.08335672, difficulty: 8.80630447),
                Row(rating: .good, phase: .learning, dueIn: 600, stability: 0.10314065, difficulty: 8.79272653),
                Row(rating: .good, phase: .review, dueIn: 86_400, stability: 0.12584424, difficulty: 8.77916217),
                Row(rating: .hard, phase: .review, dueIn: 86_400, stability: 0.51862894, difficulty: 9.17477933),
                Row(rating: .again, phase: .relearning, dueIn: 600, stability: 0.19279358, difficulty: 9.71398395),
                Row(rating: .again, phase: .relearning, dueIn: 600, stability: 0.07628008, difficulty: 9.89121683),
                Row(rating: .good, phase: .review, dueIn: 86_400, stability: 0.09493703, difficulty: 9.87655398),
                Row(rating: .hard, phase: .review, dueIn: 86_400, stability: 0.26912941, difficulty: 9.90327915),
                Row(rating: .easy, phase: .review, dueIn: 259_200, stability: 1.0864008, difficulty: 9.85618792),
            ],
            [
                Row(rating: .easy, phase: .review, dueIn: 691_200, stability: 8.2956, difficulty: 1),
                Row(rating: .good, phase: .review, dueIn: 3_369_600, stability: 38.90515015, difficulty: 1),
                Row(rating: .hard, phase: .review, dueIn: 9_331_200, stability: 107.52183554, difficulty: 4.01060897),
                Row(rating: .again, phase: .relearning, dueIn: 600, stability: 3.90336128, difficulty: 8.01655626),
                Row(rating: .good, phase: .review, dueIn: 345_600, stability: 3.90336128, difficulty: 8.00376807),
                Row(rating: .good, phase: .review, dueIn: 777_600, stability: 9.01369122, difficulty: 7.99099267),
            ],
        ]

        for (index, rows) in sequences.enumerated() {
            let steps = try play(rows.map(\.rating))
            for (step, row) in zip(steps, rows).enumerated() {
                let (result, expected) = row
                let context = "sequence \(index) review \(step) (\(expected.rating))"
                #expect(result.state.phase == expected.phase, "\(context)")
                #expect(interval(result.state, from: result.at) == expected.dueIn, "\(context)")
                #expect(abs((result.state.stability ?? .nan) - expected.stability) < expected.stability * 1e-5, "\(context)")
                #expect(abs((result.state.difficulty ?? .nan) - expected.difficulty) < 1e-5, "\(context)")
            }
        }
    }

    // MARK: - The day boundary

    @Test func aSessionAcrossUTCMidnightStaysOneDay() throws {
        // 15:55 and 16:05 Pacific are 23:55 and 00:05 UTC. Two Goods ten
        // minutes apart are one session, and must graduate to the same two
        // days as at any other time of day (not seven).
        let pacific = FSRSSchedulerService(timeZone: Self.pacific)
        let start = Date(timeIntervalSince1970: 1_793_663_700)

        let first = try review(nil, .good, at: start, using: pacific)
        let second = try review(first, .good, at: start.addingTimeInterval(10 * minute), using: pacific)

        #expect(second.phase == .review)
        #expect(interval(second, from: start.addingTimeInterval(10 * minute)) == 2 * day)
        #expect(second.stability == 2.3065)
    }

    @Test func theDayRollsOverAtFourAM() throws {
        // 03:55 and 04:05 Pacific are on different days for the scheduler,
        // like Anki's "next day starts at 4am".
        let pacific = FSRSSchedulerService(timeZone: Self.pacific)
        let start = Date(timeIntervalSince1970: 1_793_706_900)

        let first = try review(nil, .good, at: start, using: pacific)
        let second = try review(first, .good, at: start.addingTimeInterval(10 * minute), using: pacific)

        #expect(second.phase == .review)
        #expect(second.stability! > 7)
        #expect(interval(second, from: start.addingTimeInterval(10 * minute)) == 7 * day)
    }

    @Test func dueDatesAreExactMinutesAndDaysFromTheReviewInAnyTimeZone() throws {
        let tokyo = FSRSSchedulerService(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        let auckland = FSRSSchedulerService(timeZone: TimeZone(identifier: "Pacific/Auckland")!)
        let pacific = FSRSSchedulerService(timeZone: Self.pacific)

        for zoned in [tokyo, auckland, pacific] {
            let again = try review(nil, .again, at: noon, using: zoned)
            let easy = try review(nil, .easy, at: noon, using: zoned)
            #expect(again.dueAt == noon.addingTimeInterval(60))
            #expect(easy.dueAt == noon.addingTimeInterval(8 * day))
            #expect(again.lastReviewedAt == noon)
        }
    }

    @Test func aClockSetBackOrATimeZoneMoveNeverBlocksARating() throws {
        // Reviewed in Tokyo, then 10 minutes later the device is in Los Angeles
        // (17 hours behind), and separately the clock is set back a day.
        let tokyo = FSRSSchedulerService(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        let first = try review(nil, .good, at: noon, using: tokyo)

        let moved = try review(first, .good, at: noon.addingTimeInterval(10 * minute), using: FSRSSchedulerService(timeZone: Self.pacific))
        #expect(moved.phase == .review)

        for rating in ReviewRating.allCases {
            let earlier = try review(first, rating, at: noon.addingTimeInterval(-day), using: tokyo)
            #expect(earlier.dueAt! > noon.addingTimeInterval(-day))
        }
    }

    @Test func theDayStartHourIsConfigurable() throws {
        // 03:55 and 04:05 Pacific: different days at the default 4am, the
        // same day when the day starts at 2am, and clamped when out of range.
        let start = Date(timeIntervalSince1970: 1_793_706_900)
        func secondStability(dayStartHour: Int) throws -> Double {
            let scheduler = FSRSSchedulerService(timeZone: Self.pacific, dayStartHour: dayStartHour)
            let first = try review(nil, .good, at: start, using: scheduler)
            return try review(first, .good, at: start.addingTimeInterval(10 * minute), using: scheduler).stability ?? .nan
        }

        #expect(try secondStability(dayStartHour: 4) > 7)
        #expect(try secondStability(dayStartHour: 2) == 2.3065)
        #expect(try secondStability(dayStartHour: 99) == (try secondStability(dayStartHour: 23)))
    }

    // MARK: - Review history

    @Test func recordedReviewIsStampedWithTheMomentOfRating() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)

        let before = Date()
        let event = try ReviewSessionService.recordReview(card: card, reviewState: nil, rating: .again, in: context)
        let after = Date()

        #expect((before...after).contains(event.reviewedAt))
        let state = try #require(context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id })
        #expect(state.dueAt == event.reviewedAt.addingTimeInterval(60))
        #expect(state.lastReviewedAt == event.reviewedAt)
    }

    @Test func reviewHistoryReplaysToTheSameState() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let ratings: [ReviewRating] = [.good, .good, .hard, .good, .again, .good, .good, .easy, .good]

        // Review at each due date, a little late.
        var at = noon
        for rating in ratings {
            let state = try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }
            if let due = state?.dueAt, state?.phase != .new { at = due.addingTimeInterval(5 * minute) }
            try ReviewSessionService.recordReview(card: card, reviewState: state, rating: rating, reviewedAt: at, in: context)
        }

        let events = try context.fetch(FetchDescriptor<ReviewEvent>()).sorted { $0.reviewedAt < $1.reviewedAt }
        let state = try #require(context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id })
        #expect(events.map(\.rating) == ratings)

        // Every event continues exactly where the one before it ended.
        #expect(events.first?.previousState?.phase == .new)
        for (previous, event) in zip(events, events.dropFirst()) {
            #expect(event.previousState == previous.resultingState)
        }
        #expect(events.last?.resultingState == state.snapshot)

        // Replaying the first n events, handed over in any order, rebuilds the state after the nth.
        let replayScheduler = FSRSSchedulerService()
        for count in 1...events.count {
            let replayed = try ReviewReplayService.projection(
                of: Array(events.prefix(count).reversed()),
                deckID: deck.id,
                cardID: card.id,
                using: replayScheduler
            )
            #expect(replayed == events[count - 1].resultingState)
        }
        #expect(try ReviewReplayService.projection(of: events, deckID: deck.id, cardID: card.id, using: replayScheduler) == state.snapshot)
        #expect(try ReviewReplayService.projection(of: [], deckID: deck.id, cardID: card.id, using: replayScheduler) == nil)
    }

    @Test func reviewSummaryExplainsTheLatestReview() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        #expect(ReviewSummaryService.lineKeys(for: []) == ["reviewSummary.new"])

        var at = noon
        var keys: [[String]] = []
        for rating in [ReviewRating.again, .hard, .good] {
            let state = try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }
            if let due = state?.dueAt, state?.phase != .new { at = due.addingTimeInterval(5 * minute) }
            try ReviewSessionService.recordReview(card: card, reviewState: state, rating: rating, reviewedAt: at, in: context)
            keys.append(ReviewSummaryService.lineKeys(for: try context.fetch(FetchDescriptor<ReviewEvent>())))
        }
        #expect(keys[0] == ["reviewSummary.again"])
        #expect(keys[1] == ["reviewSummary.hard"])
        // Good on a card still on its first steps is "still learning", not "remembered".
        #expect(keys[2] == ["reviewSummary.learning"])
    }

    @Test func aCardRecalledLateEarnsLongerIntervalsThanOneRecalledOnTime() throws {
        // Both cards graduate with two Goods (due in 2 days), then are reviewed on time or 30 days late.
        func goodIntervalAndSummary(daysLate: Double) throws -> (days: Double, summary: [String]) {
            let context = try makeContext()
            let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
            let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
            var at = noon
            for _ in 0..<2 {
                let state = try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }
                try ReviewSessionService.recordReview(card: card, reviewState: state, rating: .good, reviewedAt: at, in: context)
                at = try #require(context.fetch(FetchDescriptor<ReviewState>()).first?.dueAt).addingTimeInterval(5 * minute)
            }
            let state = try #require(context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id })
            #expect(state.phase == .review)
            let reviewedAt = try #require(state.dueAt).addingTimeInterval(daysLate * 86_400)
            try ReviewSessionService.recordReview(card: card, reviewState: state, rating: .good, reviewedAt: reviewedAt, in: context)
            let next = try #require(context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id })
            let events = try context.fetch(FetchDescriptor<ReviewEvent>())
            return (try #require(next.dueAt).timeIntervalSince(reviewedAt) / 86_400, ReviewSummaryService.lineKeys(for: events))
        }

        let onTime = try goodIntervalAndSummary(daysLate: 0)
        let late = try goodIntervalAndSummary(daysLate: 30)
        #expect(late.days > onTime.days * 2)
        #expect(onTime.summary.first == "reviewSummary.remembered")
        #expect(late.summary.first == "reviewSummary.late")
    }

    @Test func reviewHistoryShowsWhatTheButtonsOfferedAtEachReview() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let scheduler = FSRSSchedulerService()

        var at = noon
        var expected: [UUID: [ReviewRating: String]] = [:]
        for rating in [ReviewRating.good, .good, .hard, .again, .good] {
            let state = try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }
            if let due = state?.dueAt, state?.phase != .new { at = due.addingTimeInterval(5 * minute) }
            let offered = ReviewHistoryService.intervals(
                deckID: deck.id, cardID: card.id, state: state?.snapshot ?? ReviewStateSnapshot(), at: at, using: scheduler
            )
            try ReviewSessionService.recordReview(card: card, reviewState: state, rating: rating, reviewedAt: at, in: context)
            let event = try #require(context.fetch(FetchDescriptor<ReviewEvent>()).first { $0.reviewedAt == at })
            expected[event.id] = offered
        }

        let events = try context.fetch(FetchDescriptor<ReviewEvent>())
        let rows = ReviewHistoryService.rows(for: events, using: scheduler)
        #expect(rows.count == 5)
        #expect(rows.map(\.reviewedAt) == rows.map(\.reviewedAt).sorted(by: >))
        for row in rows {
            #expect(row.intervals == expected[row.id])
            #expect(row.intervals.count == 4)
        }
        #expect(rows.map(\.chosen) == [.good, .again, .hard, .good, .good])
    }

    // MARK: - Practice queue

    @Test func aCardRatedAgainReturnsWhenItsStepElapses() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let local = localNoon

        try ReviewSessionService.recordReview(card: card, reviewState: nil, rating: .again, reviewedAt: local, in: context)

        func queue(at date: Date) throws -> [PracticeQueueItem] {
            try PracticeQueueService.queue(for: deck, in: context, now: date)
        }
        #expect(try queue(at: local).isEmpty)
        #expect(try queue(at: local.addingTimeInterval(59)).isEmpty)
        // Up to a quarter of the step longer.
        #expect(try queue(at: local.addingTimeInterval(75)).map(\.cardID) == [card.id])
        #expect(try queue(at: local.addingTimeInterval(3 * day)).map(\.kind) == [.due])

        let counts = try PracticeQueueService.counts(for: deck, in: context, now: local)
        #expect(counts == PracticeCounts(dueNow: 0, dueLaterToday: 1))
    }

    @Test func theNextAvailableDateSaysWhenToLookAgain() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let learning = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let later = try LexiDataService.createCard(front: "adiós", back: "bye", deck: deck, in: context)
        let start = localNoon

        try ReviewSessionService.recordReview(card: learning, reviewState: nil, rating: .good, reviewedAt: start, in: context) // due in 10m
        try ReviewSessionService.recordReview(card: later, reviewState: nil, rating: .easy, reviewedAt: start, in: context)    // due in 8 days

        func ids(_ now: Date) throws -> [UUID] {
            try PracticeQueueService.queue(for: deck, in: context, now: now).map(\.cardID)
        }
        #expect(try ids(start).isEmpty)
        #expect(try ids(start.addingTimeInterval(9 * minute + 59)).isEmpty)
        #expect(try ids(start.addingTimeInterval(12.5 * minute)) == [learning.id])

        // Practice waits for the earliest card, then for the next one.
        let first = try #require(try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: start))
        #expect((start.addingTimeInterval(10 * minute)...start.addingTimeInterval(12.5 * minute)).contains(first))
        #expect(try ids(first) == [learning.id])
        // A review is ready up to an hour before it falls due.
        let review = try #require(try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: start.addingTimeInterval(13 * minute)))
        #expect(review > start.addingTimeInterval(8 * day - 3_600) && review <= start.addingTimeInterval(8 * day))
        #expect(try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: start.addingTimeInterval(9 * day)) == nil)
    }

    @Test func overdueReviewCardsComeBeforeNewCards() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let newCard = try LexiDataService.createCard(front: "nuevo", back: nil, deck: deck, in: context)
        let weekLate = try LexiDataService.createCard(front: "uno", back: nil, deck: deck, in: context)
        let hourLate = try LexiDataService.createCard(front: "dos", back: nil, deck: deck, in: context)
        let notDue = try LexiDataService.createCard(front: "tres", back: nil, deck: deck, in: context)

        // Each card is reviewed once with Good twice, graduating to a 2 day interval.
        func graduate(_ card: Card, at date: Date) throws {
            try ReviewSessionService.recordReview(card: card, reviewState: nil, rating: .good, reviewedAt: date, in: context)
            try ReviewSessionService.recordReview(card: card, reviewState: nil, rating: .good, reviewedAt: date.addingTimeInterval(10 * minute), in: context)
        }
        let now = localNoon.addingTimeInterval(30 * day)
        try graduate(weekLate, at: now.addingTimeInterval(-9 * day - 10 * minute))   // due 7 days ago
        try graduate(hourLate, at: now.addingTimeInterval(-2 * day - 70 * minute))   // due 1 hour ago
        try graduate(notDue, at: now.addingTimeInterval(-1 * day))                   // due tomorrow

        let queue = try PracticeQueueService.queue(for: deck, in: context, now: now)
        #expect(Set(queue.prefix(2).map(\.cardID)) == [weekLate.id, hourLate.id])
        #expect(queue.map(\.kind) == [.due, .due, .new])
        #expect(queue.last?.cardID == newCard.id)
        #expect(!queue.map(\.cardID).contains(notDue.id))
    }

    @Test func learningCardsComeFirstAndEveryGroupIsShuffled() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        try LexiDataService.setNewCardsPerDay(100, for: deck, in: context)
        let cards = try (0..<60).map { try LexiDataService.createCard(front: "\($0)", back: nil, deck: deck, in: context) }
        var now = localNoon.addingTimeInterval(30 * day)
        func rate(_ card: Card, _ rating: ReviewRating, at date: Date) throws {
            let state = try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }
            try ReviewSessionService.recordReview(card: card, reviewState: state, rating: rating, reviewedAt: date, in: context)
        }

        // Two days' worth of overdue reviews, ten learning cards rated twenty
        // minutes apart, and the rest new.
        for (index, card) in cards[..<20].enumerated() {
            try rate(card, .easy, at: localNoon.addingTimeInterval((index < 10 ? 0 : day) + Double(index) * minute))
        }
        let learning = Array(cards[20..<30])
        for (index, card) in learning.enumerated() {
            try rate(card, .again, at: now.addingTimeInterval(Double(index - 20) * 20 * minute))
        }

        func ids(seed: Int) throws -> [UUID] {
            try PracticeQueueService.queue(for: deck, in: context, now: now, shuffleSeed: seed).map(\.cardID)
        }
        let first = try ids(seed: 1)
        let second = try ids(seed: 2)
        let reviews = Set(cards[..<20].map(\.id))
        for order in [first, second] {
            #expect(Set(order.prefix(10)) == Set(learning.map(\.id)))
            #expect(Set(order.dropFirst(10)) == reviews.union(cards[30...].map(\.id)))
        }
        #expect(Array(first.prefix(10)) != learning.map(\.id))
        #expect(Array(first.prefix(10)) != Array(second.prefix(10)))
        // Reviews due on different days mix.
        let order = first.filter(reviews.contains)
        #expect(Set(order.prefix(10)) != Set(cards[..<10].map(\.id)))
        #expect(order != second.filter(reviews.contains))
        #expect(try ids(seed: 1) == first)

        // Rating a card takes it out and leaves the rest of its group in order.
        let rated = try #require(cards.first { $0.id == order[0] })
        try rate(rated, .easy, at: now)
        #expect(try ids(seed: 1).filter(reviews.contains) == Array(order.dropFirst()))

        // The same learning cards, forgotten again, come back in another order
        // within the same visit.
        for card in learning {
            try rate(card, .again, at: now)
        }
        now.addTimeInterval(2 * minute)
        let again = Array(try ids(seed: 1).prefix(10))
        #expect(Set(again) == Set(learning.map(\.id)))
        #expect(again != Array(first.prefix(10)))
    }

    @Test func reviewsAreReadyUpToAnHourEarlyAndNotInTheOrderTheyWereRated() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let cards = try (0..<10).map { try LexiDataService.createCard(front: "\($0)", back: nil, deck: deck, in: context) }
        // Rated Easy five seconds apart, so each is due in eight days, in turn.
        for (index, card) in cards.enumerated() {
            try ReviewSessionService.recordReview(
                card: card, reviewState: nil, rating: .easy,
                reviewedAt: localNoon.addingTimeInterval(Double(index) * 5), in: context
            )
        }

        var now = localNoon.addingTimeInterval(minute)
        var seen: [UUID] = []
        while let next = try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: now) {
            now = next
            let available = try PracticeQueueService.queue(for: deck, in: context, now: now).map(\.cardID)
            for id in available where !seen.contains(id) {
                seen.append(id)
                let due = localNoon.addingTimeInterval(8 * day + Double(try #require(cards.firstIndex { $0.id == id })) * 5)
                #expect(now > due.addingTimeInterval(-3_600) && now <= due)
            }
        }
        #expect(seen.count == 10)
        #expect(seen != cards.map(\.id))
    }

    @Test func learningCardsComeBackExactlyOnTimeAndShuffledWhenSeveralAreReady() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let cards = try (0..<40).map { try LexiDataService.createCard(front: "\($0)", back: nil, deck: deck, in: context) }
        // Rated Good five seconds apart, so each is due in ten minutes, in turn.
        for (index, card) in cards.enumerated() {
            try ReviewSessionService.recordReview(
                card: card, reviewState: nil, rating: .good,
                reviewedAt: localNoon.addingTimeInterval(Double(index) * 5), in: context
            )
        }

        // Waiting on Practice: each turns up the second its button said, one after another.
        var now = localNoon
        var seen: [UUID] = []
        while let next = try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: now) {
            now = next
            for id in try PracticeQueueService.queue(for: deck, in: context, now: now).map(\.cardID) where !seen.contains(id) {
                seen.append(id)
                let rated = Double(try #require(cards.firstIndex { $0.id == id })) * 5
                #expect(now.timeIntervalSince(localNoon) - rated == 10 * minute)
            }
        }
        #expect(seen.count == 40)

        // Coming in after they have stacked up: all ready, and not in the order they were rated.
        let stacked = try PracticeQueueService.queue(for: deck, in: context, now: localNoon.addingTimeInterval(20 * minute)).map(\.cardID)
        #expect(stacked.count == 40)
        #expect(stacked != cards.map(\.id))
    }

    // MARK: -

    private func makeContext() throws -> ModelContext {
        ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
    }
}
