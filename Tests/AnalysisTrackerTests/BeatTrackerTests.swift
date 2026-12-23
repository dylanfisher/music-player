import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// Beats where no one tempo fits the track (ADR 0529), over generated music: a beat that drifts,
/// stops, changes tempo or runs into another is followed, and music with none gives nothing.
@Suite struct BeatTrackerTests {
    /// Beats whose tempo is `bpm` at each beat's time, from `start` to `end`.
    static func beats(from start: Double = 0, to end: Double, bpm: (Double) -> Double) -> [Double] {
        var beats: [Double] = []
        var at = start
        while at < end - 1e-6 {
            beats.append(at)
            at += 60 / bpm(at)
        }
        return beats
    }

    /// A drummer: a kick on 1 and 3 and at times on the "and" of 3, a snare on 2 and 4 and hats
    /// on the offbeats, `swing` of a beat late, every hit up to `loose` seconds off.
    static func drums(
        _ audio: inout SongAudio, on beats: [Double], seed: UInt64, loose: Double = 0.01,
        swing: Double = 0, gain: Double = 1, beatsPerBar: Int = 4
    ) {
        var random = SplitMix64(seed: seed)
        for (index, beat) in beats.dropLast().enumerated() {
            let length = beats[index + 1] - beat
            func played(_ part: Double) -> Double {
                beat + part * length + Double.random(in: -loose...loose, using: &random)
            }
            let place = index % beatsPerBar
            if place % 2 == 0 {
                audio.kick(at: played(0), gain: (place == 0 ? 0.6 : 0.45) * gain)
                if place == 2, index % 8 == 6 { audio.kick(at: played(0.5), gain: 0.3 * gain) }
            } else {
                audio.snare(at: played(0), gain: 0.3 * gain)
            }
            audio.hat(at: played(0.5 + swing), gain: 0.08 * gain)
        }
    }

    struct Case: Sendable, CustomTestStringConvertible {
        var name: String
        /// The beats played; empty for music with none.
        var truth: [Double]
        var audio: SongAudio
        var testDescription: String { name }
    }

    static func make(
        _ name: String, seconds: Double, _ truth: [Double] = [], _ play: (inout SongAudio) -> Void
    ) -> Case {
        var audio = SongAudio(seconds: seconds)
        play(&audio)
        return Case(name: name, truth: truth, audio: audio)
    }

    static func played() -> [Case] {
        let drift = beats(to: 120) { 112 * (1 + 0.03 * sin($0 / 60 * .pi / 2)) }
        let slow = beats(to: 60) { _ in 92 }
        let changed = slow + beats(from: slow.last! + 60 / 92, to: 120) { _ in 120 }
        let before = beats(to: 50) { 104 * (1 + 0.015 * sin($0 / 12)) }
        let after = beats(from: 57.3, to: 110) { 104 * (1 + 0.015 * sin($0 / 12)) }
        let swung = beats(to: 100) { 96 * (1 + 0.025 * sin($0 / 15)) }
        let compound = beats(to: 100) { 104 * (1 + 0.025 * sin($0 / 15)) }
        let first = beats(to: 66) { _ in 100 }
        let second = beats(from: 60.13, to: 130) { _ in 126 }
        return [
            make("a drummer drifting 3% a minute", seconds: 120, drift) {
                drums(&$0, on: drift, seed: 1)
            },
            make("92 to 120", seconds: 120, changed) { drums(&$0, on: changed, seed: 2) },
            make("a stop, and back off the grid", seconds: 110, before + after) {
                drums(&$0, on: before, seed: 3)
                drums(&$0, on: after, seed: 4)
            },
            make("a swung groove, drifting", seconds: 100, swung) {
                drums(&$0, on: swung, seed: 5, swing: 1.0 / 6)
            },
            make("a 6/8, drifting", seconds: 100, compound) { audio in
                drums(&audio, on: compound, seed: 6, swing: 1.0 / 6)
                for (beat, next) in zip(compound, compound.dropFirst()) {
                    audio.hat(at: beat + (next - beat) / 3, gain: 0.08)
                }
            },
            make("a mix, 100 into 126", seconds: 130, (first + second).sorted()) {
                drums(&$0, on: first, seed: 7)
                drums(&$0, on: second, seed: 8)
            },
        ]
    }

