//
//  DefaultMarkedSlider.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/16/26.
//

import SwiftUI
import UIKit

/// A slider with a small tick behind its track showing where the default
/// value sits, so people can see how far they've moved from it. The system's
/// `SliderTick` can't do this: given `ticks:` a slider only stops on the
/// listed values, and given a `step` it marks every one.
struct DefaultMarkedSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    let defaultValue: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.secondary.opacity(0.5))
                    .frame(width: 2, height: 10)
                    .offset(x: defaultMarkerOffset(trackWidth: proxy.size.width))

                if let step {
                    Slider(value: $value, in: range, step: step)
                } else {
                    Slider(value: $value, in: range)
                }
            }
        }
        .frame(height: 28)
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
