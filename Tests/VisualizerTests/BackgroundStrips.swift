import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// What roams outside the body answering the music (ADR 0601, ADR 0602), opt-in:
/// `VISUALIZER_BACKGROUND=<folder> ./scripts/test --filter
/// '^VisualizerTests\.BackgroundStrips/'`. `_MAP`, a song map's plist, played by a stand-in for
/// its track, or `_TRACK`, a corpus track of the render lane `VISUALIZER_CORPUS_LANE`.
/// `_AT=<start>:<seconds>:<between>` picks the frames, `_SEED` the play's seed, `_LEVER` the
/// lever and `_LEVERS` its values, a sheet each, and `_NAME` the file. The run starts `_LEAD`
/// seconds before, 40 by default. Prints the lead, the drain and the answers at each frame, and
/// the GPU time of the drawn ones. `_VERB`, `strobe` or `cut`, starts that verb of a drop by hand
/// on the first of them, and `_BODY` holds a formation. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_BACKGROUND"] != nil),
    .serialized, .largeStack)
struct BackgroundStrips {
    static func value(_ name: String) -> String? {
        ProcessInfo.processInfo.environment["VISUALIZER_BACKGROUND_\(name)"]
    }
    static let fps = 60.0
    static let (width, height) = (1920, 1080)

    /// A stand-in for the sound of `map`'s track at `seconds`: its lows and level, a kick on each
    /// beat, a snare on every other where the map hears some, and its hats' rate.
    static func music(_ map: SongMap, _ seconds: Double) -> LiveFeatures {
        let frame = map.frame(at: seconds)
        var live = LiveFeatures(
            bands: SIMD16(repeating: 0.65 * frame.level), level: frame.level, onsets: .zero,
            isTapped: true)
        let hats = map.deep?.hats?.value(at: seconds) ?? 0
        live.accents.hiHatRate = hats * AccentFeatures.fullHatRate
        for band in Orbs.lowBands { live.bands[band] = frame.low }
        guard frame.low > 0.35, let grid = map.beat.grid(at: seconds) else { return live }
        let at = (seconds - grid.seconds(ofBeat: 0)) / grid.beatSeconds
        let since = Float((at - at.rounded(.down)) * grid.beatSeconds)
        let isSnare =
            Int(at.rounded(.down)) % 2 != 0 && (map.deep?.snare?.value(at: seconds) ?? 0) > 0.1
        live.onsets = SIMD3(exp(-since / 0.12), isSnare ? exp(-since / 0.12) : 0, 0)
        if since < Float(1 / fps) {
            live.drums = DrumReading(
                kick: 0.25, snare: isSnare ? 0.6 : 0, hat: 0, kickConfidence: 0.4,
                snareConfidence: isSnare ? 0.45 : 0, hatConfidence: 0)
        }
        let half = Float(grid.beatSeconds / 2)
        if hats > 0.1, since >= half, since < half + Float(1 / fps) {
            (live.drums.hat, live.drums.hatConfidence) = (1, 0.5)
        }
        return live
    }