    static func unplayed() -> [Case] {
        [
            make("rubato chords", seconds: 120) { audio in
                var random = SplitMix64(seed: 9)
                var at = 0.5
                while at < 118 {
                    audio.stab(at: at, gain: 0.5)
                    audio.tone(110, from: at, to: at + 0.6, gain: 0.3)
                    let pace = 1 + 0.2 * sin(at * 2 * .pi / 9)
                    at += 60 / 72 * pace * Double.random(in: 0.9...1.1, using: &random)
                }
            },
            make("a drone", seconds: 90) { audio in
                for hz in [55.0, 55.7, 82.5, 110.4] {
                    audio.tone(hz, from: 0, to: 90, gain: 0.2)
                }
            },
            make("noise", seconds: 90) {
                $0.noise(from: 0, to: 90, startGain: 0.3, endGain: 0.3)
            },
            make("free drums", seconds: 120) { audio in
                var random = SplitMix64(seed: 10)
                for low in [true, false] {
                    var at = 0.2
                    while at < 118 {
                        if low {
                            audio.kick(at: at, gain: 0.5)
                        } else {
                            audio.snare(at: at, gain: 0.3)
                        }
                        at += Double.random(in: 0.25...0.9, using: &random)
                    }
                }
            },
        ]
    }

    /// Each beat of `spans`, and how far it is from the nearest of `truth`, in ms, sorted.
    static func errors(_ spans: BeatSpans?, _ truth: [Double]) -> [Double] {
        (spans?.spans ?? []).flatMap(\.beats).map { beat in
            truth.map { abs($0 - beat) * 1000 }.min() ?? .infinity
        }.sorted()
    }

    /// The beats of each stretch are those played: half within 11 ms, all but the one at a change
    /// of tempo within 20, and nearly every one found. A stop or a change ends a stretch.
    @Test(arguments: zip(played(), [1, 2, 2, 1, 1, 2]))
    func aBeatThatMovesIsFollowed(_ item: Case, stretches: Int) throws {
        let found = item.audio.stretches
        #expect(found.count == stretches)
        let errors = Self.errors(
            BeatTracker.spans(found, bars: found.map { _ in nil }), item.truth)
        try #require(!errors.isEmpty)
        let far = errors.filter { $0 > 20 }.count
        let said = "median \(errors[errors.count / 2]) ms, worst \(errors.last!) ms, \(far) far"
        #expect(errors[errors.count / 2] <= 11, "\(said)")
        #expect(far <= 1, "\(said)")
        // Two beats at once in the mix's crossfade are one or none.
        #expect(Double(errors.count) >= 0.94 * Double(item.truth.count), "\(said)")
        #expect(found.allSatisfy { $0.confidence > 0.7 })
    }

    /// Music with no beat gives none, in the map too. A false beat is worse than silence.
    @Test(arguments: unplayed())
    func musicWithNoBeatHasNone(_ item: Case) {
        #expect(item.audio.stretches.isEmpty)
        let map = item.audio.map
        #expect(!map.beat.isKnown && map.deep?.bars == nil)
    }

    typealias Onsets = [(time: Double, weight: Double)]

    /// Onsets on `share` of `beats`, up to `loose` seconds off, and `extra` a second anywhere.
    static func onsets(
        on beats: [Double], share: Double, loose: Double, extra: Double, seed: UInt64
    ) -> Onsets {
        var random = SplitMix64(seed: seed)
        var onsets: Onsets = []
        for beat in beats where Double.random(in: 0..<1, using: &random) < share {
            let off = Double.random(in: -loose...loose, using: &random)
            onsets.append((max(beat + off, 0), Double.random(in: 0.7...1.5, using: &random)))
        }
        for _ in 0..<Int(extra * beats.last!) {
            onsets.append(
                (
                    Double.random(in: 0..<beats.last!, using: &random),
                    Double.random(in: 0.5...1.2, using: &random)
                ))
        }
        return onsets.sorted { $0.time < $1.time }
    }

