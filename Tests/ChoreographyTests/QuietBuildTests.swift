import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A slow build held down before the track's first peak (`QuietBuild`, ADR 0482's amendment),
/// on a generated track whose build the map calls a main part and the live reading doesn't.
@Suite(.largeStack) struct QuietBuildTests {
    static let peak = 100.0
    static let beat = SongPlanTests.beat

    /// Music as intense as `x`, as `SongPlanTests.map` reads it: its level, its low bands and
    /// 12 onsets a second at 1, a piano's note every 0.4 s, and a kick on each beat.
    static func music(_ seconds: Double, _ x: Float) -> LiveFeatures {
        func since(_ period: Double) -> Double { seconds.truncatingRemainder(dividingBy: period) }
        func pulse(_ period: Double) -> Float { Float(exp(-since(period) / 0.05)) }
        var bands = SIMD16<Float>(repeating: 0.3 + 0.4 * x)
        for band in Orbs.lowBands { bands[band] = 0.3 + 0.55 * x }
        var features = RiftPunchesTests.piano(seconds)
        (features.bands, features.level) = (bands, 0.6 + 0.35 * x)
        features.onsets = SIMD3(pulse(beat), pulse(1 / Double(max(12 * x - 2.3, 0.1))), 0)
        if since(beat) < 1 / DirectorTests.fps {
            features.drums = DrumReading(
                kick: 0.5, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                hatConfidence: 0)
        }
        features.melody = MelodyReading(key: features.notes[0], confidence: 0.8)
        return features
    }

    /// How intense the track is: a long build, then its peak.
    static func intensity(_ seconds: Double) -> Float {
        guard seconds < peak else { return 0.95 }
        let share = Float(seconds / peak)
        return 0.1 + 0.5 * share * share * share
    }
    static func build(_ seconds: Double) -> LiveFeatures { music(seconds, intensity(seconds)) }

    /// The map of `build`, which calls its second half a main part at 0.74.
    static let map: SongMap = {
        var map = SongPlanTests.map(
            duration: 240,
            [
                SongPlanTests.Part(start: 0, kind: .intro, intensity: 0.12),
                SongPlanTests.Part(start: 40, kind: .main, intensity: 0.4),
                SongPlanTests.Part(start: peak, kind: .main, intensity: 0.95),
            ])
        map.sections[1].intensity = 0.74
        return map
    }()

    /// The largest of each held answer over a window: the swimmers, the rifts' pushes summed,
    /// the takeover and the macro-event, and the hue's turn a second.
    struct Held {
        var swimmers: Float = 0
        var rifts: Float = 0
        var taken: Float = 0
        var cannon: Float = 0
        var hue: Float = 0
        /// The escaping strands' share of the ways out and their reach, each by the weight.
        var ways: Float = 0
        var reach: Float = 0
        var tracers: Float = 0
        var showing: Float = 0
    }

    struct Second {
        var budget: AnswerBudget
        var held = Held()
    }

    /// Each second of `music` under Answer Budget `lever`, with `map` or none.
    static func run(
        _ seconds: Int, map: SongMap?, lever: Double = 1, seed: UInt32 = 3,
        _ music: (Double) -> LiveFeatures
    ) -> [Second] {
        var base = TuningValues()
        base[.answerBudget] = lever
        // The seeds were drawn before a section's look changed over bars, a line leaned the draw of
        // looks (ADR 0553, 0554), the music led a mingle (ADR 0639) and a section kept the form (ADR 0645).
        (base[.lookBlend], base[.lineStrands], base[.formSpread]) = (0, 0, 0)
        base[.scenePressures] = 0
        var director = Director()
        director.startTrack(nil, seed: seed)
        if let map { director.useMap(map) }
        var hue: Float?
        return (0..<seconds).map { second in
            var held = Held()
            for frame in 0..<Int(DirectorTests.fps) {
                let time = Double(second) + Double(frame) / DirectorTests.fps
                let direction = director.step(
                    features: music(time), occupancy: nil, dt: Float(1 / DirectorTests.fps),
                    base: base, position: map == nil ? nil : time)
                held.swimmers = max(held.swimmers, direction.swimmers.share)
                held.rifts = max(
                    held.rifts, direction.riftPunches.rifts.map(\.strength).reduce(0, +))
                held.taken = max(held.taken, direction.field.weight, direction.macro.weight)
                held.cannon = max(
                    held.cannon, direction.cannon.amount, direction.hardForms.amount,
                    direction.cellSplit.amount)
                held.hue += abs(KeyHue.wrapped(direction.baseHue - (hue ?? direction.baseHue)))
                hue = direction.baseHue
                let strands = direction.escapeStrands
                held.ways = max(held.ways, strands.weight * strands.share)
                held.reach = max(held.reach, strands.weight * strands.reach)
                held.tracers = max(held.tracers, direction.tracerShowing.share)
                held.showing = max(held.showing, direction.swimmerShowing)
            }
            return Second(budget: director.answerBudget, held: held)
        }
    }

