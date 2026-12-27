import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The map's largest hit, quietest point, fill and fake drop, each answered on its time and
/// nowhere else (`MomentAnswer`, ADR 0473), on a hand-built map of `DirectorDropTests` whose
/// drop, at 19.5 s, falls after the run.
@Suite(.largeStack) struct MomentAnswerTests {
    static let beat = SongPlanTests.beat
    static let bar = 4 * beat
    static let hit = 5.0
    static let fill = 7.0
    static let quiet = 13.0
    static let fake = 17.0...18.0

    static let map = DirectorDropTests.map(
        before: .main, at: 19.5,
        moments: [
            DeepMap.Moment(kind: .largestHit, seconds: hit, confidence: 1),
            DeepMap.Moment(kind: .fill, seconds: fill, endSeconds: fill + bar, confidence: 1),
            DeepMap.Moment(kind: .quietest, seconds: quiet, confidence: 1),
            DeepMap.Moment(
                kind: .fakeDrop, seconds: fake.lowerBound, endSeconds: fake.upperBound,
                confidence: 1),
        ])

    /// Each frame of playing the map from 4 s to 19 s at 20 frames a second at Moment Answer
    /// `lever`: its time and the direction.
    static func play(lever: Float) -> [(seconds: Double, direction: Direction)] {
        var base = TuningValues()
        base[.momentAnswer] = Double(lever)
        // The answers' budget (ADR 0482) would hold this answer back in a quiet part.
        base[.answerBudget] = 0
        // The spin a flock keeps would carry an answer's kicks past its time (ADR 0546).
        base[.momentum] = 0
        // And the sound's own rocking (ADR 0550).
        (base[.swellStir], base[.wobbleRock]) = (0, 0)
        // And what hits leave in the shape (ADR 0551).
        base[.shapeMemory] = 0
        // And how near they bring the next new temper (ADR 0629).
        base[.manyFlocks] = 0
        // Nor parts of the body that hear parts of the music (ADR 0640).
        base[.listeningAreas] = 0
        // Nor sections that keep the form (ADR 0645).
        base[.scenePressures] = 0
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, at: 4, base: base)
        return (1...Int(15 * fps)).map { index in
            let time = 4 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: base, position: time)
            return (time, direction)
        }
    }

    /// Each moment's answer lies on its time: the largest hit's values at the tops of their
    /// ranges and never past them, a kick wave on it; the fill's partial throws and the wave
    /// on the next bar's first beat; the quietest's dim, still body; the fake's held kick and
    /// light. Elsewhere, and at Moment Answer 0 everywhere, the director is as before.
    @Test func eachMomentIsAnsweredOnItsTimeAndNowhereElse() throws {
        let (on, off) = (Self.play(lever: 1), Self.play(lever: 0))
        #expect(off.allSatisfy { $0.direction.moment == 0 })
        // The map's position runs a frame or so behind the time played.
        let frame = 0.15
        let windows: [ClosedRange<Double>] = [
            (Self.hit - Self.beat / 2)...(Self.hit + Self.beat / 2 + frame),
            Self.fill...(Self.fill + Self.bar + frame),
            (Self.quiet - 2 - Self.bar)...(Self.quiet + 2 + Self.bar + frame),
            Self.fake.lowerBound...(Self.fake.upperBound + frame),
        ]
        for (one, other) in zip(on, off) where !windows.contains(where: { $0 ~= one.seconds }) {
            #expect(
                PartTraitsTests.text(of: one.direction)
                    == PartTraitsTests.text(of: other.direction),
                "\(one.seconds)")
        }
        // The largest hit.
        let atHit = try #require(
            on.indices.max {
                on[$0].direction.orchestrated[.kickThrow]
                    < on[$1].direction.orchestrated[.kickThrow]
            })
        #expect(abs(on[atHit].seconds - Self.hit) <= 0.1, "\(on[atHit].seconds)")
        let hit = on[atHit].direction.orchestrated
        for tune in [Tune.kickThrow, .hitLight] {
            #expect(abs(hit[tune] - Float(tune.range.upperBound)) < 0.2, "\(tune)")
            #expect(
                on.allSatisfy { $0.direction.orchestrated[tune] <= Float(tune.range.upperBound) })
        }
        let waves = on.indices.filter {
            abs(on[$0].seconds - Self.hit) <= 0.1
                && on[$0].direction.kickWave > off[$0].direction.kickWave
        }
        #expect(waves.count == 1)
        // The fill: partial throws on its beats, never the whole body, and a wave after it.
        let inFill = on.indices.filter { (Self.fill..<(Self.fill + Self.bar)) ~= on[$0].seconds }
        #expect(inFill.allSatisfy { on[$0].direction.snarePart.kind != .whole })
        let stutters = inFill.filter {
            on[$0].direction.snareTwist != 0 && off[$0].direction.snareTwist == 0
        }
        #expect(stutters.count >= 2, "\(stutters.map { on[$0].seconds })")
        let resolves = on.indices.filter {
            abs(on[$0].seconds - Self.fill - Self.bar) <= 0.1
                && on[$0].direction.kickWave > off[$0].direction.kickWave
        }
        #expect(resolves.count == 1)
        // The quietest: dimmer and stiller over the seconds around it.
        let still = on.indices.filter { abs(on[$0].seconds - Self.quiet) <= 2 }
        #expect(!still.isEmpty)
        for index in still {
            #expect(on[index].direction.light < off[index].direction.light)
            #expect(on[index].direction.topSpeed <= off[index].direction.topSpeed)
        }
        // The fake: the kick and the light held back from its jump.
        let faking = on.indices.filter {
            ((Self.fake.lowerBound + 0.1)..<(Self.fake.upperBound - 0.2)) ~= on[$0].seconds
        }
        #expect(!faking.isEmpty)
        for index in faking {
            #expect(on[index].direction.light < off[index].direction.light)
            #expect(on[index].direction.kick <= off[index].direction.kick)
        }
    }

    /// The stillness lets go as the music comes back after the quietest point, and a shift answers;
    /// a small rise changes nothing, and before a drop it holds to the hit.
    @Test func theMusicComingBackEndsTheStillness() {
        /// The stillness a second after the point, and how many returns were answered, where the
        /// level goes from 0.1 to `level` half a second after it.
        func after(_ level: Float, cools: Bool = false) -> (still: Float, returns: Int) {
            var (answer, returns) = (MomentAnswer(), 0)
            for frame in 0...90 {
                let at = Self.quiet - 2 + Double(frame) / 30
                answer.step(
                    [DeepMap.Moment(kind: .quietest, seconds: Self.quiet, confidence: 1)], at: at,
                    lever: 1, beat: Self.beat, build: 0, level: at < Self.quiet + 0.5 ? 0.1 : level,
                    cools: cools)
                returns += answer.returned > 0 ? 1 : 0
            }
            return (answer.quiet, returns)
        }
        #expect(after(0.7).still < 0.05 && after(0.7).returns == 1)
        #expect(after(0.15).still == 1 && after(0.15).returns == 0)
        #expect(after(0.7, cools: true).still == 1 && after(0.7, cools: true).returns == 0)

        let of = Self.map
        var map = SongMap(
            durationSeconds: of.durationSeconds,
            frames: (0..<SongMap.frameCount(durationSeconds: of.durationSeconds)).map {
                var frame = of.frame($0)
                let at = Double($0) / SongMap.framesPerSecond
                if (12.5..<13.5) ~= at { frame.level = 0.1 }
                return frame
            }, beats: of.beats, sections: of.sections, character: of.character)
        map.deep = of.deep
        var director = DirectorPhraseTests.director(map, at: 10)
        for frame in 1...120 {
            let time = 10 + Double(frame) / 30
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 1 / 30,
                base: TuningValues(), position: time)
        }
        #expect(director.log.lines.filter { $0.contains("the music comes back") }.count == 1)
    }
}
