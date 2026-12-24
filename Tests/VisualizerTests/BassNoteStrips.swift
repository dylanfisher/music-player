import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The bass's notes (ADR 0542) as stills, opt-in: `VISUALIZER_BASS=<folder> ./scripts/test
/// --filter '^VisualizerTests\.BassNoteStrips/'`. Generated dub, a kick and a snare under a slow
/// bass line, with the director on and a formation held, 2M particles: three notes, low, high and
/// long, 80 ms a frame, seen from a medium and a close camera, `<body>-<camera>-<lever>.png`.
/// `VISUALIZER_BASS_BODIES` holds other formations, `_LEVERS` sets Bass Notes, `_EVERY` spaces
/// the frames. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_BASS"] != nil), .serialized,
    .largeStack)
struct BassNoteStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (1280, 720)
    static let bodies = (environment["VISUALIZER_BASS_BODIES"] ?? "sphere,ribbons")
        .split(separator: ",").map(String.init)
    static let levers = (environment["VISUALIZER_BASS_LEVERS"] ?? "0,1").split(separator: ",")
        .compactMap { Double($0) }
    static let every = environment["VISUALIZER_BASS_EVERY"].flatMap(Int.init) ?? 5

    @Test(arguments: bodies, levers) func drawTheLine(_ body: String, lever: Double) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_BASS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        for held in [
            Tune.macroEvents, .fieldTakeovers, .cannon, .ikebana, .directorComet, .chainDetonation,
            .cellSplit, .hardForms,
        ] { tuning[held] = 0 }
        tuning[.bassNotes] = lever
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Dub", artist: "Test", genre: "Dub"), seed: 7, map: nil,
            width: Self.width, height: Self.height, tuning: tuning)
        let made = render.renderer
        let begins = Int(DubMusic.bar * 4 * Self.fps)
        let last = begins + Int(DubMusic.bar * Self.fps)
        let medium = ChainStrips.pose(at: 2.3, from: .zero)
        made.pinnedPose = medium
        var sheets: [String: [(CGImage, String)]] = [:]
        func isHeld(_ frame: Int) -> Bool { frame >= begins && (frame - begins) % Self.every == 0 }
        func keep(_ camera: String, _ frame: Int) throws {
            let image = try StillImage.image(
                try render.pixels(), width: Self.width, height: Self.height)
            let seconds = Double(frame) / Self.fps
            let lumps = made.direction?.bassNotes.lumps.filter { $0.push > 0 }.map {
                String(format: "%.1f,%.1f p%.2f", $0.place.x, $0.place.y, $0.push)
            }.joined(separator: " ")
            let kick = made.direction.map { $0.kickWave > 0 ? "KICK" : "" } ?? ""
            let label = String(
                format: "%@ %.2f beat %.0f Hz %@ %@", body,
                (seconds / DubMusic.beat).truncatingRemainder(dividingBy: 4),
                DubMusic.note(seconds)?.hz ?? 0, lumps ?? "", kick)
            try StillImage.writePNG(
                image,
                to: out.appendingPathComponent("\(body)-\(camera)-\(lever)-\(frame - begins).png"))
            sheets[camera, default: []].append((image, label))
        }
        _ = try render.run(
            features: (0...last).map { DubMusic.features(Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: last, draws: isHeld, holds: isHeld,
            onHeld: { frame, _ in
                try keep("medium", frame)
                made.pinnedPose = ChainStrips.pose(at: 1.6, from: .zero)
                let commands = try #require(made.makeCommandBuffer())
                made.encodeFrame(
                    into: render.target, features: .untapped, dt: 0, headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                try keep("close", frame)
                made.pinnedPose = medium
            })
        for (camera, stills) in sheets {
            try DetonationStrips.write(
                stills, to: out.appendingPathComponent("\(body)-\(camera)-\(lever).png"))
        }
    }

    /// What the notes cost at 2M: the GPU's time for a step while two lumps push, and while none
    /// does, a second of each in turn, of one flock.
    @Test func theCostOfTheNotes() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        for held in [Tune.macroEvents, .directorComet, .cannon, .chainDetonation, .bassNotes] {
            made.tuning[held] = 0
        }
        var frame = BassNotes.Frame()
        for (index, y) in [Float(-0.4), 0.4].enumerated() {
            (frame.lumps[index].place, frame.lumps[index].radius) = (SIMD3(0.3, y, 0.2), 0.45)
            (frame.lumps[index].push, frame.lumps[index].before) = (0.8, 0.8)
        }
        var times: [Bool: [Double]] = [:]
        for index in 0..<1400 {
            let isOn = index / 60 % 2 == 1
            made.directing = { [frame] in $0.bassNotes = isOn ? frame : BassNotes.Frame() }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(index) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard index >= 200 else { continue }
            let runs = made.passesAfterSteer(try #require(made.lastStep)).contains(.bass)
            times[runs, default: []].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (runs, all) in times {
            let sorted = all.sorted()
            print(
                "bass cost, notes \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1])")
        }
        #expect(times.count == 2)
    }
}

/// Generated dub: a kick on the third beat, a snare on the second and fourth, and one bar of bass,
/// a low note, two high ones and a long one.
enum DubMusic {
    static let beat = 60.0 / 75
    static let bar = 4 * beat
    /// Each note's start and length, in beats of the bar, and its pitch.
    static let line: [(start: Double, beats: Double, hz: Float)] = [
        (0, 0.7, 49), (0.9, 0.35, 98), (1.4, 0.35, 87), (2.1, 1.7, 65),
    ]

    static func note(_ seconds: Double) -> (hz: Float, since: Double)? {
        let at = (seconds / beat).truncatingRemainder(dividingBy: 4)
        return line.first { at >= $0.start && at < $0.start + $0.beats }.map {
            ($0.hz, (at - $0.start) * beat)
        }
    }

    static func features(_ seconds: Double) -> LiveFeatures {
        let at = (seconds / beat).truncatingRemainder(dividingBy: 4)
        func since(_ beats: [Double]) -> Double {
            beats.map { (at - $0 + 4).truncatingRemainder(dividingBy: 4) }.min()! * beat
        }
        let (kick, snare) = (since([2]), since([1, 3]))
        func pulse(_ since: Double) -> Float { Float(exp(-since / 0.12)) }
        let sounding = note(seconds)
        let bass: Float = sounding.map { $0.since < 0.02 ? 0.5 : 0.85 } ?? 0.45
        var bands = SIMD16<Float>(repeating: 0.7 + 0.05 * pulse(snare))
        for band in Orbs.lowBands { bands[band] = max(bass, 0.45 + 0.45 * pulse(kick)) }
        var features = LiveFeatures(
            bands: bands, level: 0.9 + 0.05 * pulse(min(kick, snare)),
            onsets: SIMD3(
                pulse(kick), pulse(snare), pulse(at.truncatingRemainder(dividingBy: 0.25) * beat)),
            isTapped: true)
        let (kicked, snared) = (kick < 1 / 60, snare < 1 / 60)
        features.drums = DrumReading(
            kick: kicked ? 0.8 : 0, snare: snared ? 0.7 : 0, hat: 0,
            kickConfidence: kicked ? 0.4 : 0, snareConfidence: snared ? 0.45 : 0, hatConfidence: 0)
        // The pitch takes most of the analysis's window to be read.
        features.sweep.bassHz = sounding.map { $0.since >= 0.04 ? $0.hz : 0 } ?? 0
        return features
    }
}
