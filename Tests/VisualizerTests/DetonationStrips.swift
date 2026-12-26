import CoreGraphics
import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Chains of detonations (ADR 0540) measured and as stills, opt-in: `VISUALIZER_DETONATION=<folder>
/// ./scripts/test --filter '^VisualizerTests\.DetonationStrips/'`. A chain fired as key E does in
/// each of `runs`: generated hard music with no drums heard, in four states of the flock, and
/// written drums over song maps from the folder `VISUALIZER_DETONATION_MAPS`. Prints each blast's
/// second, size, radius and place, the light and the flock's mean speed through it and the share
/// of it thrown past the body's outline, and draws `<run>.png`, a sheet of
/// frames from a medium camera. `VISUALIZER_DETONATION_EVERY` spaces the frames, `_LEVER` sets
/// Chain Detonation and `_RUNS` picks runs. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_DETONATION"] != nil),
    .serialized, .largeStack)
struct DetonationStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (960, 540)
    static let every = environment["VISUALIZER_DETONATION_EVERY"].flatMap(Int.init) ?? 6
    static let lever = environment["VISUALIZER_DETONATION_LEVER"].flatMap(Double.init) ?? 1
    static let maps = environment["VISUALIZER_DETONATION_MAPS"]

    struct Run: CustomTestStringConvertible {
        var name: String
        var seed: UInt32
        /// The formation held, nil for the director's own look.
        var body: Formation?
        /// The song map played and the second of it the chain is fired at.
        var map: String?
        /// When it is fired: after this many seconds of the run, or at this second of the song.
        var fires: Double
        var testDescription: String { name }
    }

    static let runs: [Run] = [
        Run(name: "sphere", seed: 7, body: .sphere, fires: 8),
        Run(name: "sphere-later", seed: 7, body: .sphere, fires: 11.3),
        Run(name: "ribbons", seed: 21, body: .ribbons, fires: 8),
        Run(name: "torus", seed: 33, body: .torus, fires: 8),
        Run(name: "wake-me", seed: 5, map: "wake-me", fires: 205),
        Run(name: "chubrub", seed: 6, map: "chubrub", fires: 55),
        Run(name: "one-more-time", seed: 7, map: "one-more-time", fires: 62.1),
        Run(name: "glob", seed: 8, map: "glob", fires: 100),
    ].filter {
        ($0.map == nil || maps != nil)
            && environment["VISUALIZER_DETONATION_RUNS"]?.split(separator: ",").map(String.init)
                .contains($0.name) ?? true
    }

    /// Drums written over `map` at `seconds`: a kick and a snare on the beats, the sixteenths of a
    /// break at drum and bass tempo, and the snares of the map's fills and rolls, each growing to
    /// its end, as loud as the map is there.
    static func written(_ map: SongMap, at seconds: Double) -> LiveFeatures {
        let level = map.frame(at: seconds).level
        var live = LiveFeatures(
            bands: SIMD16(repeating: 0.75 * level), level: level, onsets: .zero, isTapped: true)
        let bpm = map.deep?.tempoSpans.last { $0.startSeconds <= seconds }?.bpm ?? 125
        let sixteenth = 15 / bpm
        let now = Int((seconds / sixteenth).rounded(.down))
        guard now != Int(((seconds - 1 / fps) / sixteenth).rounded(.down)) else { return live }
        let (step, isFast) = (now % 16, bpm > 160)
        let kicks: Set<Int> = isFast ? [0, 10] : [0, 4, 8, 12]
        let ghosts: Set<Int> = isFast ? [7, 9, 15] : []
        if kicks.contains(step) { (live.drums.kick, live.drums.kickConfidence) = (0.9, 0.9) }
        if step == 4 || step == 12 { live.drums.snare = 0.8 }
        if ghosts.contains(step) { live.drums.snare = 0.4 }
        for roll in map.deep?.moments ?? [] where roll.kind == .fill || roll.kind == .roll {
            if let end = roll.endSeconds, seconds >= roll.seconds, seconds < end {
                live.drums.snare =
                    0.4 + 0.6 * Float((seconds - roll.seconds) / (end - roll.seconds))
            }
        }
        if live.drums.snare > 0 { live.drums.snareConfidence = 0.5 }
        live.onsets = SIMD3(live.drums.kick, live.drums.snare, 0)
        return live
    }

    struct Blast {
        var seconds: Double
        var size: Float
        var radius: Float
        /// In the flock's own space, in body radii.
        var place: SIMD3<Float>
    }

    @Test(arguments: runs) func drawAChain(_ run: Run) async throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_DETONATION"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try await FlockPipelines.accentsBuilt()
        let map = try run.map.map {
            try PropertyListDecoder().decode(
                SongMap.self,
                from: Data(
                    contentsOf: URL(fileURLWithPath: Self.maps ?? "")
                        .appendingPathComponent("\($0).plist")))
        }
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 1_000_000)
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .ikebana, .directorComet] {
            made.tuning[held] = 0
        }
        made.tuning[.chainDetonation] = Self.lever
        if let body = run.body {
            made.tuning[.formation] = Double(try #require(Formation.allCases.firstIndex(of: body)))
        }
        made.follow(
            track: VisualizedTrack(title: run.name, artist: "Test", genre: "Techno"),
            seed: run.seed)
        if let map { made.useMap(map) }
        made.pinnedPose = ChainStrips.pose(at: 3, from: .zero)
        let target = try made.makeTarget(width: Self.width, height: Self.height)
        let begins = map == nil ? 0 : run.fires - 8
        let fires = Int((run.fires - begins) * Self.fps)
        var blasts: [Blast] = []
        var stills: [(CGImage, String)] = []
        var lights: [(Double, Float)] = []
        var speeds: [(Double, Float)] = []
        var thrown: [(Double, Float)] = []
        var outline: [Float] = []
        for frame in 0..<(fires + 300) {
            let seconds = begins + Double(frame) / Self.fps
            let since = Double(frame - fires) / Self.fps
            if frame == fires { made.fire(.detonation) }
            if map != nil { made.songPosition = SongPosition(seconds: seconds, seeks: 0) }
            let features = map.map { Self.written($0, at: seconds) } ?? DirectorTests.hard(seconds)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: target, features: features, dt: Float(1 / Self.fps), headroom: 1,
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame >= fires - 30 else { continue }
            if frame >= fires { blasts += Self.blown(made, since: since) }
            if (frame - fires) % 3 == 0 {
                let pixels = try made.pixels(of: target)
                var light: Float = 0
                for index in stride(from: 0, to: pixels.count, by: 4) {
                    light += pixels[index] + pixels[index + 1] + pixels[index + 2]
                }
                lights.append((since, light / Float(3 * pixels.count / 4)))
                if frame >= fires, (frame - fires) % Self.every == 0 {
                    stills.append(
                        (
                            try StillImage.image(pixels, width: Self.width, height: Self.height),
                            "\(run.name) +\(Int(since * 1000)) ms, \(blasts.count) blown"
                        ))
                }
            }
            if frame >= fires - 1, (frame - fires) % 6 == 0 || frame == fires - 1 {
                let at = try made.readPositions()
                if frame == fires - 1 { outline = Self.outline(at) }
                if frame >= fires { thrown.append((since, Self.past(outline, at))) }
            }
            if (frame - fires) % 6 == 0 {
                let all = try made.readVelocities()
                let sum = all.reduce(Float(0)) { $0 + simd_length(SIMD3($1.x, $1.y, $1.z)) }
                speeds.append((since, sum / Float(all.count)))
            }
        }
        func shown(_ all: [(Double, Float)]) -> String {
            all.map { String(format: "%.2f:%.4f", $0.0, $0.1) }.joined(separator: " ")
        }
        for blast in blasts {
            print(
                "blast,\(run.name),"
                    + String(
                        format: "%.3f,%.3f,%.3f,%.3f,%.3f,%.3f", blast.seconds, blast.size,
                        blast.radius, blast.place.x, blast.place.y, blast.place.z))
        }
        print("light,\(run.name),\(shown(lights))")
        print("thrown,\(run.name),\(shown(thrown))")
        print("speed,\(run.name),\(shown(speeds))")
        try Self.write(stills, to: out.appendingPathComponent("\(run.name).png"))
    }

    /// Which way of 96 `place` lies from the middle.
    private static func way(_ place: SIMD3<Float>, _ out: Float) -> Int {
        let up = min(max(Int((place.y / max(out, 1e-6) + 1) * 4), 0), 7)
        return up * 12 + min(Int((atan2(place.z, place.x) / Float.pi + 1) * 6), 11)
    }

    /// How far out nineteen in twenty of the particles are, each way of the middle.
    static func outline(_ at: [SIMD4<Float>]) -> [Float] {
        var ways = [[Float]](repeating: [], count: 96)
        for index in stride(from: 0, to: at.count, by: 4) {
            let place = SIMD3(at[index].x, at[index].y, at[index].z)
            let out = simd_length(place)
            ways[way(place, out)].append(out)
        }
        return ways.map { $0.isEmpty ? 0 : $0.sorted()[$0.count * 19 / 20] }
    }

    /// The share of the particles over a tenth of the space's unit past `outline`.
    static func past(_ outline: [Float], _ at: [SIMD4<Float>]) -> Float {
        var past = 0
        for index in stride(from: 0, to: at.count, by: 4) {
            let place = SIMD3(at[index].x, at[index].y, at[index].z)
            let out = simd_length(place)
            if out > outline[way(place, out)] + 0.1 { past += 1 }
        }
        return Float(past) / Float((at.count + 3) / 4)
    }

    /// The blasts of the last step.
    static func blown(_ made: FlockRenderer, since: Double) -> [Blast] {
        let reach = max(made.lastStep?.reach.x ?? 1, 1e-3)
        guard made.detonation.isAlive else { return [] }
        return made.swarmGrid.pockets.pockets.filter { $0.since == 0 }.map {
            Blast(
                seconds: since, size: $0.size, radius: $0.radius, place: $0.middle / reach)
        }
    }

    /// What a chain costs at 2M: the GPU's time for a step while one runs, and before it, whole
    /// at 60 Hz. The two are of one flock, so the forces of the look are in both.
    @Test(.enabled(if: environment["VISUALIZER_DETONATION_COST"] != nil))
    func theCostOfAChain() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        for held in [Tune.macroEvents, .directorComet, .cannon] { made.tuning[held] = 0 }
        var times: [Bool: [Double]] = [:]
        for frame in 0..<1500 {
            if frame % 420 == 300 { made.fire(.detonation) }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame >= 200 else { continue }
            let runs = made.passesAfterSteer(try #require(made.lastStep)).contains(.detonation)
            times[runs, default: []].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (runs, all) in times {
            let sorted = all.sorted()
            print(
                "detonation cost, a chain \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1])")
        }
        #expect(times.count == 2)
    }

    /// The stills, small, in rows of five, each with its label over it.
    static func write(_ stills: [(CGImage, String)], to url: URL) throws {
        let (columns, wide, high) = (5, 480, 270)
        let rows = (stills.count + columns - 1) / columns
        let context = try StillImage.context(width: wide * columns, height: (high + 18) * rows)
        for (index, still) in stills.enumerated() {
            let (x, y) = (index % columns * wide, (rows - 1 - index / columns) * (high + 18))
            context.draw(still.0, in: CGRect(x: x, y: y, width: wide, height: high))
            StillImage.label(still.1, in: context, x: CGFloat(x + 4), y: CGFloat(y + high + 4))
        }
        try StillImage.writePNG(try #require(context.makeImage()), to: url)
    }
}
