import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The deep map (ADR 0274) on generated music with known bars, tempos, keys, forms, pulses,
/// joins and textures.
@Suite struct DeepMapTests {
    static func describe(_ map: SongMap) -> String {
        guard let deep = map.deep else { return "no deep map" }
        let beats = map.beats.map { String(format: "%.2f BPM conf %.2f", $0.bpm, $0.confidence) }
        let bars = deep.bars.map {
            String(format: "bars at %.2f BPM, ", $0.grid.bpm)
                + "of \($0.beatsPerBar) from beat \($0.firstDownbeat) meter \($0.meterConfidence) "
                + "downbeat \($0.downbeatConfidence), "
                + "phrase \($0.phraseBars) from \($0.phraseFirstBar) conf \($0.phraseConfidence), "
                + "doubled \($0.doubledByMids), half time \($0.halfTimeFeel)"
        }
        let sections = zip(deep.sections, deep.readings).map {
            String(
                format: "%.1f %@ %d%@ %@ swing %.2f", $0.startSeconds, $0.kind.rawValue,
                $1.letter, $1.prime ? "'" : "", $1.rhythm.rawValue, $1.swing)
        }
        return
            "\(beats ?? "no grid"); \(bars ?? "no bars"); tempo \(deep.tempoSpans.map { String(format: "%.0f–%.0f %.1f", $0.startSeconds, $0.endSeconds, $0.bpm) }); "
            + "keys \(deep.keys.map { "\($0.tonic)\($0.minor ? "m" : "") \(Int($0.startSeconds))" }); "
            + "sections \(sections); pulses \(deep.pulses.map { "\($0.kind) \($0.groups) \(String(format: "%.1f dB %.2f Hz", $0.depthDB, $0.rateHz)) \($0.periodBeats ?? 0) \($0.confidence)" }); "
            + "moments \(deep.moments.map { "\($0.kind) \(String(format: "%.1f", $0.seconds)) \(String(format: "%.2f", $0.confidence))" }); "
            + "reverb \(deep.reverbSeconds) grain \(deep.grain) arc \(deep.arc)"
    }

    // MARK: Rhythm

    /// 2-step at 136: a kick that skips beats 2 and 4, a snare on them, hats on the 8ths, with
    /// and without swing, has its bars at its tempo and is named.
    @Test(arguments: [0.0, 0.7])
    func twoStepGetsAGridAndItsName(swing: Double) throws {
        let bpm = 136.0
        var audio = SongAudio(seconds: 16)
        audio.drums(
            bars: 0..<10, bpm: bpm, kick: [0, 10], snare: [4, 12],
            hat: [2, 3, 6, 7, 10, 11, 14, 15], swing: swing)
        let map = audio.map
        let grid = try #require(map.deep?.bars?.grid, "\(Self.describe(map))")
        #expect(abs(grid.bpm - bpm) < 0.5, "\(Self.describe(map))")
        let reading = try #require(map.deep?.readings.first)
        #expect(reading.rhythm == .twoStep, "\(Self.describe(map))")
        if swing > 0 {
            #expect(reading.swing >= 0.4, "\(Self.describe(map))")
        } else {
            #expect(reading.swing < 0.2, "\(Self.describe(map))")
        }
    }

