import Foundation
import Testing
import simd

@testable import Analysis
@testable import Visualizer

/// The color expansion (ADR 0258): the key and chord hue, timbre warmth, element layers,
/// trails that cool, and what the shaders do with heat, depth and density.
@Suite(.serialized) struct ColorExpansionTests {
    static let step: Float = 1.0 / 20

    static func features(
        bands: SIMD16<Float> = .zero, onsets: SIMD3<Float> = .zero,
        classes: SIMD16<Float> = .zero, hats: Float = 0, synth: Float = 0
    ) -> LiveFeatures {
        var features = LiveFeatures(
            bands: bands, level: 0.5, onsets: onsets, isTapped: true, pitchClasses: classes)
        features.accents.hiHatRate = hats
        features.synth.motifConfidence = synth
        return features
    }

    /// A key's profile as pitch classes: its tonic's profile turned to start at the tonic.
    static func classes(tonic: Int, minor: Bool) -> SIMD16<Float> {
        var classes = SIMD16<Float>.zero
        let profile = minor ? KeyHue.minor : KeyHue.major
        for index in 0..<12 { classes[(index + tonic) % 12] = profile[index] / 40 }
        return classes
    }

    static func hue(tonic: Int, minor: Bool) -> Float {
        var key = KeyHue()
        let features = Self.features(classes: classes(tonic: tonic, minor: minor))
        for _ in 0..<1200 { key.step(features, dt: step) }
        return key.hue
    }

    // MARK: Key and chord

    @Test func aKeyAndItsRelativeMinorShareAHueAndFifthsAreNeighbors() {
        let cMajor = Self.hue(tonic: 0, minor: false)
        let aMinor = Self.hue(tonic: 9, minor: true)
        let gMajor = Self.hue(tonic: 7, minor: false)
        let fSharp = Self.hue(tonic: 6, minor: false)
        #expect(abs(KeyHue.wrapped(cMajor - aMinor)) < 0.01, "\(cMajor) and \(aMinor)")
        #expect(abs(KeyHue.wrapped(gMajor - cMajor) - 1.0 / 12) < 0.01, "\(gMajor)")
        #expect(abs(KeyHue.wrapped(fSharp - cMajor)) > 0.45, "\(fSharp)")
    }

    @Test func noiseFindsNoKeyAndSilenceLetsItGo() {
        var key = KeyHue()
        let flat = Self.features(
            classes: SIMD16(repeating: 0.05).replacing(
                with: 0, where: SIMD16(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1) .== 1))
        for _ in 0..<600 { key.step(flat, dt: Self.step) }
        #expect(key.confidence < 0.2, "\(key.confidence)")
        for _ in 0..<1200 {
            key.step(Self.features(classes: Self.classes(tonic: 2, minor: false)), dt: Self.step)
        }
        #expect(key.confidence > 0.8, "\(key.confidence)")
        for _ in 0..<600 { key.step(.untapped, dt: Self.step) }
        #expect(key.confidence < 0.1, "\(key.confidence)")
    }

    @Test func theChordIsItsRootsHue() {
        func chordHue(_ notes: [Int]) -> Float {
            var classes = SIMD16<Float>.zero
            for note in notes { classes[note] = 0.3 }
            var key = KeyHue()
            for _ in 0..<200 { key.step(Self.features(classes: classes), dt: Self.step) }
            return key.chordHue
        }
        #expect(abs(chordHue([0, 4, 7]) - Melody.hue(of: 0, order: .fifths)) < 0.01)
        #expect(abs(chordHue([7, 11, 2]) - Melody.hue(of: 7, order: .fifths)) < 0.01)
        // A minor chord takes its relative major's hue, as a minor key does.
        #expect(abs(chordHue([2, 5, 9]) - Melody.hue(of: 5, order: .fifths)) < 0.01)
    }

    @Test func theTonicChordOfAMinorKeyBendsNothing() {
        for (tonic, minor) in [(0, false), (9, true), (2, true)] {
            var key = KeyHue()
            let heard = Self.features(classes: Self.classes(tonic: tonic, minor: minor))
            for _ in 0..<1200 { key.step(heard, dt: Self.step) }
            let bend = KeyHue.wrapped(key.chordHue - key.hue)
            #expect(key.tonic == tonic && key.isMinor == minor)
            #expect(abs(bend) < 0.01, "tonic \(tonic) minor \(minor): \(bend)")
        }
    }

