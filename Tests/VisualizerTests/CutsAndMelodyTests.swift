import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Visualizer

/// The camera's cuts and the melody's color (ADR 0250), on generated audio.
@Suite struct CutsAndMelodyTests {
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

    /// A sine's pitch class is the strongest, clearly, and the melody's hue glides to that
    /// note's hue, in either order; a step to another note moves the hue there.
    @Test(arguments: Melody.Order.allCases)
    func aSinesPitchClassGivesItsHue(_ order: Melody.Order) throws {
        // A4 then E5: classes 9 and 4.
        let a = Self.analyzed(3, Self.sine(440))
        let e = Self.analyzed(3, Self.sine(659.255))
        var melody = Melody()
        for features in a {
            _ = melody.step(
                features, dt: Float(1 / Self.fps), order: order, inUse: false, perHour: 0)
        }
        #expect(melody.note == 9)
        #expect(melody.confidence > Melody.clear, "confidence \(melody.confidence)")
        #expect(abs(melody.hue - Melody.hue(of: 9, order: order)) < 0.01, "hue \(melody.hue)")
        for features in e {
            _ = melody.step(
                features, dt: Float(1 / Self.fps), order: order, inUse: false, perHour: 0)
        }
        #expect(melody.note == 4)
        #expect(abs(melody.hue - Melody.hue(of: 4, order: order)) < 0.01, "hue \(melody.hue)")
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
            {
                DirectorTests.ambient($0).with(pitchClasses: noise[Int($0 * Self.fps)].pitchClasses)
            },
            seconds: 120, perHour: Tune.melodyColor.range.upperBound)
        #expect(!used.contains(true))
        #expect(noise.allSatisfy { Melody.standing($0.pitchClasses).confidence < Melody.clear })
    }

    /// A note held all through brings the palette in, and no more often than asked: at most
    /// once in each stretch the rate allows, and never at 0.
    @Test func theMelodyPaletteComesNoMoreOftenThanAsked() {
        var held = SIMD16<Float>.zero
        held[7] = 0.8
        for index in 0..<12 where index != 7 { held[index] = 0.2 / 11 }
        let note = { (seconds: Double) in DirectorTests.ambient(seconds).with(pitchClasses: held) }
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
        var held = SIMD16<Float>.zero
        held[7] = 0.8
        for index in 0..<12 where index != 7 { held[index] = 0.2 / 11 }
        var base = TuningValues()
        base[.melodyColor] = 1
        var director = Director(seed: 3)
        var shaping = AudioShaping()
        var time = 0.0
        func run(_ seconds: Double, until done: (Director) -> Bool = { _ in false }) {
            for _ in 0..<Int(seconds * Self.fps) {
                let features = shaping.features(
                    live: DirectorTests.ambient(time).with(pitchClasses: held), mode: .live,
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

    /// Hard music runs beat-locked rhythmic jump sequences; calm music never does instant jumps,
    /// and with cuts off nothing moves.
    @Test func cutsLandOnlyOnBeatsAndNeverWhenCalm() {
        let hard = DirectorTests.run(seconds: 300, source: DirectorTests.hard)
        let cuts = hard.filter(\.direction.camera.cut)
        #expect(cuts.count >= 4, "\(cuts.count) cuts")
        for cut in cuts {
            #expect(cut.beatBegan, "a cut off the beat at \(cut.time) s")
        }
        // A sequence starts on a phrase's downbeat: the first cut after a gap of 8 beats or
        // more, longer than any gap within a sequence, falls on one.
        for (before, cut) in zip(cuts, cuts.dropFirst()) where cut.beats - before.beats >= 8 {
            #expect(
                cut.beats % cut.phraseBeats == 0,
                "a sequence started off the phrase at beat \(cut.beats), \(cut.time) s")
        }
        let calm = DirectorTests.run(seconds: 300, source: DirectorTests.ambient)
        #expect(!calm.contains { $0.direction.camera.cut })
        var off = TuningValues()
        off[.cameraCuts] = 0
        let none = DirectorTests.run(seconds: 300, base: off, source: DirectorTests.hard)
        #expect(!none.contains { $0.direction.camera.cut || $0.direction.camera.distance != 1 })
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

    /// A cut moves the camera but changes no particle's drawn size: the line's streak and the
    /// sprite's radius stay, and each particle's light.
    @Test func aCutChangesNoParticlesDrawnSize() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        let target = try renderer.makeTarget(width: 64, height: 48)
        func uniforms() throws -> FlockUniforms {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / 60, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return try #require(renderer.lastStep)
        }
        let before = try uniforms()
        renderer.cut = CameraCuts.Frame(angle: 2, elevation: 0.7, distance: 0.7, cut: true)
        let after = try uniforms()
        #expect(before.viewProjection != after.viewProjection)
        #expect(before.look.y == after.look.y && before.draw.y == after.draw.y)
        #expect(abs(before.look.x / after.look.x - 1) < 1e-4)
    }
}

extension LiveFeatures {
    /// These features with `pitchClasses`.
    func with(pitchClasses: SIMD16<Float>) -> LiveFeatures {
        var made = self
        made.pitchClasses = pitchClasses
        return made
    }
}
