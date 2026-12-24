import Foundation
import Metal
import QuartzCore
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The cost of a frame, pass by pass (ADR 0251): at each particle count and scene size, in
/// each state, the CPU time of `encodeFrame` (the director, the uniforms and the encoding)
/// and the GPU time of the frame, then of each pass on a command buffer of its own, the tiles'
/// four kernels each on its own too. It runs only when `VISUALIZER_PERF` is set, alone on the
/// Mac, and writes its table to `.build/visualizer-perf/<VISUALIZER_PERF>.txt` too.
/// `VISUALIZER_PERF_MATRIX=lane` runs the performance lane's matrix (`FlockPerfLane`) in place
/// of the default one. `VISUALIZER_PERF_COUNTS`, `VISUALIZER_PERF_SIZES` (as 1920x1080) and
/// `VISUALIZER_PERF_STATES` (hard, calm, burst, takeover, lightning, macro, and in the lane
/// shape and landscape; by name only, cannon and hardforms) narrow either, comma-separated; a
/// state with `+busy` on it, such as `sphere+busy`, plays a snare, notes, a hat and a kick in
/// every frame too, in no matrix and no ratchet row. `VISUALIZER_PERF_FORMATION=<raw value>`
/// (such as `torusKnot`) fixes the panel's formation, and
/// `VISUALIZER_PERF_TUNE=<tune>=<value>,…` (such as `edgeBand=0`) sets panel values.
/// `VISUALIZER_PERF_STEER_OFF` (`FlockPerfLane.steerFeatures`, `all`) times the steer pass at
/// the first size with each named feature off in turn, and `VISUALIZER_PERF_WARM_OFF` keeps the
/// named features off in it from the warm-up on.
/// `VISUALIZER_PERF_SORT_STEPS` sorts the particles every that many steps, 0 for never.
/// `VISUALIZER_PERF_FPS` steps at another rate than 120, and `VISUALIZER_PERF_FORCES=<Hz>` gives
/// the forces theirs (`HalfSteer`): 60 for the halves of ADR 0536, whole at 60.
/// `VISUALIZER_PERF_REST` is how much longer a turn of the forces takes at rest, 1 for never.
/// `VISUALIZER_PERF_SWIMMERS=<share>` holds the director to a swimmers look of that share
/// (ADR 0433).
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF"] != nil), .serialized,
    .largeStack)
struct FlockPerfTests {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = environment["VISUALIZER_PERF_FPS"].flatMap(Double.init) ?? 120
    static let frames = 240

    static func list(_ key: String, _ all: [String]) -> [String] {
        environment[key].map { $0.split(separator: ",").map(String.init) } ?? all
    }

    /// What a run measures: the counts, scene sizes and states, the headroom the last pass
    /// maps to, and whether the target is made as the view's drawable is.
    struct Matrix {
        var counts: [Int]
        var sizes: [(width: Int, height: Int)]
        var states: [String]
        var headroom: Float
        var drawable: Bool

        /// The matrix before this lane: SDR, the scene up to 6K, to 4M.
        static let standard = Matrix(
            counts: [1_000_000, 2_000_000, 4_000_000],
            sizes: [(1920, 1080), (5120, 2880), (6016, 3384)], states: ["hard", "calm", "burst"],
            headroom: 1, drawable: false)

        /// The matrix `VISUALIZER_PERF_MATRIX` names, narrowed by the other variables.
        static var chosen: Matrix {
            var matrix =
                environment["VISUALIZER_PERF_MATRIX"] == "lane" ? FlockPerfLane.matrix : standard
            matrix.counts = list("VISUALIZER_PERF_COUNTS", matrix.counts.map(String.init))
                .compactMap(Int.init)
            matrix.sizes = list("VISUALIZER_PERF_SIZES", matrix.sizes.map { "\($0)x\($1)" }).map {
                let sides = $0.split(separator: "x").compactMap { Int($0) }
                return (sides[0], sides[1])
            }
            matrix.states = list("VISUALIZER_PERF_STATES", matrix.states)
            return matrix
        }
    }

