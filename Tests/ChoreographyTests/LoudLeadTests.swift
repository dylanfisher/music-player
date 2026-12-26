import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// What is loud takes the picture, and a drop's run-up (ADR 0556), on a hand-built map: two
/// minutes of hard music with, from 60 s, a drum solo, a guitar with no drums or near silence, and
/// a drop at 72 s.
@Suite(.largeStack) struct LoudLeadTests {
    static let drop = 72.0

    static func map(
        _ part: (Double) -> (frame: SongMap.Frame, drums: Float, bass: Float), calm: Float = 0.02
    )
        -> SongMap
    {
        func at(_ seconds: Double) -> (frame: SongMap.Frame, drums: Float, bass: Float) {
            (60..<drop).contains(seconds) ? part(seconds) : (FiercePartsTests.whole, 0.7, 0.7)
        }
        func section(
            _ from: Double, _ to: Double, _ kind: SongSection.Kind, _ intensity: Float,
            rank: Int? = nil
        ) -> SongSection {
            SongSection(
                startSeconds: from, endSeconds: to, kind: kind, intensity: intensity, rise: 0.5,
                dropRank: rank, arrivalRank: nil)
        }
        var map = SongMap(
            durationSeconds: 120,
            frames: (0..<SongMap.frameCount(durationSeconds: 120)).map {
                at(Double($0) / SongMap.framesPerSecond).frame
            },
            beats: BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 240, confidence: 0.8),
            sections: [
                section(0, 60, .main, 0.9), section(60, drop, .breakdown, 0.3),
                section(drop, 120, .drop, 0.95, rank: 1),
            ],
            character: SongCharacter(calm: calm, hardness: 0.8, drops: 1, pace: 0.7))
        func layer(_ of: (Double) -> Float) -> SoundLayers.Layer {
            SoundLayers.Layer(
                reader: .musicUnderstanding,
                strength: Data((0..<120).map { UInt8(255 * of(Double($0))) }),
                present: [SoundLayers.Stretch(startSeconds: 0, endSeconds: 120)])
        }
        map.layers = SoundLayers(drums: layer { at($0).drums }, bass: layer { at($0).bass })
        return map
    }

    static let solo = (frame: FiercePartsTests.solo, drums: Float(0.35), bass: Float(0.08))
    static let guitar = (frame: FiercePartsTests.guitar, drums: Float(0.02), bass: Float(0.1))

    /// The directions from 55 to 75 s, a tom on every half beat where the drums stand alone, else a
    /// kick on each beat.
    static func run(
        _ map: SongMap, seed: UInt32 = 7, _ tune: (inout TuningValues) -> Void = { _ in }
    )
        -> [(seconds: Double, step: Direction, director: Director)]
    {
        var base = TuningValues()
        tune(&base)
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        return (55 * 60..<75 * 60).map { index in
            let seconds = Double(index) / 60
            let frame = map.frame(at: seconds)
            let alone = (60..<drop).contains(seconds)
            var features = LiveFeatures(
                bands: SIMD16(repeating: frame.low), level: frame.level, onsets: .zero,
                isTapped: true)
            if alone, index % 15 == 0 {
                features.onsets = SIMD3(0, 1, 0)
                features.drums.tom = 0.8
            } else if !alone, index % 30 == 0 {
                features.onsets = SIMD3(1, 0, 0)
                features.drums.kick = 0.8
                features.drums.kickConfidence = 0.4
            }
            let step = director.step(
                features: features, occupancy: nil, dt: 1 / 60, base: base, position: seconds)
            return (seconds, step, director)
        }
    }

    @Test func aDrumSoloMovesAStillBodyAndAGuitarStrainsIt() throws {
        let solo = Self.run(Self.map { _ in Self.solo }).filter { (63..<71).contains($0.seconds) }
        let last = try #require(solo.last)
        #expect(last.director.loud.drums > 0.4 && last.director.loud.strain < 0.1)
        #expect(solo.contains { $0.step.dropAct.act == .push && $0.step.dropAct.amount > 0.3 })
        // The tom's gusts come from sides of their own.
        #expect(
            Set(solo.filter { $0.step.dropAct.amount > 0.1 }.map(\.step.dropAct.seed)).count > 10)
        let guitar = Self.run(Self.map { _ in Self.guitar })
            .filter { (63..<71).contains($0.seconds) }
        #expect(guitar.allSatisfy { $0.director.loud.drums < 0.1 })
        #expect(guitar.contains { $0.step.dropAct.act != .push && $0.step.dropAct.amount > 0.15 })
    }

    /// A solo loses its color, and gets most of it back if it goes on; the edge stays as hard.
    @Test func aLongPartGetsItsColorBack() {
        var loud = LoudLead()
        func saturation(after seconds: Int) -> (color: Float, edge: Float) {
            for _ in 0..<seconds * 60 {
                loud.step(LoudLead.Moment(drums: 1, strain: 0), seed: 7, dt: 1 / 60)
            }
            var direction = Direction(base: TuningValues())
            let was = direction.saturation
            loud.apply(to: &direction, lever: 1, hard: 1, beat: 0.5, hasPush: true)
            return (direction.saturation / was, loud.edge)
        }
        let (early, late) = (saturation(after: 3), saturation(after: 6))
        #expect(early.color < 0.3 && late.color > 0.75)
        #expect(abs(early.edge - late.edge) < 0.01)
    }

    @Test func atZeroAndOnACalmTrackNothingChanges() throws {
        let map = Self.map { _ in Self.solo }
        let off = Self.run(map) { ($0[.loudLead], $0[.dropRunUp]) = (0, 0) }
        #expect(off.allSatisfy { $0.step.loudLead == 0 && $0.step.dropRunUp == 0 })
        #expect(off.allSatisfy { !$0.director.loud.isIn && $0.director.runUp.hush == 0 })
        let calm = Self.map({ _ in Self.solo }, calm: 0.58)
        let (without, with) = (
            Self.run(calm) { ($0[.loudLead], $0[.dropRunUp]) = (0, 0) }, Self.run(calm)
        )
        #expect(zip(without, with).allSatisfy { $0.step == $1.step })
    }

    /// The hits harden toward the drop, and what flashes there are keep the strobe's limits.
    @Test func theHitsHardenAndFlashSeldom() throws {
        let map = Self.map { _ in Self.solo }
        var most = 0
        for seed in UInt32(1)...6 {
            let steps = Self.run(map, seed: seed)
            func largest(_ range: Range<Double>) -> Float {
                steps.filter { range.contains($0.seconds) }.map { abs($0.step.snareTwist) }.max()!
            }
            #expect(largest(69..<71.5) > largest(61..<63.5))
            let flashes = zip(steps, steps.dropFirst()).filter {
                $0.director.runUp.flashed < $1.director.runUp.flashed
            }.map(\.1.seconds)
            #expect(flashes.count <= DropRunUp.flashes)
            #expect(zip(flashes, flashes.dropFirst()).allSatisfy { $1 - $0 > 1.0 / 3 })
            #expect(flashes.allSatisfy { $0 < Self.drop - 0.7 })
            most = max(most, flashes.count)
        }
        #expect(most > 0)
    }

    /// Near silence before the drop empties the picture, and the drop lets it go at once.
    @Test func aHushEmptiesThePicture() throws {
        let silence = SongMap.Frame(intensity: 0, level: 0.6, low: 0.3, onsetRate: 0.2)
        let map = Self.map { $0 < 68 ? Self.guitar : (silence, 0, 0) }
        func light(_ steps: [(seconds: Double, step: Direction, director: Director)], _ at: Double)
            -> Float
        { steps.first { $0.seconds >= at }!.step.light }
        let on = Self.run(map)
        let off = Self.run(map) { $0[.dropRunUp] = 0 }
        #expect(light(on, 71) < 0.3 * light(off, 71))
        #expect(light(on, 72.4) > 3 * light(on, 71) && light(on, 72.4) > light(off, 72.4))
    }
}
