import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The cues above the beat and the intensity (ADR 0246), fed the test pattern as the view
/// shapes it, or plain levels.
@Suite struct SongCuesTests {
    static let fps = 60.0

    /// The pattern shaped as the view shapes it, a frame at a time, with the low bands' mean
    /// and whether the low onset rose.
    struct Pattern {
        var shaping = AudioShaping()
        var lastLow: Float = 0
        var last = SIMD3<Float>.zero

        mutating func at(_ seconds: Double) -> (
            features: LiveFeatures, low: Float, lowRose: Bool, rises: Int
        ) {
            let features = shaping.features(
                live: TestPattern.at(seconds), mode: .live, smoothingSeconds: 0.3,
                dt: 1 / SongCuesTests.fps)
            var low: Float = 0
            for band in 0..<5 { low += features.bands[band] }
            defer {
                lastLow = features.onsets[0]
                last = features.onsets
            }
            // Every group's onsets count toward the intensity, as the director counts them.
            let rises = (0..<3).filter {
                FlockEvents.isOnset(features.onsets[$0], after: last[$0])
            }.count
            return (features, low / 5, features.onsets[0] > lastLow, rises)
        }
    }

    @Test func thePatternsBreakdownEndsInADropOnTheKick() {
        var cues = SongCues()
        var pattern = Pattern()
        var drops: [Double] = []
        var inBreakdown: [Double] = []
        for frame in 0..<Int(50 * Self.fps) {
            let time = Double(frame) / Self.fps
            let now = pattern.at(time)
            let cue = cues.advance(
                low: now.low, level: now.features.level, lowOnset: now.lowRose, isTapped: true,
                beatSeconds: Float(TestPattern.beatSeconds), dt: Float(1 / Self.fps))
            if cue == .drop { drops.append(time) }
            #expect(
                cue != .surge && cue != .soundAfterSilence, "\(String(describing: cue)) at \(time)")
            if cues.isBreakdown { inBreakdown.append(time) }
        }
        // Each phrase is 16 s; its breakdown is its last 4, and its drop its first beat.
        #expect(drops.count == 3, "\(drops)")
        for (drop, phrase) in zip(drops, [16.0, 32, 48]) {
            #expect(abs(drop - phrase) < 0.03, "a drop at \(drop)")
        }
        // It needs 4 beats, 2 s, under the low bands' average.
        #expect(inBreakdown.contains { $0 > 14.2 && $0 < 14.6 })
        #expect(!inBreakdown.contains { $0 < 13.8 })
        #expect(!inBreakdown.contains { $0 > 16.1 && $0 < 28 })
    }

    @Test func aRiseInLevelIsASurge() {
        var cues = SongCues()
        var surges: [Double] = []
        for frame in 0..<Int(40 * Self.fps) {
            let time = Double(frame) / Self.fps
            let cue = cues.advance(
                low: 0.5, level: time < 25 ? 0.3 : 0.6, lowOnset: false, isTapped: true,
                beatSeconds: 0.5, dt: Float(1 / Self.fps))
            if cue == .surge { surges.append(time) }
        }
        #expect(surges.count == 1 && surges.allSatisfy { $0 > 25 && $0 < 27 }, "\(surges)")
    }

    @Test func soundAfterSilenceIsACue() {
        var cues = SongCues()
        var heard: [Double] = []
        for frame in 0..<Int(10 * Self.fps) {
            let time = Double(frame) / Self.fps
            let playing = time < 3 || time >= 6
            let cue = cues.advance(
                low: playing ? 0.5 : 0, level: playing ? 0.5 : 0, lowOnset: false,
                isTapped: true, beatSeconds: 0.5, dt: Float(1 / Self.fps))
            if cue == .soundAfterSilence { heard.append(time) }
        }
        #expect(heard == [6], "\(heard)")
    }

    @Test func steadyKicksGiveNoCue() {
        var cues = SongCues()
        for frame in 0..<Int(60 * Self.fps) {
            let time = Double(frame) / Self.fps
            let beat = time.truncatingRemainder(dividingBy: 0.5)
            let kick = Float(exp(-beat / 0.15))
            let cue = cues.advance(
                low: 0.4 + 0.3 * kick, level: 0.5 + 0.2 * kick, lowOnset: beat < 1 / Self.fps,
                isTapped: true, beatSeconds: 0.5, dt: Float(1 / Self.fps))
            #expect(cue == nil, "\(String(describing: cue)) at \(time)")
        }
        #expect(!cues.isBreakdown)
    }

    /// A kick every 4 beats that rings for a second: the low bands fall under their average
    /// between kicks, but not far enough or for long enough, so there is no breakdown and no
    /// drop.
    @Test func aSparseKickPatternHasNoBreakdown() {
        var cues = SongCues()
        for frame in 0..<Int(60 * Self.fps) {
            let time = Double(frame) / Self.fps
            let since = time.truncatingRemainder(dividingBy: 2)
            let kick = Float(exp(-since / 0.5))
            let cue = cues.advance(
                low: kick, level: 0.5, lowOnset: since < 1 / Self.fps,
                isTapped: true, beatSeconds: 0.5, dt: Float(1 / Self.fps))
            #expect(cue == nil, "\(String(describing: cue)) at \(time)")
            #expect(!cues.isBreakdown, "a breakdown at \(time)")
        }
    }

    // MARK: Intensity

    @Test func intensityFollowsSectionsNotBeats() {
        var intensity = Intensity()
        var pattern = Pattern()
        var last: Float?
        var steepest: Float = 0
        var breakdowns: [Float] = []
        var sectionEnds: [Float] = []
        for frame in 0..<Int(80 * Self.fps) {
            let time = Double(frame) / Self.fps
            let now = pattern.at(time)
            intensity.advance(
                level: now.features.level, low: now.low, onsets: now.rises, isTapped: true,
                beatSeconds: 0.5, dt: Float(1 / Self.fps))
            let value = intensity.value
            if let last { steepest = max(steepest, abs(value - last)) }
            last = value
            let inPhrase = time.truncatingRemainder(dividingBy: 16)
            if time > 16 && abs(inPhrase - 15.9) < 0.01 { breakdowns.append(value) }
            if time > 16 && abs(inPhrase - 11.9) < 0.01 { sectionEnds.append(value) }
        }
        #expect(breakdowns.allSatisfy { $0 < 0.25 }, "\(breakdowns)")
        #expect(sectionEnds.allSatisfy { $0 > 0.75 }, "\(sectionEnds)")
        // No step follows a single kick.
        #expect(steepest < 0.03, "\(steepest)")
    }

    /// A quiet track's chorus reads over its verse, but the absolute cap keeps it low, so
    /// its picture stays atmospheric; a loud track's chorus reads intense.
    @Test(arguments: [false, true])
    func aChorusReadsOverItsVerseUnderTheAbsoluteCap(_ loud: Bool) {
        var intensity = Intensity()
        var choruses: [Float] = []
        var verses: [Float] = []
        for frame in 0..<Int(120 * Self.fps) {
            let time = Double(frame) / Self.fps
            let chorus = time.truncatingRemainder(dividingBy: 30) >= 15
            let level: Float = loud ? (chorus ? 0.9 : 0.7) : (chorus ? 0.3 : 0.22)
            let low: Float = loud ? (chorus ? 0.85 : 0.6) : (chorus ? 0.25 : 0.18)
            intensity.advance(
                level: level, low: low, onsets: loud && frame % 15 == 0 ? 1 : 0,
                isTapped: true, beatSeconds: 0.5, dt: Float(1 / Self.fps))
            let inPart = time.truncatingRemainder(dividingBy: 15)
            if time > 30 && abs(inPart - 14.9) < 0.01 {
                if chorus {
                    choruses.append(intensity.value)
                } else {
                    verses.append(intensity.value)
                }
            }
        }
        #expect(choruses.min()! > verses.max()! + 0.1, "\(choruses) over \(verses)")
        if loud {
            #expect(choruses.allSatisfy { $0 > 0.8 }, "\(choruses)")
        } else {
            #expect(choruses.allSatisfy { $0 <= IntensityMix.quietCeiling + 0.01 }, "\(choruses)")
        }
    }

    @Test func withNothingTappedIntensityFalls() {
        var intensity = Intensity()
        for _ in 0..<Int(20 * Self.fps) {
            intensity.advance(
                level: 0.9, low: 0.8, onsets: 1, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps))
        }
        for _ in 0..<Int(10 * Self.fps) {
            intensity.advance(
                level: 0.9, low: 0.8, onsets: 1, isTapped: false, beatSeconds: 0.5,
                dt: Float(1 / Self.fps))
        }
        #expect(intensity.value < 0.1, "\(intensity.value)")
    }

    /// A steady track has nothing to scale between, so it reads its absolute loudness and
    /// holds it, from its first seconds.
    @Test(arguments: [false, true])
    func aSteadyTrackReadsItsLoudnessSteadily(_ loud: Bool) {
        var intensity = Intensity()
        var values: [Float] = []
        for frame in 0..<Int(80 * Self.fps) {
            intensity.advance(
                level: loud ? 0.9 : 0.5, low: loud ? 0.85 : 0.3,
                onsets: loud && frame % 15 == 0 ? 1 : 0, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps))
            if Double(frame) / Self.fps > 16 { values.append(intensity.value) }
        }
        #expect(values.max()! - values.min()! < 0.05)
        #expect(loud ? values.min()! > 0.8 : values.max()! < 0.2, "\(values.last!)")
    }

    /// After silence the range starts over: the track after it reads as it would alone.
    @Test func soundAfterSilenceStartsTheRangeOver() {
        var intensity = Intensity()
        var alone = Intensity()
        func play(_ seconds: Double, level: Float, low: Float, both: Bool) {
            for _ in 0..<Int(seconds * Self.fps) {
                intensity.advance(
                    level: level, low: low, onsets: 0, isTapped: true, beatSeconds: 0.5,
                    dt: Float(1 / Self.fps))
                if both {
                    alone.advance(
                        level: level, low: low, onsets: 0, isTapped: true, beatSeconds: 0.5,
                        dt: Float(1 / Self.fps))
                }
            }
        }
        play(40, level: 0.9, low: 0.9, both: false)
        play(3, level: 0, low: 0, both: false)
        for _ in 0..<3 {
            play(10, level: 0.6, low: 0.4, both: true)
            play(10, level: 1, low: 1, both: true)
        }
        #expect(abs(intensity.value - alone.value) < 0.02, "\(intensity.value), \(alone.value)")
        #expect(intensity.value > 0.5)
    }

    /// Steady music, the level easing to `target` as the view smooths it, an onset every eight
    /// frames while it sounds; each frame's measure.
    struct Steady {
        var intensity = Intensity()
        var level: Float = 0

        mutating func play(
            _ seconds: Double, to target: Float, mapped: Intensity.Mapped? = nil
        ) -> [(value: Float, fast: Float, onsetRate: Float)] {
            (0..<Int(seconds * fps)).map { frame in
                level += (target - level) * (1 - exp(-1 / Float(fps) / 0.3))
                intensity.advance(
                    level: level, low: 0.9 * level, onsets: target > 0 && frame % 8 == 0 ? 1 : 0,
                    isTapped: true, beatSeconds: 0.5, mapped: mapped, dt: Float(1 / fps))
                return (intensity.value, intensity.fast, intensity.onsetRate)
            }
        }
    }

    /// The seconds until `values` come and stay within `tolerance` of `target`.
    static func secondsTo(_ target: Float, in values: [Float], within tolerance: Float) -> Double {
        let last = values.lastIndex { abs($0 - target) > tolerance }
        return Double(last.map { $0 + 1 } ?? 0) / fps
    }

    /// Music resumed after a five-second pause, the level falling and rising as the view
    /// smooths it, is at the strength it had before within about half a second, where it took
    /// over eight: the silence held the measure as it was before the music fell into it.
    @Test func aPauseHoldsTheMeasureForTheSongResumed() {
        var steady = Steady()
        let before = steady.play(30, to: 0.8).last!
        #expect(before.value > 0.8 && before.onsetRate > 6, "\(before)")
        _ = steady.play(5, to: 0)
        let after = steady.play(3, to: 0.8)
        let value = Self.secondsTo(before.value, in: after.map(\.value), within: 0.03)
        let fast = Self.secondsTo(before.fast, in: after.map(\.fast), within: 0.05)
        #expect(value <= 0.6, "value at strength after \(value) s")
        #expect(fast <= 0.6, "fast at strength after \(fast) s")
        #expect(after.allSatisfy { abs($0.onsetRate - before.onsetRate) < 0.5 }, "\(after.last!)")
    }

    /// A new track with a map, after a gap of silence, starts its level and low bands from the
    /// map's where it starts, and takes the map's onset rate once the first two seconds bear it
    /// out, so it is at strength in under three seconds, where it took about nine; a map
    /// whose onset rate the music doesn't bear out leaves the rate listening in.
    @Test(arguments: [true, false])
    func aMappedTrackStartsFromTheMap(_ borneOut: Bool) {
        var steady = Steady()
        _ = steady.play(20, to: 0.3)
        _ = steady.play(2, to: 0)
        steady.intensity.startTrack()
        let map = Intensity.Mapped(
            range: (0.2, 0.7),
            heard: SongMap.Frame(
                intensity: 0, level: 0.8, low: 0.72, onsetRate: borneOut ? 7.5 : 20))
        let run = steady.play(15, to: 0.8, mapped: map)
        let end = run.last!
        let value = Self.secondsTo(end.value, in: run.map(\.value), within: 0.05)
        let fast = Self.secondsTo(end.fast, in: run.map(\.fast), within: 0.05)
        let onsets = Self.secondsTo(7.5, in: run.map(\.onsetRate), within: 0.5)
        if borneOut {
            #expect(value < 3 && fast < 3 && onsets < 3, "\(value), \(fast), \(onsets) s")
        } else {
            #expect(onsets > 5, "the rate taken at \(onsets) s")
        }
    }

    /// Back from a breakdown, the fast follower climbs within a beat; the slow value lags.
    @Test func theFastSideFollowsTheBeatBackWithinABeat() {
        var intensity = Intensity()
        var pattern = Pattern()
        var atReturn: (fast: Float, value: Float)?
        for frame in 0..<Int(33 * Self.fps) {
            let time = Double(frame) / Self.fps
            let now = pattern.at(time)
            intensity.advance(
                level: now.features.level, low: now.low, onsets: now.rises, isTapped: true,
                beatSeconds: 0.5, dt: Float(1 / Self.fps))
            if abs(time - 31.9) < 0.01 { #expect(intensity.fast < 0.3, "\(intensity.fast)") }
            // The pattern's drop is at 32 s: a beat later.
            if abs(time - 32.5) < 0.01 { atReturn = (intensity.fast, intensity.value) }
        }
        let back = try! #require(atReturn)
        #expect(back.fast > 0.6, "\(back)")
        #expect(back.value < back.fast - 0.2, "\(back)")
    }

    @Test func aNewTrackStartsTheIntensityOver() {
        var intensity = Intensity()
        for _ in 0..<Int(20 * Self.fps) {
            intensity.advance(
                level: 0.9, low: 0.8, onsets: 1, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps))
        }
        let shown = intensity.value
        #expect(shown > 0.9)
        intensity.startTrack()
        // The measure starts over, the value shown stays and then eases to the new measure.
        #expect(intensity.value == shown && intensity.onsetRate == 0)
        var steepest: Float = 0
        for _ in 0..<Int(10 * Self.fps) {
            let before = intensity.value
            intensity.advance(
                level: 0.4, low: 0.2, onsets: 0, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps))
            steepest = max(steepest, abs(intensity.value - before))
        }
        #expect(intensity.value < 0.4, "\(intensity.value)")
        #expect(steepest < 3 / Float(Self.fps), "\(steepest)")
    }

    /// A level rising out of silence smoothed, as the view gives it, still gives the cue.
    @Test func smoothedSoundAfterSilenceIsACue() {
        var cues = SongCues()
        var intensity = Intensity()
        var level: Float = 0
        var heard = 0
        for frame in 0..<Int(20 * Self.fps) {
            let time = Double(frame) / Self.fps
            let target: Float = time < 10 ? 0 : 0.7
            level += (target - level) * (1 - exp(-1 / Float(Self.fps) / 0.3))
            if cues.advance(
                low: level, level: level, lowOnset: false, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps)) == .soundAfterSilence
            {
                heard += 1
            }
            intensity.advance(
                level: level, low: level, onsets: 0, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps))
        }
        #expect(heard == 1)
    }

    /// Quiet music after a rest, under the sound level, is the piece going on: it is measured,
    /// and a crescendo out of it later is no sound after silence.
    @Test func quietMusicAfterARestIsNoNewStart() {
        var cues = SongCues()
        var intensity = Intensity()
        var cued: [Double] = []
        var quietValues: [Float] = []
        for frame in 0..<Int(32 * Self.fps) {
            let time = Double(frame) / Self.fps
            let level: Float =
                switch time {
                case ..<10: 0.6
                case ..<16: 0
                case ..<26: 0.14
                default: min(0.14 + Float(time - 26) * 0.1, 0.6)
                }
            if cues.advance(
                low: level, level: level, lowOnset: false, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps)) == .soundAfterSilence
            {
                cued.append(time)
            }
            intensity.advance(
                level: level, low: level, onsets: 0, isTapped: true, beatSeconds: 0.5,
                dt: Float(1 / Self.fps))
            if time >= 17 && time < 26 { quietValues.append(intensity.fastMix) }
        }
        #expect(cued.allSatisfy { $0 < 1 }, "\(cued)")
        // The quiet passage's own mix, not the rest's, which a frozen measure would keep.
        #expect(quietValues.min()! > 0.08, "\(quietValues.min()!)")
    }
}
