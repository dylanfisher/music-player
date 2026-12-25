import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The flock's own time (ADRs 0547 and 0548) as strips, opt-in: `VISUALIZER_LOCALTIME=<folder>
/// ./scripts/test --filter '^VisualizerTests\.LocalTimeStrips/'`, 2M particles, the director on,
/// its own camera. `_MAP=<a song map's plist>` plays a stand-in for that track's sound made from
/// its map, else generated hard music. `_AT=<start>:<seconds>;...` names passages, `_EVERY` the
/// seconds between stills and `_FPS` the rate. `_CATCH=<seconds>` holds a drawn region for that
/// long a second into each passage, with its streaks (ADR 0589). `_LEVERS` sets both levers, or
/// those `_TUNES` names, as `loudLead,dropRunUp` (ADR 0556). Each still says how fast the
/// flock goes, as the median and the 95th percentile of its particles' speeds, in body radii a
/// second. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_LOCALTIME"] != nil),
    .serialized, .largeStack)
struct LocalTimeStrips {
    static let environment = ProcessInfo.processInfo.environment
    static func value(_ name: String) -> String? { environment["VISUALIZER_LOCALTIME_\(name)"] }
    static let fps = value("FPS").flatMap(Double.init) ?? 60
    static let every = value("EVERY").flatMap(Double.init) ?? 0.1
    static let levers = (value("LEVERS") ?? "1").split(separator: ",").compactMap { Double($0) }
    static let tunes = (value("TUNES") ?? "catchRelease,quietRest").split(separator: ",").map {
        Tune(rawValue: String($0))!
    }
    static let passages = (value("AT") ?? "9:3").split(separator: ";").compactMap {
        let parts = $0.split(separator: ":").compactMap { Double($0) }
        return parts.count == 2 ? (at: parts[0], seconds: parts[1]) : nil
    }
    static let (width, height) = (1280, 720)

    /// A stand-in for the sound of `map`'s track at `seconds`: its level and low band, with a kick
    /// on each beat and a snare on every other where it has a grid and lows, or, where its drums
    /// stand alone, a tom or an unnamed hit on each half beat.
    static func music(_ map: SongMap, _ seconds: Double) -> LiveFeatures {
        let frame = map.frame(at: seconds)
        var bands = SIMD16<Float>(repeating: 0.8 * frame.level)
        for band in Orbs.lowBands { bands[band] = frame.low }
        var features = LiveFeatures(
            bands: bands, level: frame.level, onsets: .zero, isTapped: true)
        let kit = map.layers?.drums?.strength(at: seconds) ?? 0
        if kit - (map.layers?.bass?.strength(at: seconds) ?? 0) > 0.1 {
            let half = (map.beat.beatSeconds ?? 0.5) / 2
            let since = Float(seconds.truncatingRemainder(dividingBy: half))
            features.onsets = SIMD3(0, exp(-since / 0.08), 0.6 * exp(-since / 0.05))
            if since < Float(1 / fps), (map.deep?.tomClap?.value(at: seconds) ?? 0) > 0 {
                features.drums.tom = 0.8
                features.drums.tomStep = Int(seconds / half) % 3 == 0 ? 3 : -2
            }
            return features
        }
        guard frame.low > 0.35, let grid = map.beat.grid(at: seconds) else { return features }
        let at = (seconds - grid.seconds(ofBeat: 0)) / grid.beatSeconds
        let since = Float((at - at.rounded(.down)) * grid.beatSeconds)
        let isSnare = Int(at.rounded(.down)) % 2 != 0
        features.onsets = SIMD3(exp(-since / 0.12), isSnare ? exp(-since / 0.12) : 0, 0)
        if since < Float(1 / fps) {
            features.drums = DrumReading(
                kick: 0.8, snare: isSnare ? 0.7 : 0, hat: 0, kickConfidence: 0.4,
                snareConfidence: isSnare ? 0.45 : 0, hatConfidence: 0)
        }
        return features
    }

