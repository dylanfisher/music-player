import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The color expansion (ADR 0258): the key and chord hue, timbre warmth, element layers,
/// trails that cool, and what the shaders do with heat, depth and density.
@Suite(.largeStack) struct ColorExpansionTests {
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
        #expect(abs(chordHue([0, 4, 7]) - PitchMap.hue(ofClass: 0)) < 0.01)
        #expect(abs(chordHue([7, 11, 2]) - PitchMap.hue(ofClass: 7)) < 0.01)
        // A minor chord takes its relative major's hue, as a minor key does.
        #expect(abs(chordHue([2, 5, 9]) - PitchMap.hue(ofClass: 5)) < 0.01)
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
            dt: Self.step, calm: 0, keyColor: 1, timbreColor: 1, elementColor: 1)
        #expect(abs(KeyHue.wrapped(frame.pulled(0.4) - 0.4)) < 0.005)
    }

    /// Relative keys flip between major and minor often: the mode's move of the warmth eases
    /// instead of jumping.
    @Test func aFlipBetweenRelativeKeysEasesTheWarmth() {
        var colorist = Colorist()
        var last: Float?
        var steepest: Float = 0
        var modes: [Bool] = []
        for (tonic, minor) in [(9, true), (0, false)] {
            let features = Self.features(
                bands: SIMD16(repeating: 0.5), classes: Self.classes(tonic: tonic, minor: minor))
            for _ in 0..<Int(30 / Self.step) {
                let warmth = colorist.step(
                    features, dt: Self.step, calm: 0, keyColor: 1, timbreColor: 1, elementColor: 1
                ).warmth
                if let last { steepest = max(steepest, abs(warmth - last)) }
                last = warmth
            }
            modes.append(colorist.key.isMinor)
        }
        #expect(modes == [true, false], "the key never flipped: \(modes)")
        #expect(steepest < 0.01, "the warmth jumped \(steepest) in a step")
    }

    /// The chord's bend never flips sign where the chord crosses the far side of the wheel.
    @Test func theChordsBendIsSmoothAcrossTheWheel() {
        #expect(Colorist.bend(0.25, from: 0) > 0 && Colorist.bend(0.75, from: 0) < 0)
        #expect(abs(Colorist.bend(1.0 / 12, from: 0) - 1.0 / 12) < 0.005)
        var steepest: Float = 0
        for index in 0..<1000 {
            let gap = Float(index) / 1000
            steepest = max(
                steepest, abs(Colorist.bend(gap + 0.001, from: 0) - Colorist.bend(gap, from: 0)))
        }
        #expect(steepest < 0.0011, "\(steepest)")
    }

    /// A seek or a change of track inside a full arrangement in a clear key moves no color in
    /// one frame: the key, warmth, richness and accents cross over from where they were.
    @Test func aSeekOrATrackChangeMovesNoColorInAFrame() {
        let beat: Float = 60.0 / 128
        // The hats strike sixteenths, which the onsets hear, so the track reads busy, not calm.
        func features(_ time: Float) -> LiveFeatures {
            let since = time.truncatingRemainder(dividingBy: beat)
            let hat = time.truncatingRemainder(dividingBy: beat / 4)
            var bands = SIMD16<Float>(repeating: 0.4)
            for index in 0..<5 { bands[index] = max(0.7, 0.9 * exp(-since * 8)) }
            return Self.features(
                bands: bands, onsets: SIMD3(exp(-since / 0.12), 0, exp(-hat / 0.03)),
                classes: Self.classes(tonic: 9, minor: true), hats: 6, synth: 0.9)
        }
        var director = Director()
        let dt: Float = 1.0 / 60
        var time: Float = 0
        var seeks = 0
        var last: Colorist.Frame?
        var steepest: Float = 0
        var full = Colorist.Frame()
        for second in 0..<60 {
            if second == 40 { seeks += 1 }
            if second == 50 { director.startTrack(nil) }
            for _ in 0..<60 {
                let color = director.step(
                    features: features(time), occupancy: nil, dt: dt, base: TuningValues(),
                    seeks: seeks
                ).color
                if second == 39 { full = color }
                if let last, second >= 30 {
                    let moved = max(
                        abs(KeyHue.wrapped(color.pulled(0.3) - last.pulled(0.3))),
                        abs(color.richness - last.richness), abs(color.warmth - last.warmth),
                        abs(color.chordBend - last.chordBend),
                        simd_reduce_max(abs(color.accents - last.accents)))
                    steepest = max(steepest, moved)
                }
                last = color
                time += dt
            }
        }
        #expect(full.keyPull > 0.1 && simd_reduce_max(full.accents) > 0.05, "\(full)")
        #expect(steepest < 0.01, "the color moved \(steepest) in a frame")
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
                dt: Self.step, calm: 0, keyColor: 0, timbreColor: 0, elementColor: elementColor)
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

    /// On a real track a bass holds the low pulse up between kicks: each kick's rise still
    /// counts, as the director counts one, and offbeat hats at 110 BPM are a layer.
    @Test func aKickOverABassAndOffbeatHatsAreLayers() {
        var layers = ElementLayers()
        var time: Float = 0
        while time < 8 {
            let since = time.truncatingRemainder(dividingBy: 0.5)
            var features = Self.features(onsets: SIMD3(0.45 + 0.55 * exp(-since / 0.12), 0, 0))
            features.accents.hiHatRate = 110.0 / 60
            layers.step(features, dt: 1.0 / 120)
            time += 1.0 / 120
        }
        #expect(layers.presence.x > 0.9 && layers.presence.y > 0.9, "\(layers.presence)")
    }

    /// The synth layer hears the melody tracker, not the chroma: a held chord, one class far
    /// over the rest, with no tune tracked leaves it out, and a tracked tune brings it in. Fails
    /// with the old stand-out of the chroma (`Melody.standing(features.pitchClasses)`) in its
    /// place.
    @Test func aDroneIsNoSynthLayerAndATrackedTuneIs() {
        func synth(melody: MelodyReading) -> Float {
            var layers = ElementLayers()
            var features = Self.features()
            features.pitchClasses[0] = 1
            features.pitchClasses[7] = 0.1
            features.melody = melody
            for _ in 0..<Int(4 / Self.step) { layers.step(features, dt: Self.step) }
            return layers.presence.w
        }
        #expect(synth(melody: .none) < 0.05)
        #expect(synth(melody: MelodyReading(key: 72, confidence: 0.8)) > 0.5)
    }

    /// Orchestral music as the low onsets hear it: its timpani and basses at random gaps,
    /// about two a second, enough to count as a kick, and nothing else striking, so the
    /// track reads calm.
    static func timpani(_ seconds: Double) -> LiveFeatures {
        var features = DirectorTests.ambient(seconds)
        features.onsets = SIMD3(DirectorTests.randomPulse(seconds, group: 0, share: 0.2), 0, 0)
        return features
    }

    /// Calm music's low onsets can read as a kick, but its color isn't layered: the bare
    /// kick's single hue would take over an orchestra (ADR 0258). Hard music keeps its layers.
    @Test func calmMusicIsNotLayeredOnItsLowOnsets() {
        func run(_ source: (Double) -> LiveFeatures) -> (Director, [Colorist.Frame]) {
            var director = Director()
            var shaping = AudioShaping()
            var frames: [Colorist.Frame] = []
            for index in 0..<(60 * 60) {
                let time = Double(index) / 60
                let features = shaping.features(
                    live: source(time), mode: .live, smoothingSeconds: 0.1, dt: 1.0 / 60)
                let color = director.step(
                    features: features, occupancy: nil, dt: 1.0 / 60, base: TuningValues()
                ).color
                if time >= 30 { frames.append(color) }
            }
            return (director, frames)
        }
        let (calm, calmFrames) = run(Self.timpani)
        #expect(calm.character.traits.calm > 0.7, "\(calm.character.traits)")
        #expect(calm.colorist.layers.presence.x > 0.5, "the low onsets never read as a kick")
        #expect(calm.colorist.kick < 0.05, "\(calm.colorist.kick)")
        #expect(
            calmFrames.allSatisfy { $0.richness > 0.99 && simd_reduce_max($0.accents) < 0.01 },
            "\(calmFrames.last!)")
        let (hard, _) = run(DirectorTests.hard)
        #expect(hard.colorist.kick > 0.9, "\(hard.colorist.kick)")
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

    // MARK: Lightning

    static func orbs() -> [Orb] {
        [
            SIMD3<Float>(0.2, 0.1, 0), SIMD3<Float>(-0.3, 0.2, 0),
            SIMD3<Float>(0, -0.4, 0.1), SIMD3<Float>(0.4, -0.2, -0.1),
        ].map { Orb(center: SIMD4($0, 0.07), axis: SIMD4(0, 1, 0, 1), color: .zero, screen: .zero) }
    }

    @Test func lightningStrikesNearOrbsOnADropThenRests() {
        var bolt = ChainLightning(seed: 1)
        var active: [Float] = []
        var seedPulses = 0
        var time: Float = 0
        for frame in 0..<600 {
            bolt.step(
                dt: 1.0 / 60, weight: 1, burst: frame == 10 || frame == 40 ? 2 : 0, accent: 0,
                pulse: 0, orbs: Self.orbs(), accentsAllowed: true)
            time += 1.0 / 60
            if bolt.isActive { active.append(time) }
            if bolt.seedPulse > 0.5 { seedPulses += 1 }
        }
        let first = active.first ?? 0
        let last = active.last { $0 < 3 } ?? 0
        #expect(first > 10.0 / 60 + ChainLightning.delay - 0.03 && first < 0.4, "\(first)")
        #expect(last - first >= 0.3 && last - first <= 1.2, "\(last - first)")
        #expect(seedPulses == 1, "one strike seeded: \(seedPulses)")
        // The drop at frame 40 is inside the rest; the next strike is not before it ends.
        #expect(active.filter { $0 > 1.5 && $0 < 3 }.isEmpty)
        // Its seed origin lies on the dense shell near one of the visible orbs.
        var line = ChainLightning(seed: 1)
        for _ in 0..<12 {
            line.step(
                dt: 1.0 / 60, weight: 1, burst: 2, accent: 0, pulse: 0, orbs: Self.orbs(),
                accentsAllowed: true)
        }
        #expect(line.isActive && line.strength > 0)
        #expect(
            Self.orbs().contains {
                simd_distance($0.position, line.origin) <= 2.4 * max($0.center.w, 0.07) + 1e-4
            })
    }

    /// A strike's flash fades out to nothing at its end, never dropping in a frame, and its
    /// seed is found on the strike's first frame and lit on the next: near an orb's shell, or
    /// anywhere with no orb showing.
    @Test func aStrikeFadesOutAndSeedsItsDensestCell() {
        for orbs in [Self.orbs(), []] {
            var bolt = ChainLightning(seed: 1)
            var last: Float = 0
            var steepest: Float = 0
            var stages: [Float] = []
            for frame in 0..<120 {
                bolt.step(
                    dt: 1.0 / 60, weight: 1, burst: frame == 10 ? 2 : 0, accent: 0, pulse: 0,
                    orbs: orbs, accentsAllowed: true)
                steepest = max(steepest, last - bolt.strength)
                last = bolt.strength
                if bolt.seedStage != 0 { stages.append(bolt.seedStage) }
            }
            #expect(steepest < 0.08, "the flash fell \(steepest) in a frame")
            let reach = orbs.isEmpty ? ChainLightning.anywhere : ChainLightning.nearReach
            #expect(stages == [reach, -1], "\(stages)")
        }
    }

    /// A strike keeps the weight it struck with: the director's wander of the weight under it
    /// doesn't brighten or dim a flash already on its way.
    @Test func aStrikeKeepsTheWeightItStruckWith() {
        var held = ChainLightning(seed: 1)
        var moved = ChainLightning(seed: 1)
        var strengths: [(Float, Float)] = []
        for frame in 0..<60 {
            let burst: Float = frame == 10 ? 2 : 0
            let struck = held.isActive
            held.step(
                dt: 1.0 / 60, weight: 1, burst: burst, accent: 0, pulse: 0, orbs: Self.orbs(),
                accentsAllowed: true)
            moved.step(
                dt: 1.0 / 60, weight: struck ? 0.4 : 1, burst: burst, accent: 0, pulse: 0,
                orbs: Self.orbs(), accentsAllowed: true)
            if held.isActive { strengths.append((held.strength, moved.strength)) }
        }
        #expect(strengths.count > 10, "no strike")
        #expect(strengths.allSatisfy { $0.0 == $0.1 }, "\(strengths)")
    }

    @Test func lightningAtWeightZeroDrawsAndKeepsNothing() {
        var bolt = ChainLightning(seed: 1)
        for _ in 0..<600 {
            bolt.step(
                dt: 1.0 / 60, weight: 0, burst: 2, accent: 1, pulse: 1, orbs: Self.orbs(),
                accentsAllowed: true)
            #expect(!bolt.isActive && bolt.strength == 0 && bolt.seedPulse == 0)
        }
    }

    @Test func aBigAccentStrikesAtTheWeightsChanceAndRestsLonger() {
        func strikes(weight: Float, seconds: Int) -> Int {
            var bolt = ChainLightning(seed: 1)
            var count = 0
            var was = false
            for frame in 0..<(60 * seconds) {
                // An accent each second.
                let hit: Float = frame % 60 < 5 ? 1 : 0
                bolt.step(
                    dt: 1.0 / 60, weight: weight, burst: 0, accent: hit, pulse: hit,
                    orbs: Self.orbs(), accentsAllowed: true)
                if bolt.isActive && !was { count += 1 }
                was = bolt.isActive
            }
            return count
        }
        let always = strikes(weight: 1, seconds: 60)
        // About one in six seconds at most.
        #expect(always >= 7 && always <= 11, "\(always)")
        #expect(strikes(weight: 0.2, seconds: 60) < always)
    }

    /// An accent strikes only when allowed, a drop whatever the accents, and a track's seed
    /// gives its own strikes.
    @Test func anAccentStrikesOnlyWhenAllowedAndEachTrackHasItsOwn() {
        func strikes(seed: UInt32, allowed: Bool, burst: Float = 0) -> [Float] {
            var bolt = ChainLightning(seed: seed)
            var durations: [Float] = []
            for frame in 0..<(60 * 60) {
                let hit: Float = frame % 60 < 5 ? 1 : 0
                bolt.step(
                    dt: 1.0 / 60, weight: 1, burst: frame % 600 == 0 ? burst : 0, accent: hit,
                    pulse: hit, orbs: Self.orbs(), accentsAllowed: allowed)
                if bolt.seedPulse > 0.5 { durations.append(bolt.duration) }
            }
            return durations
        }
        #expect(strikes(seed: 1, allowed: false).isEmpty)
        #expect(strikes(seed: 1, allowed: false, burst: 2).count == 6)
        #expect(strikes(seed: 1, allowed: true) != strikes(seed: 2, allowed: true))
    }

    /// The director lets an accent strike only outside calm music and the event cadence.
    @Test func theDirectorHoldsAccentLightningInCalmAndAroundItsEvents() {
        func allowed(_ source: (Double) -> LiveFeatures) -> (share: Float, nearBurst: Int) {
            var director = Director()
            var lastBurst = -Int.max / 2
            var yes = 0
            var nearBurst = 0
            let frames = Int(240 * DirectorTests.fps)
            for index in 0..<frames {
                let direction = director.step(
                    features: source(Double(index) / DirectorTests.fps), occupancy: nil,
                    dt: Float(1 / DirectorTests.fps), base: TuningValues())
                if direction.burst > 0 { lastBurst = director.clock.beats }
                guard director.lightsAccents(direction) else { continue }
                yes += 1
                if Float(director.clock.beats - lastBurst) < CameraCuts.afterBurstBeats {
                    nearBurst += 1
                }
            }
            return (Float(yes) / Float(frames), nearBurst)
        }
        let hard = allowed(DirectorTests.hard)
        #expect(hard.share > 0.3 && hard.nearBurst == 0, "\(hard)")
        let calm = allowed(DirectorTests.ambient)
        #expect(calm.share < 0.2, "\(calm)")
    }
}
