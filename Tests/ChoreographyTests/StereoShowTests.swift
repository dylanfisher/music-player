import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The stereo image shown in light, colour and the hits' sides (ADR 0444), as the director
/// directs it.
@Suite(.largeStack) struct StereoShowTests {
    static let dt: Float = 1.0 / 60

    /// Features with `onsets`, each band group panned by `pan`, at `width`.
    static func heard(
        onsets: SIMD3<Float> = .zero, pan: SIMD3<Float> = .zero, width: Float = 0
    ) -> LiveFeatures {
        var made = LiveFeatures(
            bands: SIMD16(repeating: 0.5), level: 0.5, onsets: onsets, isTapped: true)
        made.stereo.pan = pan
        made.stereo.width = width
        return made
    }

    /// `show` stepped `frames` times over `features` with every lever at 1.
    static func stepped(
        _ features: LiveFeatures, frames: Int, from show: StereoShow = StereoShow()
    ) -> StereoShow {
        var show = show
        for _ in 0..<frames {
            show.step(features, fade: 1, lightLever: 1, toneLever: 1, hitsLever: 1, dt: dt)
        }
        return show
    }

    /// A hit in the high group panned left lights the left side only, rising over a few frames,
    /// not in one; one panned right the right side; a hit panned within the dead zone, as a
    /// usual master's low and mid groups are, lights neither. Mutations: the sides swapped
    /// (`max(pan, 0)` for the left); no dead zone (`deadPan` 0: the centred hit lights); no
    /// ease (the first frame is the whole light).
    @Test func aPannedHitLightsItsSideAndACentredOneNothing() {
        let left = Self.heard(onsets: SIMD3(0, 0, 1), pan: SIMD3(0, 0, -0.8))
        let first = Self.stepped(left, frames: 1)
        let lit = Self.stepped(left, frames: 20)
        #expect(lit.light.x > 0.5 * StereoShow.light && lit.light.y == 0, "\(lit.light)")
        #expect(first.light.x > 0 && first.light.x < 0.6 * lit.light.x, "\(first.light)")
        let right = Self.stepped(
            Self.heard(onsets: SIMD3(0, 1, 0), pan: SIMD3(0, 0.8, 0)), frames: 20)
        #expect(right.light.y > 0.5 * StereoShow.light && right.light.x == 0, "\(right.light)")
        let centred = Self.stepped(
            Self.heard(onsets: SIMD3(1, 1, 1), pan: SIMD3(0.1, -0.12, 0.14)), frames: 20)
        #expect(centred.light == .zero, "\(centred.light)")
        // The light falls once the onset has.
        let after = Self.stepped(Self.heard(pan: SIMD3(0, 0, -0.8)), frames: 60, from: lit)
        #expect(after.light.x < 0.01 * lit.light.x, "\(after.light)")
    }