    /// The stretches of `onsets` alone, with no audio analyzed.
    static func stretches(_ onsets: Onsets, durationSeconds: Double) -> [BeatTracker.Stretch] {
        let path = BeatTracker.tempoPath(onsets, durationSeconds: durationSeconds)
        return BeatTracker.stretches(
            BeatTracker.track(onsets, path: path, durationSeconds: durationSeconds), onsets)
    }

    /// The beats go from the first to the last whatever the duration is over a whole number of
    /// the tempogram's steps. Fails if the last tempo stops half a step past its window.
    @Test(arguments: [60, 60.6, 61, 61.02, 61.3, 61.853, 61.99])
    func everyDurationIsTrackedToItsEnd(_ duration: Double) {
        let onsets = stride(from: 0.25, to: duration, by: 0.5).map { (time: $0, weight: 1.0) }
        let path = BeatTracker.tempoPath(onsets, durationSeconds: duration)
        let beats = BeatTracker.track(onsets, path: path, durationSeconds: duration)
        #expect(abs(beats.count - onsets.count) <= 1, "\(beats.count) of \(onsets.count)")
    }

    /// Loose live playing, two beats in three with a hit up to 25 ms off and as many hits
    /// elsewhere, is followed where it is steady.
    @Test func looseDrumsAreFollowed() {
        let played = Self.beats(from: 0.4, to: 90) { 124 * (1 + 0.012 * sin($0 / 11)) }
        var (found, near, total) = (0, 0, 0)
        for seed in UInt64(0)..<20 {
            let onsets = Self.onsets(on: played, share: 0.68, loose: 0.025, extra: 1.6, seed: seed)
            let beats = Self.stretches(onsets, durationSeconds: 90).flatMap(\.beats)
            if beats.count >= BeatTracker.leastBeats { found += 1 }
            near += beats.filter { beat in played.contains { abs($0 - beat) < 0.045 } }.count
            total += beats.count
        }
        #expect(found >= 15, "\(found) of 20")
        #expect(Double(near) >= 0.9 * Double(total), "\(near) of \(total)")
    }

    /// Onsets at random keep no stretch but one in 200 times.
    @Test(arguments: [3.0, 4.5, 6]) func onsetsAtRandomHaveNoBeat(aSecond rate: Double) {
        let found = (UInt64(0)..<200).filter { seed in
            let onsets = Self.onsets(on: [240], share: 0, loose: 0, extra: rate, seed: seed)
            return !Self.stretches(onsets, durationSeconds: 240).isEmpty
        }
        #expect(found.count <= 1, "seeds \(found)")
    }

    /// A machine's tempo under sparse onsets is one span, not a chain that wanders about it.
    @Test func oneTempoIsOneSpan() throws {
        let played = Self.beats(from: 0.4, to: 120) { _ in 122.9 }
        let onsets = Self.onsets(on: played, share: 0.8, loose: 0.02, extra: 1, seed: 3)
        let found = Self.stretches(onsets, durationSeconds: 120)
        try #require(found.count == 1)
        let spans = BeatTracker.spans(found[0].beats)
        #expect(spans.count == 1, "\(spans.map(\.bpm))")
        #expect(abs(spans[0].bpm - 122.9) < 0.05)
    }

    /// Beats that bend at each place in turn are all in spans of two or more, as a map holds
    /// them. Fails if a span may be the one beat before a bend.
    @Test(arguments: 3...12) func aBentBeatIsNoSpanOfItsOwn(count: Int) {
        for bend in 1..<count {
            for off in [-0.05, 0.05] {
                let beats = (0..<count).map { Double($0) * 0.5 + ($0 >= bend ? off : 0) }
                let spans = BeatTracker.spans(beats)
                #expect(spans.allSatisfy { $0.count >= 2 }, "\(bend): \(spans)")
                #expect(spans.reduce(0) { $0 + $1.count } == count)
                #expect(BeatSpans(spans: spans, confidence: 1).fits(durationSeconds: 10))
            }
        }
    }

