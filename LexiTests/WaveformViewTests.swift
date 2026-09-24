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
        let view = WaveformView(bins: bins, color: .white, scrollsToLatest: true)
            .frame(width: 300, height: 40)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)

        // A loud bar spans the full height, so the very top row is lit
        // somewhere; quiet bars only cover the middle two pixels.
        #expect(rowHasInk(atY: 2, in: image))
    }

    @Test func aLiveWaveformWithFewSamplesStillDraws() throws {
        let view = WaveformView(bins: [Float](repeating: 1, count: 10), color: .white, scrollsToLatest: true)
            .frame(width: 300, height: 40)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)

        #expect(rowHasInk(atY: 2, in: image))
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
