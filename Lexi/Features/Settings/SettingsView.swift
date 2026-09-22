//
//  SettingsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]
    private let syncStatus = SyncStatusProvider().status

    var body: some View {
        Form {
            Section {
                Toggle(AppStrings.showFrontTextOnBackTitle, isOn: showFrontTextOnBackBinding)
                Toggle(AppStrings.autoPlayAudioTitle, isOn: autoPlaysAudioBinding)
            } header: {
                Text(AppStrings.practiceSettingsTitle)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(AppStrings.showFrontTextOnBackFooter)
                    Text(AppStrings.autoPlayAudioFooter)
                }
            }

            Section {
                CardFontSizeSlider(
                    title: AppStrings.primaryCardFontSizeTitle,
                    value: primaryFontSizeBinding,
                    defaultValue: CardTypography.primaryDefaultSize
                )

                CardFontSizeSlider(
                    title: AppStrings.secondaryCardFontSizeTitle,
                    value: secondaryFontSizeBinding,
                    defaultValue: CardTypography.secondaryDefaultSize
                )
            } header: {
                Text(AppStrings.cardFontSizeTitle)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(AppStrings.cardFontSizePrimaryFooter)
                    Text(AppStrings.cardFontSizeSecondaryFooter)
                }
            }

            Section {
                Toggle(AppStrings.debugModeTitle, isOn: debugModeBinding)
            } header: {
                Text(AppStrings.debugTitle)
            } footer: {
                Text(AppStrings.debugModeFooter)
            }

            Section(AppStrings.iCloudSyncTitle) {
                Toggle(AppStrings.iCloudSyncTitle, isOn: .constant(false))
                    .disabled(true)

                LabeledContent(AppStrings.syncStatusTitle, value: syncStatus.title)
            }
        }
        .navigationTitle(AppStrings.settingsTitle)
    }

    private var debugModeBinding: Binding<Bool> {
        Binding {
            currentSettings?.isDebugModeEnabled ?? false
        } set: { isEnabled in
            try? LexiDataService.setDebugModeEnabled(isEnabled, in: modelContext)
        }
    }

    private var showFrontTextOnBackBinding: Binding<Bool> {
        Binding {
            currentSettings?.showsFrontTextOnCardBack ?? false
        } set: { isEnabled in
            try? LexiDataService.setShowsFrontTextOnCardBack(isEnabled, in: modelContext)
        }
    }

    private var autoPlaysAudioBinding: Binding<Bool> {
        Binding {
            currentSettings?.autoPlaysAudio ?? false
        } set: { isEnabled in
            try? LexiDataService.setAutoPlaysAudio(isEnabled, in: modelContext)
        }
    }

    private var primaryFontSizeBinding: Binding<Double> {
        Binding {
            currentSettings?.primaryCardFontSize ?? CardTypography.primaryDefaultSize
        } set: { size in
            try? LexiDataService.setPrimaryCardFontSize(size, in: modelContext)
        }
    }

    private var secondaryFontSizeBinding: Binding<Double> {
        Binding {
            currentSettings?.secondaryCardFontSize ?? CardTypography.secondaryDefaultSize
        } set: { size in
            try? LexiDataService.setSecondaryCardFontSize(size, in: modelContext)
        }
    }

    private var currentSettings: AppSettings? {
        settings.sorted { $0.createdAt < $1.createdAt }.first
    }
}

private struct CardFontSizeSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let defaultValue: Double

    private var range: ClosedRange<Double> { CardTypography.sizeRange }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            // Reserve height for the largest possible preview so the slider below
            // never shifts vertically as the sample text grows while dragging.
            Text("Aa")
                .font(.system(size: CGFloat(range.upperBound)))
                .opacity(0)
                .overlay(alignment: .bottomLeading) {
                    Text("Aa")
                        .font(.system(size: CGFloat(value)))
                }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.secondary.opacity(0.5))
                        .frame(width: 2, height: 10)
                        .offset(x: defaultMarkerOffset(trackWidth: proxy.size.width))

                    Slider(value: $value, in: range, step: 1)
                }
            }
            .frame(height: 28)
        }
        .padding(.vertical, 4)
    }

    /// Uses `UISlider`'s own thumb-geometry calculation (rather than an approximated
    /// inset) so the marker lines up with the real slider thumb regardless of how far
    /// `defaultValue` sits from the middle of `range` — a fixed inset guess only lines
    /// up near the track's center and drifts increasingly out of place near either end.
    private func defaultMarkerOffset(trackWidth: CGFloat) -> CGFloat {
        let slider = UISlider(frame: CGRect(x: 0, y: 0, width: trackWidth, height: 31))
        slider.minimumValue = Float(range.lowerBound)
        slider.maximumValue = Float(range.upperBound)
        let trackRect = slider.trackRect(forBounds: slider.bounds)
        let thumbRect = slider.thumbRect(forBounds: slider.bounds, trackRect: trackRect, value: Float(defaultValue))
        return thumbRect.midX - 1
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .modelContainer(LexiModelContainer.preview)
}
