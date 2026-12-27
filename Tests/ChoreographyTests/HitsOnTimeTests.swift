import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The map's drums answered as they sound (`HitsOnTime`, ADR 0634), on made-up hits whose times
/// are known.
@Suite(.largeStack) struct HitsOnTimeTests {
    typealias Drum = DeepMap.Hits.Drum
    typealias Hit = DeepMap.Hits.Hit
    static let fps = 120.0
    /// How long after a hit strikes a tracker with no wait would tell it, and how much later each
    /// drum's does.
    static let heardSeconds = 0.006
    static func late(_ drum: Drum) -> Double {
        switch drum {
        case .kick: 0
        case .snare: 0.023
        case .tom: 0.14
        case .clap: 0.03
        case .hat: 0.052
        }
    }
    static func confidence(_ drum: Drum) -> Float { drum == .hat ? 0.7 : 0.4 }

    /// A hit answered: when, which and how large.
    struct Answer: Equatable {
        var at: Double
        var drum: Drum
        var strength: Float
    }

    /// The hits of a bar of 2 s, each bar: kicks and snares, off-beat hats a little swung, and a
    /// tom struck with a snare's neighbor.
    static func hits(from start: Double = 0, to end: Double, swing: Double = 0.03) -> [Hit] {
        let bar: [(Double, Drum, Float)] = [
            (0, .kick, 0.8), (0.25 + swing, .hat, 1), (0.5, .snare, 0.9), (0.75 + swing, .hat, 1),
            (1, .kick, 0.7), (1.13, .kick, 0.6), (1.25 + swing, .hat, 1), (1.5, .snare, 0.8),
            (1.71, .tom, 0.7), (1.86, .clap, 0.6),
        ]
        return stride(from: start, to: end, by: 2).flatMap { at in
            bar.map {
                Hit(seconds: at + $0.0, drum: $0.1, strength: $0.2, confidence: confidence($0.1))
            }
        }
    }

    /// The live features of the frame at `time` where `struck` sound: each told once, late.
    static func live(_ struck: [Hit], at time: Double, level: Float = 0.7) -> LiveFeatures {
        var features = LiveFeatures(
            bands: SIMD16(repeating: 0.5 + 0.1 * Float(sin(97 * time))), level: level,
            onsets: .zero, isTapped: true)
        for hit in struck {
            let told = hit.seconds + heardSeconds + late(hit.drum)
            guard told <= time, told > time - 1 / fps else { continue }
            let late = Float(late(hit.drum))
            switch hit.drum {
            case .kick:
                (features.drums.kick, features.drums.kickConfidence) = (hit.strength, 0.4)
            case .snare:
                (features.drums.snare, features.drums.snareConfidence) = (hit.strength, 0.4)
                features.drums.snareLateSeconds = late
            case .tom: (features.drums.tom, features.drums.tomLateSeconds) = (hit.strength, late)
            case .clap: (features.drums.clap, features.drums.clapLateSeconds) = (hit.strength, late)
            case .hat:
                (features.drums.hat, features.drums.hatConfidence) = (1, 0.7)
                features.drums.hatLateSeconds = late
            }
        }
        return features
    }

    static func answers(_ drums: DrumReading, at time: Double) -> [Answer] {
        [
            (Drum.kick, drums.kick), (.snare, drums.snare), (.tom, drums.tom),
            (.clap, drums.clap), (.hat, drums.hat),
        ].filter { $0.1 > 0 }.map { Answer(at: time, drum: $0.0, strength: $0.1) }
    }

    /// One frame of a run: what sounds, where the song's position is, and the map in hand.
    struct Moment {
        var struck: [Hit]
        var position: Double?
        var hits: DeepMap.Hits?
        var sought = false
        var level: Float = 0.7
    }

    /// The answers of a run of `seconds` at Hits on Time `lever`, each at the time it was given,
    /// and the live ones as they came.
    static func run(
        _ seconds: Double, lever: Float = 1, _ moment: (Double) -> Moment
    ) -> (answers: [Answer], live: [Answer]) {
        var onTime = HitsOnTime()
        var (given, came): ([Answer], [Answer]) = ([], [])
        for frame in 1...Int(seconds * fps) {
            let time = Double(frame) / fps
            let now = moment(time)
            let live = live(now.struck, at: time, level: now.level)
            let drums = onTime.step(
                live, hits: now.hits, at: now.position, sought: now.sought, lever: lever,
                dt: Float(1 / fps))
            given += answers(drums, at: time)
            came += answers(live.drums, at: time)
        }
        return (given, came)
    }

