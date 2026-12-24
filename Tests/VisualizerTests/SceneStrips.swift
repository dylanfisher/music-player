import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Whole changes of look, and strands under a synth line, as strips (ADRs 0553 and 0554), opt-in:
/// `VISUALIZER_SCENES=<folder> VISUALIZER_SCENES_MAP=<a song map's plist> ./scripts/test --filter
/// '^VisualizerTests\.SceneStrips/'`, 2M particles, the director on, its own camera. A stand-in for
/// the track's sound is made from its map, with a line on its register's course that swells with
/// its intensity. `_AT=<start>:<seconds>;...` names passages, `_EVERY` the seconds between stills,
/// `_SEED` the play's seed, `_TUNE` levers as `name=value,...`, `_NAME` the sheets' name. With
/// `_STANDS` the camera stands. Each still says the change's reason and share, the camera's turn,
/// the light, and the swell. `_COST=1` times the steps instead (`theCost`). Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SCENES"] != nil),
    .serialized, .largeStack)
struct SceneStrips {
    static let environment = ProcessInfo.processInfo.environment
    static func value(_ name: String) -> String? { environment["VISUALIZER_SCENES_\(name)"] }
    static let fps = 60.0
    static let (width, height) = (1280, 720)

    static func music(_ map: SongMap, _ seconds: Double) -> LiveFeatures {
        var features = LocalTimeStrips.music(map, seconds)
        let frame = map.frame(at: seconds)
        // The mids and highs swell with the intensity, which the map's level leaves flat.
        for band in SynthSwell.firstMidBand..<16 {
            features.bands[band] = frame.level * (0.25 + 0.6 * frame.intensity)
        }
        guard let register = map.deep?.register?.value(at: seconds) else { return features }
        let keys = NoteCourses.keys
        features.melody = MelodyReading(
            key: keys.lowerBound + (keys.upperBound - keys.lowerBound) * register,
            confidence: 0.8)
        return features
    }

    @Test(.enabled(if: value("COST") == nil)) func drawThePassages() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SCENES"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let path = URL(fileURLWithPath: try #require(Self.value("MAP")))
        let map = try PropertyListDecoder().decode(SongMap.self, from: Data(contentsOf: path))
        let every = Self.value("EVERY").flatMap(Double.init) ?? 1
        let passages = (Self.value("AT") ?? "118:20").split(separator: ";").compactMap {
            let parts = $0.split(separator: ":").compactMap { Double($0) }
            return parts.count == 2 ? (at: parts[0], seconds: parts[1]) : nil
        }
        let tuning = try SnapshotMoment.tuned(TuningValues(), Self.value("TUNE") ?? "")
        let render = try CorpusRender(
            particles: Self.value("PARTICLES").flatMap(Int.init) ?? 2_000_000,
            track: VisualizedTrack(title: "Strip", artist: "Test", genre: "Techno"),
            seed: Self.value("SEED").flatMap(UInt32.init) ?? 1, map: map, width: Self.width,
            height: Self.height, tuning: tuning)
        let made = render.renderer
        made.halfSteer.tick = Float(1 / Self.fps)
        if Self.value("STANDS") != nil { made.pinnedPose = ChainStrips.pose(at: 2.3, from: .zero) }
        let step = max(Int((every * Self.fps).rounded()), 1)
        func passage(_ frame: Int) -> Int? {
            passages.firstIndex {
                let since = frame - Int($0.at * Self.fps)
                return since >= 0 && Double(since) <= $0.seconds * Self.fps && since % step == 0
            }
        }
        var sheets: [Int: [(CGImage, String)]] = [:]
        let last = Int(passages.map { ($0.at + $0.seconds) * Self.fps }.max() ?? 0)
        _ = try render.run(
            features: (0...last).map { Self.music(map, Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: last, draws: { passage($0) != nil },
            holds: { passage($0) != nil },
            onHeld: { held, seconds in
                let image = try StillImage.image(
                    try render.pixels(), width: Self.width, height: Self.height)
                let speeds = try LocalTimeStrips.speeds(made)
                let direction = try #require(made.direction)
                let looks = made.director.looks
                sheets[try #require(passage(held)), default: []].append(
                    (
                        image,
                        String(
                            format: "%.1f %@>%@ %.2f%@ cam %.1f light %.2f swell %.2f v %.2f",
                            seconds, looks.from.formation.rawValue, looks.look.formation.rawValue,
                            looks.eased, looks.mingles ? "m" : "", direction.camera.angle,
                            direction.light, made.director.synthSwell.order, speeds.middle)
                    ))
            })
        for line in made.director.log.lines { print("scene log \(line)") }
        let name = Self.value("NAME") ?? path.deletingPathExtension().lastPathComponent
        for (index, stills) in sheets {
            try DetonationStrips.write(
                stills,
                to: out.appendingPathComponent("\(name)-\(Int(passages[index].at)).png"))
        }
    }

    /// What the line and the assembling patches cost at 2M: the GPU's time for a step of the
    /// rings mingling into the columns with neither, with the patches' leans, and with both, each
    /// kind for a second in turn over one flock.
    @Test(.enabled(if: value("COST") != nil)) func theCost() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockShapeTests.live(.rings, frames: 60, particles: 2_000_000)
        let kinds = ["neither", "leans", "leans and line"]
        nonisolated(unsafe) var kind = 0
        made.steerUniforms = { u in
            u.mingle = SIMD4(0.5, 1, 0.3, -1)
            u.form = SIMD4(0, 0.5, 0.5, 0)
            let lean: Float = kind > 0 ? 1 : 0
            u.minglePatch = (SIMD4(1, 1.2, lean, lean), SIMD4(3.1, 7.4, 1.9, 0))
            u.strandLine = kind > 1 ? SIMD4(0.3, 0.2, 0.1, 0.05) : .zero
        }
        var times = [[Double]](repeating: [], count: kinds.count)
        for frame in 0..<1800 {
            kind = frame / 60 % kinds.count
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame % 60 >= 5 else { continue }
            times[kind].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (name, all) in zip(kinds, times.map { $0.sorted() }) {
            print(
                String(
                    format: "scene cost, %@: %d steps, mean %.3f ms, p95 %.3f, worst %.3f", name,
                    all.count, all.reduce(0, +) / Double(all.count), all[all.count * 95 / 100],
                    all[all.count - 1]))
        }
    }
}
