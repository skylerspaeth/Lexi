//
//  ReviewDebugMetricsService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 7/1/26.
//

import Foundation

struct ReviewDebugMetrics: Equatable, Sendable {
    var phase: ReviewPhase
    var dueAt: Date?
    var scheduledDays: Int
    var reps: Int
    var lapses: Int
    var stability: Double?
    var difficulty: Double?
    var retrievabilityText: String
}

enum ReviewDebugMetricsService {
    static func metrics(
        for state: ReviewState?,
        now: Date = Date()
    ) -> ReviewDebugMetrics {
        let snapshot = state?.snapshot ?? ReviewStateSnapshot(phase: .new, dueAt: now)
        let retrievabilityText: String

        do {
            retrievabilityText = try FSRSSchedulerService().retrievability(for: snapshot, now: now)
        } catch {
            retrievabilityText = "--"
        }

        return ReviewDebugMetrics(
            phase: snapshot.phase,
            dueAt: snapshot.dueAt,
            scheduledDays: snapshot.scheduledDays,
            reps: snapshot.reps,
            lapses: snapshot.lapses,
            stability: snapshot.stability,
            difficulty: snapshot.difficulty,
            retrievabilityText: retrievabilityText
        )
    }
}
