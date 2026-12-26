import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The drums and their pattern (ADR 0261), on generated drums and on hits given as values.
@Suite struct DrumTrackerTests {
    static let bpm = 120.0
    static let beatSeconds = 60 / bpm

    /// The drum readings of `audio` with the seconds of each hop's end.
    static func readings(_ samples: [Float]) -> [(seconds: Double, DrumReading)] {
        var made: [(Double, DrumReading)] = []
        TrackerAudio.analyze(samples, hop: LiveAnalyzer.hopSamples) { seconds, features in
            made.append((seconds, features.drums))
        }
        return made
    }

    /// Hits of each kind a bar from bar `from` on.
    static func perBar(
        _ readings: [(seconds: Double, DrumReading)], from: Int, _ hit: (DrumReading) -> Float
    ) -> Double {
        let start = SongAudio.seconds(ofBar: from, bpm: bpm)
        let counted = readings.filter { $0.seconds >= start }
        let bars = (counted.last!.seconds - start) / (4 * beatSeconds)
        return Double(counted.filter { hit($0.1) > 0 }.count) / bars
    }

    /// A held bass, A1, a sawtooth through a gentle low-pass at 400 Hz, for 32 s, made once.
    static let bass = TrackerAudio.filtered(
        TrackerAudio.saw(seconds: 32, gain: 0.5) { _ in 55 }, q: 0.7
    ) { _ in 400 }

    /// A kick on each beat, a snare on 2 and 4 and a hat on each off-beat, over the held
    /// bass, for 32 s, and its drum readings, each made once.
    static let groove: [Float] = {
        var audio = SongAudio(seconds: 32)
        for index in 0..<64 {
            let seconds = Double(index) * beatSeconds
            audio.kick(at: seconds, gain: 0.6)
            if index % 2 == 1 { audio.snare(at: seconds, gain: 0.4) }
            audio.hat(at: seconds + beatSeconds / 2, gain: 0.3)
        }
        return TrackerAudio.mix(audio.samples, bass)
    }()
    static let grooveReadings = readings(groove)

    /// The groove: four kicks, two snares and four hats a bar.
    @Test func aGrooveOverAHeldBassCountsEachDrum() {
        let readings = Self.grooveReadings
        let kicks = Self.perBar(readings, from: 1) { $0.kick }
        let snares = Self.perBar(readings, from: 1) { $0.snare }
        let hats = Self.perBar(readings, from: 1) { $0.hat }
        #expect(abs(kicks - 4) <= 0.3, "\(kicks) kicks a bar")
        #expect(abs(snares - 2) <= 0.5, "\(snares) snares a bar")
        #expect(abs(hats - 4) <= 0.5, "\(hats) hats a bar")
        #expect(readings.allSatisfy { $0.1.snareConfidence <= DrumTracker.snareTrust })
    }

    /// The picture's generated bar (`HitBar`), 8 s of it: each snare alone on 2 and 4 is heard
    /// as a snare and never as a kick, though its body and noise reach into the kick's band
    /// (item 10: 12 of 53 kick waves fired on snares), and each kick is still heard.
    @Test func aSnareAloneIsNoKick() {
        let seconds = 8.0
        let rate = Int(TrackerAudio.rateHz)
        let samples = (0..<Int(seconds) * rate).map { Float(HitBar.sample($0, rateHz: rate)) }
        let readings = Self.readings(samples)
        func heard(_ drum: HitBar.Drum, _ sure: (DrumReading) -> Float) -> Int {
            HitBar.times(of: drum, after: 1, seconds: seconds).filter { at in
                readings.contains {
                    (0...0.04).contains($0.seconds - at) && sure($0.1) >= DrumReading.heard
                }
            }.count
        }
        let snares = HitBar.times(of: .snare, after: 1, seconds: seconds).count
        let kicks = HitBar.times(of: .kick, after: 1, seconds: seconds).count
        let kicksOnSnares = heard(.snare) { $0.kickConfidence }
        #expect(kicksOnSnares == 0, "\(kicksOnSnares) of \(snares) snares heard as kicks")
        #expect(heard(.kick) { $0.kickConfidence } >= kicks - 1)
        #expect(heard(.snare) { $0.snareConfidence } >= snares - 1)
    }

