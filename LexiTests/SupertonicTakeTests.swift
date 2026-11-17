//
//  SupertonicTakeTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 11/11/26.
//

import Foundation
import Testing
@testable import Lexi_Languages

struct SupertonicTakeTests {
    private let sampleRate = 1_000

    /// Half a second of full-volume tone, then either a decay to -60 dB over
    /// half a second (a clean ending) or nothing at all (cut off while loud).
    private func take(fades: Bool) -> [Float] {
        let speech = (0..<500).map { Float($0 % 2 == 0 ? 1 : -1) }
        let tail = (0..<500).map { fades ? speech[$0] * Float(pow(10.0, -3.0 * Double($0) / 500)) : 0 }
        return speech + tail
    }

    @Test func endLevelIsLoudWhenSpeechIsCutOff() {
        #expect(SherpaEngine.endLevel(of: take(fades: false), sampleRate: sampleRate) > -1)
    }

    @Test func endLevelIsQuietWhenSpeechFadesOut() {
        #expect(SherpaEngine.endLevel(of: take(fades: true), sampleRate: sampleRate) < -35)
    }

    @Test func endLevelOfSilenceIsNegativeInfinity() {
        #expect(SherpaEngine.endLevel(of: [Float](repeating: 0, count: 100), sampleRate: sampleRate) == -.infinity)
        #expect(SherpaEngine.endLevel(of: [], sampleRate: sampleRate) == -.infinity)
    }

    @Test func stopsAtTheFirstCleanTake() {
        var seeds: [Int] = []
        let clean = take(fades: true)
        let result = SherpaEngine.bestTake(attempts: 5, sampleRate: sampleRate) { seed in
            seeds.append(seed)
            return seed < 2 ? take(fades: false) : clean
        }
        #expect(seeds == [0, 1, 2])
        #expect(result == clean)
    }

    @Test func aCleanFirstTakeIsRenderedOnce() {
        var renders = 0
        _ = SherpaEngine.bestTake(attempts: 5, sampleRate: sampleRate) { _ in
            renders += 1
            return take(fades: true)
        }
        #expect(renders == 1)
    }

    @Test func whenNoTakeIsCleanTheQuietestEndingWins() {
        // Every take is cut off, but the second one stops at half volume
        // instead of full volume.
        let loud = take(fades: false)
        var quieter = take(fades: false)
        quieter.replaceSubrange(450..<500, with: repeatElement(0.5, count: 50))
        let takes = [loud, quieter, loud]

        var renders = 0
        let result = SherpaEngine.bestTake(attempts: 3, sampleRate: sampleRate) { seed in
            renders += 1
            return takes[seed]
        }
        #expect(renders == 3)
        #expect(result == quieter)
    }
}
