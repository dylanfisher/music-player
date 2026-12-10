import Foundation
import Metal
import QuartzCore
import Testing

@testable import Analysis
@testable import Visualizer

/// The cost of a frame, pass by pass (ADR 0251): at each particle count and scene size, in
/// three states, the CPU time of `encodeFrame` (the director, the uniforms and the encoding)
/// and the GPU time of the frame, then of each pass on a command buffer of its own. It runs
/// only when `VISUALIZER_PERF` is set, alone on the Mac, and writes its table to
/// `.build/visualizer-perf/<VISUALIZER_PERF>.txt` too. `VISUALIZER_PERF_COUNTS`,
/// `VISUALIZER_PERF_SIZES` (as 1920x1080) and `VISUALIZER_PERF_STATES` (hard, calm, burst)
/// narrow it, comma-separated. `VISUALIZER_PERF_FORMATION=<raw value>` (such as `torusKnot`)
/// fixes the panel's formation.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF"] != nil), .serialized)
struct FlockPerfTests {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 120.0
    static let frames = 240

    static func list(_ key: String, _ all: [String]) -> [String] {
        environment[key].map { $0.split(separator: ",").map(String.init) } ?? all
    }

    static let counts = list("VISUALIZER_PERF_COUNTS", ["1000000", "2000000", "4000000"])
        .compactMap(Int.init)
    static let sizes: [(width: Int, height: Int)] = list(
        "VISUALIZER_PERF_SIZES", ["1920x1080", "5120x2880", "6016x3384"]
    ).map {
        let sides = $0.split(separator: "x").compactMap { Int($0) }
        return (sides[0], sides[1])
    }
    static let states = list("VISUALIZER_PERF_STATES", ["hard", "calm", "burst"])

    /// Mean, 95th percentile and worst of `values` in ms.
    static func spread(_ values: [Double]) -> String {
        guard !values.isEmpty else { return "     –      –      –" }
        let sorted = values.sorted()
        let mean = values.reduce(0, +) / Double(values.count)
        return String(
            format: "%6.2f %6.2f %6.2f", mean * 1000,
            sorted[min(sorted.count * 95 / 100, sorted.count - 1)] * 1000, sorted.last! * 1000)
    }

    /// A renderer at `count` in `state`, warmed until the director has locked on (hard), the
    /// calm haze has gathered its banks and trails (calm).
    static func warmed(_ state: String, count: Int) throws -> (
        FlockRenderer, (Double) -> LiveFeatures
    ) {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        let source: (Double) -> LiveFeatures
        if state == "calm" {
            // As `measureSlowTrails` sets the haze, the director off so it holds.
            renderer.tuning[.director] = 0
            renderer.tuning[.spread] = 1
            renderer.tuning[.topSpeed] = 0.08
            var ambience = Ambience.Frame()
            ambience.steer = 1.2
            ambience.windSpeed = 0.08
            ambience.cloud = 0.5
            ambience.trail = 0.8
            ambience.trailShare = Float(Tune.slowTrails.range.upperBound) * 0.4
            ambience.bank = Float(Tune.hazeBanks.defaultValue)
            ambience.settle = Ambience.bankSettle
            ambience.separation = 1 - Ambience.bankParting
            ambience.white = Ambience.calmWhite
            ambience.sway = Ambience.swayReach * SIMD4(0.7, -0.5, 0.6, 0.5)
            renderer.ambience = ambience
            source = { _ in .untapped }
        } else {
            let baseSource = DirectorTests.hard
            if let species = environment["VISUALIZER_PERF_SPECIES"].flatMap(Double.init),
                species > 0
            {
                source = { t in
                    var live = baseSource(t)
                    for band in Orbs.groups[2] { live.bands[band] = 0.15 }
                    return live
                }
            } else {
                source = baseSource
            }
        }
        if let species = environment["VISUALIZER_PERF_SPECIES"].flatMap(Double.init) {
            renderer.tuning[.speciesLife] = species
        }
        if let raw = environment["VISUALIZER_PERF_FORMATION"] {
            let formation = try #require(Formation(rawValue: raw))
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        }
        var shaping = AudioShaping()
        var commands = try #require(renderer.makeCommandBuffer())
        for index in 0..<Int(20 * fps) {
            let features = shaping.features(
                live: source(Double(index) / fps), mode: .live, smoothingSeconds: 0,
                dt: 1 / fps)
            renderer.encodeStep(features: features, dt: Float(1 / fps), on: commands)
            if index % 60 == 59 {
                commands.commit()
                commands.waitUntilCompleted()
                commands = try #require(renderer.makeCommandBuffer())
            }
        }
        commands.commit()
        commands.waitUntilCompleted()
        return (renderer, source)
    }