    /// The position runs 40 ms ahead of the sound, as through a device's latency. Every hit is
    /// answered once, at its size, on the first or the second frame it could be heard on, and none
    /// before it sounds. Fails if the position is taken for the sound, or an echo answers too.
    @Test func aMappedHitAnswersOnItsFrameAndOnce() {
        let struck = Self.hits(to: 30)
        let map = DeepMap.Hits(struck)
        let (answers, live) = Self.run(30) {
            Moment(struck: struck, position: $0 + 0.04, hits: map)
        }
        #expect(answers.count == struck.count && live.count == struck.count)
        for hit in struck where hit.seconds > 4 {
            let its = answers.filter {
                $0.drum == hit.drum && $0.at > hit.seconds - 0.1 && $0.at < hit.seconds + 0.2
                    && abs($0.strength - hit.strength) < 0.005
            }
            #expect(its.count == 1, "\(hit): \(its)")
            guard let answer = its.first else { continue }
            let late = answer.at - hit.seconds
            #expect(late >= Self.heardSeconds - 1e-3, "\(hit) \(late)")
            #expect(late <= Self.heardSeconds + 2 / Self.fps, "\(hit) \(late)")
        }
    }

    /// Hits the map lacks answer when they are told, and nothing else changes for them.
    @Test func aLiveHitTheMapLacksAnswersAsNow() {
        let struck = Self.hits(to: 30)
        let lacking = struck.filter { $0.drum == .snare && Int($0.seconds) % 8 == 5 }
        let map = DeepMap.Hits(struck.filter { !lacking.contains($0) })
        let (answers, live) = Self.run(30) {
            Moment(struck: struck, position: $0 + 0.02, hits: map)
        }
        #expect(lacking.count >= 3 && answers.count == struck.count)
        for hit in lacking {
            let told = live.filter { $0.drum == .snare && abs($0.at - hit.seconds) < 0.1 }
            #expect(told.count == 1 && answers.filter { told.contains($0) } == told, "\(hit)")
        }
    }

    /// A seek just after a hit was answered and before it is told: what was heard isn't answered
    /// again, and what comes is answered once each.
    @Test func aSeekAnswersNothingTwice() {
        let song = Self.hits(to: 120)
        let map = DeepMap.Hits(song)
        // Bar 5's second snare sounds at 11.5; the position jumps 20 ms after it to 61.0.
        let jump = 11.52
        let ahead = 0.02
        // The sound of the old place runs on until the new place's comes through the device.
        let struck =
            song.filter { $0.seconds < jump }
            + song.filter { $0.seconds >= 61 }.map {
                Hit(
                    seconds: $0.seconds - 61 + jump + ahead, drum: $0.drum, strength: $0.strength,
                    confidence: $0.confidence)
            }
        let end = 30.0
        let (answers, live) = Self.run(end) { time in
            Moment(
                struck: struck, position: time < jump ? time + ahead : 61 + time - jump, hits: map,
                sought: time >= jump && time - 1 / Self.fps < jump)
        }
        #expect(live.count == answers.count)
        for hit in struck where hit.seconds < end - 0.3 {
            let its = answers.filter {
                $0.drum == hit.drum && $0.at > hit.seconds && $0.at < hit.seconds + 0.17
                    && abs($0.strength - hit.strength) < 0.005
            }
            #expect(its.count == 1, "\(hit): \(its)")
        }
    }

    /// With no map, a map with no hits, no position, the lever at 0, or a map of other music, the
    /// drums are the live ones to the bit.
    @Test func withoutAMapThatAgreesTheDrumsAreTheLiveOnes() {
        let struck = Self.hits(to: 40)
        let map = DeepMap.Hits(struck)
        var random = SeededRandom(seed: 9)
        let other = DeepMap.Hits(
            struck.map {
                Hit(
                    seconds: 40 * Double(random.next()), drum: $0.drum, strength: 1,
                    confidence: $0.confidence)
            })
        let runs: [(String, Float, (Double) -> Moment)] = [
            ("no hits", 1, { Moment(struck: struck, position: $0, hits: nil) }),
            ("no position", 1, { _ in Moment(struck: struck, position: nil, hits: map) }),
            ("at 0", 0, { Moment(struck: struck, position: $0, hits: map) }),
            ("other music", 1, { Moment(struck: struck, position: $0, hits: other) }),
            ("too late a device", 1, { Moment(struck: struck, position: $0 + 0.2, hits: map) }),
        ]
        for (name, lever, moment) in runs {
            let (answers, live) = Self.run(40, lever: lever, moment)
            #expect(answers == live, "\(name)")
        }
    }

