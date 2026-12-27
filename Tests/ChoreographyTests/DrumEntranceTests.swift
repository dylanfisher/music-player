import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The drums coming in, answered as a small drop (`DrumEntrance`, ADR 0479's amendment), on
/// generated courses and hits at 138 BPM.
@Suite(.largeStack) struct DrumEntranceTests {
    typealias Bar = BreakIntensityTests.Bar

    static let bar = KickPatternTests.bar
    static let kit = Bar(kicks: [0, 4, 8, 12], snares: [4, 12])
    static let kickOnly = Bar(kicks: [0, 4, 8, 12], snares: [])
    static let roll = Bar(kicks: [], snares: [0, 2, 4, 6, 8, 10, 12, 14])
    static let empty = Bar(kicks: [], snares: [])

    /// The bars the kit comes in on in a map of 64 bars whose kick plays where `kick` says and
    /// whose hats, eight a bar, where `hats` does, and the bars it was away.
    static func planned(kick: (Int) -> Bool, hats: (Int) -> Bool) -> [[Int]]? {
        let map = map(kick: kick, hats: hats)
        return DrumEntrance.entrances(in: map, events: []).map { entrances in
            entrances.map { [Int(($0.seconds / bar).rounded()), Int($0.away)] }
        }
    }

    static func map(kick: (Int) -> Bool, hats: (Int) -> Bool) -> SongMap {
        var map = KickPatternTests.map(
            bars: 64, kick: KickPatternTests.kick(bars: 64) { kick($0) ? 4 : 0 })
        map.deep?.hats = KickPatternTests.kick(bars: 64) { hats($0) ? 8 : 0 }
        return map
    }

    /// From the map: hats joining a kick that plays from the start, as on Around The World,
    /// which `KickPattern` doesn't see, and the kit back after a break. None for a steady kit,
    /// one missed bar, a fill's bar inside a break, or a string of them.
    @Test func theMapsKitComesInOnItsBar() {
        #expect(Self.planned(kick: { _ in true }, hats: { $0 >= 16 }) == [[16, 16]])
        #expect(
            KickPattern(map: Self.map(kick: { _ in true }, hats: { $0 >= 16 })).returns.isEmpty)
        let broken: (Int) -> Bool = { !(24..<32).contains($0) }
        #expect(Self.planned(kick: broken, hats: { _ in true }) == [[32, 8]])
        #expect(Self.planned(kick: { _ in true }, hats: { _ in true }) == [])
        #expect(Self.planned(kick: { $0 != 24 }, hats: { $0 != 24 }) == [])
        let filled: (Int) -> Bool = { broken($0) || $0 == 28 }
        #expect(Self.planned(kick: filled, hats: { _ in true }) == [[32, 8]])
        let often = Self.planned(kick: { $0 % 8 >= 4 }, hats: { _ in true })!
        #expect(zip(often, often.dropFirst()).allSatisfy { $1[0] - $0[0] >= 16 }, "\(often)")
        #expect(
            DrumEntrance.entrances(in: KickPatternTests.map(bars: 64, kick: nil), events: [])
                == nil)
    }

    /// The hits in the frame that starts at `seconds`, for the bars `bars` gives.
    static func drums(_ seconds: Double, _ bars: (Int) -> Bar) -> DrumReading {
        let sixteenth = bar / 16
        let now = Int((seconds / sixteenth + 1e-6).rounded(.down))
        guard seconds - Double(now) * sixteenth < 1 / 60 - 1e-6 else { return .none }
        let bar = bars(now / 16)
        let (kick, snare) = (bar.kicks.contains(now % 16), bar.snares.contains(now % 16))
        return DrumReading(
            kick: kick ? 0.8 : 0, snare: snare ? 0.8 : 0, hat: 0, kickConfidence: kick ? 0.4 : 0,
            snareConfidence: snare ? 0.5 : 0, hatConfidence: 0)
    }

    /// The bars, from 0, in which the kit is heard to come in over 40 bars of `bars`.
    static func heard(_ bars: (Int) -> Bar) -> [Int] {
        var kit = DrumEntrance()
        let beat = Float(KickPatternTests.beat)
        return (0..<Int(40 * bar * 60)).compactMap { index in
            let seconds = Double(index) / 60
            return kit.hear(
                Self.drums(seconds, bars), trackSeconds: Float(seconds),
                beat: beat, dt: 1 / 60
            ).map { Int($0.seconds / bar) }
        }
    }

    /// Heard, with no map: one entrance in the kit's first bar, from the track's start, after a
    /// break or joining a kick; none for a steady kit, one missed bar or a roll without a kick.
    @Test func theKitIsHeardComingIn() {
        #expect(Self.heard { $0 < 8 ? Self.empty : Self.kit } == [8])
        #expect(Self.heard { $0 < 8 ? Self.kickOnly : Self.kit } == [8])
        #expect(Self.heard { (12..<18).contains($0) ? Self.empty : Self.kit } == [18])
        #expect(Self.heard { $0 == 20 ? Self.empty : Self.kit } == [])
        #expect(Self.heard { _ in Self.kit } == [])
        #expect(Self.heard { $0 >= 12 && $0 % 4 == 3 ? Self.roll : Self.empty } == [])
    }

    /// The director over 20 bars whose hats join the kick at bar 16, Entrance Answer at `lever`.
    static func direct(mapped: Bool, lever: Double) -> [(bar: Double, direction: Direction)] {
        var base = TuningValues()
        base[.entranceAnswer] = lever
        var director = Director()
        director.startTrack(nil, seed: 3)
        if mapped { director.useMap(map(kick: { _ in true }, hats: { $0 >= 16 })) }
        return (0..<Int(20 * bar * 60)).map { index in
            let seconds = Double(index) / 60
            var features = QuietBuildTests.music(seconds, 0.6)
            features.drums = Self.drums(seconds) {
                $0 < 16 ? Self.kickOnly : Self.kit
            }
            let direction = director.step(
                features: features, occupancy: nil, dt: 1 / 60, base: base,
                position: mapped ? seconds : nil)
            return (seconds / bar, direction)
        }
    }

    /// Through the director, one throw starts at bar 16 and is over in 2 beats, under a drop's,
    /// with the edge hard for the bar, on its beat with the map and in its first bar without;
    /// at Entrance Answer 0, none. A kick's own small throw (`DrumVerbs`) is under 0.2.
    @Test(arguments: [true, false]) func theEntranceThrowsOnce(mapped: Bool) throws {
        let frames = Self.direct(mapped: mapped, lever: 1)
        let thrown = frames.filter { $0.direction.release > 0.2 }
        let first = try #require(thrown.first)
        #expect(first.bar >= 16 && first.bar < (mapped ? 16.02 : 17), "\(first.bar)")
        #expect(thrown.last!.bar - first.bar < 0.51)
        let most = thrown.map(\.direction.release).max()!
        #expect(most > 0.5 && most <= SongPlan.lesserSize, "\(most)")
        let held = frames.first { $0.bar >= first.bar + 0.5 }!
        #expect(held.direction.body.softness < 0.001)
        #expect(
            frames.first { $0.bar >= first.bar - 0.1 }!.direction.body.softness > 0.001)
        #expect(
            Self.direct(mapped: mapped, lever: 0).allSatisfy { $0.direction.release < 0.2 })
    }

    /// On a section's start, as on Chubrub at 0:50, the look changes once, on the drums' beat
    /// and over two beats, not over the section's own long mingle; the throw is larger than a
    /// lesser drop's on hard music with drops, and under a whole one; and the light on the
    /// drums' hits is whole through the first bar. Half the tempo hides none of it: 4 bars at
    /// 87.5 BPM last as long as 6 at 128.
    @Test(arguments: [87.5, 128]) func theDrumsOnASectionsStartAreUnmistakable(bpm: Double) {
        let music = DrumEntranceMusic(bpm: bpm, away: 4, onSection: true)
        let frames = music.direct(lever: 1)
        let near = frames.filter { $0.beats >= -9 && $0.beats < 8 }
        let changes = zip(near, near.dropFirst()).filter { $0.changes != $1.changes }.map(\.1)
        #expect(changes.count == 1)
        #expect(changes.allSatisfy { $0.beats >= -0.01 && $0.beats < 0.1 }, "\(changes)")
        #expect(changes.allSatisfy { abs(Double($0.lookSeconds) - 2 * music.beat) < 0.01 })
        let most = near.map(\.direction.release).max()!
        #expect(most > SongPlan.lesserSize && most < 0.95, "\(most)")
        let bar = near.filter { $0.beats >= 0.1 && $0.beats < 4 }
        #expect(bar.allSatisfy { $0.direction.flash.level > 0.5 && $0.kickShare == 1 })
        #expect(near.first { $0.beats >= -0.1 }!.direction.rise > 0)
    }

    /// Three bars away are none at 128 BPM, but at 87.5, perhaps 175 read at half time, they
    /// last 8 s and are an entrance; and the same bars away are a larger one the longer they
    /// last.
    @Test func anAbsenceIsJudgedInSecondsToo() throws {
        func planned(_ bpm: Double, _ away: Int) throws -> [DrumEntrance.Entrance] {
            let music = DrumEntranceMusic(bpm: bpm, away: away, onSection: false)
            return try #require(DrumEntrance.entrances(in: music.map, events: []))
        }
        #expect(try planned(128, 3).isEmpty)
        #expect(try planned(87.5, 3).map { Int($0.away) } == [3])
        #expect(try planned(87.5, 8)[0].size > planned(128, 8)[0].size)
    }

    /// At Entrance Answer 0 the director over an entrance on a section's start is as it was
    /// before the drums' answer had a look change of its own, value for value. FNV-1a over every
    /// tenth frame's direction as text.
    @Test func atZeroTheDirectorIsAsBefore() {
        var print: UInt64 = 0xcbf2_9ce4_8422_2325
        let music = DrumEntranceMusic(bpm: 87.5, away: 8, onSection: true)
        var base = TuningValues()
        // Compositions came after the hash (ADR 0523).
        base[.ikebana] = 0
        // So did the hard views (ADR 0531).
        base[.hardViews] = 0
        // And the drums' own floor (round 13).
        base[.drumPresence] = 0
        // And the bass's notes (ADR 0542).
        base[.bassNotes] = 0
        // And the spin the flock keeps, and what a drop does to it (ADR 0546).
        (base[.momentum], base[.dropVerbs]) = (0, 0)
        // Nor are the flock's own time and its rest (ADR 0547, 0548).
        (base[.catchRelease], base[.quietRest]) = (0, 0)
        // Nor is how loud a part is against its intensity (ADR 0555).
        base[.fierceParts] = 0
        // And what a swell sounds like (ADR 0550).
        (base[.swellStir], base[.wobbleRock]) = (0, 0)
        // And what hits leave in the shape (ADR 0551).
        base[.shapeMemory] = 0
        // Nor are strands that follow a line and looks that assemble (ADR 0553, 0554); the
        // hash is with Long Blend at 0 and with a section's turn answered (ADR 0553).
        (base[.lineStrands], base[.lookBlend]) = (0, 0)
        // Nor what it does with the picture, nor the run-up to a drop (ADR 0556).
        (base[.loudLead], base[.dropRunUp]) = (0, 0)
        // Nor the track's own colors (ADR 0567).
        base[.colorSchemes] = 0
        // Nor where the camera looks and goes (ADR 0561). The hash is again from before it, with
        // the lever, which already turned the look round from inside, at 0.
        base[.cameraExplore] = 0
        // Nor what may live past the old edge (ADR 0573).
        base[.largerWorld] = 0
        // Nor values that drift together (ADR 0585).
        base[.sharedDrift] = 0
        // Nor what the readings move drawn per track (ADR 0587).
        base[.drawnWiring] = 0
        // Nor colors the particles hand on (ADR 0588).
        base[.inheritedColor] = 0
        base[.manyFlocks] = 0
        // Nor parts of the body that hear parts of the music (ADR 0640).
        base[.listeningAreas] = 0
        // Nor sections that keep the form (ADR 0645).
        base[.scenePressures] = 0
        // Nor mingles the music leads (ADR 0639).
        base[.formSpread] = 0
        // Nor a hard kick's dark (ADR 0607).
        base[.lightDrain] = 0
        // Nor the camera's small cuts on a run of hits (ADR 0633).
        base[.microCuts] = 0
        // Nor its arcs.
        base[.cameraArcs] = 0
        for frame in music.direct(lever: 0, base: base).enumerated().filter({ $0.offset % 10 == 0 })
        {
            // A free body's growth, which Bound Outline scales, came after (ADR 0614).
            var direction = frame.element.direction
            direction.body.free = FreeGrowth.Frame()
            for byte in PartTraitsTests.text(of: direction).utf8 {
                print = (print ^ UInt64(byte)) &* 0x100_0000_01b3
            }
        }
        // The hash is with the budget's higher floors and hits that stand out (ADR 0592).
        #expect(String(print, radix: 16) == "532060362bf6531a")
    }
}