    @Test func measureThePasses() throws {
        let label = try #require(Self.environment["VISUALIZER_PERF"])
        var report: [String] = [
            "state  count    size       | CPU mean   p95  worst | GPU mean   p95  worst | passes, GPU mean p95 worst"
        ]
        for count in Self.counts {
            for state in Self.states {
                let (renderer, source) = try Self.warmed(state, count: count)
                var time = 20.0
                var shaping = AudioShaping()
                for size in Self.sizes {
                    let target = try renderer.makeTarget(width: size.width, height: size.height)
                    var cpu: [Double] = []
                    var gpu: [Double] = []
                    for timed in [false, true] {
                        renderer.passTimes = timed ? PassTimes() : nil
                        for index in 0..<Self.frames {
                            if state == "burst" && index % 120 == 0 { renderer.fire(.burst) }
                            let features = shaping.features(
                                live: source(time), mode: .live, smoothingSeconds: 0,
                                dt: 1 / Self.fps)
                            time += 1 / Self.fps
                            let commands = try #require(renderer.makeCommandBuffer())
                            let start = CACurrentMediaTime()
                            renderer.encodeFrame(
                                into: target, features: features, dt: Float(1 / Self.fps),
                                headroom: 1, on: commands)
                            commands.commit()
                            let encoded = CACurrentMediaTime() - start
                            commands.waitUntilCompleted()
                            #expect(commands.error == nil)
                            // The first frames at a size make its textures.
                            guard index >= 10, !timed else { continue }
                            cpu.append(encoded)
                            gpu.append(commands.gpuEndTime - commands.gpuStartTime)
                        }
                    }
                    let passes = renderer.passTimes?.drain() ?? [:]
                    renderer.passTimes = nil
                    let order = [
                        "splat", "gradient", "swarm", "species", "count", "steer", "slow trails",
                        "particles", "sprites", "tone",
                    ]
                    let passText = order.compactMap { name in
                        passes[name].map { "\(name) \(Self.spread($0))" }
                    }.joined(separator: " | ")
                    let line = String(
                        format: "%-6@ %-8d %-10@ | %@ | %@ | %@", state, count,
                        "\(size.width)x\(size.height)", Self.spread(cpu), Self.spread(gpu),
                        passText)
                    print("visualizer perf " + line)
                    report.append(line)
                }
            }
        }
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/visualizer-perf", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try report.joined(separator: "\n").write(
            to: folder.appendingPathComponent("\(label).txt"), atomically: true, encoding: .utf8)
    }

    /// Reproduces simultaneous burst, comets, camera cut, and takeover morph at 1M–2M particles
    /// across 1080p and 5K, printing pass times and tile-list usage.
    @Test func measureHeavyHits() throws {
        let scenarios:
            [(name: String, width: Int, height: Int, count: Int, mode: String, fps: Double)] = [
                ("lines-5K-2M-120", 5120, 2880, 2_000_000, "lines", 120),
                ("takeover-5K-2M-120", 5120, 2880, 2_000_000, "takeover", 120),
                ("morph-5K-2M-120", 5120, 2880, 2_000_000, "morph", 120),
                ("takeover-1080-2M-120", 1920, 1080, 2_000_000, "takeover", 120),
                ("morph-5K-2M-60", 5120, 2880, 2_000_000, "morph", 60),
                ("takeover-5K-2M-60", 5120, 2880, 2_000_000, "takeover", 60),
            ]
        for scenario in scenarios {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: scenario.count)
            let dubstep = VisualizedTrack(title: "Louder", artist: "Caspa", genre: "Dubstep")
            renderer.follow(track: dubstep, seed: 7)
            if scenario.mode == "inside" {
                renderer.tuning[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: .inside)!)
            } else if scenario.mode == "takeover" {
                renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .takeover)!)
            }
            var shaping = AudioShaping()
            let dt = 1 / scenario.fps
            var commands = try #require(renderer.makeCommandBuffer())
            for index in 0..<Int(3 * scenario.fps) {
                let features = shaping.features(
                    live: DirectorTests.hard(Double(index) * dt), mode: .live,
                    smoothingSeconds: 0, dt: dt)
                renderer.encodeStep(features: features, dt: Float(dt), on: commands)
                if index % 60 == 59 {
                    commands.commit()
                    commands.waitUntilCompleted()
                    commands = try #require(renderer.makeCommandBuffer())
                }
            }
            commands.commit()
            commands.waitUntilCompleted()
            let target = try renderer.makeTarget(width: scenario.width, height: scenario.height)
            var time = 3.0
            var cpu: [Double] = []
            var gpu: [Double] = []
            var maxListed = 0
            var maxCap = 0
            for timed in [false, true] {
                renderer.passTimes = timed ? PassTimes() : nil
                for index in 0..<60 {
                    if scenario.mode == "morph" && index % 30 == 10 {
                        let toggle = (index / 30) % 2 == 0
                        renderer.tuning[.formation] = Double(
                            Formation.allCases.firstIndex(of: toggle ? .takeover : .vortex)!)
                    }
                    if index % 20 == 10 {
                        renderer.fire(.burst)
                        renderer.fire(.comet)
                        renderer.fire(.comet)
                    }
                    let features = shaping.features(
                        live: DirectorTests.hard(time), mode: .live, smoothingSeconds: 0, dt: dt)
                    time += dt
                    let buf = try #require(renderer.makeCommandBuffer())
                    let start = CACurrentMediaTime()
                    renderer.encodeFrame(
                        into: target, features: features, dt: Float(dt), headroom: 1, on: buf)
                    buf.commit()
                    let encoded = CACurrentMediaTime() - start
                    buf.waitUntilCompleted()
                    #expect(buf.error == nil)
                    maxListed = max(maxListed, renderer.tileListListed)
                    maxCap = max(maxCap, renderer.tileListEntries)
                    guard index >= 5, !timed else { continue }
                    cpu.append(encoded)
                    gpu.append(buf.gpuEndTime - buf.gpuStartTime)
                }
            }
            let passes = renderer.passTimes?.drain() ?? [:]
            renderer.passTimes = nil
            let order = [
                "splat", "gradient", "count", "steer", "slow trails", "particles", "sprites",
                "tone",
            ]
            let passText = order.compactMap { name in
                passes[name].map { "\(name) \(Self.spread($0))" }
            }.joined(separator: " | ")
            print(
                "HEAVY \(scenario.name) | listed=\(maxListed)/\(maxCap) | CPU \(Self.spread(cpu)) | GPU \(Self.spread(gpu)) | \(passText)"
            )
            let sorted = gpu.sorted()
            let p95 = sorted[min(sorted.count * 95 / 100, sorted.count - 1)]
            let budget = 1 / scenario.fps
            #expect(
                p95 < budget,
                "\(scenario.name) p95 GPU \(p95 * 1000) ms exceeded \(budget * 1000) ms")
            if maxCap > 0 {
                #expect(
                    maxListed <= maxCap,
                    "\(scenario.name) tile list overflowed: \(maxListed) > \(maxCap)")
            }
        }
    }
}