    /// A 2-step beat, its kick too sparse for a felt grid, whose drummer wanders: one tempo fits
    /// its low and mid peaks together yet drifts off them. The beats are the ones played, all
    /// through, and the bars are on those beats, not on that tempo's.
    @Test func aDriftingGridGivesWayToTheBeatsPlayed() throws {
        let truth = Self.beats(from: 0.2, to: 150) { 118 * (1 + 0.004 * sin($0 / 20)) }
        var audio = SongAudio(seconds: 150)
        let roots = [220.0, 174.6, 261.6, 196]
        for (index, beat) in truth.dropLast().enumerated() {
            let length = truth[index + 1] - beat
            switch index % 4 {
            case 0: audio.kick(at: beat, gain: 0.6)
            case 2: audio.kick(at: beat + length / 2, gain: 0.45)
            default: audio.snare(at: beat, gain: 0.35)
            }
            audio.hat(at: beat + length / 2, gain: 0.08)
            if index % 4 == 0, index + 4 < truth.count {
                for ratio in [1, 1.26, 1.5] {
                    audio.tone(
                        roots[index / 4 % 4] * ratio, from: beat, to: truth[index + 4], gain: 0.06)
                }
            }
        }
        let found = audio.beats
        try #require(found.felt == nil)
        let tempo = try #require(found.tempo)
        let map = audio.map
        let errors = Self.errors(map.beatSpans, truth)
        #expect(errors.count >= truth.count * 95 / 100 && errors.last! <= 25, "\(errors.last!)")
        #expect(!map.beatSpans!.keep(tempo))
        #expect(!map.beat.everyBars.isEmpty)
        for bars in map.beat.everyBars {
            let downbeat = bars.grid.seconds(ofBeat: bars.firstDownbeat)
            let played = truth.indices.min { abs(truth[$0] - downbeat) < abs(truth[$1] - downbeat) }
            #expect(played! % 4 == 0 && abs(truth[played!] - downbeat) < 0.025, "\(downbeat)")
        }
    }

