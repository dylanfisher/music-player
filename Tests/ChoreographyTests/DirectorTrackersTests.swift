import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The riff and the drums' pattern run live by the director on its beat clock (99v-c, ADR
/// 0261), on scripted features.
@Suite(.largeStack) struct DirectorTrackersTests {
    static let fps = DirectorTests.fps
    /// 150 BPM, off the riff's 120 BPM of seconds, so a riff counted in seconds misreads it.
    static let beatSeconds = 0.4
    /// A four-beat figure of eighth notes, no two alike.
    static let figure: [Float] = [60, 62, 64, 65, 67, 69, 71, 72]

    /// A kick on every beat, as a low onset and from `kicksFrom` as a drum hit, under the
    /// figure as the melody, at `confidence`, and the chroma.
    static func features(
        _ seconds: Double, confidence: Float = 0.8, kicksFrom: Double = 0, shiftEvery: Double = 0
    ) -> LiveFeatures {
        let since = seconds.truncatingRemainder(dividingBy: beatSeconds)
        let kick = Float(exp(-since / 0.15))
        var bands = SIMD16<Float>(repeating: 0.5)
        for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
        var made = LiveFeatures(
            bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
        var key = figure[Int(seconds / (beatSeconds / 2)) % figure.count]
        // Every `shiftEvery` beats the figure moves to a new key, a whole tone up, five times.
        if shiftEvery > 0 { key += Float(Int(seconds / beatSeconds / shiftEvery) % 5 * 2) }
        made.melody = MelodyReading(key: key, confidence: confidence)
        made.pitchClasses[Int(key) % 12] = 0.5
        if since < 1 / fps, seconds >= kicksFrom {
            made.drums = DrumReading(
                kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                hatConfidence: 0)
        }
        return made
    }

    /// A director that heard 20 s of it.
    static func heard() -> Director {
        var director = Director()
        for frame in 0..<Int(20 * fps) {
            _ = director.step(
                features: features(Double(frame) / fps), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues())
        }
        return director
    }

    /// Locked on the kick, the riff counts the figure in the clock's beats, not in seconds.
    @Test func theRiffCountsOnTheBeatClock() throws {
        let director = Self.heard()
        try #require(director.clock.isLocked && abs(director.clock.bpm - 150) < 3)
        let riff = director.trackers.riff
        #expect(!riff.inSeconds && riff.figureBeats == 4 && riff.figureConfidence >= 0.5, "\(riff)")
    }

    /// The live drums reach the pattern: a kick on every beat is four on the floor.
    @Test func thePatternHearsTheLiveDrums() {
        let pattern = Self.heard().trackers.pattern
        #expect(pattern.fourOnTheFloor, "\(pattern)")
    }

    /// A seek starts them over: what was heard before it says nothing of where it landed.
    @Test func aSeekStartsThemOver() {
        var director = Self.heard()
        _ = director.step(
            features: Self.features(20), occupancy: nil, dt: Float(1 / Self.fps),
            base: TuningValues(), seeks: 1)
        #expect(director.trackers.riff.figureBeats == 0, "\(director.trackers.riff)")
        #expect(!director.trackers.pattern.fourOnTheFloor, "\(director.trackers.pattern)")
    }

    /// Steps `director` from `from` to `to` seconds of the figure with the melody at
    /// `confidence` and the drums' kicks from `kicksFrom`, `each` called after every step with the time and the director; returns the largest
    /// change of a driver's share of the hue in one step.
    @discardableResult
    static func play(
        _ director: inout Director, from: Double = 0, to: Double, confidence: Float,
        kicksFrom: Double = 0, shiftEvery: Double = 0,
        each: (Double, Director) -> Void = { _, _ in }
    ) -> Float {
        var largest: Float = 0
        for frame in Int(from * fps)..<Int(to * fps) {
            let seconds = Double(frame) / fps
            let before = director.leadVoice.shares[LeadVoice.Channel.hue.rawValue]
            _ = director.step(
                features: features(
                    seconds, confidence: confidence, kicksFrom: kicksFrom, shiftEvery: shiftEvery),
                occupancy: nil,
                dt: Float(1 / fps), base: TuningValues())
            let change = director.leadVoice.shares[LeadVoice.Channel.hue.rawValue] - before
            largest = max(largest, change.max(), (-change).max())
            each(seconds, director)
        }
        return largest
    }

    /// The channels `director`'s riff leads.
    static func riffLeads(_ director: Director) -> [LeadVoice.Channel] {
        LeadVoice.Channel.allCases.filter { director.leadVoice.lead(of: $0) == .riff }
    }

    /// With the melody under its floor, the riff leads nothing until three of its figure's
    /// cycles are heard and it is at `TrackerRun.leading`; then it takes the shape, which no
    /// other driver holds, and from the next section's start the hue and the orbs too, never
    /// the place. Fails with no warm-up (`floor: 0` on the riff's row) or without its report
    /// (`reports[.riff] = 0` in `leadReports`).
    @Test func theRiffLeadsAfterItsWarmUp() throws {
        var director = Director()
        var first: Double?
        Self.play(&director, to: 34, confidence: 0.4) { seconds, director in
            guard first == nil, !Self.riffLeads(director).isEmpty else { return }
            first = seconds
            #expect(director.trackers.riff.figureConfidence >= TrackerRun.leading)
        }
        let warmUp = Double(RiffTracker.trustedCycles) * 4 * Self.beatSeconds
        let led = try #require(first, "the riff never led")
        #expect(led > warmUp, "led at \(led) s")
        #expect(director.melody.confidence < Melody.clear)
        #expect(Self.riffLeads(director) == [.hue, .shape, .orbs], "\(director.leadVoice.line)")
    }

    /// With the melody as sure as the riff, the melody keeps the hue and the shape through a
    /// section's start; once it fades under its keep the riff takes them, the hue's shares
    /// crossing over `LeadVoice.easeSeconds` with no step larger than one frame's ease and
    /// the lead's hue gliding. Fails with the riff before the melody in `Driver`'s order, or
    /// with shares that jump (`shares[index] = target` in `LeadVoice.step`).
    @Test func theMelodyKeepsTheLeadAndHandsItOverEased() throws {
        var director = Director()
        Self.play(&director, to: 34, confidence: 0.8)
        try #require(director.trackers.riff.figureConfidence >= TrackerRun.leading)
        #expect(director.leadVoice.lead(of: .hue) == .melody, "\(director.leadVoice.line)")
        #expect(director.leadVoice.lead(of: .shape) == .melody)
        var hue = director.hueLead.hue
        var glide: Float = 0
        let largest = Self.play(&director, from: 34, to: 44, confidence: 0.1) { _, director in
            glide = max(glide, abs(KeyHue.wrapped(director.hueLead.hue - hue)))
            hue = director.hueLead.hue
        }
        try #require(director.trackers.riff.figureConfidence >= TrackerRun.leading)
        #expect(director.leadVoice.lead(of: .hue) == .riff, "\(director.leadVoice.line)")
        #expect(director.leadVoice.lead(of: .shape) == .riff)
        #expect(director.leadVoice.share(of: .riff, in: .hue) > 0.9)
        #expect(largest <= Float(1 / Self.fps) / LeadVoice.easeSeconds * 1.01, "\(largest)")
        #expect(glide <= Float(1 / Self.fps) / LeadVoice.easeSeconds, "\(glide)")
    }

    /// The drums' kick coming in as four on the floor while the riff leads is a surge, which
    /// holds while the kick does and reports the kick's confidence, which
    /// `DrumTracker.kickTrust` caps under the surge's floor: it reaches the lead voice and
    /// leads nothing. Fails if the surge is only the hop the kick came in (`surging = surge`
    /// in `BeatTrackers.advance`).
    @Test func theSurgeUnderItsFloorNeverLeads() throws {
        var director = Director()
        var led = false
        Self.play(&director, to: 20, confidence: 0.8, kicksFrom: 10) { _, director in
            led =
                led
                || LeadVoice.Channel.allCases.contains {
                    director.leadVoice.lead(of: $0) == .surge
                }
        }
        try #require(director.trackers.pattern.fourOnTheFloor)
        #expect(director.trackers.surging)
        let surge = director.leadVoice.reports[.surge]
        #expect(surge > 0 && surge < TrackerRun.leading, "\(surge)")
        #expect(!led)
    }

    /// The riff's key is the melody's at its figure's change, held between: taken first once
    /// the figure may lead, then only at a change, and only of a note heard. Fails if it takes
    /// every note (`if true` for its condition in `RiffSteps.step`) or misses the changes
    /// (`riff.changed ||` dropped).
    @Test func theRiffsKeyStepsAtItsChanges() {
        var steps = RiffSteps()
        var riff = RiffReading.none
        func hear(_ key: Float, confidence: Float = 0.8) -> Float? {
            steps.step(riff: riff, melody: MelodyReading(key: key, confidence: confidence))
            return steps.key
        }
        riff.figureConfidence = TrackerRun.leading - 0.1
        #expect(hear(60) == nil)
        riff.figureConfidence = TrackerRun.leading
        #expect(hear(62) == 62)
        #expect(hear(64) == 62)
        riff.changed = true
        #expect(hear(67) == 67)
        #expect(hear(69, confidence: Melody.followed / 2) == 67)
        steps.restart()
        #expect(steps.key == nil)
    }

    /// While the riff leads, what it leads stands still over a figure whose notes span an
    /// octave: the shape's value holds at one of the figure's notes. Fails with the riff giving
    /// the melody's own key (`case .riff: melody.key` in `leadKey`).
    @Test func theRiffsValueHoldsBetweenItsChanges() throws {
        var director = Director()
        Self.play(&director, to: 34, confidence: 0.4)
        try #require(
            Self.riffLeads(director) == [.hue, .shape, .orbs], "\(director.leadVoice.line)")
        let key = try #require(director.riffSteps.key)
        #expect(Self.figure.contains(key), "\(key)")
        var values: [Float] = []
        Self.play(&director, from: 34, to: 38, confidence: 0.4) { _, director in
            values.append(director.leadChannels.shape.value)
        }
        #expect(values.max()! - values.min()! < 0.01, "\(values.min()!)...\(values.max()!)")
        #expect(abs(values.last! - key) < 0.01, "\(values.last!) against \(key)")
    }

    /// A figure that moves a whole tone up every 16 beats: the riff's key steps with it, once
    /// a move, each within half a beat of it (a change is known once its sixteenth ends, about
    /// a third of a beat after the move here), and holds between. Fails if the key misses the
    /// changes (`riff.changed ||` dropped in `RiffSteps.step`) or takes every note.
    @Test func theRiffsKeyFollowsTheFiguresMoves() throws {
        var director = Director()
        var moves: [(seconds: Double, key: Float)] = []
        var last: Float?
        Self.play(&director, to: 50, confidence: 0.4, shiftEvery: 16) { seconds, director in
            guard let key = director.riffSteps.key, key != last else { return }
            last = key
            moves.append((seconds, key))
        }
        let late = moves.filter { $0.seconds > 20 }
        let period = 16 * Self.beatSeconds
        // The moves after 20 s, at 25.6, 32, 38.4 and 44.8 s.
        try #require(late.count == 4, "\(moves)")
        for move in late {
            let since = move.seconds.truncatingRemainder(dividingBy: period)
            #expect(since <= Self.beatSeconds / 2, "\(move) is \(since) s late")
        }
    }
}