    // MARK: Timbre and the pull

    @Test func aDarkSoundIsWarmAndAThinOneIsCool() throws {
        var dark = SIMD16<Float>.zero
        var thin = SIMD16<Float>.zero
        for index in 0..<16 {
            dark[index] = index < 5 ? 0.8 : 0.1
            thin[index] = index > 10 ? 0.8 : 0.1
        }
        #expect(try #require(Colorist.warmth(of: dark)) > 0.8)
        #expect(try #require(Colorist.warmth(of: thin)) < 0.2)
        #expect(Colorist.warmth(of: .zero) == nil)
    }

    @Test func theHuePullsTowardTheKeyAndTheWarmthAndNeverJumps() {
        var frame = Colorist.Frame()
        #expect(frame.pulled(0.3) == 0.3)
        frame.keyHue = 0.7
        frame.keyPull = 0.5
        frame.warmth = 1
        frame.warmthPull = 0.3
        var last = frame.pulled(0)
        var steepest: Float = 0
        for index in 1...2000 {
            let hue = Float(index) / 2000
            let now = frame.pulled(hue)
            steepest = max(steepest, abs(KeyHue.wrapped(now - last)))
            last = now
        }
        // The pull is at most 1 + share of the hue's own step.
        #expect(steepest < 2.0 / 2000 * 1.01, "\(steepest)")
        #expect(abs(KeyHue.wrapped(frame.pulled(0.6) - 0.7)) < abs(KeyHue.wrapped(0.6 - 0.7)))
    }

    @Test func aTrackStartsFromThePanelsHue() {
        var colorist = Colorist()
        let frame = colorist.step(
            Self.features(
                bands: SIMD16(repeating: 0.5), classes: Self.classes(tonic: 0, minor: false)),
            dt: Self.step, keyColor: 1, timbreColor: 1, elementColor: 1)
        #expect(abs(KeyHue.wrapped(frame.pulled(0.4) - 0.4)) < 0.005)
    }

    // MARK: Layers

    /// Seconds of a kick every half second, with the rest as asked.
    static func run(
        _ colorist: inout Colorist, seconds: Float, kick: Bool = true, hats: Float = 0,
        low: Float = 0, synth: Float = 0, elementColor: Float = 1
    ) -> Colorist.Frame {
        var frame = Colorist.Frame()
        var time: Float = 0
        while time < seconds {
            let beat = time.truncatingRemainder(dividingBy: 0.5)
            let onsets = SIMD3<Float>(kick && beat < 0.1 ? 1 : 0, 0, 0)
            var bands = SIMD16<Float>.zero
            for index in 0..<5 { bands[index] = max(low, kick ? 0.8 * exp(-beat * 8) : 0) }
            frame = colorist.step(
                Self.features(bands: bands, onsets: onsets, hats: hats, synth: synth),
                dt: Self.step, keyColor: 0, timbreColor: 0, elementColor: elementColor)
            time += Self.step
        }
        return frame
    }

    @Test func aBareKickHoldsOneHueAndEachEnteringElementUnlocksAColor() {
        var colorist = Colorist()
        let bare = Self.run(&colorist, seconds: 8)
        #expect(colorist.layers.presence.x > 0.9 && colorist.layers.presence.y < 0.05)
        #expect(bare.richness < 0.25, "\(bare.richness)")
        #expect(bare.accents == .zero || simd_reduce_max(bare.accents) < 0.01)
        let hats = Self.run(&colorist, seconds: 6, hats: 6)
        #expect(hats.richness > 0.8 && hats.accents.x > 0.08 && hats.accents.y < 0.01, "\(hats)")
        let bass = Self.run(&colorist, seconds: 8, hats: 6, low: 0.7)
        #expect(bass.accents.y > 0.08, "\(bass)")
        let synths = Self.run(&colorist, seconds: 6, hats: 6, low: 0.7, synth: 0.9)
        #expect(synths.accents.z > 0.08, "\(synths)")
        // Each leaves again.
        let bare2 = Self.run(&colorist, seconds: 14)
        #expect(bare2.richness < 0.3 && simd_reduce_max(bare2.accents) < 0.01, "\(bare2)")
    }

