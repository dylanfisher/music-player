import AppKit
import Foundation
import Testing

@testable import Analysis
@testable import Visualizer

/// The director (ADR 0246), driven frame by frame on the CPU: over the test pattern, over
/// music with no steady kick, and over nothing.
@Suite struct DirectorTests {
    static let fps = 60.0

    struct Frame {
        var time: Double
        var direction: Direction
        var beats: Int
        var beatBegan: Bool
        var phraseBeats: Int
    }

    /// Runs a director for `seconds` with the features `source` gives at each time, the
    /// occupancy `occupancy` gives, and `base`.
    static func run(
        seconds: Double, base: TuningValues = TuningValues(), director: Director = Director(),
        occupancy: (Double) -> Float? = { _ in nil }, source: (Double) -> LiveFeatures
    ) -> [Frame] {
        var director = director
        var shaping = AudioShaping()
        var frames: [Frame] = []
        var beats = director.clock.beats
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: occupancy(time), dt: Float(1 / fps), base: base)
            let now = director.clock.beats
            frames.append(
                Frame(
                    time: time, direction: direction, beats: now, beatBegan: now != beats,
                    phraseBeats: director.phraseBeats))
            beats = now
        }
        return frames
    }

    static func pattern(_ seconds: Double) -> LiveFeatures { TestPattern.at(seconds) }

    /// Music with no steady kick: onsets at seeded random gaps in each group, and levels that
    /// wander.
    static func noSteadyKick(_ seconds: Double) -> LiveFeatures {
        func pulse(_ group: Int) -> Float {
            // Onsets where a seeded hash of the 0.1 s slot falls under a share, so the gaps
            // are random and repeat.
            let slot = Int(seconds * 10)
            for back in 0..<6 {
                let at = slot - back
                var x = UInt32(truncatingIfNeeded: at &* 31 &+ group &* 7 &+ 11) &* 0x9E37_79B9
                x ^= x >> 15
                x &*= 0x85EB_CA6B
                x ^= x >> 13
                if Float(x) / 4_294_967_296 < 0.12 {
                    return Float(exp(-(seconds - Double(at) / 10) / 0.15))
                }
            }
            return 0
        }
        let level = Float(0.4 + 0.15 * sin(seconds * 0.21) + 0.05 * sin(seconds * 1.3))
        return LiveFeatures(
            bands: SIMD16(repeating: level), level: level,
            onsets: SIMD3(pulse(0), pulse(1), pulse(2)), isTapped: true)
    }

    /// What each phrase's downbeat fired, in order: a phrase event, or a drop's burst.
    static func downbeatEvents(_ frames: [Frame]) -> [(time: Double, event: Director.Event?)] {
        var found: [(Double, Director.Event?)] = []
        for (index, frame) in frames.enumerated()
        where frame.beatBegan && frame.beats % frame.phraseBeats == 0 {
            // A drop's burst a frame or two before its downbeat counts for it.
            let near = frames[max(index - 3, 0)...index].compactMap(\.direction.event)
            found.append(
                (
                    frame.time,
                    near.first { if case .phrase = $0 { true } else { false } }
                        ?? near.first { $0 == .cue(.drop) }
                ))
        }
        return found
    }

    @Test func thePatternsDropFiresABurstOnItsDownbeat() {
        let frames = Self.run(seconds: 50, source: Self.pattern)
        for drop in [16.0, 32, 48] {
            let near = frames.filter { abs($0.time - drop) < 0.05 }
            #expect(near.contains { $0.direction.burst > 0 }, "no burst at \(drop)")
            #expect(near.contains { $0.direction.event == .cue(.drop) }, "no drop at \(drop)")
            // The drop's beat is a phrase's downbeat.
            #expect(
                near.contains { $0.beatBegan && $0.beats % $0.phraseBeats == 0 },
                "the drop at \(drop) isn't a downbeat")
        }
    }

    @Test(arguments: ["pattern", "no steady kick"])
    func everyPhraseDownbeatFiresSomethingAndNeverTheSameTwice(_ music: String) {
        let source: (Double) -> LiveFeatures =
            music == "pattern" ? { Self.pattern($0) } : { Self.noSteadyKick($0) }
        let frames = Self.run(seconds: 240, source: source)
        let events = Self.downbeatEvents(frames)
        #expect(events.count >= 12, "\(events.count) downbeats")
        var last: Director.PhraseEvent?
        for (time, event) in events {
            switch event {
            case .phrase(let kind)?:
                #expect(kind != last, "\(kind.rawValue) twice in a row at \(time)")
                last = kind
            case .cue(.drop)?: last = .burst
            default: Issue.record("nothing fired at the downbeat at \(time)")
            }
        }
    }

    @Test func driftedValuesStayInTheirRangesAndNeverJump() {
        var base = TuningValues()
        base[.driftDepth] = 1
        base[.driftRate] = 4
        let frames = Self.run(seconds: 300, base: base, source: Self.pattern)
        let dt = Float(1 / Self.fps)
        let moved = Tune.allCases.filter { Direction(base: base).value(of: $0) != nil }
        #expect(moved.count == 17)
        for tune in moved {
            let range = tune.range
            let span = Float(range.upperBound - range.lowerBound)
            var steepest: Float = 0
            var values: [Float] = []
            for frame in frames {
                let value = frame.direction.value(of: tune)!
                #expect(
                    Double(value) >= range.lowerBound && Double(value) <= range.upperBound,
                    "\(tune.rawValue) at \(value)")
                if let last = values.last {
                    var change = abs(value - last)
                    // The hue goes around the wheel.
                    if tune == .baseHue { change = min(change, 1 - change) }
                    steepest = max(steepest, change)
                }
                values.append(value)
            }
            // Eased events included, nothing moves more than 3 spans a second.
            #expect(steepest <= 3 * span * dt, "\(tune.rawValue) stepped \(steepest)")
            // And everything moved.
            #expect(values.max()! - values.min()! > span * 0.02, "\(tune.rawValue) held still")
        }
    }

    @Test func theHueGoesAroundTheWholeWheel() {
        let frames = Self.run(seconds: 300, source: Self.pattern)
        var covered = Set<Int>()
        for frame in frames { covered.insert(Int(frame.direction.baseHue * 12)) }
        #expect(covered.count == 12, "\(covered.sorted())")
    }

    @Test func aRunRepeats() {
        let first = Self.run(seconds: 60, source: Self.noSteadyKick)
        let second = Self.run(seconds: 60, source: Self.noSteadyKick)
        #expect(first.map(\.direction) == second.map(\.direction))
        let reseeded = Self.run(
            seconds: 60, director: Director(seed: 2), source: Self.noSteadyKick)
        #expect(first.map(\.direction) != reseeded.map(\.direction))
    }

    @Test(arguments: [true, false])
    func lowOccupancyFiresAnEventWithinABound(_ tapped: Bool) throws {
        let clumpedFrom = 20.0
        let frames = Self.run(
            seconds: 40, occupancy: { $0 < clumpedFrom ? 0.3 : 0.02 },
            source: tapped ? Self.pattern : { _ in .untapped })
        let unclumps = frames.filter {
            if case .unclump = $0.direction.event { true } else { false }
        }
        #expect(!unclumps.contains { $0.time < clumpedFrom })
        let first = try #require(unclumps.first)
        // Four seconds, then the next beat; with nothing tapped, at once.
        let bound = clumpedFrom + Double(Director.clumpSeconds) + (tapped ? 0.5 : 0) + 2 / Self.fps
        #expect(first.time <= bound, "first at \(first.time)")
        #expect(first.direction.burst > 0 || first.direction.comet > 0)
    }

    @Test func intensityRaisesTheLightAndTheWhite() {
        let frames = Self.run(seconds: 50, source: Self.pattern)
        // Near the end of a phrase's loud part, and at the end of its breakdown.
        let loud = frames.first { abs($0.time - 43.9) < 0.01 }!.direction
        let quiet = frames.first { abs($0.time - 47.9) < 0.01 }!.direction
        #expect(loud.light > 1.5 && quiet.light < 0.7, "\(loud.light), \(quiet.light)")
        #expect(loud.whiteness > 0.3 && quiet.whiteness == 0)
        #expect(loud.whiteHot < quiet.whiteHot && loud.heat > quiet.heat)
    }

    @Test func aSectionsDownbeatChangesTheMoodThroughAllFour() {
        var moods: [Director.Mood] = []
        var director = Director()
        var shaping = AudioShaping()
        for index in 0..<Int(140 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: .untapped, mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues())
            if moods.last != director.mood {
                moods.append(director.mood)
                // At 120 BPM, a section is 32 s.
                #expect(
                    moods.count == 1 || abs(time - 32 * Double(moods.count - 1)) < 0.02,
                    "\(director.mood) at \(time)")
            }
        }
        #expect(Set(moods) == Set(Director.Mood.allCases), "\(moods)")
    }

    @Test func withTheDirectorOffTheRendererUsesThePanelsValues() {
        var base = TuningValues()
        base[.baseHue] = 0.3
        let off = DirectedTuning(base: base, direction: nil)
        for tune in Tune.allCases { #expect(off.float(tune) == base.float(tune)) }
        var direction = Direction(base: base)
        direction.baseHue = 0.31234
        let on = DirectedTuning(base: base, direction: direction)
        // Not snapped to the parameter's resolution.
        #expect(on.float(.baseHue) == 0.31234)
        #expect(on.float(.cohesion) == base.float(.cohesion))
    }

    /// A breakdown with a single bass hit every 3.1 s: each hit ends it and the next needs 4
    /// quiet beats, but a drop's burst and its move of the count come at most once in 16 beats,
    /// 8 s at 120.
    @Test func singleBassHitsInABreakdownBurstAtMostOnceIn16Beats() {
        func music(_ seconds: Double) -> LiveFeatures {
            if seconds < 10 {
                let since = seconds.truncatingRemainder(dividingBy: 0.5)
                let kick = Float(exp(-since / 0.15))
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.4 + 0.3 * kick), level: 0.6,
                    onsets: SIMD3(kick, 0, 0), isTapped: true)
            }
            let since = (seconds - 10).truncatingRemainder(dividingBy: 3.1)
            let hit = Float(exp(-since / 0.15))
            var bands = SIMD16<Float>(repeating: 0.05)
            for band in 0..<5 { bands[band] = 0.05 + 0.2 * hit }
            return LiveFeatures(
                bands: bands, level: 0.3, onsets: SIMD3(since < 0.05 ? 1 : hit, 0, 0),
                isTapped: true)
        }
        let frames = Self.run(seconds: 70, source: music)
        let drops = frames.filter { $0.direction.event == .cue(.drop) }
        let bursts = drops.filter { $0.direction.burst > 0 }
        #expect(!bursts.isEmpty)
        for (before, after) in zip(bursts, bursts.dropFirst()) {
            #expect(after.time - before.time >= 7.9, "drops at \(before.time) and \(after.time)")
        }
        // The others are only a shock.
        #expect(drops.count > bursts.count)
        #expect(drops.allSatisfy { $0.direction.shock > 0 || $0.direction.burst > 0 })
    }

    /// What a calm director may fire: a gentle phrase event, or an unclump.
    static func isGentle(_ event: Director.Event) -> Bool {
        switch event {
        case .phrase(let kind): Director.calmEvents.contains(kind)
        case .mood, .unclump: true
        case .cue, .bar: false
        }
    }

    /// With nothing tapped, or silence past a couple of seconds, the director is calm: no
    /// tempo lock, no bar shocks, bursts or comets, a gentle event on every other phrase, and
    /// the drift going on.
    @Test(arguments: ["nothing tapped", "silence"])
    func withNothingTappedOrSilenceItIsCalm(_ music: String) throws {
        let loud: Double = 20
        let silent = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
        func source(_ time: Double) -> LiveFeatures {
            if music == "nothing tapped" { return .untapped }
            return time < loud ? Self.pattern(time) : silent
        }
        let from = music == "nothing tapped" ? 0 : loud + Double(Director.calmSeconds) + 0.5
        let frames = Self.run(seconds: 280, source: source).filter { $0.time >= from }
        #expect(frames.allSatisfy { $0.direction.burst == 0 && $0.direction.comet == 0 })
        #expect(frames.allSatisfy { $0.direction.shock == 0 })
        let events = frames.compactMap(\.direction.event)
        #expect(events.allSatisfy(Self.isGentle), "\(events)")
        let phrases = events.filter { if case .phrase = $0 { true } else { false } }
        // A downbeat every 8 s, and every other one fires.
        let downbeats = (280 - from) / 8
        #expect(
            abs(Double(phrases.count) - downbeats / 2) <= 2,
            "\(phrases.count) of \(downbeats) downbeats")
        // The drift goes on.
        #expect(Set(frames.map(\.direction.topSpeed)).count > 100)
    }

    @Test func silenceReleasesTheTempoLock() {
        var director = Director()
        var shaping = AudioShaping()
        var lockedAtEnd = true
        for index in 0..<Int(40 * Self.fps) {
            let time = Double(index) / Self.fps
            let live =
                time < 20
                ? Self.pattern(time)
                : LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues())
            if time == 19.5 { #expect(director.clock.isLocked && !director.isCalm) }
            lockedAtEnd = director.clock.isLocked
        }
        #expect(!lockedAtEnd)
    }

    /// Starting the director moves no value more than a frame's drift in the first frame, and
    /// the drift's depth comes in over a couple of seconds.
    @Test func theDirectorStartsFromThePanelsValues() {
        var base = TuningValues()
        base[.driftDepth] = 1
        let frames = Self.run(seconds: 4, base: base, source: Self.pattern)
        let plain = Direction(base: base)
        for tune in Tune.allCases {
            guard let start = plain.value(of: tune), let first = frames[0].direction.value(of: tune)
            else { continue }
            let span = Float(tune.range.upperBound - tune.range.lowerBound)
            // The hue turns, and the camera's drift is the largest: under 2% of a range.
            var change = abs(first - start)
            if tune == .baseHue { change = min(change, 1 - change) }
            #expect(change < 0.02 * span, "\(tune.rawValue) jumped \(change) of \(span)")
        }
    }

    /// Switched on, the director starts over: a stale beat count and mood don't resume.
    @Test func switchingTheDirectorOnStartsItOver() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 4096)
        func step(_ seconds: Double, tuning: TuningValues) throws {
            renderer.tuning = tuning
            let commands = try #require(renderer.makeCommandBuffer())
            for index in 0..<Int(seconds * Self.fps) {
                renderer.encodeStep(
                    features: Self.pattern(Double(index) / Self.fps), dt: Float(1 / Self.fps),
                    on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
        }
        var on = TuningValues()
        on[.director] = 1
        var off = on
        off[.director] = 0
        try step(40, tuning: on)
        #expect(renderer.director.clock.beats > 40)
        try step(1, tuning: off)
        try step(0.1, tuning: on)
        #expect(renderer.director.clock.beats < 5, "\(renderer.director.clock.beats)")
    }

    /// Every line of the director's readout over a long run is no wider than the panel's
    /// widest other readout line, which sets the panel's width, so the longest event doesn't
    /// widen the panel.
    @MainActor @Test func theReadoutFitsThePanel() {
        let font = NSFont.monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        func width(_ line: String) -> CGFloat {
            (line as NSString).size(withAttributes: [.font: font]).width
        }
        let room = width(
            "GPU 12.34 ms  1,000,000 particles  step fixed 12.34 ms of 16.67 ms")
        var director = Director()
        var shaping = AudioShaping()
        var widest: CGFloat = 0
        var seen = Set<String>()
        for index in 0..<Int(1800 * Self.fps) {
            let time = Double(index) / Self.fps
            // Music, then silence, then music again, with a flock clumped for a while.
            let live: LiveFeatures =
                time < 300 || time > 900
                ? Self.pattern(time)
                : LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: time > 1200 ? 0.01 : 0.3,
                dt: Float(1 / Self.fps), base: TuningValues())
            if index % 6 == 0 {
                let lines = director.readout
                for (index, line) in lines.enumerated() {
                    seen.insert(line)
                    widest = max(widest, width((index == 0 ? "director " : "  ") + line))
                }
            }
        }
        // The longest label too, which a run may not reach.
        let longest = Director.Event.cue(.soundAfterSilence).description
        let line = "  shells  intensity 0.99  last \(longest)"
        widest = max(widest, width(line))
        #expect(widest <= room, "\(widest) of \(room)")
        #expect(seen.count > 50)
    }
}
