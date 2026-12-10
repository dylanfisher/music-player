import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The performance lane's matrix and ratchet (ADR 0251): the frame as the app draws it full
/// screen in HDR on an XDR panel, in the states that cost the most. `scripts/perf-lane` runs
/// both on mbp2021 through `scripts/remote`.
enum FlockPerfLane {
    /// The panels the lane is measured for: mbp2021's built-in XDR and the primary Mac's
    /// Studio Display XDR, each drawn 1:1 full screen.
    static let sizes: [(width: Int, height: Int)] = [(3456, 2234), (5120, 2880)]
    /// What an XDR screen's headroom is while EDR content shows, between about 2 and 16 with
    /// its brightness. Any headroom past `sdrHeadroomEnd` and 1 over the knee's share takes the
    /// last pass's same branches: no SDR compensation, and the knee at 1.
    static let headroom: Float = 4
    static let states = ["hard", "calm", "burst", "takeover", "lightning", "macro"]

    /// The device tier of the Mac it runs on, which the app draws by default, and 2M.
    static var counts: [Int] {
        let tier = (try? FlockRenderer.systemDevice()).map(FlockRenderer.particleCount(for:))
        // A Mac with no Metal device fails at the renderer, which says why.
        return Array(Set([tier ?? 2_000_000, 2_000_000])).sorted()
    }

    static var matrix: FlockPerfTests.Matrix {
        FlockPerfTests.Matrix(
            counts: counts, sizes: sizes, states: states, headroom: headroom, drawable: true)
    }