    /// A wide mix turns the two sides' hue apart, up to `toneTurn`, easing over seconds; a mix
    /// as narrow as a usual master's keeps one hue, exactly. Mutation: the turn not gated by
    /// the width (`wide` = the width alone: the narrow mix turns).
    @Test func aWideMixTurnsTheSidesAndANarrowOneDoesNot() {
        let wide = Self.stepped(Self.heard(width: 0.6), frames: 600)
        #expect(
            abs(wide.tone - StereoShow.toneTurn) < 0.01 * StereoShow.toneTurn, "\(wide.tone)")
        let early = Self.stepped(Self.heard(width: 0.6), frames: 30)
        #expect(early.tone < 0.4 * wide.tone, "\(early.tone)")
        let narrow = Self.stepped(Self.heard(width: 0.12), frames: 600)
        #expect(narrow.tone == 0, "\(narrow.tone)")
    }

    /// The hat leans by the high group's pan and the snare by the mid and high groups', each at
    /// most `hitMost`; a piano note's place moves across the frame toward the mid group's pan,
    /// held inside `pianoEdge`, and a lane with no light stays. Mutations: the piano's shift
    /// signed the wrong way; the hat read from the low group.
    @Test func aPannedHitLeansToItsSide() {
        let hats = Self.stepped(Self.heard(pan: SIMD3(0.9, 0, -0.6)), frames: 120)
        #expect(hats.hitSides.x < -0.5 && hats.hitSides.y < 0, "\(hats.hitSides)")
        let hard = Self.stepped(Self.heard(pan: SIMD3(0, 1, 1)), frames: 120)
        #expect(hard.hitSides == SIMD2(repeating: StereoShow.hitMost), "\(hard.hitSides)")
        var glints = SIMD16<Float>.zero
        glints[0] = 0.85
        glints[2] = 1
        glints[4] = -0.5
        glints[6] = 1
        glints[8] = 0.3
        let right = Self.stepped(Self.heard(pan: SIMD3(0, 0.6, 0)), frames: 120)
        let moved = right.shifted(glints)
        #expect(moved[0] == StereoShow.pianoEdge, "\(moved[0])")
        #expect(moved[4] > -0.5 + 0.2, "\(moved[4])")
        #expect(moved[8] == 0.3 && moved[1] == glints[1], "\(moved)")
        let centred = Self.stepped(Self.heard(pan: SIMD3(0, 0.1, 0)), frames: 120)
        #expect(centred.shifted(glints) == glints)
    }

    /// A sweep of one a second is followed at its own period: the orbs' lean and the hits' side
    /// keep most of its swing, where the pan's own ease keeps a third, and its light goes from
    /// side to side with it, never on both. A mix opening wide spreads the body over seconds.
    /// At the levers' 0 neither moves anything (ADR 0506).
    @Test func aSweepIsFollowedAndAWideningSpreads() {
        func ran(sweep: Bool, widening: Float = 0, lever: Float = 1) -> [StereoVisuals] {
            var visuals = StereoVisuals()
            return (0..<360).map { frame in
                let pan = 0.6 * sin(2 * .pi * Float(frame) / 60)
                var heard = Self.heard(pan: SIMD3(0, pan, 0))
                heard.stereo.widening = widening
                if sweep {
                    heard.stereo.midSweep = PanMotion(
                        rateHz: 1, depth: 0.6, confidence: 1, offset: pan)
                }
                visuals.step(
                    heard, fade: 1, spreadLever: lever, orbLever: lever, sidesLever: lever,
                    dt: Self.dt)
                visuals.show.step(
                    heard, fade: 1, lightLever: lever, toneLever: lever, hitsLever: lever,
                    dt: Self.dt)
                return visuals
            }
        }
        let swept = ran(sweep: true)[180...]
        let eased = ran(sweep: false)[180...]
        #expect(swept.map(\.pan.y).max()! > 0.5 && eased.map(\.pan.y).max()! < 0.25)
        #expect(swept.map(\.show.hitPan.y).max()! > 1.3 * eased.map(\.show.hitPan.y).max()!)
        #expect(swept.map(\.show.light.x).max()! > 0.6 && swept.map(\.show.light.y).max()! > 0.6)
        #expect(swept.allSatisfy { min($0.show.light.x, $0.show.light.y) < 0.4 })
        #expect(eased.allSatisfy { $0.show.light == .zero })
        let wide = ran(sweep: false, widening: 1)
        #expect(wide[10].spread < 0.05 && wide[359].spread > 0.15, "\(wide[359].spread)")
        #expect(ran(sweep: true, widening: 1, lever: 0).allSatisfy { $0 == StereoVisuals() })
    }

    /// A director over 20 s of piano notes on a wide mix panned hard left, with hits in the mid
    /// and high groups: at the three levers' 0 (and the older stereo levers at 0) every frame's direction
    /// is the one a mono mix gives; at 1 the light, the hue turn and the hits' lean come on and
    /// the notes' places move left. Mutations: a lever left out (`hitsLever` not read: the
    /// notes move at 0); the direction not given the light (`stereoLight` left 0 at 1).
    @Test func theLeversAt0GiveTheMonoDirection() {
        let started = Date()
        let played = PianoKeysTests.notes(seconds: 20)
        func directions(wide: Bool, lever: Double) -> [Direction] {
            var director = Director(seed: 7)
            var base = TuningValues()
            for tune in [Tune.stereoSpread, .stereoOrbs, .stereoSides] { base[tune] = 0 }
            for tune in [Tune.stereoLight, .stereoTone, .stereoHits] { base[tune] = lever }
            return (0..<(20 * 60)).map { frame in
                var heard = PianoKeysTests.features(Double(frame) / 60, played)
                let beat = Float(frame % 30) / 30
                heard.onsets = SIMD3(0, 1, 1) * exp(-beat * 8)
                heard.piano = 0.9
                if wide {
                    heard.stereo.pan = SIMD3(repeating: -0.9)
                    heard.stereo.width = 0.7
                }
                return director.step(
                    features: heard, occupancy: nil, dt: Self.dt, base: base)
            }
        }
        let mono = directions(wide: false, lever: 1)
        let off = directions(wide: true, lever: 0)
        if let frame = zip(mono, off).enumerated().first(where: { $0.element.0 != $0.element.1 })?
            .offset
        {
            Issue.record("frame \(frame) differs from the mono mix's at the levers' 0")
        }
        let on = directions(wide: true, lever: 1)
        let late = on[(15 * 60)...]
        #expect(
            late.contains { $0.stereoLight.x > 0.5 } && late.allSatisfy { $0.stereoLight.y == 0 })
        #expect(late.allSatisfy { $0.stereoTone > 0.5 * StereoShow.toneTurn })
        #expect(late.allSatisfy { $0.stereoLight.z < 0 && $0.stereoLight.w < 0 })
        let shifted = zip(late, mono[(15 * 60)...]).filter { $0.0.glints[2] > 0 }
        #expect(
            !shifted.isEmpty && shifted.allSatisfy { $0.0.glints[0] < $0.1.glints[0] },
            "\(shifted.count) frames with a note")
        #expect(Date().timeIntervalSince(started) < 60)
    }
}
