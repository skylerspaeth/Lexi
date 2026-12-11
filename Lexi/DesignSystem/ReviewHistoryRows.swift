//
//  ReviewHistoryRows.swift
//  Lexi
//

import SwiftData
import SwiftUI

/// A card's past reviews: each date with the four rating buttons as they read
/// then, the one picked outlined. Rows go inside a `List` (or `Section`).
struct ReviewHistoryRows: View {
    let events: [ReviewEvent]
    var dayStartHour: Int = FSRSSchedulerService.defaultDayStartHour
    var rowBackground = Color(.secondarySystemGroupedBackground)
    @State private var expanded: Set<UUID> = []

    var body: some View {
        let rows = ReviewHistoryService.rows(for: events, using: FSRSSchedulerService(dayStartHour: dayStartHour))
        if rows.isEmpty {
            Text(AppStrings.reviewHistoryEmpty)
                .foregroundStyle(.secondary)
        } else {
            ForEach(rows) { row in
                let isExpanded = expanded.contains(row.id)
                Button {
                    withAnimation {
                        if isExpanded { expanded.remove(row.id) } else { expanded.insert(row.id) }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text("#\(row.number)")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(row.reviewedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        }

                        HStack(spacing: 6) {
                            ForEach(ReviewRating.allCases, id: \.self) { rating in
                                chip(rating, interval: row.intervals[rating], isChosen: rating == row.chosen)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowSeparator(isExpanded ? .hidden : .automatic, edges: .bottom)
                .listRowBackground(rowBackground)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 14, trailing: 16))
                .accessibilityAddTraits(.isButton)

                if isExpanded {
                    details(row)
                        .listRowBackground(rowBackground)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
                }
            }
        }
    }

    private func details(_ row: ReviewHistoryRow) -> some View {
        VStack(spacing: 6) {
            if row.durationSeconds > 0 {
                stat(AppStrings.reviewHistoryTimeOnCard, TimeFormatting.clock(row.durationSeconds))
            }
            if let since = row.sinceLastReview {
                stat(AppStrings.reviewHistorySinceLast, since)
            }
            if let due = row.nextDueAt {
                stat(AppStrings.reviewHistoryNextDue, due.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .font(.footnote)
        .padding(.top, 2)
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        LabeledContent(title, value: value)
    }

    private func chip(_ rating: ReviewRating, interval: String?, isChosen: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Text(interval ?? "–")
            .font(.caption.weight(isChosen ? .semibold : .medium))
            .foregroundStyle(rating.foregroundColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(rating.backgroundColor, in: shape)
            .overlay {
                if isChosen {
                    shape.strokeBorder(rating.highlightColor, lineWidth: 2)
                }
            }
            .accessibilityLabel(AppStrings.reviewHistoryChip(rating.title, interval ?? "–", isChosen: isChosen))
    }
}

/// A card's history as a list, for Practice's sheet.
struct ReviewHistoryList: View {
    @Query private var events: [ReviewEvent]
    let dayStartHour: Int
    /// Space above the first row; the sheet's resting edge hides the header while it's there.
    let topMargin: CGFloat
    private let rowBackground = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.14, alpha: 1) : .secondarySystemGroupedBackground })

    init(cardID: UUID, dayStartHour: Int, topMargin: CGFloat) {
        self.topMargin = topMargin
        _events = Query(filter: #Predicate { $0.cardID == cardID })
        self.dayStartHour = dayStartHour
    }

    var body: some View {
        List {
            Section(AppStrings.reviewSummaryTitle) {
                ForEach(ReviewSummaryService.lineKeys(for: events), id: \.self) {
                    Text(LocalizedStringKey($0))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))
                }
            }
            Section(AppStrings.reviewHistoryTitle) {
                ReviewHistoryRows(events: events, dayStartHour: dayStartHour, rowBackground: rowBackground)
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, topMargin, for: .scrollContent)
    }
}