    @Test func drawTheBackground() async throws {
        try await FlockPipelines.accentsBuilt()
        let out = URL(
            fileURLWithPath: try #require(
                ProcessInfo.processInfo.environment["VISUALIZER_BACKGROUND"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let at = (Self.value("AT") ?? "112:1.92:0.12").split(separator: ":").compactMap {
            Double($0)
        }
        let start = max(at[0] - (Self.value("LEAD").flatMap(Double.init) ?? 40), 0)
        let frames = Int((at[0] + at[1] - start) * Self.fps)
        var (map, track, features): (SongMap, VisualizedTrack, [LiveFeatures])
        if let id = Self.value("TRACK") {
            let loaded = try CorpusRenderTests.load(
                try CorpusManifest.load().tracks([id])[0], hash: try FeatureCache.sourceHash())
            (map, track) = (loaded.cache.map, loaded.identity)
            features = Array(
                CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
                    .dropFirst(Int(start * Self.fps)).prefix(frames))
        } else {
            let read = try PropertyListDecoder().decode(
                SongMap.self,
                from: Data(contentsOf: URL(fileURLWithPath: try #require(Self.value("MAP")))))
            map = read
            track = VisualizedTrack(title: "Strip", artist: "Test", genre: "Techno")
            features = (0..<frames).map { Self.music(read, start + Double($0) / Self.fps) }
        }
        let tune = try #require(Tune(rawValue: Self.value("LEVER") ?? "loneKick"))
        let step = max(Int((at[2] * Self.fps).rounded()), 1)
        let first = Int((at[0] - start) * Self.fps)
        for lever in (Self.value("LEVERS") ?? "0,1.5").split(separator: ",").compactMap({
            Double($0)
        }) {
            var tuning = TuningValues()
            tuning[tune] = lever
            if let body = Self.value("BODY") {
                tuning[.formation] = Double(
                    try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
            }
            let render = try CorpusRender(
                particles: 2_000_000, track: track,
                seed: Self.value("SEED").flatMap(UInt32.init) ?? 7, map: map, width: Self.width,
                height: Self.height, tuning: tuning)
            let made = render.renderer
            made.halfSteer.tick = Float(1 / Self.fps)
            var (stills, times): ([(CGImage, String)], [Double]) = ([], [])
            var drained: Float = 0
            _ = try render.run(
                features: features, framesPerSecond: Self.fps,
                position: { start + Double($0) / Self.fps }, draws: { $0 >= first - 60 },
                holds: { $0 >= first && ($0 - first) % step == 0 },
                onGrid: { times.append($0.gpuMilliseconds) },
                onHeld: { frame, _ in
                    let answers = made.direction?.largerWorld.answers ?? .init()
                    let text = String(
                        format: "%.2fs lead %.2f fl %.1f bu %.0f tr %.2f li %.2f dr %.2f",
                        start + Double(frame) / Self.fps, made.director.heardKick.brutal.lead,
                        answers.flash, answers.burst,
                        answers.trail * answers.trailLight, made.direction?.light ?? 0, drained)
                    drained = 0
                    let part = made.direction?.largerWorld.part ?? .init()
                    print(
                        String(
                            format:
                                "background part %@ %.2f turn %.2f front %.2f tint %.2f gather %.2f",
                            made.director.largerWorld.follows.part.map { "\($0)" } ?? "none",
                            made.director.largerWorld.follows.weight, part.turn, part.front,
                            part.tint, part.gather))
                    print("background \(lever) \(text) \(try LargerWorldStrips.figures(made))")
                    stills.append(
                        (
                            try StillImage.image(
                                try render.pixels(), width: Self.width, height: Self.height), text
                        ))
                },
                onStep: { frame, _ in
                    var random = SeededRandom(seed: 5 + made.director.trackSeed)
                    switch frame == first ? Self.value("VERB") : nil {
                    case "strobe": made.director.dropMoves.verbs.flash(random)
                    case "cut":
                        // A drop makes none while the body divides slowly, as the strip's may.
                        made.director.cellSplit = CellSplit()
                        made.director.cellSplit.cut(random: &random, size: 1)
                    default: break
                    }
                    guard let direction = made.direction else { return }
                    drained = max(drained, direction.lightDrain, direction.strobeDrain.w)
                    guard direction.kickWave > 0, start + Double(frame) / Self.fps > at[0] - 8
                    else { return }
                    print(
                        String(
                            format:
                                "background kick %.2fs kick %.2f hard %.2f calm %.2f drain %.2f",
                            start + Double(frame) / Self.fps, direction.kick,
                            made.director.shown.hardness, made.director.shown.calm,
                            direction.lightDrain))
                })
            times.sort()
            print(
                String(
                    format: "background %.1f GPU ms a drawn frame: median %.2f p95 %.2f", lever,
                    times[times.count / 2], times[times.count * 95 / 100]))
            let name = "\(Self.value("NAME") ?? "background")-\(tune.rawValue)-\(lever)"
            try Self.write(stills, to: out.appendingPathComponent("\(name).png"))
        }
    }

    /// The stills four across, in rows.
    static func write(_ stills: [(CGImage, String)], to url: URL) throws {
        let (across, wide) = (4, 960)
        let high = wide * height / width + 18
        let rows = (stills.count + across - 1) / across
        let context = try StillImage.context(width: wide * across, height: high * rows)
        for (index, still) in stills.enumerated() {
            let (x, y) = (index % across * wide, (rows - 1 - index / across) * high)
            context.draw(still.0, in: CGRect(x: x, y: y, width: wide, height: high - 18))
            StillImage.label(still.1, in: context, x: CGFloat(x + 4), y: CGFloat(y + high - 14))
        }
        try StillImage.writePNG(try #require(context.makeImage()), to: url)
    }
}