    /// The bars on the tempo's grid are the track's only where its spans are on that grid.
    @Test func barsOffTheSpansBeatsArentTheTracks() {
        let grid = BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 200, confidence: 0.4)
        let bars = DeepMap.Bars(
            grid: grid, beatsPerBar: 4, firstDownbeat: 0, meterConfidence: 1,
            downbeatConfidence: 0.9, phraseBars: 8, phraseFirstBar: 0, phraseConfidence: 0.5,
            doubledByMids: 0, halfTimeFeel: 0)
        func beat(_ beatSeconds: Double) -> TrackBeat {
            let span = BeatSpans.Span(firstSeconds: 0, beatSeconds: beatSeconds, count: 180)
            return TrackBeat(
                grid: nil, spans: BeatSpans(spans: [span], confidence: 0.8), bars: bars)
        }
        #expect(beat(0.5).bars == bars && beat(0.5005).bars == nil)
        #expect(TrackBeat(grid: grid, spans: nil, bars: bars).bars == bars)
    }

    /// A song at 100 BPM whose tempo swings 5% either way, too far for one grid: 24 bars, 8
    /// without drums, and 32 with a bass, the chord changing each bar.
    static let song: (map: SongMap, beats: [Double], drop: Double) = {
        let truth = beats(to: 160) { 100 * (1 + 0.05 * sin($0 / 25)) }
        var audio = SongAudio(seconds: 161)
        let drums = Array(truth[0...96])
        let after = Array(truth[128...])
        Self.drums(&audio, on: drums, seed: 11)
        Self.drums(&audio, on: after, seed: 12, gain: 1.2)
        let roots = [220.0, 174.6, 261.6, 196]
        for bar in 0..<(truth.count / 4 - 1) {
            let (from, to) = (truth[bar * 4], truth[bar * 4 + 4])
            let root = roots[bar % 4]
            for hz in [root, root * 1.26, root * 1.5] {
                audio.tone(hz, from: from, to: to, gain: bar >= 24 && bar < 32 ? 0.03 : 0.08)
            }
            if bar >= 32 { audio.tone(root / 4, from: from, to: to - 0.05, gain: 0.25) }
        }
        return (audio.map, truth, truth[128])
    }()

    /// The song's map: no grid, spans over nearly all of it, its drop found on its beat as on a
    /// track with a grid (ADR 0414 gave it none), and each span's bars and phrases on the bars
    /// and phrases played.
    @Test func aSongWhoseTempoMovesHasBarsAndADrop() throws {
        let (map, truth, drop) = Self.song
        #expect(map.beats == nil && map.deep?.bars == nil)
        let spans = try #require(map.beatSpans)
        let errors = Self.errors(spans, truth)
        #expect(errors[errors.count / 2] <= 11 && errors.last! <= 25)
        #expect(spans.spans.reduce(0) { $0 + $1.count } >= truth.count * 9 / 10)
        let drops = map.sections.filter { $0.kind == .drop }
        #expect(drops.count == 1 && drops.allSatisfy { $0.dropRank == 1 })
        #expect(abs(try #require(drops.first).startSeconds - drop) < 0.03)
        #expect(map.deep?.drops.count == 1)
        for bars in map.beat.everyBars {
            #expect(bars.beatsPerBar == 4 && bars.downbeatConfidence > 0.5)
            let downbeat = bars.grid.seconds(ofBeat: bars.firstDownbeat)
            let played = truth.indices.min { abs(truth[$0] - downbeat) < abs(truth[$1] - downbeat) }
            #expect(played! % 4 == 0, "\(downbeat)")
            #expect((played! / 4 + bars.phraseFirstBar) % 8 == 0, "\(downbeat)")
        }
        #expect(map.beat.everyBars.count == spans.spans.count)
        // Stored and read again it is the same map.
        let kept = try PropertyListDecoder().decode(
            SongMap.self, from: PropertyListEncoder().encode(map))
        #expect(kept == map)
    }

    /// Music Understanding's spans stand as they are, with our bars where they keep our beat,
    /// and ours fill what they leave out, no beat counted twice.
    @Test func theFrameworksSpansGoFirst() throws {
        let bars = BeatSpans.Bars(
            DeepMap.Bars(
                grid: BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 100, confidence: 1),
                beatsPerBar: 4, firstDownbeat: 1, meterConfidence: 1, downbeatConfidence: 0.9,
                phraseBars: 8, phraseFirstBar: 2, phraseConfidence: 0.5, doubledByMids: 0,
                halfTimeFeel: 0))
        let ours = BeatSpans(
            spans: [
                .init(firstSeconds: 0, beatSeconds: 0.5, count: 200, confidence: 0.8, bars: bars)
            ], confidence: 0.8)
        let theirs = BeatSpans(
            spans: [.init(firstSeconds: 20.01, beatSeconds: 0.5, count: 40)], confidence: 0.6)
        #expect(BeatSpans.preferring(nil, over: ours) == ours)
        #expect(BeatSpans.preferring(theirs, over: nil) == theirs)
        let both = try #require(BeatSpans.preferring(theirs, over: ours))
        try #require(both.spans.count == 3)
        #expect(both.spans[1].beats == theirs.spans[0].beats)
        #expect(both.fits(durationSeconds: 100))
        for index in both.spans.indices {
            let read = try #require(both.bars(index))
            let downbeat = read.grid.seconds(ofBeat: read.beat(ofBar: read.phraseFirstBar))
            // Ours has a phrase on beat 9, 4.5 s, and every 32 bars.
            #expect(abs((downbeat - 4.5).remainder(dividingBy: 64)) < 0.02, "\(downbeat)")
        }
        let halved = BeatSpans(
            spans: [.init(firstSeconds: 20, beatSeconds: 1, count: 20)], confidence: 0.6)
        #expect(BeatSpans.preferring(halved, over: ours)?.spans[1].bars == nil)
    }
}
