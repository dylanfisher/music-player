import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// Classical and wide-dynamic-range passages (ADR 0255): quiet acoustic passages stay clearly
/// visible, and sudden fortissimo transients out of quiet music trigger a proportional visual
/// surge.
@Suite(.largeStack) struct DynamicContrastTests {
    static let fps = DirectorTests.fps

    /// A Beethoven Op. 74 string-quartet stand-in: pianissimo strings for `quietSeconds`, then
    /// an abrupt fortissimo bow stroke at `quietSeconds` lasting `loudSeconds`.
    static func quartet(
        _ seconds: Double, quietLevel: Float = 0.16, loudLevel: Float = 0.78,
        quietSeconds: Double = 14, loudSeconds: Double = 3
    ) -> LiveFeatures {
        let isLoud = seconds >= quietSeconds && seconds < quietSeconds + loudSeconds
        let level = isLoud ? loudLevel : quietLevel
        var bands = SIMD16<Float>(repeating: level * 0.85)
        for band in Orbs.lowBands { bands[band] = level * 0.45 }
        let strike = seconds >= quietSeconds && seconds < quietSeconds + 0.08
        let midOnset: Float = strike ? 1 : 0
        let highOnset: Float = strike ? 1 : 0
        return LiveFeatures(
            bands: bands, level: level, onsets: SIMD3(0, midOnset, highOnset), isTapped: true)
    }

    static func run(
        seconds: Double, genre: String? = "Classical", source: (Double) -> LiveFeatures
    ) -> (frames: [DirectorTests.Frame], looks: [Look]) {
        var director = Director(seed: 11)
        director.startTrack(VisualizedTrack(title: "Op. 74", artist: "Beethoven", genre: genre))
        var shaping = AudioShaping()
        var frames: [DirectorTests.Frame] = []
        var looks: [Look] = []
        let base = TuningValues()
        var beats = 0
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base)
            frames.append(
                DirectorTests.Frame(
                    time: time, direction: direction, beats: director.clock.beats,
                    beatBegan: director.clock.beats != beats, phraseBeats: director.phraseBeats))
            looks.append(director.looks.look)
            beats = director.clock.beats
        }
        return (frames, looks)
    }

    /// Quiet acoustic/classical passages (both tagged and untagged) stay clearly lit instead of
    /// dimming below 1.0 toward black.
    @Test(arguments: ["Classical", nil] as [String?])
    func quietClassicalPassagesStayClearlyLit(_ genre: String?) {
        let result = Self.run(seconds: 20, genre: genre) {
            Self.quartet($0, quietLevel: 0.16, loudLevel: 0.16, quietSeconds: 25)
        }
        let steady = result.frames.filter { $0.time >= 6 && $0.time <= 18 }
        let minLight = steady.map(\.direction.light).min() ?? 0
        #expect(
            minLight >= 1.8,
            "quiet classical (\(genre ?? "untagged")) dimmed to light \(minLight)")
    }

    /// An abrupt fortissimo bow stroke out of a quiet passage triggers a strong visual reaction
    /// (speed surge, shock, spread contraction, light jump, and a look change), much stronger
    /// than a gentle rise from the same quiet floor.
    @Test func aFortissimoStrokeOutOfQuietTriggersADramaticProportionalSurge() {
        let fortissimo = Self.run(seconds: 20) {
            Self.quartet($0, quietLevel: 0.15, loudLevel: 0.80, quietSeconds: 14)
        }
        let gentle = Self.run(seconds: 20) {
            Self.quartet($0, quietLevel: 0.15, loudLevel: 0.32, quietSeconds: 14)
        }
        let alreadyLoud = Self.run(seconds: 20) {
            Self.quartet($0, quietLevel: 0.62, loudLevel: 0.80, quietSeconds: 14)
        }
        func window(_ run: (frames: [DirectorTests.Frame], looks: [Look]))
            -> (
                before: Direction, peakSpeed: Float, peakLight: Float, peakShock: Float,
                minSpread: Float, lookChanged: Bool
            )
        {
            let before = run.frames.first { abs($0.time - 13.8) < 0.02 }!.direction
            let after = run.frames.filter { $0.time >= 14.0 && $0.time <= 15.5 }
            let lookBefore = run.looks[Int(13.8 * Self.fps)]
            let lookAfter = run.looks[Int(15.5 * Self.fps)]
            return (
                before: before,
                peakSpeed: after.map(\.direction.topSpeed).max() ?? 0,
                peakLight: after.map(\.direction.light).max() ?? 0,
                peakShock: after.map(\.direction.shock).max() ?? 0,
                minSpread: after.map(\.direction.spread).min() ?? 1,
                lookChanged: lookAfter != lookBefore
            )
        }
        let ff = window(fortissimo)
        let mf = window(gentle)
        let loud = window(alreadyLoud)
        #expect(
            ff.peakSpeed > ff.before.topSpeed * 1.8,
            "fortissimo speed \(ff.peakSpeed) vs quiet \(ff.before.topSpeed)")
        #expect(ff.peakShock > 0.5, "fortissimo shock \(ff.peakShock)")
        #expect(
            ff.minSpread < ff.before.spread - 0.25,
            "fortissimo spread \(ff.minSpread) vs quiet \(ff.before.spread)")
        #expect(
            ff.peakLight > ff.before.light * 1.4,
            "fortissimo light \(ff.peakLight) vs \(ff.before.light)")
        #expect(ff.lookChanged, "fortissimo out of quiet should shift the look")
        let lookEventReported = fortissimo.frames.filter { $0.time >= 14.0 && $0.time <= 15.5 }
            .contains {
                if case .look = $0.direction.event { true } else { false }
            }
        #expect(lookEventReported, "contrast-surge look shift was not reported in direction.event")
        // Proportional: stronger than both a gentle rise and a small jump from already-loud music.
        #expect(ff.peakShock > mf.peakShock + 0.3, "ff \(ff.peakShock) vs gentle \(mf.peakShock)")
        #expect(ff.peakShock > loud.peakShock + 0.3, "ff \(ff.peakShock) vs loud \(loud.peakShock)")
    }

    /// A brief sub-2s musical rest between a quiet passage and a fortissimo bow stroke does not
    /// disarm contrast detection: the fortissimo entrance still fires its surge and look shift.
    @Test func aFortissimoStrokeAfterABriefRestStillTriggersAContrastSurge() {
        let run = Self.run(seconds: 20) { time in
            if time >= 13.0 && time < 14.0 {
                // Brief 1-second musical rest below SongCues.silentLevel while still playing.
                return LiveFeatures(bands: .zero, level: 0.02, onsets: .zero, isTapped: true)
            }
            return Self.quartet(time, quietLevel: 0.15, loudLevel: 0.80, quietSeconds: 14.0)
        }
        let before = run.frames.first { abs($0.time - 12.8) < 0.02 }!.direction
        let after = run.frames.filter { $0.time >= 14.0 && $0.time <= 15.5 }
        let peakShock = after.map(\.direction.shock).max() ?? 0
        let peakSpeed = after.map(\.direction.topSpeed).max() ?? 0
        let lookEvent = after.contains {
            if case .look = $0.direction.event { true } else { false }
        }
        #expect(peakShock > 0.5, "post-rest fortissimo shock \(peakShock)")
        #expect(
            peakSpeed > before.topSpeed * 1.8,
            "post-rest fortissimo speed \(peakSpeed) vs quiet \(before.topSpeed)")
        #expect(lookEvent, "post-rest fortissimo should report a look shift in direction.event")
    }
}
