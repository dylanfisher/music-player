import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The camera's cuts and the melody's color (ADR 0250), on generated audio.
@Suite(.largeStack) struct CutsAndMelodyTests {
    static let fps = DirectorTests.fps
    static let rateHz = 44_100.0

    /// The analysis's features at `fps` for `seconds` of `samples(time)`, mono at `rateHz`.
    static func analyzed(
        _ seconds: Double, rateHz: Double = rateHz, _ samples: (Double) -> Float
    ) -> [LiveFeatures] {
        let analyzer = LiveAnalyzer()
        let perFrame = Int(rateHz / fps)
        var chunk = [Float](repeating: 0, count: perFrame)
        var made: [LiveFeatures] = []
        for frame in 0..<Int(seconds * fps) {
            for index in 0..<perFrame {
                chunk[index] = samples(Double(frame * perFrame + index) / rateHz)
            }
            chunk.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: rateHz) }
            made.append(analyzer.features)
        }
        return made
    }

    static func sine(_ hz: Double) -> (Double) -> Float {
        { Float(0.3 * sin(2 * .pi * hz * $0)) }
    }

    /// A line of sines, each of `hz` for 0.3 s, then `last` held to 3 s.
    static func line(_ hz: [Double], last: Double) -> (Double) -> Float {
        { Float(0.3 * sin(2 * .pi * (Int($0 / 0.3) < hz.count ? hz[Int($0 / 0.3)] : last) * $0)) }
    }

    /// A line is the melody, clearly, and the melody's hue glides to its note's hue, the
    /// pitch class's in `PitchMap`; a line that ends on another note moves the hue there.
    @Test func aLinesNoteGivesItsHue() throws {
        // Ending on A4, then on E5: classes 9 and 4.
        let a = Self.analyzed(3, Self.line([523.25, 587.33, 698.46, 523.25, 587.33], last: 440))
        let e = Self.analyzed(3, Self.line([392, 349.23, 392, 493.88, 392], last: 659.255))
        var melody = Melody()
        for features in a {
            _ = melody.step(features, dt: Float(1 / Self.fps), inUse: false, perHour: 0)
        }
        #expect(melody.note == 9)
        #expect(melody.confidence > Melody.clear, "confidence \(melody.confidence)")
        #expect(abs(melody.hue - PitchMap.hue(ofClass: 9)) < 0.01, "hue \(melody.hue)")
        for features in e {
            _ = melody.step(features, dt: Float(1 / Self.fps), inUse: false, perHour: 0)
        }
        #expect(melody.note == 4)
        #expect(abs(melody.hue - PitchMap.hue(ofClass: 4)) < 0.01, "hue \(melody.hue)")
    }

    /// At 48 kHz a sine still gives its note; at 96 kHz, whose bins are too wide to tell the
    /// notes apart, the analysis gives none.
    @Test func aBinTooWideForTheNotesGivesNone() {
        let at48 = Self.analyzed(1, rateHz: 48_000, Self.sine(440)).last!.pitchClasses
        let strongest = (0..<12).max { at48[$0] < at48[$1] }
        #expect(strongest == 9, "\(at48)")
        let at96 = Self.analyzed(1, rateHz: 96_000, Self.sine(440)).last!.pitchClasses
        #expect(at96 == .zero, "\(at96)")
    }

    /// The director over `features`, with the melody palette asked for up to `perHour` times an
    /// hour, and the frames it was in play.
    static func melodyFrames(_ features: (Double) -> LiveFeatures, seconds: Double, perHour: Double)
        -> [Bool]
    {
        var base = TuningValues()
        base[.melodyColor] = perHour
        let run = AmbienceTests.direct(seconds, base: base, source: features)
        return run.looks.map { $0.palette == .melody }
    }

    static func entries(_ used: [Bool]) -> Int {
        zip(used, used.dropFirst()).filter { !$0 && $1 }.count
    }

    /// White noise has no note: the palette never comes in, however often it is allowed.
    @Test func noiseNeverPicksTheMelodyPalette() {
        var random = SeededRandom(seed: 9)
        let noise = Self.analyzed(120) { _ in 0.3 * (2 * random.next() - 1) }
        let used = Self.melodyFrames(
            { DirectorTests.ambient($0).with(melody: noise[Int($0 * Self.fps)].melody) },
            seconds: 120, perHour: Tune.melodyColor.range.upperBound)
        #expect(!used.contains(true))
        #expect(noise.allSatisfy { $0.melody.confidence < Melody.clear })
    }

    /// A clear melody all through, G4, as the analysis gives it.
    static let held = MelodyReading(key: 67, confidence: 0.9)

    /// A melody heard all through brings the palette in, and no more often than asked: at
    /// most once in each stretch the rate allows, and never at 0.
    @Test func theMelodyPaletteComesNoMoreOftenThanAsked() {
        let note = { (seconds: Double) in DirectorTests.ambient(seconds).with(melody: Self.held) }
        let seconds = 1800.0
        let used = Self.melodyFrames(note, seconds: seconds, perHour: 6)
        let entries = Self.entries(used)
        #expect(entries >= 1 && entries <= 3, "came in \(entries) times in 30 minutes at 6 an hour")
        #expect(Self.entries(Self.melodyFrames(note, seconds: 600, perHour: 0)) == 0)
    }

    /// A change of track starts the melody over and takes its palette out; and while the
    /// panel fixes the palette, the melody takes no turn, so it comes in once the palette is
    /// the director's again.
    @Test func aNewTrackStartsTheMelodyOverAndAFixedPaletteTakesNoTurn() {
        var base = TuningValues()
        base[.melodyColor] = 1
        var director = Director(seed: 3)
        var shaping = AudioShaping()
        var time = 0.0
        func run(_ seconds: Double, until done: (Director) -> Bool = { _ in false }) {
            for _ in 0..<Int(seconds * Self.fps) {
                let features = shaping.features(
                    live: DirectorTests.ambient(time).with(melody: Self.held), mode: .live,
                    smoothingSeconds: 0.3, dt: 1 / Self.fps)
                time += 1 / Self.fps
                _ = director.step(
                    features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
                if done(director) { return }
            }
        }
        base[.palette] = Double(Palette.allCases.firstIndex(of: .mono)!)
        run(30)
        #expect(director.looks.look.palette != .melody)
        base[.palette] = 0
        run(30) { $0.looks.look.palette == .melody }
        #expect(director.looks.look.palette == .melody)
        run(Double(Director.melodyFade) + 1)
        director.startTrack(nil, seed: 4)
        #expect(director.melody.confidence == 0)
        #expect(director.looks.look.palette != .melody)
    }

    /// One frame of hard music's camera: the clock's count of beats, whether a beat began, a
    /// look held, a section of the map started, a sequence started, and the camera cut.
    struct CutFrame {
        var time: Double
        var beats: Int
        var beatBegan: Bool
        var holding: Bool
        var sectionStart: Bool
        var started: Bool
        var cut: Bool
        var phraseBeats: Int
        /// The running sequence's beats behind the clock's bar, 0 when it is on the bar.
        var offBar: Int?
    }

    /// The camera over `seconds` of hard music, the director seeded `seed`, with `map`.
    static func cutFrames(seconds: Double, seed: UInt32, map: SongMap? = nil) -> [CutFrame] {
        var director = Director(seed: seed)
        if let map { director.useMap(map) }
        let base = TuningValues()
        var shaping = AudioShaping()
        var frames: [CutFrame] = []
        var beats = director.clock.beats
        var sections = 0
        for index in 0..<Int(seconds * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: DirectorTests.hard(time), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / Self.fps)
            let running = director.cuts.activeSequence != nil
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base,
                position: map == nil ? nil : time)
            let now = director.clock.beats
            let section = map?.sections.lastIndex { $0.startSeconds <= time } ?? 0
            let sequence = director.cuts.activeSequence
            frames.append(
                CutFrame(
                    time: time, beats: now, beatBegan: now != beats,
                    holding: director.holdsLook, sectionStart: section != sections,
                    started: !running && sequence != nil, cut: direction.camera.cut,
                    phraseBeats: director.phraseBeats,
                    offBar: sequence.map { ((now - $0.beatIndex) % 4 + 4) % 4 }))
            (beats, sections) = (now, section)
        }
        return frames
    }

    /// The beat a cut or a start at `index` falls on: the frame's own beat heard, or the beat
    /// the clock expects in the frame after (ADR 0316: a jump fires in the frame that contains
    /// its beat, a frame early at worst), with whether it was early; nil off a beat.
    static func beat(_ frames: [CutFrame], _ index: Int) -> (beats: Int, early: Bool)? {
        if frames[index].beatBegan { return (frames[index].beats, false) }
        guard index + 1 < frames.count, frames[index + 1].beatBegan else { return nil }
        return (frames[index + 1].beats, true)
    }

    /// Whether a frame before `index`, back to the bar line before its own, holds `test`.
    static func sinceLastBar(_ frames: [CutFrame], _ index: Int, _ test: (CutFrame) -> Bool)
        -> Bool
    {
        let lastBar = frames[index].beats - 4
        return frames[..<index].reversed().prefix { $0.beats >= lastBar }.contains(where: test)
    }

    /// Hard music runs beat-locked rhythmic jump sequences; calm music never does instant jumps,
    /// and with cuts off nothing moves. A cut lands only on a beat, heard or a frame before it
    /// as the clock expects it, and a sequence starts on a phrase's downbeat, or, drawn while a
    /// look held, on the first bar line after the hold.
    @Test func cutsLandOnlyOnBeatsAndNeverWhenCalm() {
        let hard = Self.cutFrames(seconds: 300, seed: 1)
        let cuts = hard.indices.filter { hard[$0].cut }
        #expect(cuts.count >= 4, "\(cuts.count) cuts")
        for index in cuts {
            #expect(Self.beat(hard, index) != nil, "a cut off the beat at \(hard[index].time) s")
        }
        var afterHold = 0
        for (index, frame) in hard.enumerated() where frame.started {
            let beats = Self.beat(hard, index)?.beats ?? -1
            let onPhrase = beats % frame.phraseBeats == 0 && !frame.holding
            let held = beats % 4 == 0 && Self.sinceLastBar(hard, index, \.holding)
            if held && !onPhrase { afterHold += 1 }
            #expect(
                Self.beat(hard, index) != nil && (onPhrase || held),
                "a sequence started at beat \(frame.beats), \(frame.time) s")
        }
        #expect(afterHold > 0, "no sequence waited out a hold")
        let calm = DirectorTests.run(seconds: 300, source: DirectorTests.ambient)
        #expect(!calm.contains { $0.direction.camera.cut })
        var off = TuningValues()
        off[.cameraCuts] = 0
        let none = DirectorTests.run(seconds: 300, base: off, source: DirectorTests.hard)
        #expect(!none.contains { $0.direction.camera.cut || $0.direction.camera.distance != 1 })
    }

    /// With a map whose sections start 2 beats into a bar, a sequence their downbeats draw
    /// starts on the clock's bar line, not a bar counted from the section's start, and every
    /// cut of it keeps to the bar.
    @Test func aSectionOffTheBarStartsItsSequenceOnTheBar() {
        let beat = SongPlanTests.beat
        let parts = stride(from: 30 * beat, to: 200, by: 64 * beat).enumerated().map {
            SongPlanTests.Part(
                start: $0.element, kind: $0.offset % 2 == 0 ? .main : .build, intensity: 0.9)
        }
        let map = SongPlanTests.map(
            duration: 200, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9)] + parts)
        var fromSections = 0
        for seed in UInt32(1)...2 {
            let frames = Self.cutFrames(seconds: 200, seed: seed, map: map)
            for (index, frame) in frames.enumerated() where frame.started {
                let beat = Self.beat(frames, index)
                #expect(
                    beat.map { $0.beats % 4 == 0 } == true,
                    "seed \(seed): a sequence started at beat \(frame.beats), \(frame.time) s")
                let window = frames[..<index].reversed().prefix {
                    $0.beats >= frame.beats - 16
                }
                if window.contains(where: \.sectionStart) { fromSections += 1 }
            }
            for (index, frame) in frames.enumerated() where frame.cut {
                // A cut a frame early counts its beat before the clock does.
                let early = Self.beat(frames, index)?.early == true
                #expect(
                    frame.offBar.map { ($0 + (early ? 1 : 0)) % 4 } == 0,
                    "seed \(seed): a cut \(frame.offBar ?? -1) beats off the bar at \(frame.time) s"
                )
            }
        }
        #expect(fromSections > 0, "no section's downbeat drew a sequence")
    }

    /// A seek ends a running sequence, whose beats would otherwise land off the bar, and the
    /// camera eases back from it.
    @Test func aSeekEndsASequence() throws {
        var director = Director()
        var shaping = AudioShaping()
        let base = TuningValues()
        func step(_ index: Int, seeks: Int) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: DirectorTests.hard(time), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base,
                seeks: seeks)
        }
        var index = 0
        while index < Int(300 * Self.fps), director.cuts.activeSequence == nil {
            step(index, seeks: 0)
            index += 1
        }
        try #require(director.cuts.activeSequence != nil, "no sequence in 300 s")
        step(index, seeks: 1)
        #expect(director.cuts.activeSequence == nil)
    }
}

extension LiveFeatures {
    /// These features with `melody`.
    func with(melody: MelodyReading) -> LiveFeatures {
        var made = self
        made.melody = melody
        return made
    }
}