    /// A map that arrives in the middle takes over with no hit lost or answered twice, and a pause
    /// answers nothing while the position stands still or runs on over silence.
    @Test func aLateMapAndAPauseLoseAndDoubleNothing() {
        let song = Self.hits(to: 60)
        let map = DeepMap.Hits(song)
        // Paused from 20 s to 23 s; the position runs on for a quarter of a second.
        let struck =
            song.filter { $0.seconds < 20 }
            + song.filter { $0.seconds >= 20 }.map {
                Hit(
                    seconds: $0.seconds + 3, drum: $0.drum, strength: $0.strength,
                    confidence: $0.confidence)
            }
        let (answers, live) = Self.run(40) { time in
            let position =
                time < 20.25 ? time : time < 23 ? 20.25 : 20 + (time - 23) + 0.02
            var moment = Moment(struck: struck, position: position, hits: time < 8.6 ? nil : map)
            if time > 20.02, time < 23 { moment.level = 0 }
            return moment
        }
        #expect(answers.count == live.count)
        #expect(!answers.contains { $0.at > 20.2 && $0.at < 23 })
        // It leads the live ones both before the pause and after it.
        for span in [14.0..<19, 32.0..<39] {
            let snares = answers.filter { $0.drum == .snare && span.contains($0.at) }
            let told = live.filter { $0.drum == .snare && span.contains($0.at) }
            #expect(snares.count == told.count && !snares.isEmpty)
            #expect(zip(snares, told).allSatisfy { $1.at - $0.at > 0.01 }, "\(span)")
        }
    }

    /// The whole director: at 0, and with a map that has no hits, a run is the same to the bit, and
    /// at 1 as many snares throw the flock, as hard, sooner.
    @Test func atZeroTheDirectorIsAsBeforeAndAtOneItsSnaresComeSooner() {
        let struck = Self.hits(to: 40)
        func frames(_ hits: DeepMap.Hits?, lever: Double) -> [DirectorTests.Frame] {
            var base = TuningValues()
            (base[.hitsOnTime], base[.ownRhythm]) = (lever, 0)
            // What the drums claim of the body goes by the map's hits too (ADR 0640).
            base[.listeningAreas] = 0
            // Nor sections that keep the form (ADR 0645).
            base[.scenePressures] = 0
            var map = DirectorPhraseTests.map(duration: 40) {
                DirectorPhraseTests.deep(
                    grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
            }
            map.deep?.hits = hits
            return DirectorTests.run(
                seconds: 40, base: base, director: Director(seed: 5), map: map
            ) { time in
                var features = DirectorTests.hard(time)
                features.bands[15] = Float(0.5 + 0.1 * sin(97 * time))
                features.drums = Self.tellings(struck, at: time)
                return features
            }
        }
        let map = DeepMap.Hits(struck)
        let (off, unread) = (frames(map, lever: 0), frames(nil, lever: 1))
        #expect(off.map(\.direction) == unread.map(\.direction))
        func throwing(_ frames: [DirectorTests.Frame]) -> [(at: Double, size: Float)] {
            frames.filter { $0.direction.snareTwist != 0 && $0.time > 8 }
                .map { ($0.time, abs($0.direction.snareTwist)) }
        }
        let (before, now) = (throwing(off), throwing(frames(map, lever: 1)))
        #expect(before.count > 20 && now.count == before.count)
        #expect(zip(now, before).filter { $0.at < $1.at }.count > before.count * 9 / 10)
    }

    /// The live drums of the frame at `time` at the director tests' slower rate.
    static func tellings(_ struck: [Hit], at time: Double) -> DrumReading {
        var drums = DrumReading.none
        for step in 0..<Int(fps / DirectorTests.fps) {
            drums = drums.merged(with: live(struck, at: time - Double(step) / fps).drums)
        }
        return drums
    }
}
