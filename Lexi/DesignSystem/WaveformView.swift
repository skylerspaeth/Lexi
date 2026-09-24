//
//  WaveformView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import SwiftUI

/// Draws a bar-style waveform from level bins, 0...1 each. Used
/// both for a static clip (bins from `WaveformAnalyzer`) and a live
/// recording (bins from `AudioRecorderService.levels`, growing over time) —
/// a `Canvas` redraws automatically as the array grows, so nothing else
/// about this view needs to know which case it's in.
struct WaveformView: View {
    let bins: [Float]
    var color: Color = .accentColor
    /// For a live, growing waveform: fixed-width bars, showing only the most
    /// recent ones that fit so it keeps scrolling instead of running off the
    /// edge once there are more samples than pixels (which froze it ~4s in).
    var scrollsToLatest = false

    var body: some View {
        Canvas { context, size in
            guard !bins.isEmpty, size.width > 0, size.height > 0 else { return }

            let spacing: CGFloat = 2
            let minBarHeight: CGFloat = 2
            let barWidth: CGFloat = 2
            let visibleBins: [Float]
            // Horizontal distance between bar starts.
            let pitch: CGFloat
            if scrollsToLatest {
                let capacity = max(1, Int(size.width / (barWidth + spacing)))
                visibleBins = Array(bins.suffix(capacity))
                pitch = barWidth + spacing
            } else {
                // A finished clip: the same 2pt bars as the live view, each
                // centered in an equal slice of the full width — position
                // must map linearly onto time, or trim handles and the
                // playhead drift away from what's audible. Source bins are
                // finer than the bars, so each bar takes its group's peak.
                let barCount = max(1, min(bins.count, Int(size.width / (barWidth + spacing))))
                visibleBins = (0..<barCount).map { bar in
                    let start = bar * bins.count / barCount
                    let end = max(start + 1, (bar + 1) * bins.count / barCount)
                    return bins[start..<end].max() ?? 0
                }
                pitch = size.width / CGFloat(barCount)
            }

            for (index, amplitude) in visibleBins.enumerated() {
                let x = CGFloat(index) * pitch + (pitch - barWidth) / 2
                let barHeight = max(minBarHeight, CGFloat(amplitude) * size.height)
                let rect = CGRect(x: x, y: (size.height - barHeight) / 2, width: barWidth, height: barHeight)
                context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    WaveformView(bins: (0..<60).map { i in Float(abs(sin(Double(i) / 4))) })
        .frame(height: 100)
        .padding()
}