    @Test(.enabled(if: value("COST") == nil), arguments: levers)
    func drawThePassages(_ lever: Double) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_LOCALTIME"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let map = try Self.value("MAP").map {
            try PropertyListDecoder().decode(
                SongMap.self, from: Data(contentsOf: URL(fileURLWithPath: $0)))
        }
        let name = Self.value("MAP").map {
            URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent
        }
        var tuning = TuningValues()
        for tune in Self.tunes { tuning[tune] = lever }
        if let body = Self.value("BODY") {
            tuning[.formation] = Double(
                try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        }
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Strip", artist: "Test", genre: "Techno"),
            seed: Self.value("SEED").flatMap(UInt32.init) ?? 7, map: map, width: Self.width,
            height: Self.height, tuning: tuning)
        let made = render.renderer
        made.halfSteer.tick = Float(1 / Self.fps)
        let hold = Self.value("CATCH").flatMap(Double.init)
        let last = Int(Self.passages.map { ($0.at + $0.seconds) * Self.fps }.max() ?? 0)
        let step = max(Int((Self.every * Self.fps).rounded()), 1)
        func passage(_ frame: Int) -> Int? {
            Self.passages.firstIndex {
                let since = frame - Int($0.at * Self.fps)
                return since >= 0 && Double(since) <= $0.seconds * Self.fps && since % step == 0
            }
        }
        var sheets: [Int: [(CGImage, String)]] = [:]
        var frame = 0
        if let hold {
            var caught = CatchRelease.Frame()
            (caught.way, caught.edge) = (simd_normalize(SIMD3(0.8, 0.4, 0.3)), 0.05)
            (caught.least, caught.movers, caught.seed) = (0.05, 0.18, 9)
            var trails = SpeedTrails.Frame()
            (trails.share, trails.brake, trails.release) = (0.14, 1, 0.7)
            let isCaught = Self.tunes.contains(.catchRelease) ? Float(lever) : 1
            let trailed = Self.tunes.contains(.speedTrails) ? Float(lever) : 1
            made.directing = { direction in
                let seconds = Double(frame) / Self.fps
                for passage in Self.passages {
                    let since = Float(seconds - passage.at - 1)
                    let into = TrackCharacter.smooth(since, 0...0.12)
                    if since >= 0, since < Float(hold) + 2.5 {
                        direction.speedTrails = trails
                        direction.speedTrails.amount = trailed
                    }
                    let left = 1 - TrackCharacter.smooth(since - Float(hold), 0...0.12)
                    if since >= 0, into * left > 0 {
                        direction.catching = caught
                        direction.catching.amount = into * left * isCaught
                        direction.catching.drifted = CatchRelease.drift * since
                    }
                }
            }
        }
        _ = try render.run(
            features: (0...last).map { index in
                let seconds = Double(index) / Self.fps
                return map.map { Self.music($0, seconds) } ?? DirectorTests.hard(seconds)
            },
            framesPerSecond: Self.fps, last: last, draws: { passage($0) != nil },
            holds: { passage($0) != nil },
            onHeld: { held, seconds in
                let speeds = try Self.speeds(made)
                let image = try StillImage.image(
                    try render.pixels(), width: Self.width, height: Self.height)
                let direction = made.direction
                sheets[try #require(passage(held)), default: []].append(
                    (
                        image,
                        String(
                            format:
                                "%.2f s i %.2f rest %.2f catch %.2f act %.2f speed %.2f/%.2f light %.2f",
                            seconds, map?.frame(at: seconds).intensity ?? 0,
                            direction?.resting.amount ?? 0, direction?.catching.amount ?? 0,
                            direction?.dropAct.amount ?? 0, speeds.middle, speeds.fast,
                            made.direction?.light ?? 0)
                    ))
            }, onStep: { stepped, _ in frame = stepped + 1 })
        for (index, stills) in sheets {
            try DetonationStrips.write(
                stills,
                to: out.appendingPathComponent(
                    "\(name ?? "hard")-\(Self.passages[index].at)-\(lever)-\(Int(Self.fps)).png"))
        }
    }

    /// How fast the particles went in the last step, by where they were before it.
    static func speeds(_ made: FlockRenderer) throws -> (middle: Double, fast: Double) {
        let step = try #require(made.lastStep)
        let (now, before) = (try made.readPositions(), try made.readPreviousPositions())
        let speeds = stride(from: 0, to: now.count, by: 101).map {
            Double(simd_distance(now[$0], before[$0]) / step.motion.x / step.reach.x)
        }.sorted()
        return (speeds[speeds.count / 2], speeds[speeds.count * 95 / 100])
    }

    /// What the passes cost at 2M: the GPU's time for a step with a region caught and the flock at
    /// rest, and with neither, a second of each in turn, of one flock.
    @Test(.enabled(if: value("COST") != nil)) func theCost() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.halfSteer.tick = Float(1 / Self.fps)
        for held in [
            Tune.macroEvents, .directorComet, .cannon, .chainDetonation, .bassNotes, .catchRelease,
            .quietRest, .dropActs, .loudLead, .dropRunUp, .momentum,
        ] { made.tuning[held] = 0 }
        var (caught, rest) = (CatchRelease.Frame(), QuietRest.Frame())
        (caught.amount, caught.movers, caught.least) = (1, 0.2, 0.05)
        (rest.amount, rest.movers, rest.least) = (0.7, 0.1, 0.1)
        // `_COST=act` times the pass a drop's act and a loud part's hits run in instead.
        let act = Self.value("COST") == "act"
        var push = DropActs.Frame()
        (push.amount, push.before, push.act, push.seed) = (0.6, 0.6, .push, 9)
        var times: [Bool: [Double]] = [:]
        let second = Int(Self.fps)
        for index in 0..<(24 * second) {
            let isOn = index / second % 2 == 1
            made.directing = { [caught, rest, push] in
                guard !act else {
                    $0.dropAct = isOn ? push : DropActs.Frame()
                    return
                }
                $0.catching = isOn ? caught : CatchRelease.Frame()
                $0.resting = isOn ? rest : QuietRest.Frame()
            }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(index) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard index >= 4 * second else { continue }
            let runs = made.passesAfterSteer(try #require(made.lastStep)).contains(
                act ? .dropAct : .localTime)
            times[runs, default: []].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (runs, all) in times {
            let sorted = all.sorted()
            print(
                "\(act ? "act" : "local time") cost at \(second) Hz, runs \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1]) at step \(all.firstIndex(of: sorted[all.count - 1])!), next "
                    + "\(sorted.suffix(5).dropLast())")
        }
        #expect(times.count == 2)
    }
}