    /// Mean, 95th percentile and worst of `values` in ms.
    static func spread(_ values: [Double]) -> String {
        guard !values.isEmpty else { return "     –      –      –" }
        let sorted = values.sorted()
        let mean = values.reduce(0, +) / Double(values.count)
        return String(
            format: "%6.2f %6.2f %6.2f", mean * 1000, p95(values) * 1000, sorted.last! * 1000)
    }

    /// The 120 Hz frame's budget, and how many of `values` are over it: at 120 frames a second
    /// each is a frame the screen misses, whatever the mean (ADR 0251).
    static let budget = 1 / fps

    static func over(_ values: [Double]) -> Int { values.filter { $0 > budget }.count }

    /// The 95th percentile of `values`, as `spread` takes it.
    static func p95(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted[min(sorted.count * 95 / 100, sorted.count - 1)]
    }

    /// A renderer at `count` in `state`, warmed until the director has locked on (hard, burst,
    /// lightning), the calm haze has gathered its banks and trails (calm), the takeover's fog
    /// has settled over hard music (takeover), or the flock has gathered into the macro-event's
    /// sphere (macro).
    static func warmed(_ state: String, count: Int) throws -> (
        FlockRenderer, (Double) -> LiveFeatures
    ) {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        if let thinning = environment["VISUALIZER_PERF_THINNING"] {
            renderer.splatThinning = try #require(
                Int(thinning), "VISUALIZER_PERF_THINNING=\(thinning)")
        }
        if let steps = environment["VISUALIZER_PERF_SORT_STEPS"] {
            renderer.sortSteps = try #require(Int(steps), "VISUALIZER_PERF_SORT_STEPS=\(steps)")
        }
        if let rate = environment["VISUALIZER_PERF_FORCES"] {
            renderer.halfSteer.turn =
                1 / (try #require(Float(rate), "VISUALIZER_PERF_FORCES=\(rate)"))
        }
        if let rest = environment["VISUALIZER_PERF_REST"] {
            renderer.halfSteer.restTurns = try #require(Float(rest), "VISUALIZER_PERF_REST=\(rest)")
        }
        // Features kept off in the steer pass from the warm-up on, for a start state without them.
        let warmOff = try list("VISUALIZER_PERF_WARM_OFF", []).map {
            try #require(FlockPerfLane.steerOff($0), "no steer feature \($0)")
        }
        let (state, isBusy) = FlockPerfLane.parsed(state)
        if !warmOff.isEmpty || isBusy {
            renderer.steerUniforms = { u in
                if isBusy { FlockPerfLane.busy(&u) }
                for off in warmOff { off(&u) }
            }
        }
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
            renderer.ambience = ambience
            source = { _ in .untapped }
        } else {
            FlockPerfLane.set(state, on: renderer)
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
        for pair in (environment["VISUALIZER_PERF_TUNE"] ?? "").split(separator: ",") {
            let parts = pair.split(separator: "=")
            let tune = try #require(
                parts.count == 2 ? Tune(rawValue: String(parts[0])) : nil, "no tune in \(pair)")
            renderer.tuning[tune] = try #require(Double(parts[1]), "no value in \(pair)")
        }
        let swimmers = environment["VISUALIZER_PERF_SWIMMERS"].flatMap(Float.init)
        var shaping = AudioShaping()
        var commands = try #require(renderer.makeCommandBuffer())
        for index in 0..<Int(20 * fps) {
            // The renderer makes its director at its first directed frame.
            if index == 1, let swimmers {
                renderer.director.heardSnare.swimmers.pinned = Swimmers.Draw(
                    share: swimmers, drums: 0.5, shootChance: 0.5, shootSize: 0.8,
                    shootShare: 0.3)
            }
            let features = shaping.features(
                live: source(Double(index) / fps), mode: .live, smoothingSeconds: 0,
                dt: 1 / fps)
            FlockPerfLane.hold(state, on: renderer)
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

    /// One row's times in seconds: the CPU's encoding and the GPU's frame, each frame, and with
    /// `passes`, each pass's GPU time in a second run of as many frames.
    struct Row {
        var cpu: [Double] = []
        var gpu: [Double] = []
        var passes: [String: [Double]] = [:]
    }

    /// Draws `frames` frames of `state` into `target` after ten that make its textures, the
    /// music from `source` at `time` on.
    static func measure(
        _ renderer: FlockRenderer, state: String, source: (Double) -> LiveFeatures,
        into target: MTLTexture, headroom: Float, time: inout Double,
        shaping: inout AudioShaping, passes: Bool
    ) throws -> Row {
        var row = Row()
        for timed in passes ? [false, true] : [false] {
            renderer.passTimes = timed ? PassTimes() : nil
            for index in 0..<(frames + 10) {
                if state == "burst" && index % 120 == 0 { renderer.fire(.burst) }
                var features = shaping.features(
                    live: source(time), mode: .live, smoothingSeconds: 0, dt: 1 / fps)
                FlockPerfLane.excite(state, frame: index, features: &features, on: renderer)
                time += 1 / fps
                let commands = try #require(renderer.makeCommandBuffer())
                let start = CACurrentMediaTime()
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / fps), headroom: headroom,
                    on: commands)
                commands.commit()
                let encoded = CACurrentMediaTime() - start
                commands.waitUntilCompleted()
                #expect(commands.error == nil)
                // The first frames at a size make its textures.
                guard index >= 10, !timed else { continue }
                row.cpu.append(encoded)
                row.gpu.append(commands.gpuEndTime - commands.gpuStartTime)
            }
        }
        row.passes = renderer.passTimes?.drain() ?? [:]
        renderer.passTimes = nil
        return row
    }

    /// The passes in the order a frame runs them; the tiles' totals are their kernels' sums.
    static let passOrder = [
        "cell sort", "splat", "gradient", "swarm", "species", "count", "steer", "cell rank",
        "slow trails", "particles", "sprites", "whites", "tone",
    ]
    /// The tiles' kernels; the trails have all but the last.
    static let tileKernels = ["bin", "scan", "again", "raster", "around"]

    /// `passes` with each tiled pass's kernels added up, frame by frame, under the pass's name.
    static func totaled(_ passes: [String: [Double]]) -> [String: [Double]] {
        var passes = passes
        for name in ["slow trails", "particles"] {
            let kernels = tileKernels.compactMap { passes["\(name) \($0)"] }
            guard kernels.count >= tileKernels.count - 1 else { continue }
            let frames = kernels.map(\.count).min() ?? 0
            let sums = (0..<frames).map { frame in kernels.reduce(0) { $0 + $1[frame] } }
            passes[name, default: []] += sums
        }
        return passes
    }

    /// A row of the table: the times and each pass's, then the tiles' kernels.
    static func line(state: String, count: Int, size: (width: Int, height: Int), _ row: Row)
        -> String
    {
        let passes = totaled(row.passes)
        let known =
            passOrder
            + ["slow trails", "particles"].flatMap { name in tileKernels.map { "\(name) \($0)" } }
        // A pass the order doesn't name yet, such as one a lever brings in, still shows.
        let names = known + passes.keys.filter { !known.contains($0) }.sorted()
        let passText = names.compactMap { name in
            passes[name].map { "\(name) \(spread($0))" }
        }.joined(separator: " | ")
        return String(
            format: "%@ %-8d %@ | %@ | %@ | %4ld | %@",
            state.padding(toLength: max(9, state.count), withPad: " ", startingAt: 0), count,
            "\(size.width)x\(size.height)".padding(toLength: 10, withPad: " ", startingAt: 0),
            spread(row.cpu), spread(row.gpu), over(row.gpu), passText)
    }

    /// The repo's `.build/visualizer-perf`.
    static var outputFolder: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/visualizer-perf", isDirectory: true)
    }

    @Test func measureThePasses() async throws {
        let label = try #require(Self.environment["VISUALIZER_PERF"])
        // Frames at the lane's headroom draw the accents from the first.
        try await FlockPipelines.accentsBuilt()
        let matrix = Matrix.chosen
        var report: [String] = [
            "state     count    size       | CPU mean   p95  worst | GPU mean   p95  worst | over | passes, GPU mean p95 worst"
        ]
        // Each kernel's threads a group can hold, which falls as its registers grow. The steer
        // kernel is specialized three ways by its function constants, so its three pipelines
        // stand for it. A kernel whose pipeline can't be made is reported, and the lane goes on.
        let device = try FlockRenderer.systemDevice()
        let pipelines = try FlockPipelines.forDevice(device)
        let library = pipelines.library
        let kernels = library.functionNames.sorted().compactMap { name -> String? in
            guard name != "steerParticles" else { return nil }
            do {
                let function = try FlockRenderer.function(name, in: library)
                guard function.functionType == .kernel else { return nil }
                let pipeline = try device.makeComputePipelineState(function: function)
                return "\(name) \(pipeline.maxTotalThreadsPerThreadgroup)"
            } catch {
                return "\(name) failed (\(error))"
            }
        }
        let steers = [
            ("steerParticles", pipelines.steerPipeline),
            ("steerParticles shapes", pipelines.shapeSteerPipeline),
            ("steerParticles music", pipelines.musicSteerPipeline),
            ("steerParticles field", pipelines.fieldSteerPipeline),
            ("steerParticles music field", pipelines.musicFieldSteerPipeline),
            ("steerParticles field only", pipelines.fieldOnlySteerPipeline),
            ("steerParticles helix", pipelines.helixSteerPipeline),
            ("steerParticles sphere", pipelines.sphereSteerPipeline),
            ("steerParticles knot", pipelines.knotSteerPipeline),
            ("steerParticles landscape", pipelines.landscapeSteerPipeline),
        ].map { "\($0) \($1!.maxTotalThreadsPerThreadgroup)" }
        report.append(
            "# threads a group at most: " + (kernels + steers).joined(separator: ", ")
                + "; SIMD width \(pipelines.steerPipeline.threadExecutionWidth)")
        for count in matrix.counts {
            for state in matrix.states {
                let (renderer, source) = try Self.warmed(state, count: count)
                var time = 20.0
                var shaping = AudioShaping()
                for size in matrix.sizes {
                    let target =
                        matrix.drawable
                        ? try FlockPerfLane.drawable(
                            renderer, width: size.width, height: size.height)
                        : try renderer.makeTarget(width: size.width, height: size.height)
                    let row = try Self.measure(
                        renderer, state: state, source: source, into: target,
                        headroom: matrix.headroom, time: &time, shaping: &shaping, passes: true)
                    let line = Self.line(state: state, count: count, size: size, row)
                    print("visualizer perf " + line)
                    report.append(line)
                    let off = Self.list("VISUALIZER_PERF_STEER_OFF", [])
                    guard !off.isEmpty, size == matrix.sizes[0] else { continue }
                    let active = renderer.lastStep.map(FlockPerfLane.steerActive) ?? []
                    let counts = try renderer.readCounts()
                    let costs = try FlockPerfLane.steerCosts(
                        off, renderer: renderer, state: state, source: source, into: target,
                        headroom: matrix.headroom, time: &time, shaping: &shaping)
                    let steer =
                        "steer \(state) on: \(active.joined(separator: ",")) | "
                        + String(format: "occupancy %.3f lit %.3f | ", counts.occupancy, counts.lit)
                        + costs.map { String(format: "%@ %.3f", $0.name, $0.ms) }
                        .joined(separator: " | ")
                    print("visualizer perf " + steer)
                    report.append(steer)
                }
            }
        }
        try FileManager.default.createDirectory(
            at: Self.outputFolder, withIntermediateDirectories: true)
        try report.joined(separator: "\n").write(
            to: Self.outputFolder.appendingPathComponent("\(label).txt"), atomically: true,
            encoding: .utf8)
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
            let passes = Self.totaled(renderer.passTimes?.drain() ?? [:])
            renderer.passTimes = nil
            let order = [
                "splat", "gradient", "count", "steer", "slow trails", "particles", "sprites",
                "whites", "tone",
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
