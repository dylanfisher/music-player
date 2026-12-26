import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Colors drawn to go together, all through a track (ADR 0567).
@Suite(.largeStack) struct ColorSchemeTests {
    /// Over many seeds the schemes' dominants reach every sixth of the wheel and every kind
    /// comes up, hard tracks take one hue more often than calm ones, and one seed gives one scheme.
    @Test func theSeedsReachTheWholeWheelAndEveryKind() {
        func schemes(_ traits: TrackCharacter.Traits) -> [ColorScheme] {
            (0..<400).map { TrackCast(seed: $0, traits: traits, source: .sound).scheme }
        }
        let hard = schemes(TrackCharacter.Traits(hardness: 0.95, pace: 0.7, drops: 0.5, calm: 0))
        let calm = schemes(TrackCharacter.Traits(hardness: 0.05, pace: 0.2, drops: 0, calm: 0.9))
        for all in [hard, calm] {
            #expect(Set(all.map { Int($0.home * 6) }).count == 6)
            #expect(Set(all.map(\.kind)).count == ColorScheme.Kind.allCases.count)
        }
        func ones(_ all: [ColorScheme]) -> Int { all.count { $0.kind == .one } }
        #expect(ones(hard) > 2 * ones(calm), "\(ones(hard)) against \(ones(calm))")
        #expect(schemes(.neutral) == schemes(.neutral))
    }

    /// No color of a scheme is gray, too dark or out of range at any hue, and a small turn of the
    /// hue is a small change of each color. Fails where the wheel's lookup skips a step.
    @Test func theColorsAreClearAndTurnSmoothly() {
        for draw in stride(from: Float(0.02), to: 1, by: 0.049) {
            let scheme = ColorScheme(home: 0, draw: draw)
            var last = scheme.colors(hue: 0, saturation: 0.832)
            for step in 1...720 {
                let next = scheme.colors(hue: Float(step) / 720, saturation: 0.832)
                for (was, now) in [
                    (last.dominant, next.dominant), (last.support, next.support),
                    (last.accent, next.accent), (last.deep, next.deep), (last.way, next.way),
                ] {
                    #expect(now.max() > 0.2 && now.max() < 2 && now.min() >= 0, "\(now)")
                    #expect(now.min() < 0.75 * now.max(), "\(now) at \(draw)")
                    #expect(simd_reduce_max(abs(now - was)) < 0.12, "\(draw) at \(step)")
                }
                last = next
            }
        }
    }

    /// A new scheme comes in over seconds, from the colors shown.
    @Test func aNewSchemeEasesIn() {
        var show = ColorSchemeShow()
        show.step(ColorScheme(home: 0, draw: 0.25), hue: 0, saturation: 0.832, dt: 1.0 / 60)
        let next = ColorScheme(home: 0.5, draw: 0.6)
        var last = show.colors
        for _ in 0..<420 {
            show.step(next, hue: 0.5, saturation: 0.832, dt: 1.0 / 60)
            #expect(simd_reduce_max(abs(show.colors.dominant - last.dominant)) < 0.02)
            last = show.colors
        }
        #expect(show.colors == next.colors(hue: 0.5, saturation: 0.832))
    }

    /// A drum's quick turn of the hue moves the dominant at once and barely swings the others,
    /// here a support near green, which the hue passes by quickly.
    @Test func aQuickTurnBarelySwingsTheOtherColors() {
        let scheme = ColorScheme(home: 0.13, draw: 0.7)
        var show = ColorSchemeShow()
        show.step(scheme, hue: 0.12, saturation: 0.832, dt: 1.0 / 60)
        let was = show.colors
        for _ in 0..<6 { show.step(scheme, hue: 0.15, saturation: 0.832, dt: 1.0 / 60) }
        let turned = scheme.colors(hue: 0.15, saturation: 0.832)
        #expect(show.colors.dominant == turned.dominant)
        for part in [\ColorScheme.Colors.way, \.support, \.lit, \.deep] {
            let full = simd_length(turned[keyPath: part] - was[keyPath: part])
            #expect(simd_length(show.colors[keyPath: part] - was[keyPath: part]) < 0.2 * full)
        }
    }

