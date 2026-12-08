import Foundation
import Testing

@testable import Analysis
@testable import Visualizer

/// The cues above the beat and the intensity (ADR 0246), fed the test pattern as the view
/// shapes it, or plain levels.
@Suite struct SongCuesTests {
    static let fps = 60.0

    /// The pattern shaped as the view shapes it, a frame at a time, with the low bands' mean
    /// and whether the low onset rose.
    struct Pattern {
        var shaping = AudioShaping()
        var lastLow: Float = 0

        mutating func at(_ seconds: Double) -> (
            features: LiveFeatures, low: Float, lowRose: Bool, rises: Int
        ) {
            let features = shaping.features(
                live: TestPattern.at(seconds), mode: .live, smoothingSeconds: 0.3,
                dt: 1 / SongCuesTests.fps)
            var low: Float = 0
            for band in 0..<5 { low += features.bands[band] }
            defer { lastLow = features.onsets[0] }
            return (
                features, low / 5, features.onsets[0] > lastLow,
                features.onsets[0] > lastLow ? 1 : 0
            )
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
                dt: Float(1 / Self.fps))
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
        #expect(steepest < 0.02, "\(steepest)")
    }

    @Test func aQuietTracksChorusStillReadsIntense() {
        var intensity = Intensity()
        var choruses: [Float] = []
        var verses: [Float] = []
        for frame in 0..<Int(120 * Self.fps) {
            let time = Double(frame) / Self.fps
            let chorus = time.truncatingRemainder(dividingBy: 30) >= 15
            intensity.advance(
                level: chorus ? 0.3 : 0.22, low: chorus ? 0.25 : 0.18, onsets: 0,
                isTapped: true, dt: Float(1 / Self.fps))
            let inPart = time.truncatingRemainder(dividingBy: 15)
            if time > 30 && abs(inPart - 14.9) < 0.01 {
                if chorus {
                    choruses.append(intensity.value)
                } else {
                    verses.append(intensity.value)
                }
            }
        }
        #expect(choruses.allSatisfy { $0 > 0.8 }, "\(choruses)")
        #expect(verses.allSatisfy { $0 < 0.25 }, "\(verses)")
    }

    @Test func withNothingTappedIntensityFalls() {
        var intensity = Intensity()
        for _ in 0..<Int(20 * Self.fps) {
            intensity.advance(
                level: 0.6, low: 0.5, onsets: 1, isTapped: true, dt: Float(1 / Self.fps))
        }
        for _ in 0..<Int(10 * Self.fps) {
            intensity.advance(
                level: 0.6, low: 0.5, onsets: 1, isTapped: false, dt: Float(1 / Self.fps))
        }
        #expect(intensity.value < 0.1, "\(intensity.value)")
    }

    /// A steady track has nothing to scale between, so it sits in the middle from the moment
    /// the range starts, not high for the first minute.
    @Test func aSteadyTrackReadsInTheMiddle() {
        var intensity = Intensity()
        for frame in 0..<Int(80 * Self.fps) {
            intensity.advance(
                level: 0.5, low: 0.4, onsets: frame % 30 == 0 ? 1 : 0, isTapped: true,
                dt: Float(1 / Self.fps))
            let time = Double(frame) / Self.fps
            if time > 16 {
                #expect(abs(intensity.value - 0.5) < 0.15, "\(intensity.value) at \(time)")
            }
        }
    }

    /// After silence the range starts over, so a quiet track after a loud one doesn't read
    /// low for a minute.
    @Test func soundAfterSilenceStartsTheRangeOver() {
        var intensity = Intensity()
        func play(_ seconds: Double, level: Float, low: Float) {
            for _ in 0..<Int(seconds * Self.fps) {
                intensity.advance(
                    level: level, low: low, onsets: 0, isTapped: true, dt: Float(1 / Self.fps))
            }
        }
        play(40, level: 0.8, low: 0.7)
        play(3, level: 0, low: 0)
        play(30, level: 0.3, low: 0.2)
        #expect(abs(intensity.value - 0.5) < 0.15, "\(intensity.value)")
    }
}
