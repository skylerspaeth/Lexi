//
//  WaveformView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import SwiftUI

/// Draws a bar-style waveform from peak-amplitude bins, 0...1 each. Used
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
            let barWidth: CGFloat
            let visibleBins: ArraySlice<Float>
            if scrollsToLatest {
                barWidth = 2
                let capacity = max(1, Int(size.width / (barWidth + spacing)))
                visibleBins = bins.suffix(capacity)
            } else {
                barWidth = max(1, size.width / CGFloat(bins.count) - spacing)
                visibleBins = bins[...]
            }

            for (index, amplitude) in visibleBins.enumerated() {
                let x = CGFloat(index) * (barWidth + spacing)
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