    /// The director opens in the cast's scheme and draws others by the seed, and gives the
    /// panel's where one is held; at Color Schemes 0, none.
    @Test func theDirectorGivesTheTracksScheme() throws {
        func play(_ change: (inout TuningValues) -> Void) -> (Director, Direction) {
            var director = Director(seed: 5)
            director.startTrack(nil, seed: 5)
            var base = TuningValues()
            base[.leadVoice] = 0
            change(&base)
            var last = Direction(base: base)
            for index in 0..<1200 {
                last = director.step(
                    features: DirectorTests.hard(Double(index) / 60), occupancy: nil, dt: 1.0 / 60,
                    base: base)
            }
            return (director, last)
        }
        let (director, on) = play { _ in }
        let scheme = try #require(on.scheme)
        #expect(director.schemeWalk.scheme == scheme && on.schemeShare == 1)
        #expect(play { _ in }.1.scheme == scheme)
        #expect(play { $0[.colorSchemes] = 0 }.1.scheme == nil)
        let held = play { ($0[.schemeDraw], $0[.schemeHue]) = (0.4, 0.7) }.1
        #expect(held.scheme == ColorScheme(home: 0.7, draw: 0.4))
        #expect(abs(KeyHue.wrapped(held.baseHue - 0.7)) < 0.2, "\(held.baseHue)")
    }

    /// Over four minutes of one track the colors keep changing, reach most of the wheel and most
    /// kinds, never within the least time, and begin with the opening scheme; a bar of sections
    /// that turn all the time draws no more than that.
    @Test func aTrackGoesThroughManySchemes() throws {
        var (free, rainbows) = (0, 0)
        for seed in UInt32(1)...12 {
            var walk = SchemeWalk()
            let traits = TrackCharacter.Traits(hardness: 0.8, pace: 0.6, drops: 0.5, calm: 0.1)
            let opening = TrackCast(seed: seed, traits: traits, source: .sound).scheme
            var (seen, last): ([ColorScheme], Float) = ([], 0)
            for frame in 0..<14400 {
                let time = Float(frame) / 60
                let next = walk.step(
                    SchemeWalk.Moment(
                        opening: opening, traits: traits, seed: seed, section: Int(time / 5),
                        looks: Int(time / 32), bar: frame % 120 == 0), dt: 1.0 / 60)
                guard next != seen.last else { continue }
                #expect(seen.isEmpty || time - last >= SchemeWalk.leastSeconds - 0.1)
                (seen, last) = (seen + [next], time)
                if walk.isFree { free += 1 }
                if next.kind == .rainbow { rainbows += 1 }
            }
            #expect(seen.first == opening && (8...20).contains(seen.count), "\(seen.count)")
            #expect(Set(seen.map { Int($0.home * 6) }).count >= 4, "seed \(seed)")
            #expect(Set(seen.map(\.kind)).count >= 3, "seed \(seed)")
        }
        // Now and then, of some 150 draws.
        #expect((8...40).contains(free) && (4...40).contains(rainbows), "\(free), \(rainbows)")
    }

    /// A tune turns the scheme and leaves it near its home, wherever its notes lie on the wheel.
    @Test func aTuneLeavesTheSchemeNearItsHome() throws {
        for note: Float in [64, 69, 75] {
            var director = Director(seed: 3)
            director.startTrack(nil, seed: 3)
            LeadVoiceTests.play(&director, to: 20) { LeadVoiceTests.sung($0, note: note) }
            try #require(director.leadVoice.lead(of: .hue) == .melody)
            let home = director.schemePlace.home
            let far = abs(KeyHue.wrapped(director.hueLead.hue - home))
            #expect(far < 0.5 * ColorSchemePlace.pitchReach + 0.02, "note \(note): \(far)")
        }
    }

    /// While two palettes mix the saturation is the panel's at the least and most of the white is
    /// left out; with one alone both are as they were.
    @Test func aMixOfPalettesKeepsItsColor() {
        func step(_ share: Float, lever: Double = 1) -> Direction {
            var director = Director()
            var base = TuningValues()
            (base[.colorSchemes], base[.schemeDraw]) = (lever, 0.5)
            var direction = Direction(base: TuningValues())
            (direction.look.fromPalette, direction.look.palette) = (.mono, .ember)
            (direction.look.paletteShare, direction.saturation) = (share, 0.5)
            direction.whiteness = 0.25
            // Long enough for the scheme to have come in.
            director.stepScheme(&direction, at: nil, began: false, base: base, dt: 600)
            return direction
        }
        #expect(step(1).saturation == 0.5 && step(1).whiteness == 0.25)
        #expect(step(0.9).saturation > 0.8 && step(0.9).whiteness < 0.1)
        #expect(step(0.9, lever: 0).saturation == 0.5)
        #expect(step(0.05).saturation > 0.6 && step(0.05).saturation < 0.7)
    }
}
