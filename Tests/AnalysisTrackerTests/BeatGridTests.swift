import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The beat's felt grid and the grid at the track's tempo (ADR 0274): drum and bass is felt
/// at half its tempo, and the mids say what its tempo is; offbeat chords and keys don't
/// double a tempo.
@Suite struct BeatGridTests {
    /// The generated tracks' length: a grid is fitted to a few seconds of onsets, so 16 s
    /// holds plenty of beats at every tempo here.
    static let seconds = 16.0

    static func describe(_ found: BeatGrid.Found) -> String {
        func grid(_ grid: BeatGrid?) -> String {
            grid.map { String(format: "%.2f BPM conf %.2f", $0.bpm, $0.confidence) } ?? "none"
        }
        return "felt \(grid(found.felt)), tempo \(grid(found.tempo)), "
            + String(format: "doubled by mids %.2f", found.doubledByMids)
    }

    /// Drum and bass: a kick on 1 and the "and" of 2, a snare on 2 and 4, at 174: the low band
    /// alone keeps 87, the felt pulse, and the snare halfway between its beats says 174. A
    /// snare all crack, under a kick on 1 and 3, says so in the highs alone, with no kick a
    /// quarter of a felt beat off (Full Force, corpus track 28).
    @Test(arguments: [false, true])
    func drumAndBassIsFeltAtHalfItsTempo(crackOnly: Bool) throws {
        let bpm = 174.0
        var audio = SongAudio(seconds: Self.seconds)
        audio.drums(
            bars: 0..<12, bpm: bpm, kick: crackOnly ? [0, 8] : [0, 6], snare: [],
            hat: [2, 6, 10, 14])
        // A snare with no body under the mids, as a bright drum and bass snare has; or only
        // its noise, differenced so it has no mids either.
        var random = SplitMix64(seed: 5)
        for bar in 0..<12 {
            for step in [4, 12] {
                var last = 0.0
                audio.add(at: Double(bar * 16 + step) * 60 / bpm / 4, length: 0.15) { t in
                    let noise = Double.random(in: -1...1, using: &random)
                    defer { last = noise }
                    if crackOnly { return 0.4 * exp(-t / 0.05) * (noise - last) / 2 }
                    return 0.4 * exp(-t / 0.05) * (0.5 * noise + 0.5 * sin(2 * .pi * 450 * t))
                }
            }
        }
        let found = audio.beats
        let felt = try #require(found.felt, "\(Self.describe(found))")
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(felt.bpm - bpm / 2) < 0.5, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 0.5, "\(Self.describe(found))")
        #expect(found.doubledByMids >= BeatGrid.doublingConfidence, "\(Self.describe(found))")
    }

    /// 2-step at 136, a kick that skips beats 2 and 4 and a snare on them, keeps no felt grid;
    /// the low and mid peaks together give its tempo.
    @Test func twoStepHasItsTempoFromTheLowAndMidPeaks() throws {
        let bpm = 136.0
        var audio = SongAudio(seconds: Self.seconds)
        audio.drums(
            bars: 0..<10, bpm: bpm, kick: [0, 10], snare: [4, 12],
            hat: [2, 3, 6, 7, 10, 11, 14, 15])
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 0.5, "\(Self.describe(found))")
    }

    /// Keys struck on every beat at 76 and 86, the bar's first beat loudest, with no kick or
    /// bass: the low band keeps no grid, and the fallback, the low and mid peaks fitted
    /// together, keeps the keys' tempo. It never doubles, though the double is in range.
    @Test(arguments: [76.0, 86])
    func aBeatWithNoFeltGridIsNotDoubled(bpm: Double) throws {
        var audio = SongAudio(seconds: Self.seconds)
        let bars = Int((Self.seconds / (240 / bpm)).rounded(.up))
        for bar in 0..<bars {
            for step in [0, 4, 8, 12] {
                audio.stab(at: Double(bar * 16 + step) * 15 / bpm, gain: step == 0 ? 0.5 : 0.3)
            }
        }
        let found = audio.beats
        #expect(found.felt == nil, "\(Self.describe(found))")
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 1, "\(Self.describe(found))")
    }

    /// Four on the floor, a snare on 2 and 4: felt and tempo the same, nothing doubled.
    @Test func fourOnTheFloorKeepsItsTempo() throws {
        var audio = SongAudio(seconds: Self.seconds)
        audio.drums(
            bars: 0..<9, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12], hat: [2, 6, 10, 14])
        let found = audio.beats
        let felt = try #require(found.felt, "\(Self.describe(found))")
        #expect(abs(felt.bpm - 128) < 0.2, "\(Self.describe(found))")
        #expect(found.tempo == found.felt, "\(Self.describe(found))")
    }

    /// Reggae's one drop, the kick and a rim shot on the third beat only, hats on the 8ths
    /// and a bass held from each bar's start, under a skank on every offbeat: the skank falls
    /// halfway between the beats as a snare on 2 and 4 of the double would. No kick falls on
    /// the double's "and" of 2, so the tempo is the one drop's.
    @Test(arguments: [76.0, 86])
    func aOneDropUnderAnOffbeatSkankIsNotDoubled(bpm: Double) throws {
        var audio = SongAudio(seconds: Self.seconds)
        let bars = Int(Self.seconds / (240 / bpm))
        audio.drums(
            bars: 0..<bars, bpm: bpm, kick: [8], snare: [8], hat: [0, 2, 4, 6, 8, 10, 12, 14],
            snareGain: 0.15)
        for bar in 0..<bars {
            for step in [2, 6, 10, 14] {
                audio.stab(at: Double(bar * 16 + step) * 15 / bpm, gain: 0.3)
            }
            audio.tone(
                55, from: Double(bar * 16) * 15 / bpm, to: Double(bar * 16 + 12) * 15 / bpm,
                gain: 0.2)
        }
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 1, "\(Self.describe(found))")
        #expect(found.doubledByMids < BeatGrid.doublingConfidence / 2, "\(Self.describe(found))")
    }

    /// A kick on every beat, or a boom-bap kick on 1 and the "and" of 2 with a snare on 2 and
    /// 4, at 76 under a loud stab on every offbeat: the stabs fall halfway between the beats,
    /// but on no backbeat, so the tempo is 76. It keeps 40 s: at 16 s the boom-bap's grid
    /// reads its double.
    @Test(arguments: [[0, 4, 8, 12], [0, 6, 10]])
    func aLoudOffbeatStabDoesNotDoubleTheTempo(kick: [Int]) throws {
        let bpm = 76.0
        var audio = SongAudio(seconds: 40)
        let bars = Int(40 / (240 / bpm))
        audio.drums(bars: 0..<bars, bpm: bpm, kick: kick, snare: kick.count == 4 ? [] : [4, 12])
        for bar in 0..<bars {
            for step in [2, 6, 10, 14] {
                audio.stab(at: Double(bar * 16 + step) * 15 / bpm, gain: 0.5)
            }
        }
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 1, "\(Self.describe(found))")
    }

    /// Hip-hop at 80 with keys on every 8th note, as loud as the snare: the keys fill the
    /// places halfway between the beats, as a drum and bass snare does, but they fill the
    /// beats as much, so the mids are no backbeat of a double, and say so.
    @Test func hipHopUnderEighthNoteKeysIsNotDoubled() throws {
        let bpm = 80.0
        var audio = SongAudio(seconds: Self.seconds)
        let bars = Int(Self.seconds / (240 / bpm))
        audio.drums(
            bars: 0..<bars, bpm: bpm, kick: [0, 7, 10], snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14])
        for bar in 0..<bars {
            for step in stride(from: 0, to: 16, by: 2) {
                audio.stab(at: Double(bar * 16 + step) * 15 / bpm, gain: 0.3)
            }
        }
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 0.5, "\(Self.describe(found))")
        #expect(found.doubledByMids < BeatGrid.doublingConfidence / 2, "\(Self.describe(found))")
    }

    /// Drum and bass after the end of a track whose loud crack falls on the felt beats, as a
    /// DJ mix runs one into the next (Full Force after Chubrub, corpus tracks 27 and 28): over
    /// the whole grid the outgoing cracks weigh the beats nearly as much as the snares weigh
    /// the places halfway, but most of the track's windows say 174. It keeps 48 s, three
    /// windows of the doubling.
    @Test func drumAndBassAfterAMixIsDoubled() throws {
        let bpm = 174.0
        let seconds = 48.0
        var audio = SongAudio(seconds: seconds)
        let bars = Int(seconds / (240 / bpm))
        // The outgoing track's kick is quiet under its crack.
        audio.drums(
            bars: 0..<12, bpm: bpm, kick: [0, 8], snare: [], hat: [2, 6, 10, 14], kickGain: 0.15)
        audio.drums(bars: 12..<bars, bpm: bpm, kick: [0, 8], snare: [], hat: [2, 6, 10, 14])
        var random = SplitMix64(seed: 5)
        for bar in 0..<bars {
            for step in bar < 12 ? [0, 8] : [4, 12] {
                var last = 0.0
                let gain = bar < 12 ? 1.0 : 0.4
                audio.add(at: Double(bar * 16 + step) * 60 / bpm / 4, length: 0.15) { t in
                    let noise = Double.random(in: -1...1, using: &random)
                    defer { last = noise }
                    return gain * exp(-t / 0.05) * (noise - last) / 2
                }
            }
        }
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 0.5, "\(Self.describe(found))")
    }

    /// Hip-hop at 80, a kick on 1 and 3 and a softer one on the "and" of 2 and 4, a snare on 2
    /// and 4, hats on the 8ths: read from the softer kicks, the snares fall halfway between
    /// the beats on every beat, as a drum and bass snare does (Gangsta's Paradise, corpus
    /// track 09), but the beats hold the stronger kicks, so the tempo is 80.
    @Test func hipHopReadFromItsOffbeatKicksIsNotDoubled() throws {
        let bpm = 80.0
        var audio = SongAudio(seconds: Self.seconds)
        let bars = Int(Self.seconds / (240 / bpm))
        audio.drums(
            bars: 0..<bars, bpm: bpm, kick: [0, 8], snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14], snareGain: 0.6)
        for bar in 0..<bars {
            for step in [6, 14] { audio.kick(at: Double(bar * 16 + step) * 15 / bpm, gain: 0.3) }
        }
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 0.5, "\(Self.describe(found))")
        #expect(found.doubledByMids < BeatGrid.doublingConfidence / 2, "\(Self.describe(found))")
    }

    /// Hip-hop at 78 and 85, a kick on 1 and 3, a snare on 2 and 4, a closed hat on each beat
    /// and an open hat twice as loud ringing 120 ms on each offbeat: the open hats fall
    /// halfway between the beats on every beat, as a drum and bass crack does, and the highs
    /// on the beats are the snare's alone, every other beat, the kick taking the closed hats
    /// with it. The snare is a backbeat on the beats, so the tempo is the beat's (ADR 0364).
    @Test(arguments: [78.0, 85])
    func hipHopUnderAnOpenHatOnEveryOffbeatIsNotDoubled(bpm: Double) throws {
        var audio = SongAudio(seconds: Self.seconds)
        let bars = Int(Self.seconds / (240 / bpm))
        audio.drums(bars: 0..<bars, bpm: bpm, kick: [0, 8], snare: [4, 12], hat: [0, 4, 8, 12])
        var random = SplitMix64(seed: 5)
        for bar in 0..<bars {
            for step in [2, 6, 10, 14] {
                var last = 0.0
                audio.add(at: Double(bar * 16 + step) * 15 / bpm, length: 0.12) { t in
                    let noise = Double.random(in: -1...1, using: &random)
                    defer { last = noise }
                    return 0.16 * exp(-t / 0.04) * (noise - last) / 2
                }
            }
        }
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 0.5, "\(Self.describe(found))")
        #expect(found.doubledByMids < BeatGrid.doublingConfidence / 2, "\(Self.describe(found))")
    }

    /// Drum and bass at 174 with a closed hat on every 8th: the felt beats that hold no kick
    /// keep their hats in the highs, every other felt beat, as hip-hop's snare does above, but
    /// they are soft against the snare halfway, so the tempo stays 174.
    @Test func drumAndBassWithHatsOnTheFeltBeatsIsDoubled() throws {
        let bpm = 174.0
        var audio = SongAudio(seconds: Self.seconds)
        audio.drums(
            bars: 0..<12, bpm: bpm, kick: [0, 10], snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14])
        let found = audio.beats
        let tempo = try #require(found.tempo, "\(Self.describe(found))")
        #expect(abs(tempo.bpm - bpm) < 0.5, "\(Self.describe(found))")
        #expect(found.doubledByMids >= BeatGrid.doublingConfidence, "\(Self.describe(found))")
    }

    /// A chopped break whose kicks fall off the beat: how far the grid's confidence drops
    /// against a straight beat, which fits the low onsets to one tempo.
    @Test func aChoppedBreakLowersTheGridsConfidence() throws {
        var straight = SongAudio(seconds: Self.seconds)
        straight.drums(bars: 0..<11, bpm: 160, kick: [0, 8], snare: [4, 12])
        var chopped = SongAudio(seconds: Self.seconds)
        let patterns: [[Int]] = [[0, 10], [0, 3, 10], [0, 6, 11], [2, 10, 13]]
        for bar in 0..<11 {
            chopped.drums(
                bars: bar..<(bar + 1), bpm: 160, kick: patterns[bar % 4],
                snare: [4, 7, 12, 15], snareGain: bar % 2 == 0 ? 0.3 : 0.2)
        }
        let straightConfidence = straight.beats.tempo?.confidence ?? 0
        let choppedConfidence = chopped.beats.tempo?.confidence ?? 0
        #expect(choppedConfidence < straightConfidence)
    }

    /// A shuffle at 90 and 110, a kick and a snare on alternate beats and a hat on each beat
    /// and on its swung 8th, two thirds of the way to the next: the hats fall on thirds of
    /// the beat, as a 6/8's 8ths fall on thirds of the dotted 8th the low band reads, but on
    /// the same third of every beat, and the beats themselves are played, so the tempo is
    /// the beat's.
    @Test(arguments: [90.0, 110])
    func aShuffleKeepsItsBeat(bpm: Double) throws {
        let beat = 60 / bpm
        var audio = SongAudio(seconds: Self.seconds)
        for index in 0..<Int(Self.seconds / beat) {
            let start = Double(index) * beat
            if index % 2 == 0 {
                audio.kick(at: start, gain: 0.5)
            } else {
                audio.snare(at: start, gain: 0.3)
            }
            audio.hat(at: start, gain: 0.08)
            audio.hat(at: start + beat * 2 / 3, gain: 0.08)
        }
        let found = audio.beats
        let felt = try #require(found.felt, "\(Self.describe(found))")
        #expect(abs(felt.bpm - bpm) < 0.5, "\(Self.describe(found))")
        #expect(found.tempo == found.felt, "\(Self.describe(found))")
    }
}