    /// Four on the floor is named.
    @Test func fourOnTheFloorIsNamed() throws {
        var audio = SongAudio(seconds: 16)
        audio.drums(
            bars: 0..<9, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12], hat: [2, 6, 10, 14])
        let map = audio.map
        #expect(map.deep?.readings.first?.rhythm == .fourOnTheFloor, "\(Self.describe(map))")
    }

    /// Dembow and tresillo: the snare on the 3+3+2 places. It keeps 60 s: at 40 s its meter
    /// read 6.
    @Test func dembowIsNamedTresillo() throws {
        var audio = SongAudio(seconds: 60)
        audio.drums(bars: 0..<24, bpm: 96, kick: [0, 4, 8, 12], snare: [3, 6, 11, 14])
        let map = audio.map
        #expect(map.deep?.readings.first?.rhythm == .tresillo, "\(Self.describe(map))")
    }

    // MARK: Bars and phrases

    /// A beat whose chords change on each bar's first beat, and whose parts change every 8
    /// bars, has bars of 4 from that beat and phrases of 8.
    @Test func barsAndPhrasesAreFound() throws {
        let bpm = 120.0
        let beat = 60 / bpm
        var audio = SongAudio(seconds: 2 + 64 * 4 * beat)
        let lead = 2 * beat  // two beats of the grid before the first downbeat
        let chords: [[Double]] = [
            [220, 277.2, 329.6], [196, 246.9, 293.7], [174.6, 220, 261.6], [164.8, 207.7, 246.9],
        ]
        for bar in 0..<64 {
            let start = lead + Double(bar * 4) * beat
            for hz in chords[bar % 4] {
                audio.tone(hz, from: start, to: start + 4 * beat, gain: 0.05)
            }
            audio.drums(
                bars: 0..<1, bpm: bpm, start: start, kick: [0, 4, 8, 12],
                snare: [4, 12], hat: (bar / 8) % 2 == 1 ? [2, 6, 10, 14] : [])
        }
        for kick in [0.0, beat] { audio.kick(at: kick, gain: 0.5) }
        let map = audio.map
        let bars = try #require(map.deep?.bars, "\(Self.describe(map))")
        let grid = bars.grid
        #expect(bars.beatsPerBar == 4, "\(Self.describe(map))")
        let downbeat = grid.seconds(ofBeat: bars.firstDownbeat)
        let offBy = (downbeat - lead).truncatingRemainder(dividingBy: 4 * beat)
        #expect(min(abs(offBy), abs(4 * beat - abs(offBy))) < 0.05, "\(Self.describe(map))")
        #expect(bars.phraseBars == 8, "\(Self.describe(map))")
        #expect(bars.downbeatConfidence > 0.3, "\(Self.describe(map))")
        #expect(bars.meterConfidence >= DeepMapBuilder.meterForStructure, "\(Self.describe(map))")
    }

    /// A kick on every beat, all alike, under chords that change every five beats: no fold of
    /// 3, 4 or 6 beats sets one beat apart, so the meter is unsure and the sections aren't
    /// placed from what repeats.
    @Test func aBeatWithNoMeterPlacesNoSectionsFromWhatRepeats() throws {
        let bpm = 120.0
        let beat = 60 / bpm
        var audio = SongAudio(seconds: 40)
        for kick in stride(from: 0.0, to: 40, by: beat) { audio.kick(at: kick, gain: 0.5) }
        let chords: [[Double]] = [
            [220, 277.2, 329.6], [196, 246.9, 293.7], [174.6, 220, 261.6],
        ]
        for (index, start) in stride(from: 0.0, to: 40, by: 5 * beat).enumerated() {
            for hz in chords[index % 3] {
                audio.tone(hz, from: start, to: start + 5 * beat, gain: 0.05)
            }
        }
        let map = audio.map
        let deep = try #require(map.deep, "\(Self.describe(map))")
        let bars = try #require(deep.bars, "\(Self.describe(map))")
        #expect(bars.meterConfidence < DeepMapBuilder.meterForStructure, "\(Self.describe(map))")
        #expect(
            deep.sections.map(\.startSeconds) == map.sections.map(\.startSeconds),
            "\(Self.describe(map))")
    }

    /// Four on the floor at 123 under a loud snare on 2 and 4, chords that change on each
    /// bar's first beat and a stab every three beats, as a techno riff runs three against
    /// four: a fold of 6 holds the backbeat's two beats as fully as a fold of 4, and the stab's
    /// three, but only 4 holds the chords, so the meter is sure.
    @Test func aBackbeatOverChordsOnTheBarIsSureOfItsMeter() throws {
        let bpm = 123.0
        let beat = 60 / bpm
        var audio = SongAudio(seconds: 16)
        let chords: [[Double]] = [[220, 277.2, 329.6], [196, 246.9, 293.7]]
        for bar in 0..<9 {
            for hz in chords[bar % 2] {
                audio.tone(
                    hz, from: Double(bar * 4) * beat, to: Double(bar * 4 + 4) * beat, gain: 0.03)
            }
        }
        audio.drums(
            bars: 0..<9, bpm: bpm, kick: [0, 4, 8, 12], snare: [4, 12], hat: [2, 6, 10, 14],
            snareGain: 0.5)
        for stab in stride(from: 0, to: 33, by: 3) {
            audio.stab(at: Double(stab) * beat, gain: 0.5)
        }
        let map = audio.map
        let bars = try #require(map.deep?.bars, "\(Self.describe(map))")
        #expect(bars.beatsPerBar == 4, "\(Self.describe(map))")
        #expect(bars.meterConfidence >= DeepMapBuilder.meterForStructure, "\(Self.describe(map))")
    }

    /// A waltz: a kick on the bar's first beat and chords changing each bar of three.
    @Test func aWaltzHasBarsOfThree() throws {
        let bpm = 150.0
        let beat = 60 / bpm
        var audio = SongAudio(seconds: 30)
        let chords: [[Double]] = [[220, 277.2, 329.6], [196, 246.9, 293.7]]
        var bar = 0
        while Double(bar * 3) * beat < 29 {
            let start = Double(bar * 3) * beat
            audio.kick(at: start, gain: 0.6)
            audio.snare(at: start + beat, gain: 0.15)
            audio.snare(at: start + 2 * beat, gain: 0.15)
            for hz in chords[bar % 2] {
                audio.tone(hz, from: start, to: start + 3 * beat, gain: 0.05)
            }
            bar += 1
        }
        let map = audio.map
        #expect(map.deep?.bars?.beatsPerBar == 3, "\(Self.describe(map))")
    }

    /// 30 s of a 6/8 at `eighthBPM` 8ths a minute: a kick on 1, a snare on 4, a hat on every
    /// 8th and chords changing each bar.
    static func sixEight(eighthBPM: Double) -> SongAudio {
        let eighth = 60 / eighthBPM
        let seconds = 30.0
        var audio = SongAudio(seconds: seconds)
        let chords: [[Double]] = [[220, 277.2, 329.6], [196, 246.9, 293.7]]
        var bar = 0
        while Double(bar * 6 + 6) * eighth < seconds {
            let start = Double(bar * 6) * eighth
            audio.kick(at: start, gain: 0.5)
            audio.snare(at: start + 3 * eighth, gain: 0.3)
            for step in 0..<6 { audio.hat(at: start + Double(step) * eighth, gain: 0.08) }
            for hz in chords[bar % 2] {
                audio.tone(hz, from: start, to: start + 6 * eighth, gain: 0.05)
            }
            bar += 1
        }
        return audio
    }

    /// A 6/8 at 150 8ths: the kick falls once a bar, so the low band reads a dotted 8th at
    /// 100, four to the bar, a beat that isn't in the music (ADR 0295); the hats fall on two
    /// thirds of it, so the bars are on the 8ths, six to the bar, from the kick.
    @Test func aSixEightHasBarsOfSixOnItsEighths() throws {
        let map = Self.sixEight(eighthBPM: 150).map
        let bars = try #require(map.deep?.bars, "\(Self.describe(map))")
        #expect(abs(bars.grid.bpm - 150) < 1, "\(Self.describe(map))")
        #expect(bars.beatsPerBar == 6, "\(Self.describe(map))")
        let downbeat = bars.grid.seconds(ofBeat: bars.firstDownbeat)
        let bar = 6 * 60 / 150.0
        let offBy = downbeat.truncatingRemainder(dividingBy: bar)
        #expect(min(offBy, bar - offBy) < 0.05, "\(Self.describe(map))")
    }

    /// A 6/8 at 200 8ths: the 8th is past the fastest beat, so the bars stay on the dotted 8th
    /// the low band reads, four to the bar, whose beats aren't in the music: the meter is
    /// unsure, and the sections aren't placed from what repeats.
    @Test func aSixEightTooFastForItsEighthsHasAnUnsureMeter() throws {
        let map = Self.sixEight(eighthBPM: 200).map
        let bars = try #require(map.deep?.bars, "\(Self.describe(map))")
        #expect(bars.meterConfidence < DeepMapBuilder.meterForStructure, "\(Self.describe(map))")
    }

    /// Hand-built accents for 64 bars of four: a kick on every beat, alike, and a snare on 2
    /// and 4, so the beats can't tell 1 from 3, and a riff of one note a beat whose four notes
    /// change every 2 bars from `turn`, the place in the bar the riff's bars start at. Every
    /// beat's note changes, so the chord change is the same on every beat too. With
    /// `kickOn`, the kick is loudest at that place instead.
    static func riffAccents(turn: Int, kickOn loud: Int? = nil) -> BarFinder.Accents {
        let beats = 64 * 4
        var accents = BarFinder.Accents(
            kick: [], snare: [], chordChange: [], bandChange: [], chroma: [], bands: [])
        for beat in 0..<beats {
            let place = (beat - turn + 4) % 4
            accents.kick.append(beat % 4 == loud ? 1 : 0.5)
            accents.snare.append(beat % 2 == (turn + 1) % 2 ? 0.8 : 0.1)
            // The riff's notes: four of the twelve, a new four every 2 bars.
            let group = (beat - turn + 8) / 8
            var chroma = [Float](repeating: 0, count: 12)
            chroma[(group * 5 + place * 3) % 12] = 1
            accents.chordChange.append(beat == 0 ? 0 : 1)
            accents.bandChange.append(0.1)
            accents.chroma.append(chroma)
            accents.bands.append([Float](repeating: 0.2, count: LiveAnalyzer.bandCount))
        }
        return accents
    }

    /// A riff whose notes change every beat but whose bars change every 2 bars, on the bar's
    /// first beat, over a kick on every beat: the bar's change says where the bar starts.
    @Test func theBarsChangeFindsTheDownbeatTheBeatsCantTell() throws {
        let accents = Self.riffAccents(turn: 1)
        let grid = BeatGrid(
            firstSeconds: 0, beatSeconds: 0.5, count: accents.kick.count, confidence: 1)
        let bars = try #require(BarFinder.bars(grid, accents, doubledByMids: 0))
        #expect(bars.beatsPerBar == 4)
        #expect(bars.firstDownbeat == 1, "downbeat \(bars.downbeatConfidence)")
        #expect(bars.downbeatConfidence >= 0.3, "downbeat \(bars.downbeatConfidence)")
    }

    /// The same riff under a kick loudest on another beat: the beats and the bar's change
    /// disagree, so the downbeat is unsure, however loud the kick.
    @Test func aDownbeatTheBarsChangeDisagreesWithIsUnsure() throws {
        let accents = Self.riffAccents(turn: 1, kickOn: 3)
        let grid = BeatGrid(
            firstSeconds: 0, beatSeconds: 0.5, count: accents.kick.count, confidence: 1)
        let bars = try #require(BarFinder.bars(grid, accents, doubledByMids: 0))
        #expect(bars.downbeatConfidence < 0.3, "downbeat \(bars.downbeatConfidence)")
    }

    /// Hand-built accents for `bars` bars of `meter`: each beat's kick, snare, pitch classes
    /// and bands as given, and a chord change and a band change alike on every beat, so they
    /// say nothing of the bar.
    static func handAccents(
        meter: Int, bars: Int, kick: (Int) -> Float, snare: [Float],
        content: (Int) -> (chroma: [Float], bands: [Float])
    ) -> BarFinder.Accents {
        var accents = BarFinder.Accents(
            kick: [], snare: [], chordChange: [], bandChange: [], chroma: [], bands: [])
        for beat in 0..<(bars * meter) {
            accents.kick.append(kick(beat))
            accents.snare.append(snare[beat % meter])
            accents.chordChange.append(beat == 0 ? 0 : 1)
            accents.bandChange.append(0.1)
            let (chroma, bands) = content(beat)
            accents.chroma.append(chroma)
            accents.bands.append(bands)
        }
        return accents
    }

    static func bars(_ accents: BarFinder.Accents) throws -> DeepMap.Bars {
        let grid = BeatGrid(
            firstSeconds: 0, beatSeconds: 0.5, count: accents.kick.count, confidence: 1)
        return try #require(BarFinder.bars(grid, accents, doubledByMids: 0))
    }

    static func note(_ pitch: Int) -> [Float] {
        var chroma = [Float](repeating: 0, count: 12)
        chroma[pitch % 12] = 1
        return chroma
    }

    static let flatBands = [Float](repeating: 0.2, count: LiveAnalyzer.bandCount)

    /// Bands with a part in the upper half, 14 dB over the rest, when `entered`.
    static func bands(entered: Bool) -> [Float] {
        flatBands.indices.map { $0 >= LiveAnalyzer.bandCount / 2 && entered ? 0.4 : 0.2 }
    }

    static let backbeat: [Float] = [0.1, 0.8, 0.1, 0.8]

    static func cleanKick(_ beat: Int) -> Float { [1, 0.5, 0.5, 0.5][beat % 4] }

    /// A kick loudest on beat 1 under content that never turns: the bar's change has no
    /// peaks and says nothing, so the downbeat is as sure as the kick makes it.
    @Test func aCleanKickUnderContentThatNeverTurnsIsSure() throws {
        let accents = Self.handAccents(
            meter: 4, bars: 64, kick: Self.cleanKick, snare: Self.backbeat
        ) { _ in (Self.note(0), Self.flatBands) }
        let bars = try Self.bars(accents)
        #expect(bars.firstDownbeat == 0)
        #expect(bars.downbeatConfidence >= 0.9, "downbeat \(bars.downbeatConfidence)")
    }

    /// The same kick with one turn in the whole track, a part entering on beat 3 of bar 33:
    /// one turn doesn't decide a window, so the downbeat stays where the kick puts it, as sure.
    @Test func oneTurnInATrackDoesntMoveItsDownbeat() throws {
        let accents = Self.handAccents(
            meter: 4, bars: 64, kick: Self.cleanKick, snare: Self.backbeat
        ) { (Self.note(0), Self.bands(entered: $0 >= 32 * 4 + 2)) }
        let bars = try Self.bars(accents)
        #expect(bars.firstDownbeat == 0)
        #expect(bars.downbeatConfidence >= 0.9, "downbeat \(bars.downbeatConfidence)")
    }

    /// A NaN in one beat's bands leaves the bar's change no peaks, so it says nothing and the
    /// kick decides.
    @Test func aNaNInTheContentLeavesTheDownbeatToTheBeats() throws {
        let accents = Self.handAccents(
            meter: 4, bars: 64, kick: Self.cleanKick, snare: Self.backbeat
        ) { beat in
            (Self.note(0), beat == 100 ? [Float](repeating: .nan, count: 16) : Self.flatBands)
        }
        let bars = try Self.bars(accents)
        #expect(bars.firstDownbeat == 0)
        #expect(bars.downbeatConfidence >= 0.9, "downbeat \(bars.downbeatConfidence)")
    }

    /// A kick and snare alike on every beat under one note, and a part entering and leaving in
    /// the upper bands every 8 bars on beat 2: the bands alone say where the bar starts.
    @Test func theBandsTurningFindTheDownbeat() throws {
        let accents = Self.handAccents(
            meter: 4, bars: 64, kick: { _ in 0.5 }, snare: [0.3, 0.3, 0.3, 0.3],
            content: { (Self.note(0), Self.bands(entered: ($0 + 31) / 32 % 2 == 1)) })
        let bars = try Self.bars(accents)
        #expect(bars.firstDownbeat == 1, "downbeat \(bars.downbeatConfidence)")
        #expect(bars.downbeatConfidence >= 0.3, "downbeat \(bars.downbeatConfidence)")
    }

    /// Hand-built accents for 64 bars of a loop of four chords, each held a bar from `turn`,
    /// over a kick alike on every beat and a snare on the second and fourth, so the beats
    /// can't tell the first from the third, and with `entering`, a part entering and leaving
    /// every 8 bars on the bar's first beat, the second of the grid, as in
    /// `theBandsTurningFindTheDownbeat`.
    static func loopAccents(turn: Int, entering: Bool) -> BarFinder.Accents {
        let chords = [0, 5, 7, 3]
        return handAccents(
            meter: 4, bars: 64, kick: { _ in 0.5 }, snare: [0.8, 0.1, 0.8, 0.1],
            content: { beat in
                let chord = chords[(beat + 4 - turn) / 4 % 4]
                var chroma = [Float](repeating: 0, count: 12)
                for note in [0, 4, 7] { chroma[(chord + note) % 12] = 1 / Float(3).squareRoot() }
                return (chroma, bands(entered: entering && (beat + 31) / 32 % 2 == 1))
            })
    }

    /// The loop turning on beat 3 under a part entering on beat 1: the chords' turn every bar
    /// is where the loop starts, not the bar (ADR 0295), and the content over four bars says
    /// beat 1, so beat 3 is not a sure downbeat.
    @Test func aLoopTurningOnBeatThreeIsNoSureDownbeat() throws {
        let bars = try Self.bars(Self.loopAccents(turn: 3, entering: true))
        #expect(
            bars.firstDownbeat != 3 || bars.downbeatConfidence < 0.3,
            "downbeat \(bars.firstDownbeat) at \(bars.downbeatConfidence)")
    }

    /// The loop turning on beat 1, with a part entering there or nothing entering at all: the
    /// downbeat is beat 1, as sure as the loop alone makes it.
    @Test(arguments: [true, false])
    func aLoopTurningOnTheOneIsASureDownbeat(entering: Bool) throws {
        let bars = try Self.bars(Self.loopAccents(turn: 1, entering: entering))
        #expect(bars.firstDownbeat == 1, "downbeat \(bars.downbeatConfidence)")
        #expect(bars.downbeatConfidence >= 0.3, "downbeat \(bars.downbeatConfidence)")
    }

    /// In 3, a kick that ties beats 1 and 2, and a part entering and leaving every 8 bars on
    /// beat 2: the bar's change says which.
    @Test func theBarsChangeFindsTheDownbeatInThree() throws {
        let accents = Self.handAccents(
            meter: 3, bars: 64, kick: { [1, 1, 0.3][$0 % 3] }, snare: [0.2, 0.2, 0.6],
            content: { (Self.note(0), Self.bands(entered: ($0 + 23) / 24 % 2 == 1)) })
        let bars = try Self.bars(accents)
        #expect(bars.beatsPerBar == 3)
        #expect(bars.firstDownbeat == 1, "downbeat \(bars.downbeatConfidence)")
        #expect(bars.downbeatConfidence >= 0.3, "downbeat \(bars.downbeatConfidence)")
    }

    // MARK: Tempo over time, and joins

    /// A one-file mix of 124 then 140 BPM has two tempo spans, a tempo change and a section
    /// boundary near where it changes.
    @Test func aMixWithTwoTemposIsMarkedAtTheChange() throws {
        var audio = SongAudio(seconds: 120)
        for kick in stride(from: 0.2, to: 60, by: 60 / 124.0) { audio.kick(at: kick, gain: 0.5) }
        for kick in stride(from: 60.0, to: 119.5, by: 60 / 140.0) {
            audio.kick(at: kick, gain: 0.5)
        }
        audio.noise(from: 0, to: 120, startGain: 0.004, endGain: 0.004)
        let map = audio.map
        let deep = try #require(map.deep)
        #expect(deep.tempoSpans.count == 2, "\(Self.describe(map))")
        #expect(deep.tempoSpans.contains { abs($0.bpm - 124) < 1 }, "\(Self.describe(map))")
        #expect(deep.tempoSpans.contains { abs($0.bpm - 140) < 1 }, "\(Self.describe(map))")
        let change = try #require(
            deep.moments.first { $0.kind == .tempoChange }, "\(Self.describe(map))")
        #expect(abs(change.seconds - 60) < 8, "\(Self.describe(map))")
        #expect(deep.sections.contains { abs($0.startSeconds - 60) < 8 }, "\(Self.describe(map))")
    }

    /// Two tracks cut from one stretch of music run into each other, keeping the beat clock;
    /// the same pair with a gap of silence between doesn't.
    @Test func tracksThatRunIntoEachOtherAreJoined() throws {
        var whole = SongAudio(seconds: 32)
        whole.drums(
            bars: 0..<18, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12],
            hat: [2, 6, 10, 14])
        whole.pad(from: 0, to: 32, gain: 0.05)
        let split = Int(16 * SongAudio.rateHz)
        var first = SongAudio(seconds: 16)
        var second = SongAudio(seconds: 16)
        first.add(at: 0, length: 16) {
            Double(whole.samples[min(Int($0 * SongAudio.rateHz), split - 1)])
        }
        second.add(at: 0, length: 16) {
            Double(whole.samples[min(split + Int($0 * SongAudio.rateHz), whole.samples.count - 1)])
        }
        let (firstMap, secondMap) = (first.map, second.map)
        let join = try #require(TrackJoin.between(firstMap, secondMap))
        #expect(
            join.confidence >= 0.6,
            "\(join) \(String(describing: firstMap.deep?.tail)) \(String(describing: secondMap.deep?.head))"
        )
        #expect(join.keepsBeatClock)

        var gapped = SongAudio(seconds: 18)
        gapped.add(at: 0, length: 16) {
            Double(first.samples[min(Int($0 * SongAudio.rateHz), split - 1)])
        }
        let apart = try #require(TrackJoin.between(gapped.map, second.map))
        #expect(apart.confidence == 0, "\(apart)")
        #expect(!apart.keepsBeatClock)
    }

    /// A DJ mix's cut where a bass line comes in: the edges' bands differ, but the beat runs on
    /// in phase across the cut, so the tracks are joined; cut half a beat late, they aren't.
    @Test func aMixsCutWhereTheBassComesInIsJoinedByItsBeat() throws {
        let bpm = 128.0
        var whole = SongAudio(seconds: 34)
        whole.drums(
            bars: 0..<18, bpm: bpm, kick: [0, 4, 8, 12], snare: [4, 12],
            hat: [2, 6, 10, 14])
        whole.tone(55, from: 16, to: 34, gain: 0.1)
        func cut(from start: Double) -> SongAudio {
            var part = SongAudio(seconds: 16)
            let first = Int(start * SongAudio.rateHz)
            part.add(at: 0, length: 16) {
                Double(
                    whole.samples[min(first + Int($0 * SongAudio.rateHz), whole.samples.count - 1)])
            }
            return part
        }
        let firstMap = cut(from: 0).map
        let join = try #require(TrackJoin.between(firstMap, cut(from: 16).map))
        #expect(join.confidence >= 0.6, "\(join)")
        #expect(join.keepsBeatClock)
        let late = try #require(TrackJoin.between(firstMap, cut(from: 16 + 30 / bpm).map))
        #expect(late.confidence < 0.6, "\(late)")
    }

    // MARK: Harmony

    /// A minute in C major then a minute in E-flat major: two keys, the change near a minute.
    /// Fails if a song's first sound out of silence, which measures hardest, is taken for the hit
    /// its biggest answer goes to.
    @Test func theHardestHitIsPastTheOpening() throws {
        let beats = (0..<200).map { (Double($0) / 2, Float(1)) }
        let hits = [(0, 9), (5, 8)] + beats + [(62.25, 2)]
        let largest = try #require(MomentFinder.largestHit(peaks: hits))
        #expect(largest.seconds == 62.25 && largest.confidence == 1)
        #expect(MomentFinder.largestHit(peaks: hits.filter { $0.0 < 10 }) == nil)
    }

    @Test func aKeyChangeIsFound() throws {
        var audio = SongAudio(seconds: 120)
        let cMajor: [[Double]] = [
            [261.6, 329.6, 392], [349.2, 440, 523.3], [392, 493.9, 587.3], [261.6, 329.6, 392],
        ]
        let eFlat = cMajor.map { $0.map { $0 * pow(2, 3.0 / 12) } }
        for (index, start) in stride(from: 0.0, to: 120, by: 2).enumerated() {
            let chord = start < 60 ? cMajor[index % 4] : eFlat[index % 4]
            for hz in chord { audio.tone(hz, from: start, to: start + 2, gain: 0.06) }
        }
        let map = audio.map
        let keys = try #require(map.deep?.keys)
        #expect(keys.count == 2, "\(Self.describe(map))")
        #expect(keys.first.map { $0.tonic == 0 && !$0.minor } ?? false, "\(Self.describe(map))")
        #expect(keys.last.map { $0.tonic == 3 && !$0.minor } ?? false, "\(Self.describe(map))")
        #expect(abs((keys.last?.startSeconds ?? 0) - 60) < 15, "\(Self.describe(map))")
        #expect(map.deep?.moments.contains { $0.kind == .keyChange } == true)
    }

    /// A triad is less rough than a cluster of semitones.
    @Test func aConsonantChordIsLessRoughThanADissonantOne() throws {
        var audio = SongAudio(seconds: 20)
        for hz in [261.6, 329.6, 392] { audio.tone(hz, from: 0, to: 10, gain: 0.06) }
        for hz in [261.6, 277.2, 293.7] { audio.tone(hz, from: 10, to: 20, gain: 0.06) }
        let map = audio.map
        let dissonance = try #require(map.deep?.dissonance)
        let consonant = dissonance[3..<8].map(Int.init).reduce(0, +)
        let dissonant = dissonance[13..<18].map(Int.init).reduce(0, +)
        #expect(dissonant > consonant + 5 * 40, "\(Array(dissonance))")
    }

    // MARK: Pulsing

    /// A pad ducked under each kick and recovering through the beat is a sidechain of one beat.
    /// It keeps 40 s: at 16 s no sidechain is found.
    @Test func aPadDuckedUnderAKickIsASidechain() throws {
        let bpm = 124.0
        let beat = 60 / bpm
        var audio = SongAudio(seconds: 40)
        for kick in stride(from: 0.0, to: 40, by: beat) { audio.kick(at: kick, gain: 0.5) }
        audio.add(at: 0, length: 40) { t in
            let into = t.truncatingRemainder(dividingBy: beat) / beat
            let duck = 0.1 + 0.9 * min(1, into / 0.6)
            return 0.15 * duck
                * (sin(2 * .pi * 220 * t) + sin(2 * .pi * 330 * t) + sin(2 * .pi * 660 * t)) / 3
        }
        let map = audio.map
        let pulse = try #require(
            map.deep?.pulses.first { $0.kind == .sidechain }, "\(Self.describe(map))")
        #expect(pulse.periodBeats == 1, "\(Self.describe(map))")
        #expect(pulse.depthDB >= 6, "\(Self.describe(map))")
    }

    /// A pad chopped on and off on the 16ths is a gate of a quarter beat. It keeps 40 s: at
    /// 16 s no gate is found.
    @Test func aGatedPadIsAGate() throws {
        let bpm = 128.0
        let beat = 60 / bpm
        var audio = SongAudio(seconds: 40)
        for kick in stride(from: 0.0, to: 40, by: beat) { audio.kick(at: kick, gain: 0.4) }
        audio.add(at: 0, length: 40) { t in
            let into = (t / (beat / 4)).truncatingRemainder(dividingBy: 1)
            let gate = into < 0.5 ? 1.0 : 0.05
            return 0.2 * gate
                * (sin(2 * .pi * 440 * t) + sin(2 * .pi * 880 * t) + sin(2 * .pi * 1320 * t)) / 3
        }
        let map = audio.map
        let pulse = try #require(
            map.deep?.pulses.first { $0.kind == .gate }, "\(Self.describe(map))")
        #expect(pulse.periodBeats == 0.25, "\(Self.describe(map))")
    }

    /// A tone whose level wobbles 5 times a second, with no beat, is a tremolo at 5 Hz.
    @Test func aTremoloIsFoundAtItsRate() throws {
        var audio = SongAudio(seconds: 16)
        audio.add(at: 0, length: 16) { t in
            0.2 * (0.55 + 0.45 * sin(2 * .pi * 5 * t)) * sin(2 * .pi * 660 * t)
        }
        let map = audio.map
        let pulse = try #require(
            map.deep?.pulses.first { $0.kind == .tremolo }, "\(Self.describe(map))")
        #expect(abs(pulse.rateHz - 5) < 0.2, "\(Self.describe(map))")
        #expect(pulse.periodBeats == nil)
    }

    /// A low bass whose level wobbles twice a beat, locked to the kicks, is a wobble of half a
    /// beat; detuned saws beating out of time are a beating. The wobble keeps 40 s: at 16 s
    /// none is found.
    @Test func aWobbleAndAReeseAreTold() throws {
        let bpm = 140.0
        let beat = 60 / bpm
        var wobble = SongAudio(seconds: 40)
        for kick in stride(from: 0.0, to: 40, by: 2 * beat) { wobble.kick(at: kick, gain: 0.3) }
        wobble.add(at: 0, length: 40) { t in
            0.3 * (0.5 - 0.5 * cos(2 * .pi * t / (beat / 2))) * sin(2 * .pi * 55 * t)
        }
        let wobbled = wobble.map
        let found = try #require(
            wobbled.deep?.pulses.first { $0.kind == .wobble }, "\(Self.describe(wobbled))")
        #expect(found.periodBeats == 0.5, "\(Self.describe(wobbled))")

        var reese = SongAudio(seconds: 16)
        reese.drums(bars: 0..<10, bpm: bpm, kick: [0, 8], snare: [4, 12])
        reese.add(at: 0, length: 16) { t in
            0.07 * (sin(2 * .pi * 55 * t) + sin(2 * .pi * 58.3 * t))
        }
        let beating = reese.map
        #expect(
            beating.deep?.pulses.contains { $0.kind == .beating } == true,
            "\(Self.describe(beating))")
    }

    // MARK: Texture

    /// Snares every 0.9 s over `seconds`, each through a reverb of `reverb` seconds of its time,
    /// 0 for none.
    static func snares(seconds: Double, reverb: (Double) -> Double) -> SongAudio {
        var audio = SongAudio(seconds: seconds)
        var random = SplitMix64(seed: 3)
        let noise = (0..<Int(3 * SongAudio.rateHz)).map { _ in
            Double.random(in: -1...1, using: &random)
        }
        for (index, start) in stride(from: 0.5, to: seconds - 1, by: 0.9).enumerated() {
            audio.snare(at: start, gain: index % 2 == 0 ? 0.3 : 0.25)
            let length = reverb(start)
            guard length > 0 else { continue }
            audio.add(at: start, length: length) { t in
                let sample = min(max(Int(t * SongAudio.rateHz), 0), noise.count - 1)
                return 0.04 * noise[sample] * exp(-6.9 * t / length)
            }
        }
        return audio
    }

    /// Clicks played dry, and through a long reverb, are told apart.
    @Test func aReverbIsToldFromADryMix() throws {
        let dry = try #require(Self.snares(seconds: 16) { _ in 0 }.map.deep)
        let wet = try #require(Self.snares(seconds: 16) { _ in 2.5 }.map.deep)
        #expect(
            wet.reverbSeconds > 2 * dry.reverbSeconds,
            "dry \(dry.reverbSeconds) wet \(wet.reverbSeconds)")
        #expect(wet.reverbConfidence > 0.3 && dry.reverbConfidence > 0.3)
    }

    /// A dry half that opens into a wet one is two reverbs, each read well inside its half
    /// (ADR 0506), and the course comes back from the store's coding; a held chord has none.
    @Test func aDryHalfAndAWetHalfAreTwoReverbs() throws {
        let deep = try #require(Self.snares(seconds: 40) { $0 < 20 ? 0 : 2.5 }.map.deep)
        let dry = try #require(deep.partReverbSeconds(at: 10))
        let wet = try #require(deep.partReverbSeconds(at: 30))
        #expect(wet > 2 * dry, "dry \(dry) wet \(wet)")
        #expect(deep.partReverbSeconds(at: 17)! < 1.5 * dry)
        #expect(deep.partReverbSeconds(at: 23)! > wet / 1.5)
        let coded = try PropertyListDecoder().decode(
            DeepMap.self, from: PropertyListEncoder().encode(deep))
        #expect(coded.reverb == deep.reverb)
        var pad = SongAudio(seconds: 16)
        pad.pad(from: 0, to: 16, gain: 0.3)
        #expect(pad.map.deep?.reverb == nil)
    }

    /// Crackle and hiss added under a clean track are found.
    @Test func crackleUnderACleanTrackIsGrain() throws {
        func track(crackle: Bool) -> SongAudio {
            var audio = SongAudio(seconds: 16)
            audio.drums(bars: 0..<9, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12])
            audio.pad(from: 0, to: 16, gain: 0.08)
            if crackle {
                audio.noise(from: 0, to: 16, startGain: 0.003, endGain: 0.003)
                var random = SplitMix64(seed: 11)
                var time = 0.1
                while time < 15.9 {
                    let gain = Double.random(in: 0.05...0.15, using: &random)
                    audio.add(at: time, length: 0.0005) { t in gain * (t < 0.00025 ? 1 : -1) }
                    time += Double.random(in: 0.05...0.4, using: &random)
                }
            }
            return audio
        }
        let clean = try #require(track(crackle: false).map.deep)
        let grainy = try #require(track(crackle: true).map.deep)
        #expect(grainy.grain >= clean.grain + 0.3, "clean \(clean.grain) grainy \(grainy.grain)")
    }

    // MARK: Structure and tension

    /// Verse, chorus, verse, chorus at one level and one beat, the chorus on other chords:
    /// four sections lettered A B A B, the chorus the refrain.
    @Test func versesAndChorusesAreLettered() throws {
        let bpm = 120.0
        let beat = 60 / bpm
        let barSeconds = 4 * beat
        var audio = SongAudio(seconds: 64 * barSeconds + 0.5)
        let verse: [[Double]] = [[220, 261.6, 329.6], [174.6, 220, 261.6]]
        let chorus: [[Double]] = [[261.6, 329.6, 392], [392, 493.9, 587.3]]
        for bar in 0..<64 {
            let start = Double(bar) * barSeconds
            let part = (bar / 16) % 2 == 0 ? verse : chorus
            for hz in part[(bar / 2) % 2] {
                audio.tone(hz, from: start, to: start + barSeconds, gain: 0.06)
            }
            let hats =
                (bar / 16) % 2 == 0 ? [2, 6, 10, 14] : [1, 2, 3, 5, 6, 7, 9, 10, 11, 13, 14, 15]
            audio.drums(
                bars: 0..<1, bpm: bpm, start: start, kick: [0, 4, 8, 12], snare: [4, 12],
                hat: hats)
        }
        let map = audio.map
        let deep = try #require(map.deep)
        #expect(deep.sections.count == 4, "\(Self.describe(map))")
        #expect(deep.readings.map(\.letter) == [0, 1, 0, 1], "\(Self.describe(map))")
        #expect(deep.refrain != nil, "\(Self.describe(map))")
        // The first chorus is new, the second a repeat.
        let surprise = Array(deep.surprise)
        let firstChorus = deep.units.firstIndex { $0 >= 16 * barSeconds - 0.1 }!
        let secondChorus = deep.units.firstIndex { $0 >= 48 * barSeconds - 0.1 }!
        #expect(surprise[firstChorus] > surprise[secondChorus], "\(surprise)")
    }

    /// A build, one bar of the full beat falling back into the build, then the real drop: the
    /// fake is a moment and the real drop isn't one.
    @Test func aFakeDropIsNamedAFake() throws {
        let bpm = 128.0
        let bar = 4 * 60 / bpm
        var audio = SongAudio(seconds: 40 * bar)
        audio.pad(from: 0, to: 40 * bar, gain: 0.04)
        audio.drums(
            bars: 0..<8, bpm: bpm, kick: [0, 4, 8, 12], snare: [], hat: [2, 6, 10, 14],
            kickGain: 0.2)
        audio.noise(from: 8 * bar, to: 16 * bar, startGain: 0.005, endGain: 0.05)
        audio.drums(
            bars: 16..<17, bpm: bpm, kick: [0, 4, 8, 12], snare: [4, 12],
            hat: [2, 6, 10, 14], kickGain: 0.9)
        audio.tone(50, from: 16 * bar, to: 17 * bar, gain: 0.3)
        audio.noise(from: 17 * bar, to: 24 * bar, startGain: 0.02, endGain: 0.05)
        audio.drums(
            bars: 24..<40, bpm: bpm, kick: [0, 4, 8, 12], snare: [4, 12],
            hat: [2, 6, 10, 14], kickGain: 0.9)
        audio.tone(50, from: 24 * bar, to: 40 * bar, gain: 0.3)
        let map = audio.map
        let deep = try #require(map.deep)
        let fake = try #require(
            deep.moments.first { $0.kind == .fakeDrop }, "\(Self.describe(map))")
        #expect(abs(fake.seconds - 16 * bar) < bar, "\(Self.describe(map))")
        #expect(
            !deep.moments.contains { $0.kind == .fakeDrop && abs($0.seconds - 24 * bar) < 2 * bar })
        let drop = try #require(
            deep.sections.firstIndex { $0.kind == .drop && abs($0.startSeconds - 24 * bar) < bar },
            "\(Self.describe(map))")
        let fakeDrop = try #require(deep.readings[drop].fakeDrop, "\(Self.describe(map))")
        #expect(fakeDrop < 0.5, "\(Self.describe(map))")
    }

    /// A build to 20 s and a drop from there to 44 s whose section starts 1.6 s before a rest
    /// from 21.6 to 24 s: the drop's fake reading and the rests, from each frame's level, low
    /// bands and onsets a second at its time, and its intensity, given or else mixed from those
    /// as the map mixes it.
    static func restBeforeADrop(
        _ frame: (Double) -> (level: Float, low: Float, onsets: Float),
        intensity given: ((Double) -> Float)? = nil
    ) -> (sectionFakes: [Float?], rests: [DeepMap.Moment]) {
        let frameSeconds = SongMap.frameSeconds
        let values = (0..<440).map { frame(Double($0) * frameSeconds) }
        let level = values.map(\.level)
        let mixes = values.map {
            IntensityMix.mix(level: $0.level, low: $0.low, onsetRate: $0.onsets)
        }
        let range = SongMapBuilder.mixRange(mixes, level: level)
        let intensity =
            given.map { given in values.indices.map { given(Double($0) * frameSeconds) } }
            ?? mixes.map { IntensityMix.scaled($0, lowest: range.lowest, highest: range.highest) }
        let frames = MomentFinder.Frames(
            level: level, low: values.map(\.low), intensity: intensity,
            onsetRate: values.map(\.onsets),
            bands: Array(repeating: 0, count: values.count * LiveAnalyzer.bandCount),
            frameSeconds: frameSeconds)
        let found = MomentFinder.fakeDrops(
            frames,
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: 20, kind: .build, intensity: 0.45, rise: 0),
                SongSection(
                    startSeconds: 20, endSeconds: 44, kind: .drop, intensity: 0.75, rise: 0.3),
            ])
        return (found.sectionFakes, found.rests)
    }

    /// A drop whose section starts 1.6 s before a rest of 2.4 s, as Ed Rush & Optical's Chubrub
    /// has at 1:07, modeled on what the file holds: mastered loud, the build as loud as the
    /// drop, and the rest, the bass out under a roll, only 10 dB down. The drop is read from
    /// where the music comes back and is no fake, as its intensity climbs; the rest is a stop.
    @Test func aRestBeforeADropIsAStopAndTheDropIsReal() throws {
        let found = Self.restBeforeADrop(
            { seconds in
                let energy: Float = seconds >= 21.6 && seconds < 24.0 ? 0.76 : 0.9
                return (energy, energy, energy)
            }, intensity: { $0 < 24.0 ? 0.45 : 0.75 })
        let fake = try #require(found.sectionFakes[1])
        #expect(fake < 0.5)
        let rest = try #require(found.rests.first)
        #expect(abs(rest.seconds - 21.6) < 0.15 && abs((rest.endSeconds ?? 0) - 24.0) < 0.15)
        #expect(rest.confidence >= 0.4)
    }

    /// The same build and rest, the music coming back as loud and busy as the build, or
    /// quieter, or quieter but busier, the drums back twice as dense without the bass, whose
    /// low bands stay 7 dB under the build's: nothing stands over the build, so the drop is a
    /// fake.
    @Test(arguments: [(Float(0.9), Float(0.9), Float(4)), (0.84, 0.84, 4), (0.9, 0.8, 8)])
    func aDropNoLouderThanItsBuildIsAFake(level: Float, low: Float, onsets: Float) throws {
        let found = Self.restBeforeADrop { seconds in
            if seconds >= 21.6 && seconds < 24.0 { return (0.76, 0.76, 2) }
            return seconds < 24.0 ? (0.9, 0.9, 4) : (level, low, onsets)
        }
        let fake = try #require(found.sectionFakes[1])
        #expect(fake >= 0.5, "\(fake)")
    }

    /// An outro whose beat cuts out every other bar, each return a jump in energy that falls
    /// back within a bar, has no fake drop: nothing builds to it.
    @Test func anOutroStutterIsNoFakeDrop() throws {
        let bpm = 128.0
        let bar = 4 * 60 / bpm
        var audio = SongAudio(seconds: 28 * bar)
        audio.drums(
            bars: 0..<20, bpm: bpm, kick: [0, 4, 8, 12], snare: [4, 12], hat: [2, 6, 10, 14],
            kickGain: 0.9)
        audio.tone(50, from: 0, to: 20 * bar, gain: 0.3)
        for on in stride(from: 20, to: 28, by: 2) {
            audio.drums(
                bars: on..<(on + 1), bpm: bpm, kick: [0, 4, 8, 12], snare: [4, 12],
                hat: [2, 6, 10, 14], kickGain: 0.9)
            audio.tone(50, from: Double(on) * bar, to: Double(on + 1) * bar, gain: 0.3)
        }
        let map = audio.map
        let deep = try #require(map.deep)
        #expect(!deep.moments.contains { $0.kind == .fakeDrop }, "\(Self.describe(map))")
    }

    /// A bowed note swelling over 12 s, from quiet to loud and from dark to bright, as a
    /// string quartet's crescendo is, with no beat: no riser. Its brightness climbs as a
    /// riser's does, enough that the tension's reading finds one; without a beat there is no
    /// drop for it to build to.
    @Test func aCrescendoIsNoRiser() throws {
        var audio = SongAudio(seconds: 30)
        audio.add(at: 4, length: 12) { t in
            let gain = 0.08 + 0.22 * t / 12
            let brightness = 0.05 + 0.9 * t / 12
            var sample = 0.0
            for harmonic in 1...20 {
                sample +=
                    pow(brightness, Double(harmonic - 1))
                    * sin(2 * .pi * 110 * Double(harmonic) * t)
            }
            return gain * sample / 4
        }
        audio.add(at: 16, length: 14) { t in
            var sample = 0.0
            for harmonic in 1...20 {
                sample +=
                    pow(0.95, Double(harmonic - 1)) * sin(2 * .pi * 110 * Double(harmonic) * t)
            }
            return 0.3 * sample / 4
        }
        let map = audio.map
        let deep = try #require(map.deep)
        #expect(!deep.moments.contains { $0.kind == .riser }, "\(Self.describe(map))")
    }

    /// A tone sweeping up over eight seconds is a riser; snares doubling bar on bar a roll.
    @Test func aRiserAndARollAreFound() throws {
        let bpm = 128.0
        let beat = 60 / bpm
        var audio = SongAudio(seconds: 40)
        audio.pad(from: 0, to: 40, gain: 0.04)
        // A tone gliding up four octaves over 8 s, from 300 Hz.
        audio.add(at: 10, length: 8) { t in
            0.08 * sin(2 * .pi * 300 * 8 / (4 * log(2.0)) * (pow(2, t / 8 * 4) - 1))
        }
        for (index, perBeat) in [1, 2, 4].enumerated() {
            let start = 24 + Double(index * 4) * beat
            for step in 0..<(4 * perBeat) {
                audio.snare(at: start + Double(step) * beat / Double(perBeat), gain: 0.2)
            }
        }
        let map = audio.map
        let deep = try #require(map.deep)
        #expect(
            deep.moments.contains { $0.kind == .riser && $0.seconds >= 8 && $0.seconds < 16 },
            "\(Self.describe(map))")
        #expect(
            deep.moments.contains { $0.kind == .roll && abs($0.seconds - 24) < 4 },
            "\(Self.describe(map))")
    }

    /// The low end drained under a steady mid tone is a filter sweep; a second of silence
    /// inside a beat is a stop; the beat dying away over the last 10 s is a fade.
    @Test func aSweepAStopAndAFadeAreFound() throws {
        let bpm = 128.0
        var audio = SongAudio(seconds: 60)
        let barSeconds = 240 / bpm
        audio.drums(
            bars: 0..<21, bpm: bpm, start: 11 * barSeconds, kick: [0, 4, 8, 12],
            snare: [4, 12], hat: [2, 6, 10, 14])
        audio.tone(880, from: 0, to: 60, gain: 0.05)
        audio.add(at: 0, length: 20) { t in
            let left = t < 10 ? 1 : max(0, 1 - (t - 10) / 6)
            return 0.3 * left * (sin(2 * .pi * 55 * t) + 0.5 * sin(2 * .pi * 110 * t))
        }
        // Silence from 30 s to 31 s, and a fade from 50 s.
        var shaped = SongAudio(seconds: 60)
        shaped.add(at: 0, length: 60) { t in
            let sample = Double(
                audio.samples[min(Int(t * SongAudio.rateHz), audio.samples.count - 1)])
            if t >= 30 && t < 31 { return 0 }
            return t >= 50 ? sample * max(0, 1 - (t - 50) / 10) : sample
        }
        let map = shaped.map
        let moments = try #require(map.deep?.moments)
        #expect(
            moments.contains { $0.kind == .filterSweep && (8...18).contains($0.seconds) },
            "\(Self.describe(map))")
        #expect(
            moments.contains { $0.kind == .stop && abs($0.seconds - 30) < 0.5 },
            "\(Self.describe(map))")
        #expect(
            moments.contains { $0.kind == .fadeStart && abs($0.seconds - 50) < 3 },
            "\(Self.describe(map))")
    }

    /// The map handed on first is the whole map less its deep map: the deep map moves no
    /// beat, section or character the director plans from, so taking the whole later changes
    /// nothing it already read.
    @Test func theFirstPartIsTheWholeLessItsDeepMap() throws {
        var audio = SongAudio(seconds: 16)
        audio.drums(bars: 0..<4, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12])
        audio.pad(from: 8, to: 16, gain: 0.06)
        let builder = SongMapBuilder(rateHz: SongAudio.rateHz)
        audio.samples.withUnsafeBufferPointer { builder.add($0) }
        var first: SongMap?
        var whole = builder.finish(durationSeconds: audio.seconds) { first = $0 }
        #expect(first?.deep == nil && whole.deep != nil)
        whole.deep = nil
        #expect(first == whole)
    }

    /// A deep map survives the store's encoding.
    @Test func theDeepMapIsStored() throws {
        var audio = SongAudio(seconds: 16)
        audio.drums(bars: 0..<9, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12])
        let map = audio.map
        #expect(map.deep != nil)
        let data = try PropertyListEncoder().encode(map)
        #expect(try PropertyListDecoder().decode(SongMap.self, from: data) == map)
    }
}
