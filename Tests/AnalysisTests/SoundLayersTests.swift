import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The map's voice, drums and bass (ADR 0279): which reader gives them, how each reading
/// becomes a layer, and that a layer no reader gives stays absent. Written numbers stand in for
/// the frameworks.
struct SoundLayersTests {
    /// Windows of 3 s a second apart over `seconds`, each voice label `voice(start)` and the
    /// rest of the voice labels 0.
    static func voiceWindows(_ seconds: Int, _ voice: (Int) -> Double) -> [SoundLabels.Window] {
        (0..<(seconds - 2)).map { start in
            var scores = Dictionary(uniqueKeysWithValues: SoundLabels.listed.map { ($0, 0.0) })
            scores["rapping"] = voice(start)
            return SoundLabels.Window(startSeconds: Double(start), seconds: 3, scores: scores)
        }
    }

    /// A time as Music Understanding encodes it, at 44.1 kHz.
    static func time(_ seconds: Double) -> [String: Any] {
        ["epoch": 0, "flags": 1, "timescale": 44_100, "value": Int(seconds * 44_100)]
    }

    /// Music Understanding's JSON for instrument activity alone: drums 0.125, 0.25 and 0.375
    /// in the first second and none after, present 0.5 to 2 s and again from 1.5 to past the end;
    /// vocal named with no ranges and 0 activity; no bass.
    static let instrumentsJSON: Data = {
        func sample(_ seconds: Double, _ value: Double) -> [String: Any] {
            ["time": time(seconds), "value": value]
        }
        func range(_ start: Double, _ end: Double) -> [String: Any] {
            ["start": time(start), "duration": time(end - start)]
        }
        let json: [String: Any] = [
            "instrumentActivity": [
                "activity": [
                    "drum": [sample(0, 0.125), sample(0.05, 0.25), sample(0.1, 0.375)],
                    "vocal": [sample(0, 0)],
                ],
                "ranges": ["drum": [range(1.5, 9), range(0.5, 2)], "vocal": []],
            ]
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }()

    /// A file the stand-ins never open.
    static let file = URL(fileURLWithPath: "/nowhere/track.wav", isDirectory: false)

    /// Music Understanding, where the system has it, gives all three parts; without it
    /// SoundAnalysis gives the voice alone; with neither every layer is absent. SoundAnalysis
    /// is asked on every Mac, for the names (ADR 0310). `system` has Music Understanding only
    /// from macOS 27.
    @Test func theReaderIsTheFirstTheSystemHas() async throws {
        let asked = Asked()
        let voice: @Sendable (URL) async throws -> [SoundLabels.Window] = { _ in
            asked.ask()
            return Self.voiceWindows(6) { _ in 0.8 }
        }
        let both = LayerReaders(instruments: { _ in Self.instrumentsJSON }, sounds: voice)
        let understood = try await both.read(Self.file).layers(durationSeconds: 4)
        #expect(understood.drums?.reader == .musicUnderstanding)
        #expect(understood.voice?.reader == .musicUnderstanding)
        #expect(asked.count == 1)

        let older = LayerReaders(instruments: nil, sounds: voice)
        let heard = try await older.read(Self.file).layers(durationSeconds: 4)
        #expect(heard.voice?.reader == .soundAnalysis)
        #expect(asked.count == 2)

        #expect(try await LayerReaders.none.read(Self.file).layers(durationSeconds: 4) == .init())
        var newer = false
        if #available(macOS 27, *) { newer = true }
        #expect((LayerReaders.system.instruments != nil) == newer)
        #expect(LayerReaders.system.sounds != nil)
    }

    /// Music Understanding's activity is a mean each second, the nearest value where a second
    /// has none; its ranges are joined and cut at the track's end; an instrument it doesn't
    /// name is absent, and one it names with nothing present is a layer of silence.
    @Test func musicUnderstandingsActivityBecomesLayers() throws {
        let layers = try LayerReaders.Reading(instruments: Self.instrumentsJSON)
            .layers(durationSeconds: 3.5)
        let drums = try #require(layers.drums)
        #expect(drums.strength.count == 4)
        #expect(drums.strength(at: 0.5) == Float(SoundLabels.code(0.25)) / 255)
        #expect(drums.strength(at: 3.2) == Float(SoundLabels.code(0.375)) / 255)
        #expect(drums.present == [.init(startSeconds: 0.5, endSeconds: 3.5)])
        #expect(!drums.isPresent(at: 0.4) && drums.isPresent(at: 3.4))
        #expect(layers.bass == nil)
        let voice = try #require(layers.voice)
        #expect(voice.present.isEmpty && voice.strength(at: 1) == 0)
    }

    /// SoundAnalysis's voice: each second the strongest voice label of the window centered
    /// nearest it, present from `SoundLabels.heardScore`. An instrumental track is a voice
    /// layer of silence, not an absent one; drums and bass are absent, not silent.
    @Test func anAbsentLayerIsNotSilence() throws {
        let sung = try SoundLayers(
            voiceWindows: Self.voiceWindows(8) { $0 >= 3 ? 0.9 : 0.1 }, durationSeconds: 7.5)
        let voice = try #require(sung.voice)
        // Window n spans n to n + 3 s, centered on second n + 1.
        #expect(
            (0..<8).map { voice.isPresent(at: Double($0) + 0.25) } == [
                false, false, false, false, true, true, true, true,
            ])
        #expect(voice.present == [.init(startSeconds: 4, endSeconds: 7.5)])
        #expect(sung.drums == nil && sung.bass == nil)

        let instrumental = try SoundLayers(
            voiceWindows: Self.voiceWindows(8) { _ in 0 }, durationSeconds: 7.5)
        let silent = try #require(instrumental.voice)
        #expect(silent.present.isEmpty && silent.strength(at: 2) == 0)
        let decoded = try PropertyListDecoder().decode(
            SoundLayers.self, from: PropertyListEncoder().encode(instrumental))
        #expect(decoded == instrumental)
        #expect(decoded.voice != nil && decoded.drums == nil && decoded.bass == nil)
    }