    @Test func musicWithoutAKickKeepsItsColorAndZeroLeavesItAlone() {
        var colorist = Colorist()
        let none = Self.run(&colorist, seconds: 10, kick: false, hats: 6, synth: 0.9)
        #expect(none.richness == 1 && none.accents == .zero, "\(none)")
        var off = Colorist()
        let zero = Self.run(&off, seconds: 10, elementColor: 0)
        #expect(zero.richness == 1 && zero.accents == .zero, "\(zero)")
    }

    // MARK: Trails

    @Test func trailsCoolIntoEmbersOrVioletAndFadeAlikeAtAnyFrameRate() {
        let off = TrailCooling.scales(amount: 0, warmth: 1)
        #expect(off == SIMD3(1, 1, 1))
        let embers = TrailCooling.scales(amount: 1, warmth: 1)
        #expect(embers.x > embers.y && embers.y > embers.z)
        let violet = TrailCooling.scales(amount: 1, warmth: 0)
        #expect(violet.z > violet.x && violet.x > violet.y)
        // A second at 30 and at 144 fps leaves the same light in each channel.
        func left(fps: Float) -> SIMD3<Float> {
            var light = SIMD3<Float>(repeating: 1)
            for _ in 0..<Int(fps) {
                let keeps = TrailCooling.keeps(dt: 1 / fps, seconds: 2, scales: embers)
                light *= SIMD3(keeps.x, keeps.y, keeps.z)
            }
            return light
        }
        let slow = left(fps: 30)
        let fast = left(fps: 144)
        #expect(simd_length(slow - fast) < 1e-4, "\(slow) against \(fast)")
        #expect(slow.x > slow.y && slow.y > slow.z)
        #expect(
            abs(TrailCooling.keeps(dt: 0.1, seconds: 2, scales: embers).w - Float(exp(-0.05)))
                < 1e-6)
    }

    @Test func noChannelOutlastsThePanelsFadeSoTheFlushKeepsItsWindow() {
        for warmth in stride(from: Float(0), through: 1, by: 0.25) {
            for amount in stride(from: Float(0), through: 1, by: 0.25) {
                let scales = TrailCooling.scales(amount: amount, warmth: warmth)
                #expect(scales.max() == 1 && scales.min() > 0, "\(scales) at \(warmth), \(amount)")
                // A flush fades the trails within `flushFade`; no channel takes longer.
                let times = FlockRenderer.flushFade * scales
                #expect(times.max() <= FlockRenderer.flushFade, "\(times)")
            }
        }
    }

    @Test func theTrailsTilesFadeEachChannelOnItsOwnClock() throws {
        let harness = try TileHarness(width: 64, height: 64)
        let scales = TrailCooling.scales(amount: 1, warmth: 1)
        let keeps = TrailCooling.keeps(dt: 1.0 / 120, seconds: 1, scales: scales)
        let planes = try harness.fadedPlanes(from: 4000, keeps: keeps, frames: 120)
        for (index, plane) in [planes.x, planes.y, planes.z, planes.w].enumerated() {
            let want = 4000 * pow(keeps[index], 120)
            #expect(abs(plane - want) < 0.03 * want + 1, "plane \(index): \(plane) against \(want)")
        }
        #expect(planes.x > planes.y && planes.y > planes.z)
    }

    // MARK: Lightning

    static func orbs() -> [Orb] {
        [
            SIMD4<Float>(100, 100, 20, 0), SIMD4<Float>(500, 120, 12, 0),
            SIMD4<Float>(300, 400, 15, 0), SIMD4<Float>(900, 600, 10, 0),
        ].map { Orb(center: .zero, axis: .zero, color: .zero, screen: $0) }
    }

    @Test func lightningStrikesBetweenOrbsOnADropThenRests() {
        var bolt = ChainLightning()
        var drawn: [Float] = []
        var time: Float = 0
        for frame in 0..<600 {
            bolt.step(
                dt: 1.0 / 60, weight: 1, burst: frame == 10 || frame == 40 ? 2 : 0, accent: 0,
                pulse: 0, orbs: Self.orbs(), height: 1080, color: SIMD3(1, 1, 1))
            time += 1.0 / 60
            if bolt.isDrawn { drawn.append(time) }
        }
        let first = drawn.first ?? 0
        let last = drawn.last { $0 < 3 } ?? 0
        #expect(first > 10.0 / 60 + ChainLightning.delay - 0.03 && first < 0.4, "\(first)")
        #expect(last - first <= ChainLightning.duration + 0.03, "\(last - first)")
        // The drop at frame 40 is inside the rest; the next strike is not before it ends.
        #expect(drawn.filter { $0 > 1 && $0 < 3 }.isEmpty)
        // The arcs start at the largest orb and go to its nearest neighbors.
        var line = ChainLightning()
        for _ in 0..<12 {
            line.step(
                dt: 1.0 / 60, weight: 1, burst: 2, accent: 0, pulse: 0, orbs: Self.orbs(),
                height: 1080, color: .zero)
        }
        #expect(line.isDrawn && line.packed[0].x == 3)
        let start = line.packed[ChainLightning.pointAt]
        #expect(SIMD2(start.x, start.y) == SIMD2(100, 100))
        let end = line.packed[ChainLightning.pointAt + ChainLightning.points - 1]
        #expect(SIMD2(end.x, end.y) == SIMD2(300, 400))
        // Jagged: a point is off the straight line.
        let middle = line.packed[ChainLightning.pointAt + 3]
        #expect(abs(middle.y - (100 + (middle.x - 100) * 300 / 200)) > 1)
    }

    @Test func aChangeOfTrackEndsAStrikeAndItsRest() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 1000)
        func steps(_ frames: Int, burst: Float) {
            for _ in 0..<frames {
                renderer.lightning.step(
                    dt: 1.0 / 60, weight: 1, burst: burst, accent: 0, pulse: 0,
                    orbs: Self.orbs(), height: 1080, color: .zero)
            }
        }
        func track(_ title: String) -> VisualizedTrack {
            VisualizedTrack(title: title, artist: nil, genre: nil)
        }
        renderer.follow(track: track("one"), seed: 1)
        steps(12, burst: 2)
        #expect(renderer.lightning.isDrawn)
        renderer.follow(track: track("two"), seed: 2)
        #expect(!renderer.lightning.isDrawn)
        // A strike that has ended starts a rest, which a change of track also ends.
        steps(12, burst: 2)
        steps(40, burst: 0)
        #expect(!renderer.lightning.isDrawn)
        renderer.follow(track: track("three"), seed: 3)
        steps(12, burst: 2)
        #expect(renderer.lightning.isDrawn)
    }

    @Test func lightningAtWeightZeroDrawsAndKeepsNothing() {
        var bolt = ChainLightning()
        for _ in 0..<600 {
            bolt.step(
                dt: 1.0 / 60, weight: 0, burst: 2, accent: 1, pulse: 1, orbs: Self.orbs(),
                height: 1080, color: .zero)
            #expect(!bolt.isDrawn && bolt.packed.allSatisfy { $0 == .zero })
        }
    }

    @Test func aBigAccentStrikesAtTheWeightsChanceAndRestsLonger() {
        func strikes(weight: Float, seconds: Int) -> Int {
            var bolt = ChainLightning()
            var count = 0
            var was = false
            for frame in 0..<(60 * seconds) {
                // An accent each second.
                let hit: Float = frame % 60 < 5 ? 1 : 0
                bolt.step(
                    dt: 1.0 / 60, weight: weight, burst: 0, accent: hit, pulse: hit,
                    orbs: Self.orbs(), height: 1080, color: .zero)
                if bolt.isDrawn && !was { count += 1 }
                was = bolt.isDrawn
            }
            return count
        }
        let always = strikes(weight: 1, seconds: 60)
        // About one in six seconds at most.
        #expect(always >= 8 && always <= 11, "\(always)")
        #expect(strikes(weight: 0.2, seconds: 60) < always)
    }
}