    /// The same snare struck at 16 places within a hop reads as strong each time: its strength
    /// is its whole rise's, not that of the hop it passed the thresholds in (9 Samurai, 7 to 11 s).
    @Test func aSnareIsAsStrongWhereverItsHopFalls() {
        let hop = Double(LiveAnalyzer.hopSamples) / TrackerAudio.rateHz
        var audio = SongAudio(seconds: 9)
        for index in 0..<16 {
            audio.snare(at: (Double(80 * (index + 1)) + Double(index) / 16) * hop, gain: 0.3)
        }
        let sure = Self.readings(audio.samples).map(\.1.snareConfidence).filter { $0 > 0 }
        #expect(
            sure.count == 16 && sure.allSatisfy { $0 >= 0.8 * DrumTracker.snareTrust }, "\(sure)")
    }

    /// A snare whose loud body is near 180 Hz, few harmonics over it, reaches far into the
    /// kick's band: struck alone it is no kick, and a kick struck with it, or just before it, is
    /// still heard. Mutation: `shapeOfAKick` without its `sinceBurst` line fails.
    @Test func aSnareWithAStrongLowBodyIsNoKick() {
        let period = 0.503
        func kicks(_ kick: Double, snareAfter: Double) -> Int {
            var audio = SongAudio(seconds: 6)
            for beat in 1..<12 {
                let at = Double(beat) * period
                if kick > 0 { audio.kick(at: at, gain: kick) }
                audio.snare(at: at + snareAfter, gain: 0.3)
                audio.add(at: at + snareAfter, length: 0.4) { t in
                    0.5 * exp(-t / 0.05) * sin(2 * .pi * 185 * t)
                }
            }
            let heard = Self.readings(audio.samples).filter {
                $0.1.kickConfidence >= DrumReading.heard
            }
            return Set(heard.map { Int($0.seconds / period) }).subtracting([0]).count
        }
        let alone = kicks(0, snareAfter: 0)
        #expect(alone <= 1, "\(alone) of 11 snares heard as kicks")
        for after in [0, 0.015] {
            let struck = kicks(0.6, snareAfter: after)
            #expect(struck >= 10, "\(struck) of 11 kicks heard, the snare \(after) s after")
        }
    }

    /// The groove's first 16 s, read once a display frame as the live tap delivers them, at
    /// 60 and 30 frames a second: every hit the hop-by-hop run finds is still there when read.
    @Test(arguments: [735, 1470]) func eachHitIsHeldUntilItIsRead(chunk: Int) {
        let samples = TrackerAudio.first(16, of: Self.groove)
        // The analyzer hears only what came before, so the groove's first hops are these.
        let hopped = Self.grooveReadings.prefix(samples.count / LiveAnalyzer.hopSamples).map(
            \.1)
        let analyzer = LiveAnalyzer()
        var framed: [DrumReading] = []
        samples.withUnsafeBufferPointer { all in
            var offset = 0
            while offset < all.count {
                let part = UnsafeBufferPointer(
                    rebasing: all[offset..<min(offset + chunk, all.count)])
                analyzer.addStereo(left: part, right: part, sampleRateHz: SongAudio.rateHz)
                framed.append(analyzer.features.drums)
                offset += chunk
            }
        }
        for hit in [\DrumReading.kick, \.snare, \.hat] {
            let live = framed.filter { $0[keyPath: hit] > 0 }.count
            let offline = hopped.filter { $0[keyPath: hit] > 0 }.count
            #expect(offline > 10 && live == offline, "\(live) read live, \(offline) hop by hop")
        }
    }

    /// A bass struck every sixteenth at 110 BPM, as a sequencer plays it, with no drums: its
    /// notes' onsets should be no kicks. A note that falls to A1 gains so little over 300 Hz
    /// that it still reads as one (ADR 0261: the kick is not yet usable); the harmonics'
    /// check keeps the rest out, under 30 in 11 s where there were 65.
    @Test func aRetriggeredBassIsNoKick() {
        let sixteenth = 60 / 110.0 / 4
        let keys: [Double] = [33, 33, 45, 33, 33, 40, 33, 43]
        let saw = TrackerAudio.saw(seconds: 12, gain: 0.5) {
            TrackerAudio.hz(keys[Int($0 / sixteenth) % keys.count])
        }
        let struck = saw.indices.map { index -> Float in
            let into = (Double(index) / TrackerAudio.rateHz).truncatingRemainder(
                dividingBy: sixteenth)
            return saw[index] * Float(exp(-into / 0.08) * min(into / 0.003, 1))
        }
        let bass = TrackerAudio.filtered(struck, q: 1.5) { _ in 800 }
        let readings = Self.readings(bass).filter { $0.seconds > 1 }
        // 0.25 when the kick's trust was 0.9, scaled with it.
        let kicks = readings.filter {
            $0.1.kickConfidence >= 0.25 * DrumTracker.kickTrust / 0.9
        }
        .count
        #expect(kicks < 30, "\(kicks) kicks in 11 s")
        withKnownIssue("a bass note falling to A1 reads as a kick") {
            #expect(Double(kicks) / (11 / (4 * 60 / 110.0)) < 0.5, "\(kicks) kicks in 11 s")
        }
    }

    /// The held bass alone strikes no kick: its median masks it.
    @Test func aHeldBassAloneIsNoKick() {
        let readings = Self.readings(TrackerAudio.first(12, of: Self.bass)).filter {
            $0.seconds > 1
        }
        #expect(readings.allSatisfy { $0.1.kick == 0 && $0.1.snare == 0 })
    }

    /// Hats on every off-beat at 175 BPM, each reported 52 ms late as the tracker reports
    /// them: they fold into the off-beat's sixteenth they struck in, not the next one.
    @Test func aLateHatFoldsWhereItStruck() {
        var pattern = DrumPattern()
        let beatSeconds = 60 / 175.0
        let late = 0.052
        var accents: [Float] = []
        var seconds = 0.0
        var lastHat = -1
        while seconds < 40 * beatSeconds {
            var drums = DrumReading.none
            let struck = seconds - late
            let hat = Int((struck / beatSeconds - 0.5).rounded(.down))
            if struck >= 0, hat > lastHat, struck / beatSeconds >= Double(hat) + 0.5 {
                lastHat = hat
                drums.hat = 1
                drums.hatLateSeconds = Float(late)
            }
            // An off-beat sixteenth's own accent, read where it begins.
            let beat = seconds / beatSeconds
            let reading = pattern.advance(
                drums: drums, beat: BeatTime(beat: beat, beatSeconds: beatSeconds))
            if beat > 20, Int((beat * 4).rounded()) % 4 == 2 { accents.append(reading.accent) }
            seconds += 0.0058
        }
        let mean = accents.reduce(0, +) / Float(max(accents.count, 1))
        #expect(mean > 2, "accent \(mean) on the off-beat")
    }

    /// Hits as values: a kick on every beat for `beats` beats from `from`, `kickConfidence`
    /// sure, and a snare on each beat `accentEvery` beats apart, at each hop of 10 ms.
    static func pattern(
        beats: Int, kicksFrom from: Int = 0, kickConfidence: Float = DrumTracker.kickTrust,
        accentEvery: Int?
    ) -> [(beat: Double, PatternReading)] {
        var pattern = DrumPattern()
        var made: [(Double, PatternReading)] = []
        let hopBeats = 0.01 / beatSeconds
        var beat = 0.0
        var lastBeat = -1
        while beat < Double(beats) {
            var drums = DrumReading.none
            let whole = Int(beat.rounded(.down))
            if whole != lastBeat {
                lastBeat = whole
                if whole >= from {
                    drums.kick = 0.5
                    drums.kickConfidence = kickConfidence
                }
                if let accentEvery, whole % accentEvery == accentEvery - 1 { drums.snare = 1 }
            }
            made.append(
                (
                    beat,
                    pattern.advance(drums: drums, beat: BeatTime(beat: beat, beatSeconds: 0.5))
                ))
            beat += hopBeats
        }
        return made
    }

    /// A snare every 8th beat over a kick on each: the pattern's cycle is 8 beats, trusted
    /// only after three of them, and its accent is high on the snare's beat.
    @Test func anAccentEveryEightBeatsIsAnEightBeatCycle() {
        let readings = Self.pattern(beats: 64, accentEvery: 8)
        #expect(readings.filter { $0.beat < 23.5 }.allSatisfy { $0.1.cycleBeats != 8 })
        let late = readings.filter { $0.beat > 32 }
        #expect(late.allSatisfy { $0.1.cycleBeats == 8 }, "\(late.first!.1)")
        let onSnare = late.filter { $0.beat.truncatingRemainder(dividingBy: 8) == 7 }
        #expect(onSnare.allSatisfy { $0.1.accent > 2 })
        #expect(late.last!.1.confidence > 0.5)
    }

    /// The same snare every 4th beat is a 4-beat cycle: the 8-beat fold's halves agree.
    @Test func anAccentEveryFourBeatsIsAFourBeatCycle() {
        let late = Self.pattern(beats: 64, accentEvery: 4).filter { $0.beat > 32 }
        #expect(late.allSatisfy { $0.1.cycleBeats == 4 }, "\(late.first!.1)")
    }

    /// Kicks coming in on every beat at beat 16 are four on the floor from six beats on, and
    /// enter once.
    @Test func theKickEntersAsFourOnTheFloor() {
        let readings = Self.pattern(beats: 40, kicksFrom: 16, accentEvery: nil)
        #expect(
            readings.filter { $0.beat < 21 }.allSatisfy {
                !$0.1.fourOnTheFloor && $0.1.fourOnTheFloorConfidence == 0
            })
        #expect(
            readings.filter { $0.beat > 23.5 }.allSatisfy {
                $0.1.fourOnTheFloor
                    && abs($0.1.fourOnTheFloorConfidence - DrumTracker.kickTrust) < 1e-6
            })
        let entered = readings.filter(\.1.kickEntered)
        #expect(entered.count == 1)
        #expect(entered.first.map { $0.beat > 21 && $0.beat < 23.5 } == true)
    }

    /// Four on the floor is as sure as its kicks: half-sure kicks make it half sure.
    @Test func fourOnTheFloorIsAsSureAsItsKicks() {
        let half = DrumTracker.kickTrust / 2
        let late = Self.pattern(beats: 16, kickConfidence: half, accentEvery: nil).filter {
            $0.beat > 9
        }
        #expect(
            late.allSatisfy {
                $0.1.fourOnTheFloor && abs($0.1.fourOnTheFloorConfidence - half) < 1e-6
            })
    }

    /// The kick is a hint: however sure it is, it never reaches the confidence that leads,
    /// since a sequenced bass with no drums still strikes kicks (ADR 0261).
    @Test func theKickCannotLead() {
        #expect(DrumTracker.kickTrust < TrackerRun.leading)
    }
}