    /// A target made as `MTKView`'s drawable is: half float, private, a render target only,
    /// which lets the GPU keep it compressed.
    static func drawable(_ renderer: FlockRenderer, width: Int, height: Int) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: FlockRenderer.pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = .renderTarget
        return try #require(renderer.device.makeTexture(descriptor: descriptor))
    }

    /// Sets the renderer up for `state` before its warm-up, through the hooks the director's
    /// own frames go through. The director runs in hard, burst and lightning. For a takeover and
    /// a macro-event it's off, as in calm, since its own frame would replace the one set: a
    /// fog takeover at full weight over hard music, and the flock pulled whole into the
    /// macro-event's sphere.
    static func set(_ state: String, on renderer: FlockRenderer) {
        switch state {
        case "takeover":
            renderer.tuning[.director] = 0
            var ambience = Ambience(seed: 4)
            var field = FieldTakeover.Frame()
            field.weight = 1
            field.kind = .fog
            var frame = Ambience.Frame()
            // As `aTakeoverBringsTheHazeToFastMusic` settles it.
            for _ in 0..<200 {
                frame = ambience.step(
                    dt: 0.5, calm: 0, topSpeed: 0.5, lit: 0.9, base: renderer.tuning, field: field)
            }
            renderer.ambience = frame
        case "macro":
            renderer.tuning[.director] = 0
            renderer.macroFrame = MacroEvents.Frame(
                weight: 1, kind: .sphere, divide: 0, daughters: 3,
                radius: MacroEvents.sphereRadius, release: 0)
        case "lightning":
            renderer.tuning[.chainLightning] = 1
        default:
            break
        }
    }

    /// Frames between forced strikes: a strike waits 0.12 s and lasts 0.35 to 1.05 s.
    static let strikeFrames = 90

    /// For lightning, a strike forced every `strikeFrames`: the bolt's rest is started over
    /// and a drop's burst queues a strike, which the director's cadence doesn't hold back as
    /// it does an accent's.
    static func excite(
        _ state: String, frame: Int, features: inout LiveFeatures, on renderer: FlockRenderer
    ) {
        guard state == "lightning", frame % strikeFrames == 0 else { return }
        renderer.lightning = ChainLightning(seed: 1)
        renderer.lightning.step(
            dt: 0, weight: 1, burst: ChainLightning.bigBurst, accent: 0, pulse: 0,
            orbs: renderer.orbs.orbs, accentsAllowed: true)
    }

    // MARK: The steer pass's features

    /// The steer kernel's features, each switched off through its uniforms in the steer pass
    /// alone, for `VISUALIZER_PERF_STEER_OFF` (ADR 0251); `all` is every one of them.
    static let steerFeatures: [(name: String, off: @Sendable (inout FlockUniforms) -> Void)] = [
        ("align", { $0.steer.x = 0 }),
        ("crowd", { ($0.steer.y, $0.flock.x) = (0, 0) }),
        ("flow", { $0.steer.w = 0 }),
        ("noise", { $0.order.x = 0 }),
        ("circling", { $0.macroAt.z = 0 }),
        ("wave", { $0.wave.x = 0 }),
        ("lightning", { $0.lightning.x = 0 }),
        ("slime", { $0.wave.z = 0 }),
        ("cells", { ($0.cells.x, $0.cells.z) = (0, 0) }),
        ("species", { $0.species.x = 0 }),
        ("orbs", { $0.orbShape.z = 0 }),
        ("planets", { $0.orbit.x = 0 }),
        ("stir", { $0.stir.x = 0 }),
        ("formation", { $0.form = .zero }),
        ("shape", { ($0.shapeWeights.x, $0.shapeWeights.y) = (0, 0) }),
        ("macro", { ($0.macro.x, $0.macroAt.y) = (0, 0) }),
        ("haze", { $0.wind.w = 0 }),
        ("banks", { $0.bank.x = 0 }),
        ("fold", { $0.fold.x = 0 }),
        ("notes", { $0.notes = (.zero, .zero, .zero, .zero) }),
        ("layers", { ($0.tint.w, $0.layerShare) = (1, .zero) }),
    ]

    static func steerOff(_ name: String) -> ((inout FlockUniforms) -> Void)? {
        if name == "none" || name == "sorted" { return { _ in } }
        if name == "all" { return { u in for feature in steerFeatures { feature.off(&u) } } }
        return steerFeatures.first { $0.name == name }?.off
    }

    /// The features whose uniforms are on in `uniforms`: those switching off changes.
    static func steerActive(_ uniforms: FlockUniforms) -> [String] {
        steerFeatures.filter { feature in
            var off = uniforms
            feature.off(&off)
            return withUnsafeBytes(of: uniforms) { a in
                withUnsafeBytes(of: off) { a.elementsEqual($0) }
            }
                == false
        }.map(\.name)
    }

    static let steerFrames = 120

    /// The steer pass's mean GPU ms over `steerFrames` frames with each of `names` switched
    /// off, and with nothing off first and last, each from the same particles: their buffers
    /// are copied before and put back after each. `sorted` lays the particles out in the
    /// order of their grid cells first.
    static func steerCosts(
        _ names: [String], renderer: FlockRenderer, state: String,
        source: (Double) -> LiveFeatures, into target: MTLTexture, headroom: Float,
        time: inout Double, shaping: inout AudioShaping
    ) throws -> [(name: String, ms: Double)] {
        let buffers = [renderer.positions, renderer.velocities, renderer.previous, renderer.lights]
        let copies = try buffers.map {
            try #require(renderer.device.makeBuffer(length: $0.length, options: .storageModeShared))
        }
        func blit(_ from: [MTLBuffer], _ to: [MTLBuffer]) throws {
            let commands = try #require(renderer.makeCommandBuffer())
            let blit = try #require(commands.makeBlitCommandEncoder())
            for (a, b) in zip(from, to) {
                blit.copy(from: a, sourceOffset: 0, to: b, destinationOffset: 0, size: a.length)
            }
            blit.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
        }
        try blit(buffers, copies)
        var costs: [(name: String, ms: Double)] = []
        // What `VISUALIZER_PERF_WARM_OFF` keeps off, under each feature switched off here.
        let kept = renderer.steerUniforms
        for name in ["none"] + names + ["none"] {
            let off = try #require(steerOff(name), "no steer feature \(name)")
            if name == "sorted" {
                try sort(
                    copies, count: renderer.particleCount, capacity: renderer.capacity,
                    into: buffers)
            }
            renderer.steerUniforms = { u in
                kept?(&u)
                off(&u)
            }
            renderer.passTimes = PassTimes()
            for index in 0..<steerFrames {
                if state == "burst" && index % 120 == 0 { renderer.fire(.burst) }
                var features = shaping.features(
                    live: source(time), mode: .live, smoothingSeconds: 0,
                    dt: 1 / FlockPerfTests.fps)
                excite(state, frame: index, features: &features, on: renderer)
                time += 1 / FlockPerfTests.fps
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / FlockPerfTests.fps),
                    headroom: headroom, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            let steer = renderer.passTimes?.drain()["steer"] ?? []
            renderer.passTimes = nil
            renderer.steerUniforms = kept
            costs.append((name, steer.reduce(0, +) / Double(max(steer.count, 1)) * 1000))
            try blit(copies, buffers)
        }
        return costs
    }

    /// The particles in `copies` laid out by their grid cells into `buffers`.
    static func sort(
        _ copies: [MTLBuffer], count: Int, capacity: Int, into buffers: [MTLBuffer]
    ) throws {
        let positions = copies[0].contents().bindMemory(to: SIMD4<Float>.self, capacity: count)
        let cells = Float(FlockRenderer.gridCells)
        func cell(_ p: SIMD4<Float>) -> Int {
            let c = (SIMD3(p.x, p.y, p.z) / FlockSpace.gridHalfWidth * 0.5 + 0.5) * cells
            let i = SIMD3<Int>(
                Int(min(max(c.x, 0), cells - 1)), Int(min(max(c.y, 0), cells - 1)),
                Int(min(max(c.z, 0), cells - 1)))
            return (i.z * Int(cells) + i.y) * Int(cells) + i.x
        }
        let order = (0..<count).sorted { cell(positions[$0]) < cell(positions[$1]) }
        let device = copies[0].device
        let sorted = try copies.map { copy in
            let size = copy.length / capacity
            let out = try #require(
                device.makeBuffer(length: copy.length, options: .storageModeShared))
            let from = copy.contents()
            let to = out.contents()
            for (index, id) in order.enumerated() {
                (to + index * size).copyMemory(from: from + id * size, byteCount: size)
            }
            return out
        }
        let queue = try #require(device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        for (a, b) in zip(sorted, buffers) {
            blit.copy(from: a, sourceOffset: 0, to: b, destinationOffset: 0, size: a.length)
        }
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
    }

    // MARK: The ratchet

    /// How much slower than its recorded mean a row's mean GPU frame may be before the ratchet
    /// fails: twice the widest spread of three runs at one commit on mbp2021 (0.12 ms, 1.5%), and
    /// at least `floor`.
    static let margin = 0.03
    static let floor = 0.15

    /// `hw.model`, which the baseline's rows are kept by.
    static var model: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var bytes = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &bytes, &size, nil, 0)
        return String(
            decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    static let baselineFile = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/perf-lane.tsv")

    static func key(state: String, count: Int, size: (width: Int, height: Int)) -> String {
        "\(state)\t\(count)\t\(size.width)x\(size.height)"
    }

    /// The file's lines that aren't comments, as (model, row key, mean ms).
    static func baselineRows(_ text: String) throws -> [(model: String, key: String, ms: Double)] {
        try text.split(separator: "\n").filter { !$0.hasPrefix("#") }.map { line in
            let fields = line.split(separator: "\t").map(String.init)
            let ms = try #require(fields.count == 5 ? Double(fields[4]) : nil, "bad line: \(line)")
            return (fields[0], fields[1...3].joined(separator: "\t"), ms)
        }
    }
}

