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
    @Environment(SyncMonitor.self) private var syncMonitor
    @Query private var settings: [AppSettings]

    var body: some View {
        Form {
            Section {
                Toggle(AppStrings.showFrontTextOnBackTitle, isOn: showFrontTextOnBackBinding)
                    .tint(.accentColor)
            } header: {
                Text(AppStrings.practiceSettingsTitle)
            } footer: {
                Text(AppStrings.showFrontTextOnBackFooter)
            }

            Section {
                Toggle(AppStrings.autoPlayAudioTitle, isOn: autoPlaysAudioBinding)
                    .tint(.accentColor)
            } footer: {
                Text(AppStrings.autoPlayAudioFooter)
            }

            Section {
                Picker(AppStrings.dayStartHourTitle, selection: dayStartHourBinding) {
                    ForEach(0..<24, id: \.self) { hour in
                        Text(Self.hourLabel(hour)).tag(hour)
                    }
                }
            } footer: {
                Text(AppStrings.dayStartHourFooter)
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
                NavigationLink {
                    TileStyleView()
                } label: {
                    LabeledContent(AppStrings.tileStyleTitle) {
                        Text(HomeTileStyle.current(in: settings).title)
                    }
                }
            } header: {
                Text(AppStrings.homeScreenSettingsTitle)
            }

            Section {
                NavigationLink(AppStrings.voiceModelsTitle) {
                    VoiceModelsView()
                }
            } header: {
                Text(AppStrings.voiceSettingsTitle)
            }

            Section {
                NavigationLink(AppStrings.globalStatsTitle) {
                    StatsView(scope: .app)
                }
            } header: {
                Text(AppStrings.statsTitle)
            }

            Section {
                Toggle(AppStrings.debugModeTitle, isOn: debugModeBinding)
                    .tint(.accentColor)
            } header: {
                Text(AppStrings.debugTitle)
            } footer: {
                Text(AppStrings.debugModeFooter)
            }

            Section {
                LabeledContent(AppStrings.syncStatusTitle, value: syncMonitor.status.title)
            } header: {
                Text(AppStrings.iCloudSyncTitle)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let detail = syncMonitor.status.detail {
                        Text(detail)
                    }
                    Text(AppStrings.iCloudSyncFooter)
                }
            }

            Section {
                LabeledContent(AppStrings.versionTitle, value: Self.version)
                Link(AppStrings.sourceCodeTitle, destination: Self.sourceCodeURL)
                Link(AppStrings.voiceLicensesTitle, destination: Self.voiceLicensesURL)
            } header: {
                Text(AppStrings.aboutTitle)
            } footer: {
                Text(AppStrings.aboutFooter)
            }
        }
        .navigationTitle(AppStrings.settingsTitle)
        .toolbar(.hidden, for: .tabBar)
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
            currentSettings?.autoPlaysAudio ?? true
        } set: { isEnabled in
            try? LexiDataService.setAutoPlaysAudio(isEnabled, in: modelContext)
        }
    }

    private var dayStartHourBinding: Binding<Int> {
        Binding {
            currentSettings?.dayStartHour ?? FSRSSchedulerService.defaultDayStartHour
        } set: { hour in
            try? LexiDataService.setDayStartHour(hour, in: modelContext)
        }
    }

    private static let sourceCodeURL = URL(string: "https://github.com/skylerspaeth/Lexi")!
    private static let voiceLicensesURL = URL(string: "https://lexi.skyspa.net/voices")!

    /// "1.1 (261203.1322)": the marketing version and the build number.
    private static let version: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }()

    /// "4:00 AM" or "04:00", per the user's locale.
    private static func hourLabel(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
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

            DefaultMarkedSlider(value: $value, range: range, step: 1, defaultValue: defaultValue)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .modelContainer(LexiModelContainer.preview)
    .environment(SyncMonitor())
}
