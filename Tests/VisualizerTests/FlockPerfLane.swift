import Foundation
import Metal
import TestSupport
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
    /// last pass's same branches: no SDR compensation, and the knee at 1. Past about 3.1 the
    /// frame draws the HDR accents (99t6); `VISUALIZER_PERF_HEADROOM` sets another, such as 1
    /// for an SDR screen or 8 for an XDR one at low brightness.
    static var headroom: Float {
        guard let raw = FlockPerfTests.environment["VISUALIZER_PERF_HEADROOM"] else { return 4 }
        guard let value = Float(raw) else {
            preconditionFailure("VISUALIZER_PERF_HEADROOM=\(raw) isn't a number")
        }
        return value
    }
    static let states = [
        "hard", "calm", "burst", "takeover", "lightning", "macro", "shape", "landscape", "helix",
        "cells", "zoom", "compress", "sphere", "song",
    ]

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
    /// macro-event's sphere. Where the director runs it mingles nothing (ADR 0281), so each row
    /// times its own look: over hard music it mingles every other phrase's change, which put a
    /// mingle in some runs' timed frames and not others'.
    static func set(_ state: String, on renderer: FlockRenderer) {
        renderer.tuning[.mingleBars] = 0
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
        case "shape", "landscape":
            // A shape held over hard music, the director off so it stays: the torus knot runs
            // the steer kernel with the shapes' code, the spectrum landscape the one with the
            // audio-reactive kinds' too.
            renderer.tuning[.director] = 0
            let formation: Formation = state == "shape" ? .torusKnot : .landscape
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        case "helix", "cells", "sphere":
            // Held under the director, over hard music: the helix and the sphere, field forms
            // (ADR 0276), run the shapes' steer kernel with their fields, each its own; the
            // cells look (ADR 0275) gathers the flock into the clumps the density grid's splat
            // reads.
            let formation: Formation =
                state == "helix" ? .helix : state == "sphere" ? .sphere : .cells
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        case "zoom":
            // The takeover formation a drop's zoom brings, held under the director over hard
            // music: the camera inside the spread flock, every particle a sprite.
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .takeover)!)
        case "compress":
            // A drop's compression, framed off center, the flock's reach counted every frame.
            renderer.director.dropMoves.drawAim(
                for: SongPlan.Event(kind: .drop(rank: 1), seconds: 0, section: 0, size: 1))
        case "caught", "freeze":
            // Hard music with a region caught, or a stillness that spreads, by turns, and the
            // streaks they leave (ADR 0589), from the warm-up on.
            var frame = 0
            for held in [Tune.catchRelease, .quietRest] { renderer.tuning[held] = 0 }
            renderer.directing = {
                Self.catches(&$0, seconds: Float(frame % 180) / 120, spreads: state == "freeze")
                frame += 1
            }
        case "lead", "voice":
            // The leading line's part drawn out (ADR 0557), and with a voice whose syllables let
            // puffs go (ADR 0609).
            var sung = VoicePuffs()
            var at: Float = 0
            renderer.directing = {
                Self.leads(&$0, sung: &sung, at: &at, sings: state == "voice")
            }
        case "song":
            // A loud song's own moment, mingling out of the helix.
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
            var frame = 0
            renderer.directing = {
                Self.plays(&$0, frame: frame)
                frame += 1
            }
        case "cannon", "hardforms":
            // A cannon through the rings (ADR 0511) and hard forms on the sphere (ADR 0514),
            // kept up by `hold`; nothing that takes the whole flock, which lets either go.
            let formation: Formation = state == "cannon" ? .rings : .sphere
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            renderer.tuning[.macroEvents] = 0
            renderer.tuning[.fieldTakeovers] = 0
        default:
            // Any other formation by its name, held as the helix is; "hard" names none.
            guard let formation = Formation(rawValue: state) else { break }
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        }
    }

    /// The part held out whole, and where a voice `sings` a loud, held note every 0.4 s.
    static func leads(
        _ direction: inout Direction, sung: inout VoicePuffs, at seconds: inout Float, sings: Bool
    ) {
        var frame = LeadPart.Frame()
        (frame.hold, frame.before, frame.share) = (1, 1, 1)
        frame.holds = SIMD8(repeating: 1)
        (frame.root, frame.way) = (SIMD3(0.4, 0, 0), SIMD3(1, 0, 0))
        (frame.length, frame.width, frame.strands) = (1.2, 0.7, 5)
        direction.leadPart = frame
        guard sings else { return }
        seconds += 1 / 120
        let syllable = exp(-seconds.truncatingRemainder(dividingBy: 0.4) / 0.09)
        sung.step(
            VoicePuffs.Moment(
                voice: 1, isSinging: true, syllable: syllable, band: 1, loudness: 1, calm: 0,
                beatSeconds: 0.6, seed: 3), lever: 1, dt: 1 / 120)
        direction.voicePuffs = sung
    }

    /// Two looks half way through a mingle, a flash twice a second, pigments, a drop's act, a bass
    /// note, the leading line's part and an open rift, at once. Whole songs took 1.3 to 2.4 times
    /// as long as "hard" while no row had any of these (ADR 0618).
    static func plays(_ direction: inout Direction, frame: Int) {
        var sung = VoicePuffs()
        var seconds: Float = 0
        leads(&direction, sung: &sung, at: &seconds, sings: false)
        var from = Look.start
        from.formation = .helix
        direction.mingle = .between(
            .of(from), .of(.start), share: 0.5, loud: 0.5, turns: Float(frame % 600) / 600,
            values: LookMingle.Values(bars: 8, sideBars: 4, loosest: 0.4, edge: 0.19))
        (direction.flash.level, direction.flash.size) = (1, frame % 60 == 0 ? 1 : 0)
        (direction.pigments.amount, direction.pigments.rate) = (1, 3)
        var act = DropActs.Frame()
        (act.amount, act.before, act.act, act.seed) = (0.8, 0.8, .stretch, 11)
        direction.dropAct = act
        var lump = direction.bassNotes.lumps[0]
        (lump.place, lump.radius, lump.seed) = ([0.5, 0, 0.2], 0.5, 9)
        (lump.push, lump.before) = (1, 1)
        direction.bassNotes.lumps[0] = lump
        var rift = RiftPunches.Rift()
        (rift.place, rift.axis, rift.bend) = ([0.1, 0, 0], [0, 1, 0], [0.05, 0, 0])
        (rift.length, rift.width, rift.strength) = (0.5, 0.1, 1)
        direction.riftPunches.rifts[0] = rift
    }

    /// A catch over 1.5 s, as the director makes one: held for 0.7 s, then let go, its streaks all
    /// along; or one that spreads, broken as far in.
    static func catches(_ direction: inout Direction, seconds: Float, spreads: Bool) {
        var trails = SpeedTrails.Frame()
        (trails.amount, trails.share, trails.brake) = (1, 0.14, 1)
        (trails.release, trails.memory) = (0.7, 0.8)
        direction.speedTrails = trails
        guard spreads else {
            (direction.catching.edge, direction.catching.least) = (0.1, 0.07)
            direction.catching.movers = 0.2
            direction.catching.amount = min(seconds / 0.05, 1, max(0.8 - seconds, 0) / 0.1)
            return
        }
        guard seconds < 1.1 else { return }
        direction.freeze.amount = min(seconds / 0.06, 1, (1.1 - seconds) / 0.06)
        direction.freeze.place = SIMD3(0.4, 0.2, 0)
        (direction.freeze.reach, direction.freeze.speed) = (0.8, 1.1)
        (direction.freeze.least, direction.freeze.movers) = (0.07, 0.2)
        (direction.freeze.dims, direction.freeze.breaking) = (0.6, seconds < 0.7 ? 0 : 5)
    }

    /// Frames between forced strikes: a strike waits 0.12 s and lasts 0.35 to 1.05 s.
    static let strikeFrames = 90

    /// For lightning, a strike forced every `strikeFrames`: the bolt's rest is started over
    /// and a drop's burst queues a strike, which the director's cadence doesn't hold back as
    /// it does an accent's.
    static func excite(
        _ state: String, frame: Int, features: inout LiveFeatures, on renderer: FlockRenderer
    ) {
        hold(state, on: renderer)
        guard state == "lightning", frame % strikeFrames == 0 else { return }
        renderer.lightning = ChainLightning(seed: 1)
        renderer.lightning.step(
            dt: 0, weight: 1, burst: ChainLightning.bigBurst, accent: 0, pulse: 0,
            orbs: renderer.orbs.orbs, accentsAllowed: true)
    }

    /// What turns a state into its busy row: "sphere+busy" is the sphere's with a snare, four
    /// piano notes, a hat and a kick in every frame, as hard music has them at once, which no
    /// other row plays. Asked for by name in `VISUALIZER_PERF_STATES`; it isn't in `states`, so
    /// the ratchet has no row for it.
    static let busySuffix = "+busy"

    /// The state a row is of, less its suffix, and whether it's the busy one.
    static func parsed(_ state: String) -> (state: String, isBusy: Bool) {
        state.hasSuffix(busySuffix)
            ? (String(state.dropLast(busySuffix.count)), true) : (state, false)
    }

    /// The busy row's hits in the steer pass's uniforms, small enough that the flock keeps the
    /// state's own shape: what is timed is the code they run. A flash is up, as a hit or a note
    /// starts one (`FlashField`).
    static func busy(_ u: inout FlockUniforms) {
        let radius = FlockSpace.sphereRadius
        (u.snare, u.snareWay, u.snareAxis) = (
            SIMD4(0.1, 0.05, 0.3, 0.5), SIMD4(1, 0, 0, 1), SIMD4(0, 1, 0, 0.5)
        )
        u.notes = (
            SIMD4(0.3 * radius, 0, 0, 0.3), SIMD4(0, 0.3 * radius, 0, 0.3),
            SIMD4(-0.3 * radius, 0, 0, 0.3), SIMD4(0, 0, 0.3 * radius, 0.3)
        )
        u.noteShape = SIMD4(0, 0, 1, 0.1 * radius)
        u.hat = SIMD4(0.1, 1, 0.3, 0.05)
        u.flash = SIMD4(1, FlashField.cellsPerSecond, 0, 1)
        u.kickThrow = SIMD4(0.1, 0.05, 0, 1)
        u.kick = SIMD4(0.1, 0.05, 0.05, 0.5)
        // Two waves, a beat apart, mid-body and at its edge.
        u.kickWaves.0 = SIMD4(0, 0, 0, 0.4 * radius)
        u.kickWaves.1 = SIMD4(0.02, 0.15, 0.3, 1)
        u.kickWaves.2 = SIMD4(0, 0, 0, 0.9 * radius)
        u.kickWaves.3 = SIMD4(0.02, 0.15, 0.2, 1)
    }

    /// For a compression, the drop's hold started again each frame from the weight it has, so
    /// it gathers once and then holds, where the director's lets go after two bars. For a cannon
    /// and hard forms, a showing drawn whenever none is up.
    static func hold(_ state: String, on renderer: FlockRenderer) {
        switch state {
        case "compress": _ = renderer.director.macro.compress()
        case "cannon": renderer.director.cannon.always = true
        case "hardforms": renderer.director.hardForms.always = true
        default: break
        }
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
        ("kickwaves", { $0.kickWaves = FlockWaveShaders.uniform([]) }),
        ("thump", { ($0.kick.y, $0.kick.z) = (0, 0) }),
        ("snare", { $0.snare = .zero }),
        ("kickthrow", { $0.kickThrow = .zero }),
        ("hits", { ($0.notes, $0.snare) = ((.zero, .zero, .zero, .zero), .zero) }),
        ("rise", { $0.pulse = .zero }),
        ("release", { $0.release = .zero }),
        ("hat", { $0.hat = .zero }),
        ("breath", { $0.breath = .zero }),
        ("path", { $0.melodyPath = .zero }),
        ("limits", { $0.limits.y = 0 }),
        ("parts", { $0.parts.0.w = 0 }),
        ("onebody", { $0.oneBody.x = 0 }),
        ("organic", { $0.organicA.x = 0 }),
        ("thrown", { ($0.thrown, $0.thrownPull) = (SIMD4(0, 0, 0, 1), .zero) }),
        ("coil", { $0.organicG = .zero }),
        ("voice", { $0.voice.w = 0 }),
        ("stereo", { ($0.stereoSides.w, $0.stereoPan.w) = (0, 0) }),
        ("stereoshow", { ($0.stereoSide, $0.stereoLight) = (.zero, .zero) }),
        ("terrain", { ($0.terrainBend, $0.terrainWave.z) = (.zero, 0) }),
        ("fountain", { ($0.fountain, $0.fountainBody) = (.zero, .zero) }),
        ("firm", { $0.formFirm = .zero }),
        ("bend", { $0.formBend = .zero }),
    ]

    static func steerOff(_ name: String) -> ((inout FlockUniforms) -> Void)? {
        if name == "none" { return { _ in } }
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

    /// Frames a block runs, two of the sort's cycles, and the blocks each way a feature takes.
    static let steerFrames = 32
    static let steerBlocks = 4

    /// What switching each of `names` off saves the steer pass, mean GPU ms: blocks of
    /// `steerFrames` frames with nothing off and with the feature off, in the order none, off,
    /// off, none, `steerBlocks` of each, so the music's drift over the run cancels to first
    /// order, each block from the same particles: their buffers, in identity order, are
    /// copied before and put back after each. `none` measures the noise.
    static func steerCosts(
        _ names: [String], renderer: FlockRenderer, state: String,
        source: (Double) -> LiveFeatures, into target: MTLTexture, headroom: Float,
        time: inout Double, shaping: inout AudioShaping
    ) throws -> [(name: String, ms: Double)] {
        // The renderer's sort swaps its buffers, so they're taken afresh each time.
        func buffers() throws -> [MTLBuffer] {
            try renderer.restoreOrder()
            return [renderer.positions, renderer.velocities, renderer.previous, renderer.lights]
        }
        let copies = try buffers().map {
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
        try blit(buffers(), copies)
        var costs: [(name: String, ms: Double)] = []
        // What `VISUALIZER_PERF_WARM_OFF` keeps off, under each feature switched off here.
        let kept = renderer.steerUniforms
        var frame = 0
        func block(_ name: String) throws -> Double {
            let off = try #require(steerOff(name), "no steer feature \(name)")
            renderer.steerUniforms = { u in
                kept?(&u)
                off(&u)
            }
            renderer.passTimes = PassTimes()
            for _ in 0..<steerFrames {
                if state == "burst" && frame % 120 == 0 { renderer.fire(.burst) }
                var features = shaping.features(
                    live: source(time), mode: .live, smoothingSeconds: 0,
                    dt: 1 / FlockPerfTests.fps)
                excite(state, frame: frame, features: &features, on: renderer)
                frame += 1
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
            try blit(copies, buffers())
            return steer.reduce(0, +) / Double(max(steer.count, 1)) * 1000
        }
        for name in names {
            var saved = 0.0
            for _ in 0..<steerBlocks / 2 {
                saved += try block("none") - block(name) - block(name) + block("none")
            }
            costs.append((name, saved / Double(steerBlocks)))
        }
        return costs
    }

    // MARK: The ratchet

    /// How much slower than its recorded mean a row's mean GPU frame may be before the ratchet
    /// fails: twice the widest spread of three runs at one commit on mbp2021 (0.12 ms, 1.5%), and
    /// at least `floor`, which the owner set at 0.2 ms (ADR 0251): rows moved 0.05 to 0.1 ms
    /// between sessions on the same host.
    static let margin = 0.03
    static let floor = 0.2
    /// The same for the row's 95th percentile, which the frames the sort runs in set (ADR 0251):
    /// three runs at one commit on mbp2021 spread 0.18 ms (2.4%) at most, and 0.26 in one row
    /// whose run was slow throughout, so twice the first and at least about the second.
    static let p95Margin = 0.05
    static let p95Floor = 0.3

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

    /// A row's GPU frame: its mean and 95th percentile, ms.
    struct Frames {
        var ms: Double
        var p95: Double
    }

    /// The file's lines that aren't comments, as (model, row key, mean and p95 ms).
    static func baselineRows(_ text: String) throws -> [(model: String, key: String, ms: Frames)] {
        try text.split(separator: "\n").filter { !$0.hasPrefix("#") }.map { line in
            let fields = line.split(separator: "\t").map(String.init)
            let numbers = fields.count == 6 ? fields[4...5].compactMap(Double.init) : []
            try #require(numbers.count == 2, "bad line: \(line)")
            let ms = Frames(ms: numbers[0], p95: numbers[1])
            return (fields[0], fields[1...3].joined(separator: "\t"), ms)
        }
    }
}

/// Fails when a row of the lane's matrix draws slower on the GPU than its recorded mean or 95th
/// percentile by more than the margin, on this Mac's model. Runs only with `VISUALIZER_PERF_RATCHET` set, alone
/// on a quiet GPU: 1 checks, `record` writes this model's rows into
/// `.build/visualizer-perf/perf-lane.tsv`, which `scripts/perf-lane record` copies over the
/// checked-in baseline. A state with a slow row is timed once more at the end, and the second time
/// counts: something else on the Mac slowed two states by 40% once, and an hour went to it.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_RATCHET"] != nil),
    .serialized, .largeStack)
struct FlockPerfRatchet {
    @Test func noRowIsSlowerThanItsRecordedFrames() async throws {
        // Frames at the lane's headroom draw the accents from the first.
        try await FlockPipelines.accentsBuilt()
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
        var measured: [(key: String, ms: FlockPerfLane.Frames)] = []
        var gains: [String] = []
        let all = matrix.counts.flatMap { count in matrix.states.map { (count, $0) } }
        var again: [(Int, String)] = []
        for isAgain in [false, true] {
            for (count, state) in isAgain ? again : all {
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
                    let p95 = FlockPerfTests.p95(row.gpu) * 1000
                    let key = FlockPerfLane.key(state: state, count: count, size: size)
                    measured.append((key, FlockPerfLane.Frames(ms: ms, p95: p95)))
                    guard !recording else { continue }
                    guard let base = recorded[key] else {
                        Issue.record("\(model) has no recorded row for \(key)")
                        continue
                    }
                    let allowed = max(base.ms * FlockPerfLane.margin, FlockPerfLane.floor)
                    let p95Allowed = max(base.p95 * FlockPerfLane.p95Margin, FlockPerfLane.p95Floor)
                    let line = String(
                        format:
                            "ratchet %@: %.2f ms, p95 %.2f, against %.2f and %.2f recorded; worst %.2f, %ld over",
                        key, ms, p95, base.ms, base.p95, try #require(row.gpu.max()) * 1000,
                        FlockPerfTests.over(row.gpu))
                    print(line)
                    if !isAgain, ms > base.ms + allowed || p95 > base.p95 + p95Allowed {
                        print("slow, to be timed again: \(key)")
                        if again.last.map({ $0 != (count, state) }) ?? true {
                            again.append((count, state))
                        }
                        continue
                    }
                    #expect(ms <= base.ms + allowed, "\(line), mean more than \(allowed) ms slower")
                    #expect(
                        p95 <= base.p95 + p95Allowed,
                        "\(line), p95 more than \(p95Allowed) ms slower")
                    if ms < base.ms - allowed || p95 < base.p95 - p95Allowed { gains.append(line) }
                }
            }
        }
        if recording {
            func tsv(_ frames: FlockPerfLane.Frames) -> String {
                String(format: "%.2f\t%.2f", frames.ms, frames.p95)
            }
            let kept = rows.filter { $0.model != model }.map {
                "\($0.model)\t\($0.key)\t\(tsv($0.ms))"
            }
            let made = measured.map { "\(model)\t\($0.key)\t\(tsv($0.ms))" }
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

/// What the lane's matrix draws, as digests, so an experiment that should leave the picture as
/// it was can show it did (ADR 0251): for each state at 2M and the first size, after the same
/// warm-up, a digest of every fifth of 60 frames, which meets the sort's 16-step cycle at
/// twelve of its phases, and at the end of the particles' buffers and the slow trails, written
/// to `.build/visualizer-perf/picture-<label>.txt`. Two trees that draw the same write the
/// same file. Runs only with `VISUALIZER_PERF_PICTURE=<label>`.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_PICTURE"] != nil),
    .serialized, .largeStack)
struct FlockPerfPicture {
    /// FNV-1a over the bytes of `values`.
    static func digest<T>(_ values: [T]) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        values.withUnsafeBytes { bytes in
            for byte in bytes { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        }
        return String(hash, radix: 16)
    }

    @Test func drawTheMatrixAsDigests() async throws {
        let label = try #require(FlockPerfTests.environment["VISUALIZER_PERF_PICTURE"])
        // Frames at the lane's headroom draw the accents from the first.
        try await FlockPipelines.accentsBuilt()
        let matrix = FlockPerfLane.matrix
        let size = matrix.sizes[0]
        var report: [String] = []
        for state in FlockPerfTests.list("VISUALIZER_PERF_STATES", FlockPerfLane.states) {
            let (renderer, source) = try FlockPerfTests.warmed(state, count: 2_000_000)
            let target = try renderer.makeTarget(width: size.width, height: size.height)
            var shaping = AudioShaping()
            var time = 20.0
            var frames: [String] = []
            for index in 0..<60 {
                if state == "burst" && index % 120 == 0 { renderer.fire(.burst) }
                var features = shaping.features(
                    live: source(time), mode: .live, smoothingSeconds: 0,
                    dt: 1 / FlockPerfTests.fps)
                FlockPerfLane.excite(state, frame: index, features: &features, on: renderer)
                time += 1 / FlockPerfTests.fps
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / FlockPerfTests.fps),
                    headroom: matrix.headroom, on: commands)
                commands.commit()
                await commands.completed()
                #expect(commands.error == nil)
                if index % 5 == 4 { frames.append(Self.digest(try renderer.pixels(of: target))) }
            }
            let particles = [
                Self.digest(try renderer.readPositions()),
                Self.digest(try renderer.readVelocities()),
                Self.digest(try renderer.readPreviousPositions()),
                Self.digest(try renderer.readLights()),
                Self.digest(try renderer.readSlowTrails()),
            ]
            report.append("\(state) frames \(frames.joined(separator: " "))")
            report.append("\(state) particles \(particles.joined(separator: " "))")
        }
        try FileManager.default.createDirectory(
            at: FlockPerfTests.outputFolder, withIntermediateDirectories: true)
        try report.joined(separator: "\n").appending("\n").write(
            to: FlockPerfTests.outputFolder.appendingPathComponent("picture-\(label).txt"),
            atomically: true, encoding: .utf8)
    }
}