/// Fails when a row of the lane's matrix draws slower on the GPU than its recorded mean by more
/// than the margin, on this Mac's model. Runs only with `VISUALIZER_PERF_RATCHET` set, alone
/// on a quiet GPU: 1 checks, `record` writes this model's rows into
/// `.build/visualizer-perf/perf-lane.tsv`, which `scripts/perf-lane record` copies over the
/// checked-in baseline.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_RATCHET"] != nil),
    .serialized)
struct FlockPerfRatchet {
    @Test func noRowIsSlowerThanItsRecordedMean() throws {
        let recording = FlockPerfTests.environment["VISUALIZER_PERF_RATCHET"] == "record"
        let model = FlockPerfLane.model
        let text = try String(contentsOf: FlockPerfLane.baselineFile, encoding: .utf8)
        let rows = try FlockPerfLane.baselineRows(text)
        let recorded = Dictionary(
            rows.filter { $0.model == model }.map { ($0.key, $0.ms) }, uniquingKeysWith: { $1 })
        if recorded.isEmpty && !recording {
            Issue.record(
                "no baseline for \(model) in \(FlockPerfLane.baselineFile.path): record one with `scripts/perf-lane record` on that Mac"
            )
            return
        }
        let matrix = FlockPerfLane.matrix
        var measured: [(key: String, ms: Double)] = []
        var gains: [String] = []
        for count in matrix.counts {
            for state in matrix.states {
                let (renderer, source) = try FlockPerfTests.warmed(state, count: count)
                var time = 20.0
                var shaping = AudioShaping()
                for size in matrix.sizes {
                    let target = try FlockPerfLane.drawable(
                        renderer, width: size.width, height: size.height)
                    let row = try FlockPerfTests.measure(
                        renderer, state: state, source: source, into: target,
                        headroom: matrix.headroom, time: &time, shaping: &shaping, passes: false)
                    let ms = row.gpu.reduce(0, +) / Double(row.gpu.count) * 1000
                    let key = FlockPerfLane.key(state: state, count: count, size: size)
                    measured.append((key, ms))
                    guard !recording else { continue }
                    guard let base = recorded[key] else {
                        Issue.record("\(model) has no recorded row for \(key)")
                        continue
                    }
                    let allowed = max(base * FlockPerfLane.margin, FlockPerfLane.floor)
                    let line = String(
                        format: "ratchet %@: %.2f ms against %.2f recorded", key, ms, base)
                    print(line)
                    #expect(ms <= base + allowed, "\(line), more than \(allowed) ms slower")
                    if ms < base - allowed { gains.append(line) }
                }
            }
        }
        if recording {
            let kept = rows.filter { $0.model != model }.map { "\($0.model)\t\($0.key)\t\($0.ms)" }
            let made = measured.map { "\(model)\t\($0.key)\t" + String(format: "%.2f", $0.ms) }
            let header = text.split(separator: "\n").filter { $0.hasPrefix("#") }.map(String.init)
            try FileManager.default.createDirectory(
                at: FlockPerfTests.outputFolder, withIntermediateDirectories: true)
            let out = FlockPerfTests.outputFolder.appendingPathComponent("perf-lane.tsv")
            try (header + kept + made).joined(separator: "\n").appending("\n").write(
                to: out, atomically: true, encoding: .utf8)
            print("ratchet recorded \(made.count) rows for \(model) in \(out.path)")
        } else if !gains.isEmpty {
            print(
                "ratchet: faster than recorded by more than the margin; if the gain is kept, re-record with `scripts/perf-lane record` and commit Tests/VisualizerTests/Fixtures/perf-lane.tsv:\n"
                    + gains.joined(separator: "\n"))
        }
    }
}
