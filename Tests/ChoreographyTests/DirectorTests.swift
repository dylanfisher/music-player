import AppKit
import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The director (ADR 0246), driven frame by frame on the CPU: over the test pattern, over
/// music with no steady kick, and over nothing.
@Suite(.largeStack) struct DirectorTests {
    static let fps = 60.0

    struct Frame {
        var time: Double
        var direction: Direction
        var beats: Int
        var beatBegan: Bool
        var phraseBeats: Int
        /// How much the cells look shows, 0 to 1.
        var cells: Float = 0
    }

    /// Runs a director for `seconds` with the features `source` gives at each time, the
    /// occupancy `occupancy` gives, `base`, and `map` if given.
    static func run(
        seconds: Double, base: TuningValues = TuningValues(), director: Director = Director(),
        map: SongMap? = nil, occupancy: (Double) -> Float? = { _ in nil },
        source: (Double) -> LiveFeatures
    ) -> [Frame] {
        var director = director
        if let map { director.useMap(map) }
        var shaping = AudioShaping()
        var frames: [Frame] = []
        var beats = director.clock.beats
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: occupancy(time), dt: Float(1 / fps), base: base,
                position: map == nil ? nil : time)
            let now = director.clock.beats
            frames.append(
                Frame(
                    time: time, direction: direction, beats: now, beatBegan: now != beats,
                    phraseBeats: director.phraseBeats, cells: director.looks.cells.presence))
            beats = now
        }
        return frames
    }

    static func pattern(_ seconds: Double) -> LiveFeatures { TestPattern.at(seconds) }

    /// Ambient music as the owner's ambient tracks read (ADR 0248): as loud, with as much
    /// bass, as anything else (the level 0.8 to 0.9, the low bands 0.5 to 0.75), swelling
    /// slowly over a minute, but sparse, about two onsets a second at random.
    static func ambient(_ seconds: Double) -> LiveFeatures {
        let swell = Float(0.5 + 0.5 * sin(seconds * 2 * .pi / 60))
        var bands = SIMD16<Float>(repeating: 0.55 + 0.1 * swell)
        for band in Orbs.lowBands { bands[band] = 0.55 + 0.15 * swell }
        return LiveFeatures(
            bands: bands, level: 0.8 + 0.08 * swell,
            onsets: SIMD3(
                randomPulse(seconds, group: 0, share: 0.04),
                randomPulse(seconds, group: 1, share: 0.08),
                randomPulse(seconds, group: 2, share: 0.08)),
            isTapped: true)
    }

    /// A pulse decaying from onsets where a seeded hash of each 0.1 s slot of `seconds` falls
    /// under `share`, for `group`: random gaps that repeat.
    static func randomPulse(_ seconds: Double, group: Int, share: Float) -> Float {
        let slot = Int(seconds * 10)
        for back in 0..<6 {
            let at = slot - back
            var x = UInt32(truncatingIfNeeded: at &* 31 &+ group &* 7 &+ 11) &* 0x9E37_79B9
            x ^= x >> 15
            x &*= 0x85EB_CA6B
            x ^= x >> 13
            if Float(x) / 4_294_967_296 < share {
                return Float(exp(-(seconds - Double(at) / 10) / 0.15))
            }
        }
        return 0
    }

    /// Hard techno at 138 BPM, shaped as the owner's hard reference track reads at its own 127 (ADR 0248): a kick on every beat and
    /// a rolling bass on the offbeats, both low onsets; claps on two and four, hats on the
    /// sixteenths, about 13 onsets a second; the level near 0.95 and the low bands near 0.85,
    /// steady under the analysis's smoothing.
    static func hard(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 138
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / 0.12))
        }
        let kick = pulse(every: beat)
        let bass = pulse(every: beat, offset: beat / 2)
        var bands = SIMD16<Float>(repeating: 0.7 + 0.05 * pulse(every: beat / 4))
        for band in Orbs.lowBands { bands[band] = min(1, 0.8 + 0.08 * max(kick, bass)) }
        return LiveFeatures(
            bands: bands, level: min(1, 0.93 + 0.04 * kick),
            onsets: SIMD3(
                max(kick, bass), pulse(every: 2 * beat, offset: beat), pulse(every: beat / 4)),
            isTapped: true)
    }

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
                        ?? near.first { $0 == .burst(.drop) || $0 == .cue(.drop) }
                ))
        }
        return found
    }

    @Test func thePatternsDropFiresABurstOnItsDownbeat() {
        var director = Director()
        var frames: [Frame] = []
        var looks: [Look] = []
        var shaping = AudioShaping()
        var beats = 0
        for index in 0..<Int(50 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: Self.pattern(time), mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues())
            frames.append(
                Frame(
                    time: time, direction: direction, beats: director.clock.beats,
                    beatBegan: director.clock.beats != beats, phraseBeats: director.phraseBeats))
            beats = director.clock.beats
            looks.append(director.looks.look)
        }
        for drop in [16.0, 32, 48] {
            // The burst is decided at the drop, within a couple of frames of the kick.
            let near = frames.filter { $0.time > drop - 0.05 && $0.time < drop + 0.06 }
            #expect(near.contains { $0.direction.burst > 0 }, "no burst at \(drop)")
            #expect(near.contains { $0.direction.event == .burst(.drop) }, "not the drop's")
            // The picture after it is another one.
            let before = looks[Int((drop - 0.5) * Self.fps)]
            let after = looks[Int((drop + 0.5) * Self.fps)]
            #expect(before != after, "\(before) after the drop at \(drop)")
            // The drop's beat is a phrase's downbeat, and the next burst is 32 beats on.
            #expect(
                near.contains { $0.beatBegan && $0.beats % $0.phraseBeats == 0 },
                "the drop at \(drop) isn't a downbeat")
        }
        // Drops 32 beats apart each burst, and no two bursts are fewer than 32 beats apart.
        let bursts = frames.filter { $0.direction.burst > 0 }.map(\.beats)
        #expect(bursts.count == 3, "\(bursts)")
        for (before, after) in zip(bursts, bursts.dropFirst()) {
            #expect(after - before >= Director.burstBeats, "bursts at beats \(before), \(after)")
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
            case .burst(.drop)?, .cue(.drop)?: last = nil
            default: Issue.record("nothing fired at the downbeat at \(time)")
            }
        }
    }

    /// How many spans a second a value may move: 3 everywhere, and 6 for the three the
    /// comeback of the beat takes, top speed and spread (the light too, but it isn't a value
    /// the panel tunes), in the 2 seconds after one.
    static let smoothest = Director.fastestSpans
    static let comebackSmoothest = Director.comebackSpans
    static let comebackWindow = Double(Director.comebackWindow)
    static let comebackValues = Director.Paced.comebackValues
    static let trailRows: Set<Tune> = [
        .slowTrails, .slowTrailSeconds, .trailSpeed, .tailFade, .darkTrails, .slowTrailLight,
        .slowTrailSpread,
    ]
    /// The trail rows that follow the gradation's level alone, the share and length following
    /// its gestural gate too (`TrailGradation.frame`).
    static let trailLevelRows: Set<Tune> = [.trailSpeed, .tailFade, .slowTrailLight]

    /// The steepest step of `tune` over `frames`, in spans a frame, outside the comeback's
    /// window and within it.
    static func steepest(_ tune: Tune, _ frames: [Frame]) -> (outside: Float, within: Float) {
        steepest(tune, frames, values: frames.map { $0.direction.value(of: tune)! })
    }

    /// `steepest` with the tune's values at each frame already read.
    static func steepest(
        _ tune: Tune, _ frames: [Frame], values: [Float]
    ) -> (outside: Float, within: Float) {
        let range = tune.range
        let span = Float(range.upperBound - range.lowerBound)
        var outside: Float = 0
        var within: Float = 0
        var comebackUntil = -Double.infinity
        for (index, frame) in frames.enumerated().dropFirst() {
            switch frame.direction.event {
            case .entrance?, .cue(.drop)?, .burst?: comebackUntil = frame.time + comebackWindow
            default: break
            }
            var change = abs(values[index] - values[index - 1])
            // The hue goes around the wheel.
            if tune == .baseHue { change = min(change, 1 - change) }
            change /= span
            if frame.time < comebackUntil {
                within = max(within, change)
            } else {
                outside = max(outside, change)
            }
        }
        return (outside, within)
    }

    /// At the drift's deepest and fastest, on eight seeds, with a map and without, whatever
    /// look multiplies a value and whatever jump lands on it.
    @Test(arguments: UInt32(1)...8, [false, true])
    func driftedValuesStayInTheirRangesAndNeverJump(seed: UInt32, mapped: Bool) {
        var base = TuningValues.trackOnly
        base[.driftDepth] = 1
        base[.driftRate] = 4
        // The map is loud throughout, which lifts its intensity past the slow trails (ADR 0555).
        base[.fierceParts] = 0
        // A lever whose default is 0 gives the director nothing to move (ADR 0330).
        base[.edgeSwing] = 0.8
        base[.coilFamily] = 0.8
        base[.cameraPunch] = 0.04
        let parts = stride(from: 0.0, to: 300, by: 32).enumerated().map {
            SongPlanTests.Part(
                start: $0.element, kind: $0.offset % 2 == 0 ? .main : .build, intensity: 0.9)
        }
        let frames = Self.run(
            seconds: 300, base: base, director: Director(seed: seed),
            map: mapped ? SongPlanTests.map(duration: 300, parts) : nil, source: Self.pattern)
        let dt = Float(1 / Self.fps)
        let moved = Tune.allCases.filter { Direction(base: base).value(of: $0) != nil }
        // Speed Spread is among the specs and the director's own values both. The new levers'
        // default of 1 (ADR 0483) adds no row: the director moves its rows at any default.
        // Snare Barrage's marker adds one (ADR 0501), and Echo Answer's (ADR 0506),
        // and Cell Split's (ADR 0509), Grit Answer's (ADR 0512) and Cannon's (ADR 0511),
        // and Hard Forms' (ADR 0514), Ikebana's (ADR 0523), Chain Detonation's (ADR 0540),
        // Drops Act on Look's (ADR 0543), Bass Notes' (ADR 0542), Wait for
        // the Turn's (ADR 0545), Momentum's (ADR 0546), Catch and Release's (ADR 0547), Settle
        // in Quiet's (ADR 0548), Swell Stirring's and Wobble Rocking's (ADR 0550) Shape
        // Memory's (ADR 0551) Strands Follow a Line's (ADR 0554), Loud
        // Takes the Picture's and Run-up to a Drop's (ADR 0556), Lead Line's (ADR 0557),
        // whose course these maps lack, Slam's (ADR 0562) and Collision's
        // and Snap's (ADR 0566), Larger World's (ADR 0573), Heavy Flyby's (ADR 0577),
        // Drawn Wiring's (ADR 0587), Speed Trails' and Spreading Freeze's (ADR 0589),
        // Inherited Color's (ADR 0588), Flocks of Their Own's (ADR 0603), Many Flocks'
        // (ADR 0629), Circling Flocks' (ADR 0642), Scene Pressures' (ADR 0645), Carried Light's
        // (ADR 0647), Sung Shape's (ADR 0660), Turn Glint's (ADR 0661) and Spoken Word's (ADR 0598),
        // which this music has none of.
        #expect(moved.count == 98 + ParameterOrchestrator.specs.count)
        let trailsOff = frames.allSatisfy { $0.direction.ambience.trailLevel == 0 }
        for tune in moved {
            let range = tune.range
            let span = Float(range.upperBound - range.lowerBound)
            let values = frames.map { $0.direction.value(of: tune)! }
            for value in values {
                #expect(
                    Double(value) >= range.lowerBound && Double(value) <= range.upperBound,
                    "\(tune.rawValue) at \(value)")
            }
            let steepest = Self.steepest(tune, frames, values: values)
            // A bass note is a hit, not a drift: its push rises as fast as it eases (ADR 0542).
            let note = 1 / BassNotes.riseSeconds
            // So is a catch, within a share of a beat (ADR 0547), and its streaks (ADR 0589).
            let caught = 1 / min(CatchRelease.leastInto.free, CatchRelease.letsGo.free)
            // And a slam, which a loud part gets now and then (ADR 0563).
            let slammed = 1.5 / Slam.inSeconds
            // A collision or a snap let go as it gathers (ADR 0566).
            let staged = 2 * 1.5 / StagedImpact.outSeconds
            let smoothest =
                tune == .bassNotes
                ? note
                : tune == .catchRelease || tune == .speedTrails || tune == .spreadingFreeze
                    ? caught
                    : tune == .slam
                        ? slammed
                        : tune == .collision || tune == .snap || tune == .flyby
                            ? staged
                            // What a hit adds to the hue comes after its pace.
                            : tune == .baseHue ? 1.25 * Self.smoothest : Self.smoothest
            #expect(
                steepest.outside <= smoothest * dt,
                "\(tune.rawValue) stepped \(steepest.outside / dt) spans a second")
            // The comeback's values may move faster in the window after it, not outside it.
            let limit = Self.comebackValues.contains(tune) ? Self.comebackSmoothest : smoothest
            #expect(
                steepest.within <= limit * dt,
                "\(tune.rawValue) stepped \(steepest.within / dt) spans a second in a comeback")
            // And everything moved, but what only the calm moves: the pattern isn't calm. The
            // force scale moves only with soft limits on (ADR 0294).
            // On some seeds the trail level stays at its floor of 0 all through, and what
            // follows the level alone holds still. The tracers' share follows the track's pace
            // alone, so it holds through a track (ADR 0434). The populations move only with the
            // map's sound layers, which these maps don't have (ADR 0457). The bound's outline
            // comes in only on calm music (ADR 0462). These maps have no pulses nor the pattern
            // an acid line (ADR 0465). The other answers, on by default since ADR 0483, answer
            // what these maps and the pattern may lack, so they may hold still: Form Variety
            // (ADR 0467), Swell Answer (ADR 0468), Space Answer and Crash Answer (ADR 0471),
            // Moment Answer (ADR 0473), Rhythm Answer (ADR 0474), Turn Answer (ADR 0472), Tom
            // and Clap Answer (ADR 0475), Arc Answer (ADR 0476), Entrance Answer (ADR 0479).
            // The answers' budget holds back only in a quiet part, and every part of these maps
            // is intense (ADR 0482). With no map the pattern's live part never reads hard, so
            // the edge's hold never starts (ADR 0484). The drums' verbs' marker moves only for a
            // drum on a lasting verb, and the pattern's only hits are its kicks, whose verb may
            // be light or the burst (ADR 0487). The pattern carries no drums tracker's reading,
            // so the break's density stays 0 (ADR 0489). The edge's patches hold a third of the
            // edge but in a hard part at 125 BPM and up, which these maps may lack (ADR 0491).
            // A tracer showing comes on a tenth to a quarter of looks, so a run may have none
            // (ADR 0500). The snare's barrage needs a heard snare (ADR 0501), and an echo a
            // delay, which the pattern hasn't (ADR 0506). A body splits on some of the looks that
            // have one, so a run may have none (ADR 0509); so are some rings a cannon (ADR 0511),
            // and hard forms start now and then (ADR 0514). A composition is at most three looks
            // in ten (ADR 0523).
            // They have a beat, so no cycle's turn to wait for (ADR 0545), and a look may not turn
            // (ADR 0546). Nor has one a slow wobble or a swell of noise (ADR 0550).
            // These maps have no course of the distortion (ADR 0512), and no one sings in them
            // (ADR 0660).
            // The slow trails' light follows how long the flock is slow, which a speed that falls
            // over seconds may never let it be on this loud pattern (ADR 0574).
            if tune != .lowestSpeed && tune != .flowSpeed && tune != .darkTrails
                && tune != .forceScale && tune != .tracers && tune != .populations
                && tune != .boundOutline && tune != .pulseAnswer && tune != .acidRise
                && tune != .formVariety && tune != .swellAnswer && tune != .spaceAnswer
                && tune != .crashAnswer && tune != .momentAnswer && tune != .rhythmAnswer
                && tune != .turnAnswer && tune != .tomClapAnswer && tune != .arcAnswer
                && tune != .entranceAnswer && !(mapped && tune == .answerBudget)
                && !(!mapped && tune == .edgeHold)
                && tune != .drumVerbs
                && tune != .breakIntensity && tune != .edgePatches && tune != .tracerShowings
                && tune != .snareBarrage && tune != .echoAnswer && tune != .cellSplit
                && tune != .gritAnswer && tune != .cannon && tune != .hardForms
                && tune != .ikebana && tune != .chainDetonation
                && tune != .dropActs && tune != .bassNotes
                && tune != .turnHold && tune != .fierceParts && tune != .dropVerbs
                && tune != .momentum && tune != .loudLead && tune != .dropRunUp
                && tune != .catchRelease && tune != .speedTrails
                && tune != .spreadingFreeze && tune != .quietRest
                && tune != .swellStir && tune != .wobbleRock
                && tune != .shapeMemory
                && tune != .lineStrands && tune != .leadLine
                && tune != .slam && tune != .collision && tune != .snap
                && tune != .flyby && tune != .inheritedColor && tune != .spokenWord
                && tune != .sungShape
                && tune != .slowTrailLight && tune != .swimmerShowings
                && !(trailsOff && Self.trailLevelRows.contains(tune))
            {
                #expect(
                    values.max()! - values.min()! > span * 0.02, "\(tune.rawValue) held still")
            }
        }
    }

    /// A run that changes track twice, calm to loud and back: what the director measures starts
    /// over, but what it shows is continuous, within the smoothness limit everywhere.
    /// The lull's samples stay a beat apart at 30 frames a second, as at 120.
    @Test(arguments: [30.0, 120.0])
    func theLullIsSampledABeatApartAtAnyFrameRate(fps: Double) {
        let beat: Float = 60.0 / 138
        var since: Float = 0
        var samples = 0
        for _ in 0..<Int(60 * fps) {
            let sampled = Director.sample(since + Float(1 / fps), every: beat)
            since = sampled.left
            if sampled.due { samples += 1 }
        }
        #expect(abs(samples - Int(60 / beat)) <= 1, "\(samples) samples in 60 s")
    }

    /// The calm holds while nothing plays and starts over on sound after silence: moderate
    /// music resumed after a pause on an ambient track isn't slowed for another 20 seconds.
    @Test func theCalmHoldsInSilenceAndStartsOverAfterIt() {
        var calm = TrackCharacter()
        let ambient = TrackCharacter.Heard(
            onsetRate: 0, isLocked: false, bpm: 120, level: 0.45, low: 0.3, span: nil, drops: 0)
        for _ in 0..<(60 * 60) {
            calm.advance(ambient, fast: 0, slowing: 0.6, beatSeconds: 0.5, dt: 1 / 60)
        }
        let held = calm.calm
        #expect(held > 0.8)
        var silence = ambient
        silence.level = 0
        silence.low = 0
        for _ in 0..<(60 * 60) {
            calm.advance(
                silence, fast: 0, slowing: 0.6, beatSeconds: 0.5, isIdle: true, dt: 1 / 60)
        }
        #expect(calm.calm == held)

        // Ambient for two minutes, silence, then moderate music: kicks at 120 BPM and a
        // middling level. The calm held through the silence, then starts over with the sound.
        var director = Director()
        var shaping = AudioShaping()
        var heldAt: Float = 0
        var resumed: Float = 1
        for index in 0..<Int(150 * Self.fps) {
            let time = Double(index) / Self.fps
            let live: LiveFeatures
            if time < 120 {
                live = Self.ambient(time)
            } else if time < 135 {
                live = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
            } else {
                let kick = Float(exp(-time.truncatingRemainder(dividingBy: 0.5) / 0.15))
                live = LiveFeatures(
                    bands: SIMD16(repeating: 0.6), level: 0.7, onsets: SIMD3(kick, 0, 0),
                    isTapped: true)
            }
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues())
            if abs(time - 119.9) < 0.01 { heldAt = director.character.calm }
            if abs(time - 134.9) < 0.01 {
                #expect(abs(director.character.calm - heldAt) < 0.01, "\(director.character.calm)")
            }
            if abs(time - 136) < 0.01 { resumed = director.character.calm }
        }
        #expect(heldAt > 0.75, "\(heldAt)")
        // Started over from the neutral 0.15 a second before.
        #expect(resumed < 0.25, "\(resumed)")
    }

    /// The director's own hue goes around the wheel, at a Lead voice of 0 as before the lead
    /// voice.
    @Test func theHueGoesAroundTheWholeWheel() {
        var base = TuningValues()
        base[.leadVoice] = 0
        let frames = Self.run(seconds: 300, base: base, source: Self.pattern)
        var covered = Set<Int>()
        for frame in frames { covered.insert(Int(frame.direction.baseHue * 12)) }
        #expect(covered.count == 12, "\(covered.sorted())")
    }

    /// At the default Lead voice, hard music with no key, melody or piano, whose kick and hats
    /// lead no hue, leaves the hue to the director, which still goes around the wheel. Fails
    /// if the layers lead the hue (`[.hue, .orbs]` in their row of `LeadVoice.Driver`).
    @Test func withNoLeadTheHueStillGoesAroundTheWholeWheel() {
        var director = Director()
        var covered = Set<Int>()
        var led = 0
        let frames = 150 * 10
        for index in 0..<frames {
            let direction = director.step(
                features: Self.hard(Double(index) / 10), occupancy: nil, dt: 1.0 / 10,
                base: TuningValues())
            covered.insert(Int(direction.baseHue * 12))
            if director.leadVoice.lead(of: .hue) != nil { led += 1 }
        }
        #expect(led < frames / 20, "\(led) of \(frames) frames led")
        #expect(covered.count == 12, "\(covered.sorted())")
    }

    /// At the default Lead voice, a steady key leads the hue and holds it within 10 degrees
    /// of the key's hue once found. Fails if the lead's hue is never taken (`guard owned > 0`
    /// made `guard owned > 2` in `HueLead.step`).
    @Test func aSteadyKeyHoldsTheHueNearItsHue() {
        var director = Director()
        var furthest: Float = 0
        for index in 0..<(60 * 30) {
            let seconds = Double(index) / 30
            var features = Self.ambient(seconds)
            features.pitchClasses = ColorExpansionTests.classes(tonic: 7, minor: false)
            let direction = director.step(
                features: features, occupancy: nil, dt: 1.0 / 30, base: TuningValues())
            guard seconds > 20 else { continue }
            #expect(director.leadVoice.lead(of: .hue) == .key)
            furthest = max(
                furthest, abs(KeyHue.wrapped(direction.baseHue - director.colorist.key.hue)))
        }
        #expect(furthest < 10.0 / 360, "\(furthest * 360) degrees off the key's hue")
    }

    @Test func aRunRepeats() {
        let first = Self.run(seconds: 60, source: Self.noSteadyKick)
        let second = Self.run(seconds: 60, source: Self.noSteadyKick)
        #expect(first.map(\.direction) == second.map(\.direction))
        let reseeded = Self.run(
            seconds: 60, director: Director(seed: 2), source: Self.noSteadyKick)
        #expect(first.map(\.direction) != reseeded.map(\.direction))
    }

    /// With nothing tapped, one seed for each rest a pause can settle into (ADR 0266).
    static let restSeeds = IdleSleep.RestKind.allCases.map { kind in
        (UInt32(1)...).first { IdleSleep.restKind(for: $0) == kind }!
    }

    @Test(arguments: [nil] + restSeeds)
    func lowOccupancyFiresAnEventWithinABound(_ idleSeed: UInt32?) throws {
        let tapped = idleSeed == nil
        let clumpedFrom = 20.0
        // The mirror the tapped run shows is the old fold, a look with no shape to hold the
        // flock: its planes (ADR 0351) are a field, which no clump watch loosens.
        var director = Director(seed: idleSeed ?? 1)
        director.shapes.organic.isOn = false
        let frames = Self.run(
            seconds: 40, director: director,
            occupancy: { $0 < clumpedFrom ? 0.3 : 0.02 },
            source: tapped ? Self.pattern : { _ in .untapped })
        let unclumps = frames.filter {
            if case .unclump = $0.direction.event { true } else { false }
        }
        #expect(!unclumps.contains { $0.time < clumpedFrom })
        let first = try #require(unclumps.first)
        // Four seconds, then the next beat; with nothing tapped, at once.
        let bound = clumpedFrom + Double(Director.clumpSeconds) + (tapped ? 0.5 : 0) + 2 / Self.fps
        #expect(first.time <= bound, "first at \(first.time)")
        // Never a burst: a comet when the music is intense, else a spread that eases in.
        #expect(unclumps.allSatisfy { $0.direction.burst == 0 })
        if tapped {
            #expect(first.direction.event == .unclump(.comet) && first.direction.comet > 0)
        } else {
            #expect(first.direction.event == .unclump(.spread))
            // It opens the flock by 0.3, or as far as the row goes: a wide rest is near it.
            let later = try #require(frames.first { $0.time > first.time + 3 })
            // Less what the track's own place on Scene Pressures takes (ADR 0645).
            let widest = Float(Tune.spread.range.upperBound) - ScenePressures.spreads
            let (from, to) = (first.direction.spread, later.direction.spread)
            #expect(
                to > min(from + 0.3, widest - 0.01),
                "\(IdleSleep.restKind(for: idleSeed!)): \(from) to \(to)")
        }
    }

    @Test func intensityRaisesTheLightAndTheWhite() {
        let frames = Self.run(seconds: 50, base: .everySection, source: Self.pattern)
        // Near the end of a phrase's loud part, and at the end of its breakdown.
        let loud = frames.first { abs($0.time - 43.9) < 0.01 }!.direction
        let quiet = frames.first { abs($0.time - 47.9) < 0.01 }!.direction
        // A quiet part dims by half a stop at most.
        #expect(
            loud.light > 1.5 && quiet.light >= 0.7 && quiet.light < 0.8,
            "\(loud.light), \(quiet.light)")
        #expect(loud.whiteness > 0.3 && quiet.whiteness == 0)
        #expect(loud.whiteHot < quiet.whiteHot && loud.heat > quiet.heat)
    }

    /// The look changes only on phrases' downbeats, at least every section, and never to the
    /// formation it had or the one before. At the old cadence: a held mingle holds off the
    /// changes after it (ADR 0495).
    @Test func theLookChangesOnDownbeatsAndNeverRepeats() {
        let base = TuningValues().beforeSlowMingles
        var formations: [Formation] = []
        var director = Director()
        var shaping = AudioShaping()
        for index in 0..<Int(300 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: .untapped, mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
            let formation = director.looks.look.formation
            if formations.last != formation {
                // At 120 BPM, a phrase of 16 beats is 8 s.
                let phrase = (time / 8).rounded() * 8
                #expect(formations.isEmpty || abs(time - phrase) < 0.02, "\(formation) at \(time)")
                formations.append(formation)
            }
        }
        for index in formations.indices.dropFirst(2) {
            #expect(formations[index] != formations[index - 1])
            #expect(formations[index] != formations[index - 2], "\(formations)")
        }
        #expect(formations.count >= 9 && Set(formations).count >= 5, "\(formations)")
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

    /// It is passed to every part of a frame's uniforms: with the direction in it, each call
    /// copied 4 KB.
    @Test func theDirectedValuesArePassedWithoutTheDirection() {
        #expect(MemoryLayout<Direction>.size > 1000)
        #expect(MemoryLayout<DirectedTuning>.size <= 16)
    }

    /// A breakdown with a single bass hit every 3.1 s: each hit ends it as a drop, but a burst
    /// comes at most once in 32 beats, 16 s at 120, and the others are only a shock.
    @Test func singleBassHitsInABreakdownBurstAtMostOnceIn32Beats() {
        func music(_ seconds: Double) -> LiveFeatures {
            if seconds < 10 {
                let since = seconds.truncatingRemainder(dividingBy: 0.5)
                let kick = Float(exp(-since / 0.15))
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.8 + 0.2 * kick), level: 0.85,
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
        let bursts = frames.filter { $0.direction.burst > 0 }
        for (before, after) in zip(bursts, bursts.dropFirst()) {
            #expect(after.time - before.time >= 15.5, "bursts at \(before.time) and \(after.time)")
            #expect(after.beats - before.beats >= Director.burstBeats)
        }
        let drops = frames.filter { $0.direction.event == .cue(.drop) }
        #expect(drops.count > bursts.count)
    }

    /// A drop out of a breakdown that followed music which was never intense doesn't burst, but
    /// is a shock: kicks at a middling level for 10 s, then a bass hit every 3.1 s.
    @Test func aDropAfterMiddlingMusicIsOnlyAShock() {
        func music(_ seconds: Double) -> LiveFeatures {
            if seconds < 10 {
                let kick = Float(exp(-seconds.truncatingRemainder(dividingBy: 0.5) / 0.15))
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.5 + 0.1 * kick), level: 0.55,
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
        #expect(frames.allSatisfy { $0.direction.burst == 0 })
        #expect(frames.contains { $0.direction.event == .cue(.drop) && $0.direction.shock > 0 })
    }

    /// What a calm director may fire: a gentle phrase event, or an unclump.
    static func isGentle(_ event: Director.Event) -> Bool {
        switch event {
        case .phrase(let kind): Director.idleEvents.contains(kind)
        case .look, .unclump: true
        case .cue, .bar, .entrance, .burst, .swell: false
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
        let from = music == "nothing tapped" ? 0 : loud + Double(Director.idleSeconds) + 0.5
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
            if time == 19.5 { #expect(director.clock.isLocked && !director.isIdle) }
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
            // The trail rows start at the track's grade (ADR 0257), not at the panel's value: the
            // share and the length are the panel's most, the rest scale either way.
            if Self.trailRows.contains(tune) {
                if tune == .slowTrails || tune == .slowTrailSeconds {
                    #expect(first <= start + 1e-4, "\(tune.rawValue) started over its panel value")
                }
                continue
            }
            // The hue turns, and the camera's drift is the largest: under 2% of a range.
            var change = abs(first - start)
            if tune == .baseHue { change = min(change, 1 - change) }
            #expect(change < 0.02 * span, "\(tune.rawValue) jumped \(change) of \(span)")
        }
    }

    /// Every line of the director's readout over a long run is no wider than the panel's
    /// widest other readout line, which sets the panel's width, so the longest event doesn't
    /// widen the panel. The run is off the main actor, which only measures each line once.
    @Test func theReadoutFitsThePanel() async {
        var director = Director()
        var shaping = AudioShaping()
        var shown = Set<String>()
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
                    shown.insert((index == 0 ? "director " : "  ") + line)
                }
            }
        }
        // The longest label too, which a run may not reach.
        let longest = Director.Event.cue(.soundAfterSilence).description
        shown.insert("  last \(longest)")
        shown.insert("  ribbons  intensity 0.99 fast 0.99  calm 0.99")
        let lines = shown
        let (widest, room) = await MainActor.run {
            let font = NSFont.monospacedDigitSystemFont(
                ofSize: NSFont.smallSystemFontSize, weight: .regular)
            func width(_ line: String) -> CGFloat {
                (line as NSString).size(withAttributes: [.font: font]).width
            }
            let room = width(
                "GPU 12.34 ms  1,000,000 particles  step fixed 12.34 ms of 16.67 ms")
            return (lines.map(width).max() ?? 0, room)
        }
        #expect(widest <= room, "\(widest) of \(room)")
        #expect(seen.count > 50)
    }

    /// Ambient music for five minutes, with the flock clumped: no burst and no comet, only
    /// gentle phrase events and loosening spreads.
    @Test func ambientMusicNeverBurstsOrFiresAComet() {
        let frames = Self.run(seconds: 300, occupancy: { _ in 0.05 }, source: Self.ambient)
        #expect(frames.allSatisfy { $0.direction.burst == 0 && $0.direction.comet == 0 })
        #expect(frames.contains { $0.direction.event == .unclump(.spread) })
    }

    /// Ambient music is a wide, slow, bright field: fully spread, the camera not backed off,
    /// and brighter by half a stop at least, through all four moods. The spread is the
    /// music's while no cells look shows: that look gathers the flock by design, since its
    /// cells form only where the flock is dense (ADR 0275).
    @Test func ambientMusicIsAWideSlowFieldThatLeansBright() {
        let base = TuningValues()
        let frames = Self.run(seconds: 300, source: Self.ambient).filter { $0.time > 30 }
        let spreads = frames.filter { $0.cells == 0 }.map(\.direction.spread)
        #expect(spreads.min()! > 0.85, "spread \(spreads.min()!)")
        let lights = frames.map(\.direction.light)
        #expect(lights.min()! >= 1.4, "light \(lights.min()!)")
        // A shells mood adds 0.3 of distance, and the drift a little.
        let distances = frames.map(\.direction.cameraDistance)
        #expect(distances.max()! < base.float(.cameraDistance) + 1.2, "\(distances.max()!)")
        let speeds = frames.map(\.direction.topSpeed)
        #expect(speeds.max()! < 0.5 * base.float(.topSpeed), "\(speeds.max()!)")
    }

    /// A calm track moves at well under the pattern's pace; hard techno isn't slowed. With soft
    /// limits on, calm slows mostly by the forces (ADR 0294), so the pace is the
    /// top speed times the force scale.
    @Test func aCalmTrackMovesSlowerAndAHardOneDoesnt() {
        func paces(_ source: (Double) -> LiveFeatures) -> (top: Float, flow: Float, path: Float) {
            var base = TuningValues()
            base[.driftDepth] = 0
            let frames = Self.run(seconds: 120, base: base, source: source).filter {
                $0.time > 90
            }
            func mean(_ value: (Direction) -> Float) -> Float {
                frames.map { value($0.direction) }.reduce(0, +) / Float(frames.count)
            }
            return (
                mean { $0.topSpeed * $0.forceScale }, mean(\.flowSpeed), mean(\.pathSpeed)
            )
        }
        let ambient = paces(Self.ambient)
        let pattern = paces(Self.pattern)
        let hard = paces(Self.hard)
        #expect(ambient.top < 0.6 * pattern.top, "\(ambient) against \(pattern)")
        #expect(ambient.flow < 0.6 * pattern.flow, "\(ambient) against \(pattern)")
        #expect(ambient.path < 0.6 * pattern.path, "\(ambient) against \(pattern)")
        let base = TuningValues()
        #expect(hard.flow >= 0.98 * base.float(.flowSpeed), "\(hard)")
        #expect(hard.top >= pattern.top, "\(hard) against \(pattern)")
    }

    /// With soft limits on, a calm track's slowing goes mostly to the force scale and the top
    /// speed keeps a third of its cut (ADR 0294); off, the force scale stays the panel's. Fails
    /// without `CalmForces.apply`.
    @Test func withSoftLimitsCalmWeakensTheForcesMoreThanTheTop() {
        func calm(soft: Bool) -> (top: Float, forces: [Float]) {
            var base = TuningValues()
            base[.driftDepth] = 0
            base[.softLimits] = soft ? 1 : 0
            let frames = Self.run(seconds: 25, base: base, source: Self.ambient).filter {
                $0.time > 20
            }
            let tops = frames.map(\.direction.topSpeed)
            return (tops.reduce(0, +) / Float(tops.count), frames.map(\.direction.forceScale))
        }
        let off = calm(soft: false)
        let on = calm(soft: true)
        #expect(off.forces.allSatisfy { $0 == 1 }, "\(off.forces.min()!)")
        let forces = on.forces.reduce(0, +) / Float(on.forces.count)
        #expect(forces < 0.7, "\(forces)")
        #expect(on.top > 1.3 * off.top, "\(on.top) against \(off.top)")
    }

    /// Back from the pattern's breakdown, the light rises and the spread falls within a beat.
    /// Swimmers off: the look the breakdown draws them for scales the kick down until the
    /// next change of look (ADR 0433).
    @Test func theBeatComingBackLiftsThePictureWithinABeat() {
        var base = TuningValues()
        base[.swimmers] = 0
        let frames = Self.run(seconds: 33, base: base, source: Self.pattern)
        let before = frames.first { abs($0.time - 31.9) < 0.01 }!.direction
        let after = frames.first { abs($0.time - 32.5) < 0.01 }!.direction
        #expect(after.light > 2 * before.light, "\(before.light) to \(after.light)")
        #expect(after.topSpeed > before.topSpeed * 1.5)
        #expect(after.kick > before.kick + 0.3)
    }

    /// A slow swell, with the drift and phrase shifts off: the spread falls, the top speed
    /// and the light rise, never back.
    @Test func aSwellMovesTheSpreadSpeedAndLightOneWay() {
        var base = TuningValues.trackOnly
        base[.driftDepth] = 0
        base[.directorShift] = 0
        base[.barAccent] = 0
        base[.calmSlowing] = 0
        // A build as the owner's swelling reference track's, its percussion steady so the calm holds: the level and
        // the bass rise.
        let frames = Self.run(seconds: 30, base: base) { time in
            let x = Float(time / 30)
            var bands = SIMD16<Float>(repeating: 0.4 + 0.5 * x)
            for band in Orbs.lowBands { bands[band] = 0.2 + 0.7 * x }
            let hit = Float(exp(-time.truncatingRemainder(dividingBy: 0.125) / 0.05))
            return LiveFeatures(
                bands: bands, level: 0.5 + 0.45 * x, onsets: SIMD3(0, hit, 0), isTapped: true)
        }.filter { $0.time > 10 }
        for (a, b) in zip(frames, frames.dropFirst()) {
            #expect(b.direction.spread <= a.direction.spread + 1e-5, "spread at \(b.time)")
            #expect(b.direction.topSpeed >= a.direction.topSpeed - 1e-5, "speed at \(b.time)")
            #expect(b.direction.light >= a.direction.light - 1e-5, "light at \(b.time)")
        }
        #expect(frames.last!.direction.light > 2 * frames.first!.direction.light)
        #expect(frames.last!.direction.spread < frames.first!.direction.spread - 0.3)
    }

    /// Locked on a kick, the flock's low onset is a pulse on each beat, not the analysis's,
    /// whose onsets a rolling bass puts all over the beat (ADR 0248); unlocked, and in the
    /// pattern's breakdown with no kick, there is none.
    @Test func lockedOnAKickTheFlockKicksOnEachBeat() {
        // The pattern with a low onset on every offbeat too, as a rolling bass gives.
        func rolling(_ seconds: Double) -> LiveFeatures {
            var features = TestPattern.at(seconds)
            let offbeat = (seconds + 0.25).truncatingRemainder(dividingBy: 0.5)
            if features.onsets[0] > 0 {
                features.onsets[0] = max(features.onsets[0], Float(exp(-offbeat / 0.15)))
            }
            return features
        }
        // On every beat, as before the pulse's period (ADR 0429), which
        // `PulsePeriodTests.theGridPulseLandsOnThePeriodsDownbeat` holds.
        var base = TuningValues()
        base[.pulsePeriod] = 0
        let frames = Self.run(seconds: 64, base: base, source: rolling)
        #expect(frames.prefix(Int(Self.fps)).allSatisfy { $0.direction.lowOnset == nil })
        // Once locked, the onsets the flock follows rise on beats only.
        var rises: [Double] = []
        var beats: [Double] = []
        var last: Float = 0
        for frame in frames where frame.time > 24 {
            let kick = frame.direction.lowOnset ?? 0
            if FlockEvents.isOnset(kick, after: last) { rises.append(frame.time) }
            last = kick
            if frame.beatBegan { beats.append(frame.time) }
        }
        #expect(!rises.isEmpty)
        for rise in rises {
            #expect(beats.contains { abs($0 - rise) < 0.01 }, "a kick off the beat at \(rise)")
        }
        // The breakdown, beats 24 to 31 of each 32, has no kick after its first two beats.
        let breakdown = rises.filter {
            let beat = Int($0 / TestPattern.beatSeconds) % TestPattern.phraseBeats
            return beat >= TestPattern.phraseBeats - TestPattern.breakdownBeats + 2
        }
        #expect(breakdown.isEmpty, "\(breakdown)")
        let kicked = rises.count
        let expected =
            beats.count * (TestPattern.phraseBeats - TestPattern.breakdownBeats)
            / TestPattern.phraseBeats
        #expect(kicked >= expected * 9 / 10, "\(kicked) kicks in \(beats.count) beats")
    }

    /// The kick weight: nearly all of the hardness in hard techno, nearly none in ambient.
    /// Without the swimmers, whose looks scale the kick down (ADR 0433).
    @Test func theKickFollowsTheIntensity() {
        var base = TuningValues()
        base[.swimmers] = 0
        let hard = Self.run(seconds: 30, base: base, source: Self.hard).last!.direction.kick
        let ambient = Self.run(seconds: 30, base: base, source: Self.ambient).last!.direction.kick
        #expect(hard > 0.7 && ambient < 0.1, "\(hard), \(ambient)")
    }

    /// The log of a scripted run: a track, the tempo lock, a breakdown, the drop and its burst
    /// and mood, the intensity's crossings; a new track starts the range over.
    @Test func theLogSaysWhatHappened() {
        var director = Director()
        var shaping = AudioShaping()
        director.startTrack(
            VisualizedTrack(title: "Swells", artist: "An Artist", genre: "Techno"))
        for index in 0..<Int(40 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: Self.pattern(time), mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues())
        }
        let lines = director.log.lines
        for expected in [
            "beat 0  track: An Artist — Swells (Techno)", "tempo locked at 120.0 BPM",
            "breakdown starts", "breakdown ends", "  drop", "burst: drop", ", burst",
            "quiet, intensity", "loud, intensity",
        ] {
            #expect(lines.contains { $0.contains(expected) }, "no \"\(expected)\" in \(lines)")
        }
        #expect(lines.first!.hasPrefix("0:00.0  beat 0  track:"))
        #expect(lines.contains { $0.hasPrefix("0:16.") && $0.contains("drop") })
        director.startTrack(nil)
        #expect(director.log.lines.contains { $0.hasSuffix("track: nothing playing") })
        #expect(director.intensity.onsetRate == 0)
    }

    /// A track's tags can hold a newline, which would make one log line two in the panel.
    @Test func aLogLineHoldsNoNewline() {
        var log = DirectorLog()
        log.add("track: A\nB\r\nC", seconds: 0, beat: 0)
        #expect(log.lines == ["0:00.0  beat 0  track: A B C"])
    }

    @Test func theLogKeepsItsLastLines() {
        var log = DirectorLog()
        for index in 0..<(DirectorLog.capacity + 5) {
            log.add("line \(index)", seconds: Float(index), beat: index)
        }
        #expect(log.lines.count == DirectorLog.capacity)
        #expect(log.lines.first!.hasSuffix("line 5"))
        #expect(log.lines.last!.hasSuffix("line \(DirectorLog.capacity + 4)"))
        #expect(log.written == DirectorLog.capacity + 5)
    }

    /// Quiet music with a kick on every beat, a breakdown from 5 to 8 s and the kick back.
    static func quietDrop(_ seconds: Double) -> LiveFeatures {
        let breakdown = seconds >= 5 && seconds < 8
        let since = seconds.truncatingRemainder(dividingBy: 0.5)
        let kick: Float = breakdown ? 0 : Float(exp(-since / 0.12))
        var bands = SIMD16<Float>(repeating: 0.35)
        for band in Orbs.lowBands { bands[band] = breakdown ? 0.1 : 0.4 + 0.1 * kick }
        return LiveFeatures(
            bands: bands, level: 0.4, onsets: SIMD3(kick, 0, 0), isTapped: true)
    }

    /// A loud track, then another: the change of track is no entrance and bursts nothing, and
    /// a drop early in a quiet next track is judged on that track's peak, not the last one's.
    @Test(arguments: ["hard", "ambient", "quietDrop"])
    func aTrackChangeBurstsNothing(_ next: String) {
        let source: (Double) -> LiveFeatures =
            switch next {
            case "hard": Self.hard
            case "ambient": Self.ambient
            default: Self.quietDrop
            }
        var director = Director()
        var shaping = AudioShaping()
        var events: [Director.Event] = []
        for index in 0..<Int(52 * Self.fps) {
            let time = Double(index) / Self.fps
            if index == Int(40 * Self.fps) {
                director.startTrack(VisualizedTrack(title: next, artist: nil, genre: nil))
            }
            let features = shaping.features(
                live: time < 40 ? Self.hard(time) : source(time - 40), mode: .live,
                smoothingSeconds: 0.3, dt: 1 / Self.fps)
            let event = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues()
            ).event
            if time >= 40, let event { events.append(event) }
        }
        #expect(!events.contains { if case .burst = $0 { true } else { false } }, "\(events)")
        #expect(!events.contains(.entrance), "\(events)")
        if next == "quietDrop" {
            #expect(director.log.lines.contains { $0.contains("drop") }, "no drop to judge")
        }
    }

    /// Hard techno with a breakdown of 8 beats every 24: each drop moves the count to a
    /// phrase's downbeat, jumping it forward, but bursts still come 32 real beats apart.
    @Test func burstsAre32RealBeatsApart() {
        let beat = 60.0 / 138
        func music(_ seconds: Double) -> LiveFeatures {
            let inCycle = (seconds / beat).truncatingRemainder(dividingBy: 24)
            guard seconds > 20, inCycle >= 16 else { return Self.hard(seconds) }
            var bands = SIMD16<Float>(repeating: 0.6)
            for band in Orbs.lowBands { bands[band] = 0.2 }
            return LiveFeatures(bands: bands, level: 0.7, onsets: .zero, isTapped: true)
        }
        let frames = Self.run(seconds: 120, source: music)
        let bursts = frames.filter { $0.direction.burst > 0 }.map(\.time)
        #expect(bursts.count >= 2, "\(bursts)")
        for (before, after) in zip(bursts, bursts.dropFirst()) {
            #expect(after - before >= 32 * beat - 0.05, "bursts at \(before) and \(after)")
        }
    }

    /// Loud music with no steady kick, a low hit only every 8 s, whose bass falls away for a
    /// while and comes back on a hit: a drop, but a rare low hit isn't a kick coming back, so
    /// it doesn't burst.
    @Test func aRareLowHitEndingABreakdownDoesntBurst() {
        func music(_ seconds: Double) -> LiveFeatures {
            let since = seconds.truncatingRemainder(dividingBy: 8)
            let hit = Float(exp(-since / 0.12))
            let away = (seconds.truncatingRemainder(dividingBy: 32)) >= 26
            var bands = SIMD16<Float>(repeating: 0.85)
            for band in Orbs.lowBands { bands[band] = away ? 0.2 : 0.8 }
            return LiveFeatures(
                bands: bands, level: 0.9, onsets: SIMD3(hit, 0, 0), isTapped: true)
        }
        let frames = Self.run(seconds: 100, source: music)
        #expect(
            frames.contains { [.cue(.drop), .burst(.drop)].contains($0.direction.event) },
            "no drop to judge")
        #expect(frames.allSatisfy { $0.direction.burst == 0 })
    }

    /// Hard techno whose kick and rolling bass stop for `lull` seconds from 60 s on, the hats
    /// and the claps going on, the low bands falling to `low` and the level a little, as the
    /// hard reference track's breakdown does (ADR 0248).
    static func hardWithLull(_ seconds: Double, lull: Double, low: Float = 0.7) -> LiveFeatures {
        guard seconds >= 60, seconds < 60 + lull else { return hard(seconds) }
        let full = hard(seconds)
        var bands = full.bands
        for band in Orbs.lowBands { bands[band] = low }
        return LiveFeatures(
            bands: bands, level: 0.85, onsets: SIMD3(0, full.onsets[1], full.onsets[2]),
            isTapped: true)
    }

    /// The kick back after a lull of 20 s, the bass held, so no breakdown, bursts once, as it
    /// comes back.
    @Test func theKickBackAfterALullBurstsOnce() {
        let frames = Self.run(seconds: 100) { Self.hardWithLull($0, lull: 20) }
        let bursts = frames.filter { $0.direction.burst > 0 }.map(\.time)
        #expect(bursts.count == 1, "\(bursts)")
        #expect(bursts.allSatisfy { $0 >= 80 && $0 < 83 }, "\(bursts)")
    }

    /// An outro's last kick after a fall of a few beats, as the hard reference track ends: a drop,
    /// but the breakdown didn't hold, so no burst.
    @Test func aKickAfterAShortFallDoesntBurst() {
        let beat = 60.0 / 138
        let frames = Self.run(seconds: 70) {
            Self.hardWithLull($0, lull: 5 * beat, low: 0.3)
        }
        #expect(frames.contains { $0.direction.event == .cue(.drop) }, "no drop to judge")
        #expect(frames.allSatisfy { $0.direction.burst == 0 })
    }

    /// A vortex never flips its spin: its orbit stalled through the turn and the flock fell
    /// into the orbs. It flips its flow instead; other looks still flip their spin.
    @Test func aVortexFlipsItsFlowNotItsSpin() {
        let vortex = LookShape.of(Self.look(.vortex)).spin
        #expect(Director.held(.spinFlip, spin: vortex) == .flowFlip)
        #expect(Director.held(.hueJump, spin: vortex) == .hueJump)
        for formation in Formation.picks where formation != .vortex {
            let spin = LookShape.of(Self.look(formation)).spin
            #expect(Director.held(.spinFlip, spin: spin) == .spinFlip, "\(formation)")
        }
    }

    /// A vortex the look changes to on the phrase's own downbeat holds its spin from that
    /// downbeat, though the shape shown hasn't begun to fade to it.
    @Test func aVortexThatComesInOnThePhraseHoldsItsSpinAtOnce() {
        var looks = LookDirector()
        var random = SeededRandom(seed: 1)
        let vortex = Look(
            formation: .vortex, palette: .director, law: .director, camera: .director,
            arrangement: .director, orbs: 0)
        looks.change(
            .section, traits: GenreFamily.techno.prior, fixed: vortex, over: 2, random: &random)
        #expect(looks.look.formation == .vortex)
        #expect(Director.held(.spinFlip, spin: looks.shape.spin) == .spinFlip, "not yet faded")
        #expect(Director.held(.spinFlip, spin: Director.phraseSpin(looks)) == .flowFlip)
        // Once the vortex has gone, a spin flip is a spin flip again.
        looks.change(
            .section, traits: GenreFamily.techno.prior, fixed: Self.look(.ribbons), over: 2,
            random: &random)
        looks.step(dt: 2)
        #expect(Director.held(.spinFlip, spin: Director.phraseSpin(looks)) == .spinFlip)
    }

    static func look(_ formation: Formation) -> Look {
        var look = Look.start
        look.formation = formation
        return look
    }

}
