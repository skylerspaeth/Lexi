//
//  WaveformViewTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 9/23/26.
//

import Testing
import SwiftUI
import UIKit
@testable import Lexi_Languages

@MainActor
struct WaveformViewTests {

    /// Regression: the live recording waveform froze around 4s in, because
    /// bars past the view's width were drawn off-canvas as samples kept
    /// arriving. With `scrollsToLatest`, the newest samples must be visible.
    @Test func liveWaveformShowsTheMostRecentSamplesOnceTheyOutnumberTheWidth() throws {
        // 300 quiet samples followed by 40 loud ones, in a 300pt-wide view
        // that only fits 75 bars.
        let bins = [Float](repeating: 0, count: 300) + [Float](repeating: 1, count: 40)
        let image = try render(bins: bins)

        // A loud bar spans the full height, so the very top row is lit
        // somewhere; quiet bars only cover the middle two pixels.
        #expect(rowHasInk(atY: 2, in: image))
    }

    @Test func aLiveWaveformWithFewSamplesStillDraws() throws {
        let image = try render(bins: [Float](repeating: 1, count: 10))

        #expect(rowHasInk(atY: 2, in: image))
    }

    /// Renders a live waveform in a 300x40pt view. `ImageRenderer` sometimes
    /// returns an empty frame for a `Canvas` that hasn't drawn yet (seen only
    /// while the whole suite runs), so an empty frame is rendered again. A view
    /// that really draws nothing stays empty on every attempt and still fails.
    private func render(bins: [Float]) throws -> CGImage {
        let view = WaveformView(bins: bins, color: .white, scrollsToLatest: true)
            .frame(width: 300, height: 40)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1

        var image = try #require(renderer.cgImage)
        for _ in 0..<5 where !hasInk(in: image) {
            image = try #require(renderer.cgImage)
        }
        return image
    }

    private func hasInk(in image: CGImage) -> Bool {
        (0..<image.height).contains { rowHasInk(atY: $0, in: image) }
    }

    private func rowHasInk(atY y: Int, in image: CGImage) -> Bool {
        let width = image.width
        var pixels = [UInt8](repeating: 0, count: width * image.height * 4)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: image.height))

        return (0..<width).contains { x in
            pixels[(y * width + x) * 4 + 3] > 0
        }
    }
}
