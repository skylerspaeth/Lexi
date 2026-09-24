//
//  AudioTrimView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import SwiftUI

/// A waveform with two draggable handles for selecting a sub-range to keep.
/// There's no built-in iOS control for this (only video trimming is
/// system-provided), so this is the one genuinely custom piece of the audio
/// feature — everything else leans on `AVFoundation`.
struct AudioTrimView: View {
    let bins: [Float]
    let duration: TimeInterval
    @Binding var selection: ClosedRange<TimeInterval>
    /// When set, a playhead is drawn while it's playing.
    var playback: AudioPlaybackService?

    /// The size of each handle's touch target — wider than the visible
    /// capsule so it's still comfortable to grab precisely.
    private let handleHitWidth: CGFloat = 44
    private let handleVisibleWidth: CGFloat = 6
    private let accessibilityStep: TimeInterval = 0.1

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let startX = xPosition(for: selection.lowerBound, width: width)
            let endX = xPosition(for: selection.upperBound, width: width)

            ZStack(alignment: .topLeading) {
                WaveformView(bins: bins)

                // Dim everything outside the current selection.
                Rectangle()
                    .fill(.black.opacity(0.55))
                    .frame(width: max(0, startX), height: height)

                Rectangle()
                    .fill(.black.opacity(0.55))
                    .frame(width: max(0, width - endX), height: height)
                    .offset(x: endX)

                if let playback, playback.isPlaying {
                    TimelineView(.animation) { _ in
                        Capsule()
                            .fill(.white)
                            .frame(width: 2, height: height)
                            .shadow(color: .black.opacity(0.4), radius: 1)
                            .offset(x: xPosition(for: playback.currentTime, width: width) - 1)
                    }
                    .allowsHitTesting(false)
                }

                handle(x: startX, height: height, isStart: true, width: width)
                handle(x: endX, height: height, isStart: false, width: width)
            }
            .clipped()
        }
    }

    private func handle(x: CGFloat, height: CGFloat, isStart: Bool, width: CGFloat) -> some View {
        Capsule()
            .fill(Color.yellow)
            .frame(width: handleVisibleWidth, height: height)
            .frame(width: handleHitWidth, height: height)
            .contentShape(Rectangle())
            .position(x: x, y: height / 2)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        move(isStart: isStart, toX: value.location.x, width: width)
                    }
            )
            .accessibilityLabel(isStart ? AppStrings.trimStartHandleAccessibility : AppStrings.trimEndHandleAccessibility)
            .accessibilityValue(Text(TimeFormatting.clock(isStart ? selection.lowerBound : selection.upperBound)))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    adjust(isStart: isStart, by: accessibilityStep)
                case .decrement:
                    adjust(isStart: isStart, by: -accessibilityStep)
                default:
                    break
                }
            }
    }

    private func move(isStart: Bool, toX x: CGFloat, width: CGFloat) {
        let time = timeValue(forX: x, width: width)
        if isStart {
            let maxStart = selection.upperBound - AudioClipLimits.minSelectionDuration
            selection = min(max(0, time), max(0, maxStart))...selection.upperBound
        } else {
            let minEnd = selection.lowerBound + AudioClipLimits.minSelectionDuration
            selection = selection.lowerBound...max(minEnd, min(duration, time))
        }
    }

    private func adjust(isStart: Bool, by delta: TimeInterval) {
        if isStart {
            let newStart = min(max(0, selection.lowerBound + delta), selection.upperBound - AudioClipLimits.minSelectionDuration)
            selection = newStart...selection.upperBound
        } else {
            let newEnd = max(min(duration, selection.upperBound + delta), selection.lowerBound + AudioClipLimits.minSelectionDuration)
            selection = selection.lowerBound...newEnd
        }
    }

    private func xPosition(for time: TimeInterval, width: CGFloat) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(time / duration) * width
    }

    private func timeValue(forX x: CGFloat, width: CGFloat) -> TimeInterval {
        guard width > 0 else { return 0 }
        let clampedX = min(max(0, x), width)
        return TimeInterval(clampedX / width) * duration
    }
}

#Preview {
    @Previewable @State var selection: ClosedRange<TimeInterval> = 2...7
    return AudioTrimView(
        bins: (0..<80).map { i in Float(abs(sin(Double(i) / 5))) },
        duration: 10,
        selection: $selection
    )
    .frame(height: 100)
    .padding()
}
