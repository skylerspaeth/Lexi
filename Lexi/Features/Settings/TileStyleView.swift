//
//  TileStyleView.swift
//  Lexi
//
//  Swipe through the home screen's tile styles, each shown at its real size
//  with the user's own tiles, and pick one.
//

import SwiftData
import SwiftUI

struct TileStyleView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]
    @State private var page = HomeTileStyle.glass
    /// Counts taps of the button, so only a tap gives haptic feedback, not
    /// opening the screen or swiping to another page.
    @State private var appliedCount = 0

    var body: some View {
        TabView(selection: $page) {
            ForEach(HomeTileStyle.allCases) { style in
                preview(of: style)
                    .tag(style)
            }
        }
        // The system's page dots, as on the Home Screen.
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        // Fixed above the page dots, whichever page is showing.
        .overlay(alignment: .bottom) {
            button(for: page)
                .padding(.horizontal, 16)
                .padding(.bottom, 56)
        }
        .navigationTitle(AppStrings.tileStyleTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { page = HomeTileStyle.current(in: settings) }
    }

    private func preview(of style: HomeTileStyle) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(style.title)
                        .font(.title2.bold())
                    Text(style.detail)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                // The same grid as the home screen's.
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                    ForEach(Array(userKinds.enumerated()), id: \.element) { index, kind in
                        StatTile(
                            title: HomeStatItem(kind: kind, value: Self.sampleValues[index], route: nil).title,
                            value: Self.sampleValues[index],
                            symbol: kind.symbol,
                            gradient: kind.gradient,
                            valueStyle: kind.valueStyle,
                            isInteractive: false
                        )
                    }
                }
                .environment(\.homeTileStyle, style)

                Text(AppStrings.tileStyleSampleNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            // Room for the page dots.
            .padding(.bottom, 40)
        }
    }

    /// One glass capsule, accent "Use" or plain "Current". Applying a style
    /// swaps it in a single frame: the two are separate views, so there is
    /// nothing to fade between.
    private func button(for style: HomeTileStyle) -> some View {
        let isCurrent = style == HomeTileStyle.current(in: settings)
        return Button {
            appliedCount += 1
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                try? LexiDataService.setHomeTileStyle(style.rawValue, in: modelContext)
            }
        } label: {
            Group {
                if isCurrent {
                    Label(AppStrings.tileStyleInUse, systemImage: "checkmark")
                        .foregroundStyle(.secondary)
                } else {
                    Text(AppStrings.tileStyleUse)
                        .foregroundStyle(.white)
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(isCurrent ? .regular : .regular.tint(.accentColor).interactive(), in: .capsule)
        .disabled(isCurrent)
        .id(isCurrent)
        .transition(.identity)
        .transaction { $0.disablesAnimations = true }
        .sensoryFeedback(.success, trigger: appliedCount)
    }

    /// The tiles on the user's home screen, as they are now.
    private var userKinds: [HomeStatKind] {
        let record = settings.min { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        guard let record, record.hasCustomizedHomeStats else { return HomeStatKind.defaultOrder }
        let kinds = HomeStatKind.order(from: record.homeStatOrder)
        return kinds.isEmpty ? HomeStatKind.defaultOrder : kinds
    }

    private static let sampleValues = [12, 48, 7, 132, 24, 3]
}