    /// Music Understanding's beats are kept as spans only where the track's low peaks fall on
    /// them (ADR 0301): 64 steady beats at 125 BPM, whose tempo the deep map agrees with, are
    /// one span with the kicks on them, and none with the kicks half a beat off them, on a calm
    /// track, or where the deep map's tempo disagrees. Fails if the phase check passes every
    /// span (`onTheBeat` true), or without the calm gate (`calm < mostCalm` left out).
    @Test func musicUnderstandingsBeatsAreKeptOnTheBeatOnly() {
        let beat = 60.0 / 125
        let beats = (0..<64).map { (index: Int) -> Double in
            0.3 + Double(index) * beat + Double(index % 3 - 1) * 0.004
        }
        let kicks = (0..<64).map { 0.3 + Double($0) * beat }
        let tempo = [DeepMap.TempoSpan(startSeconds: 0, endSeconds: 40, bpm: 125, confidence: 0.6)]
        let kept = BeatSpans.make(beats: beats, calm: 0.1, tempoSpans: tempo, lowPeaks: kicks)
        #expect(kept?.spans.count == 1 && kept?.spans.first?.count == 64)
        #expect(kept.map { abs($0.spans[0].bpm - 125) < 0.1 } == true)
        let off = kicks.map { $0 + beat / 2 }
        #expect(BeatSpans.make(beats: beats, calm: 0.1, tempoSpans: tempo, lowPeaks: off) == nil)
        #expect(BeatSpans.make(beats: beats, calm: 0.5, tempoSpans: tempo, lowPeaks: kicks) == nil)
        var slower = tempo
        slower[0].bpm = 100
        #expect(
            BeatSpans.make(beats: beats, calm: 0.1, tempoSpans: slower, lowPeaks: kicks) == nil)
    }

    /// The line through a span's beats can start before the track or end past it, which a map
    /// refuses (it crashed the app, 2026-12-17): beats from 0 s whose line starts at -0.04 s,
    /// running 0.2 s past the end of a 31 s track, are kept without their first and last beat.
    /// Fails if `trimmed` returns the spans as they are.
    @Test func beatSpansAreTrimmedToTheirTrack() throws {
        let beats = (0..<64).map { $0 == 0 ? 0 : Double($0) * 0.5 - 0.04 }
        let tempo = [DeepMap.TempoSpan(startSeconds: 0, endSeconds: 40, bpm: 120, confidence: 0.6)]
        let made = try #require(
            BeatSpans.make(beats: beats, calm: 0.1, tempoSpans: tempo, lowPeaks: beats))
        #expect(made.spans.count == 1 && made.spans[0].firstSeconds < 0)
        #expect(!made.fits(durationSeconds: 31.3))
        let kept = try #require(made.trimmed(to: 31.3))
        #expect(kept.fits(durationSeconds: 31.3))
        #expect(kept.spans.count == 1 && kept.spans[0].count == 62)
        #expect(abs(kept.spans[0].firstSeconds - 0.46) < 0.01)
        #expect(kept.confidence == made.confidence)
        #expect(made.trimmed(to: 0.3) == nil)
    }

    /// SoundAnalysis's names a second (ADR 0310): each label's score from the window centered
    /// nearest the second, kept through the store's coding; names of another label list don't
    /// decode, a window without a label fails, and no window is no names. Fails if `score`
    /// reads the bytes label by label rather than second by second, as `SoundLabels.codes`
    /// writes them.
    @Test func theNamesAreKeptASecondEach() throws {
        var windows = Self.voiceWindows(8) { $0 >= 3 ? 0.9 : 0.1 }
        for index in windows.indices { windows[index].scores["piano"] = index >= 4 ? 0.6 : 0 }
        let names = try #require(try SoundNames.make(windows, durationSeconds: 7.5))
        #expect(names.seconds == 8)
        #expect(abs(names.score("rapping", at: 5.5) - 0.9) < 0.01)
        #expect(names.score("piano", at: 0.5) == 0)
        #expect(abs(names.score("piano", at: 7.9) - 0.6) < 0.01)
        let data = try JSONEncoder().encode(names)
        #expect(try JSONDecoder().decode(SoundNames.self, from: data) == names)
        var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["labels"] = Array(SoundLabels.listed.dropLast())
        let other = try JSONSerialization.data(withJSONObject: json)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(SoundNames.self, from: other)
        }
        windows[2].scores["piano"] = nil
        #expect(throws: SoundReadingError.soundAnalysis("a window without piano")) {
            try SoundNames.make(windows, durationSeconds: 7.5)
        }
        #expect(try SoundNames.make([], durationSeconds: 2) == nil)
    }

    /// SoundAnalysis, which every macOS the app runs on has, reads every label the map keeps
    /// over 5 s of a generated groove in a temporary folder. No real music is read; the run
    /// isn't timed.
    @Test func soundAnalysisReadsAGeneratedTrack() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("sound-layers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("groove.wav", isDirectory: false)
        var audio = SongAudio(seconds: 5)
        audio.groove(bars: 0..<2, bpm: 120, kick: 0.5, hat: 0.1)
        try audio.writeWAV(to: file)
        let sounds = try #require(LayerReaders.system.sounds)
        let windows = try await sounds(file)
        #expect(windows.allSatisfy { Set($0.scores.keys) == Set(SoundLabels.listed) })
        let layers = try SoundLayers(voiceWindows: windows, durationSeconds: 5)
        #expect(layers.voice?.strength.count == 5)
    }
}

/// Counts the asks of a stand-in reader, from any thread.
private final class Asked: @unchecked Sendable {
    private let lock = NSLock()
    private var asks = 0

    func ask() { lock.withLock { asks += 1 } }
    var count: Int { lock.withLock { asks } }
}