    /// While the track builds, few and small swimmers and rifts, no takeover, macro-event,
    /// cannon, hard form or split, and a hue that moves slowly, though the kick leads; the
    /// hold then opens over bars, not at once, and the peak is the largest thing so far. With
    /// the map, which calls the build's second half a main part, and with none.
    @Test(arguments: [true, false]) func aSlowBuildIsHeldThenOpensToItsPeak(mapped: Bool) {
        let seconds = Self.run(118, map: mapped ? Self.map : nil, Self.build)
        let build = seconds[10..<70]
        #expect(build.allSatisfy { $0.held.swimmers < 0.25 && $0.held.rifts < 0.5 })
        #expect(build.allSatisfy { $0.held.taken == 0 && $0.held.cannon == 0 })
        #expect(build.allSatisfy { $0.budget.restraint > 0.9 && $0.budget.lead == .kick })
        // Never empty: a rift still opens for some notes.
        #expect(build.contains { $0.held.rifts > 0.2 })
        let opening = seconds.map(\.budget.quiet.hold).filter { $0 > 0.1 && $0 < 0.9 }
        #expect(opening.count >= 4, "\(opening)")
        let peak = seconds[102...]
        #expect(peak.allSatisfy { $0.budget.quiet.hold < 0.05 && $0.budget.restraint < 0.05 })
        #expect(
            peak.map(\.held.rifts).max()! > 2 * build.map(\.held.rifts).max()!)
        let free = Self.run(70, map: mapped ? Self.map : nil, lever: 0, Self.build)[10...]
        #expect(free.allSatisfy { !$0.budget.quiet.isIn })
        #expect(
            build.map(\.held.hue).reduce(0, +) < 0.6 * free.map(\.held.hue).reduce(0, +))
    }

    /// While the build is held, strands still leave but few and short, and no tracer or swimmer
    /// showing is in; as it opens, all but the swimmers' reach their drawn size. Seed 1 has
    /// strands in the hold and after it, seed 12 strands and tracers after it.
    @Test func strandsAndTracersAreHeldThenOpen() {
        let mapped = Self.run(90, map: Self.map, seed: 1, Self.build).map(\.held)
        let live = Self.run(95, map: nil, seed: 12, Self.build).map(\.held)
        for seconds in [mapped, live] {
            let build = seconds[20..<55]
            #expect(build.allSatisfy { $0.reach < 1 && $0.ways < 0.025 })
            #expect(build.allSatisfy { $0.tracers < 1e-3 && $0.showing < 1e-3 })
            #expect(seconds[75...].contains { $0.reach > 2.5 })
        }
        #expect(mapped[20..<55].contains { $0.reach > 0.3 })
        #expect(live[75...].contains { $0.tracers == 1 })
    }

    /// A swimmer or a tracer showing that a near-whole hold turns away waits for its next own
    /// draw, not for the hold to open.
    @Test func aShowingTurnedAwayWaitsForItsNextDraw() throws {
        var (swimmers, tracers) = (SwimmerShowing(), TracerShowing())
        func run(_ change: Int, rare: Float) {
            for _ in 0..<300 {
                swimmers.step(
                    changes: change, seed: 3, suit: 1, lever: 1, rare: rare, beat: 0.5, dt: 0.02)
                tracers.step(
                    changes: change, seed: 3, pace: 1, lever: 1, rare: rare, beat: 0.5, dt: 0.02)
            }
        }
        var (turned, change) = (SIMD2<Int>.zero, 0)
        while turned.min() == 0 {
            change += 1
            try #require(change < 100)
            run(change, rare: 1)
            guard swimmers.share > 0 || tracers.share > 0 else { continue }
            turned &+= SIMD2(swimmers.share > 0 ? 1 : 0, tracers.share > 0 ? 1 : 0)
            run(change, rare: 0)
            #expect(swimmers.share == 0 && tracers.share == 0)
            run(change, rare: 1)
            #expect(swimmers.share == 0 && tracers.share == 0)
        }
    }

    /// The hold after 20 s of `moment`.
    static func hold(_ moment: QuietBuild.Moment) -> Float {
        var quiet = QuietBuild()
        for _ in 0..<400 { quiet.step(moment, lever: 1, dt: 0.05) }
        return quiet.hold
    }

    /// Held: a low part far under what the track reaches, before its first peak. Not held: the
    /// same after the peak; a loud, compressed track, whose low readings are close under its
    /// loudest; and, with no map, hard music, and a calm track minutes in.
    @Test func onlyABuildBeforeItsPeakIsHeld() {
        let low = QuietBuild.Moment(
            live: 0.1, most: 0.1, mapped: 0.7, climb: 0.4, isBefore: true, calm: 0.1,
            trackSeconds: 60, bursts: false, isIdle: false, beat: 0.5)
        #expect(Self.hold(low) > 0.95)
        var (past, compressed) = (low, low)
        past.isBefore = false
        compressed.climb = 0.08
        #expect(Self.hold(past) == 0)
        #expect(Self.hold(compressed) == 0)
        var calm = low
        (calm.mapped, calm.calm) = (nil, 0.6)
        #expect(Self.hold(calm) > 0.95)
        var (hard, late) = (calm, calm)
        (hard.calm, late.trackSeconds) = (0.1, 200)
        #expect(Self.hold(hard) == 0)
        #expect(Self.hold(late) == 0)
    }
}
