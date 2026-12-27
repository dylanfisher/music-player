import Choreography
import Foundation
import Log
import Metal

private let logger = moduleLogger()

/// The groups of the steer kernel's features idle in a frame (ADR 0505), whose code it can step
/// without. Code a frame never runs still takes the kernel's registers: with all of it in, about
/// 460 bytes of each particle's values went out to memory and back. A group is idle only while
/// the uniforms switch every one of its features off, so leaving its code out changes nothing.
struct SteerIdle: OptionSet, Hashable, Sendable {
    var rawValue: UInt16

    /// The piano's notes and the melody's path.
    static let notes = SteerIdle(rawValue: 1)
    /// The snare's throw. The hat stays in every kernel, on in most busy music.
    static let drums = SteerIdle(rawValue: 2)
    /// The mirror, the lightning and a macro-event: each on for a few moments of a song, so a snare
    /// doesn't bring their code in.
    static let rare = SteerIdle(rawValue: 4)
    /// The older formations (ADR 0248).
    static let forms = SteerIdle(rawValue: 8)

    /// The stereo image, apart from the notes, since a wide mix is on far longer than a piano
    /// plays.
    static let sides = SteerIdle(rawValue: 16)

    /// What a build or its drop brings: the second mass, the escape field and the particles that
    /// take their speed back for a hit.
    static let builds = SteerIdle(rawValue: 32)

    /// What most songs never switch on (ADR 0620): the spoken body, the stereo sides' pull, the
    /// species' populations, the flock's hold on itself, the travelling kick and the grain.
    static let seldom = SteerIdle(rawValue: 64)

    /// The filaments, which a look without shapes has past `FlockRenderer.grainCount` particles.
    static let filaments = SteerIdle(rawValue: 128)

    /// The palettes' own colors, idle where the track's scheme gives all of the color, within a
    /// thousandth.
    static let ownColors = SteerIdle(rawValue: 512)

    /// The order a new form spreads in (ADR 0639), idle but in a mingle it runs in: at Spreading Form 0
    /// a mingle's kernel is as it was.
    static let spread = SteerIdle(rawValue: 1024)

    /// The older formations' sheets and columns, on for minutes in the looks that have them.
    static let columns = SteerIdle(rawValue: 4096)

    /// A drop's release or a crash's, which rings from one crash into the next.
    static let release = SteerIdle(rawValue: 8192)

    /// The pulse's lumps, on throughout a song too quick for its whole body to swell.
    static let lumps = SteerIdle(rawValue: 16384)

    /// A scheme's hues by heading.
    static let hues = SteerIdle(rawValue: 32768)

    /// The voice's figure, its light and its puffs' room, on through most of a sung song, so it
    /// doesn't bring the code of `seldom` in.
    static let voice = SteerIdle(rawValue: 2048)

    /// Not a group: the kernel runs over the body's particles alone, by `PackedFlock`'s list.
    static let packed = SteerIdle(rawValue: 256)

    /// Every group, in the order of the kernel's constants from `steerNotes`.
    static let groups: [SteerIdle] = [
        .notes, .drums, .rare, .forms, .sides, .builds, .seldom, .filaments, .ownColors,
        .spread, .voice, .columns, .release, .lumps, .hues,
    ]

    init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The groups idle in `u`, each by its own features alone, so a kernel has 32,767 lean ones at
    /// most and 32,768 over `packed`, each compiled when a frame first asks; a song asks for 35 to 65
    /// in all. Some looks' own code the compiler rounds otherwise by a unit in the last place
    /// without a group's (ADR 0536).
    init(_ u: FlockUniforms) {
        self = []
        let notes = [u.notes.0, u.notes.1, u.notes.2, u.notes.3]
        if notes.allSatisfy({ $0.w <= 0 }), u.melodyPath.w <= 0 { insert(.notes) }
        if u.stereoSide.w == 0, u.stereoLight.x <= 0, u.stereoLight.y <= 0,
            u.stereoLight.z == 0
        {
            insert(.sides)
        }
        if u.snare.x == 0, u.snare.y == 0, u.snare.z <= 0 { insert(.drums) }
        if u.fold.x <= 0, u.lightning.x <= 0, u.macro.x <= 0 { insert(.rare) }
        if u.breath.z == 0, u.breath.w == 0 { insert(.lumps) }
        if u.strands.6.w <= 0, u.strands.0.x <= 0, u.densityDrag.y <= 0 { insert(.builds) }
        if u.scheme.9.x <= 0 { insert(.hues) }
        if u.release.x <= 0 { insert(.release) }
        if u.form.x <= 0, u.form.w <= 0 { insert(.columns) }
        if u.spoken.1.w <= 0, u.stereoSides.w <= 0, u.population.x <= 0, u.selfHold.x <= 0,
            u.kickTravel.x <= 0, u.draw.w <= 0
        {
            insert(.seldom)
        }
        if max(u.voice.w, u.voiceShape.w, u.voiceLit.0.w) <= 0 { insert(.voice) }
        if u.fine.z == 0 { insert(.filaments) }
        if u.scheme.0.w >= 0.999 { insert(.ownColors) }
        if u.form == .zero { insert(.forms) }
        if u.minglePatch.1.w <= 0 { insert(.spread) }
    }
}

/// The kinds a frame's two shape slots hold, in either order, for a kernel without the code of
/// any other: a change from one shape to another swaps the slots halfway through.
struct ShapePair: Hashable, Sendable {
    var (low, high): (UInt32, UInt32)

    /// `u`'s, nil where `kernel` has no shapes' code, or one kind's alone already.
    init?(_ u: FlockUniforms, in kernel: SteerKernel) {
        switch kernel.variant {
        case .plain, .helix, .sphere, .knot, .landscape: return nil
        case .shapes, .music, .field, .musicField, .fieldOnly, .rebuilt: break
        }
        guard kernel.pinned == nil else { return nil }
        self.init(UInt32(u.shapeKinds.x + 0.5), UInt32(u.shapeKinds.z + 0.5))
    }

    init(_ one: ShapeKind, _ other: ShapeKind) {
        self.init(UInt32(one.rawValue), UInt32(other.rawValue))
    }

    private init(_ one: UInt32, _ other: UInt32) {
        (low, high) = (min(one, other), max(one, other))
    }
}

/// A steer kernel without the code of `idle`, nor of any shape but `pair`'s.
struct LeanSteer: Hashable, Sendable {
    var kernel: SteerKernel
    var idle: SteerIdle
    var pair: ShapePair?

    var constants: MTLFunctionConstantValues {
        FlockPipelines.steerConstants(kernel, idle: idle, pair: pair)
    }
}

extension SteerIdle {
    /// The constants of the groups whose code is in helpers that other kernels share: those set
    /// none, and have all of it.
    static let lumpsIndex = 19
    static let shared = """
        constant bool steerRarePicked [[function_constant(8)]];
        constant bool steerBuildsPicked [[function_constant(11)]];
        constant bool steerSeldomPicked [[function_constant(12)]];
        constant bool steerOwnColorsPicked [[function_constant(14)]];
        constant bool steerVoicePicked [[function_constant(16)]];
        constant bool steerReleasePicked [[function_constant(18)]];
        constant bool steerLumpsPicked [[function_constant(\(lumpsIndex))]];
        constant bool steerHuesPicked [[function_constant(20)]];
        constant bool steerRare = is_function_constant_defined(steerRarePicked)
            ? steerRarePicked : true;
        constant bool steerBuilds = is_function_constant_defined(steerBuildsPicked)
            ? steerBuildsPicked : true;
        constant bool steerSeldom = is_function_constant_defined(steerSeldomPicked)
            ? steerSeldomPicked : true;
        constant bool steerOwnColors = is_function_constant_defined(steerOwnColorsPicked)
            ? steerOwnColorsPicked : true;
        constant bool steerVoice = is_function_constant_defined(steerVoicePicked)
            ? steerVoicePicked : true;
        constant bool steerRelease = is_function_constant_defined(steerReleasePicked)
            ? steerReleasePicked : true;
        constant bool steerLumps = is_function_constant_defined(steerLumpsPicked)
            ? steerLumpsPicked : true;
        constant bool steerHues = is_function_constant_defined(steerHuesPicked)
            ? steerHuesPicked : true;

        """

    /// The groups whose code is in those helpers.
    static let inHelpers: SteerIdle = [
        .rare, .builds, .seldom, .ownColors, .voice, .release, .lumps, .hues,
    ]

    /// Their constants, by index: 1 for a group whose code is in the kernel.
    var helpersCode: [Int: UInt32] {
        var code: [Int: UInt32] = [:]
        for (index, group) in Self.groups.enumerated() where Self.inHelpers.contains(group) {
            code[FlockPipelines.steerIdleIndex + index] = contains(group) ? 0 : 1
        }
        return code
    }
}

/// The step's kernels beside the steer that share its helpers and run without the code idle in
/// them, each compiled the first time a frame has its set (ADR 0505).
struct LeanSteps: Sendable {
    /// Those a particle's light and forces take long enough in to gain by it.
    static let kernels: [FlockOptionalKernel] = [.swimParticles, .temperParticles]

    private let made: [FlockOptionalKernel: KernelsOnAsk<SteerIdle>]

    /// `compile` as `KernelsOnAsk` takes it, for the kernel by that name.
    init(waits: Bool = false, compile: (String) -> KernelsOnAsk<SteerIdle>.Compile) {
        made = Dictionary(
            uniqueKeysWithValues: Self.kernels.map { kernel in
                let name = kernel.rawValue
                let kernels = KernelsOnAsk<SteerIdle>(waits: waits, compile: compile(name)) {
                    idle, error in
                    logger.error(
                        """
                        \(name, privacy: .public) without \(idle.rawValue, privacy: .public) didn't \
                        compile, so the whole one runs: \(error, privacy: .public)
                        """)
                }
                return (kernel, kernels)
            })
    }

    /// `kernel` without the code idle in `u`, or nil while it compiles, if it failed, or for one
    /// that is always whole.
    func pipeline(_ kernel: FlockOptionalKernel, _ u: FlockUniforms) -> MTLComputePipelineState? {
        made[kernel]?.pipeline(SteerIdle(u).intersection(.inHelpers))
    }
}

extension FlockRenderer {
    /// The shaders' function `name`, or why there's none. One that shares helpers with the steer
    /// has `SteerIdle.shared`'s constants, which Metal builds only from a set of values, here none.
    static func function(_ name: String, in library: MTLLibrary) throws -> MTLFunction {
        guard let made = library.makeFunction(name: name) else {
            throw VisualizerError(description: "The visualizer's shaders have no \(name).")
        }
        guard !made.functionConstantsDictionary.isEmpty else { return made }
        return try library.makeFunction(name: name, constantValues: MTLFunctionConstantValues())
    }
}

/// Kernels each compiled the first time a frame asks for it, by `Key`. A frame never waits: it
/// does without until the kernel is ready, or for good if it doesn't compile, which is reported
/// once. For tests and tools a set that `waits` holds a frame that asks while another thread
/// compiles, or which kernel stepped a flock, and its last bits (ADR 0569), would hang on when
/// another test asked.
///
/// `lock` guards `slots`; the rest is immutable.
final class KernelsOnAsk<Key: Hashable & Sendable>: @unchecked Sendable {
    /// Starts a kernel's compile, calling `Done` when it ends: at once, or later on any thread.
    typealias Compile = @Sendable (Key, @escaping FlockSteerPipelines.Done) -> Void

    private enum Slot {
        case compiling
        case built(MTLComputePipelineState)
        case failed

        var pipeline: MTLComputePipelineState? {
            guard case .built(let pipeline) = self else { return nil }
            return pipeline
        }
    }

    private let lock = NSCondition()
    private var slots: [Key: Slot] = [:]
    private let compile: Compile
    private let report: @Sendable (Key, Error) -> Void

    private let waits: Bool

    /// `report` hears a kernel that didn't compile.
    init(
        waits: Bool = false, compile: @escaping Compile,
        report: @escaping @Sendable (Key, Error) -> Void
    ) {
        self.waits = waits
        self.compile = compile
        self.report = report
    }

    /// The kernel, or nil while it compiles, which the first call starts, or if it didn't.
    func pipeline(_ key: Key) -> MTLComputePipelineState? {
        let known: Slot? = lock.withLock {
            defer { if slots[key] == nil { slots[key] = .compiling } }
            return slots[key]
        }
        guard known == nil else {
            return lock.withLock {
                while waits, case .compiling = slots[key] { lock.wait() }
                return slots[key]?.pipeline
            }
        }
        compile(key) { [self] made in
            switch made {
            case .success(let pipeline): set(key, .built(pipeline))
            case .failure(let error):
                set(key, .failed)
                report(key, error)
            }
        }
        return lock.withLock { slots[key]?.pipeline }
    }

    /// The built kernel `rank` puts highest, nil if it gives every one none.
    func closest(_ rank: (Key) -> Int?) -> MTLComputePipelineState? {
        lock.withLock {
            slots.compactMap { key, slot in
                slot.pipeline.flatMap { made in rank(key).map { ($0, made) } }
            }
            .max { $0.0 < $1.0 }?.1
        }
    }

    private func set(_ key: Key, _ slot: Slot) {
        lock.withLock {
            slots[key] = slot
            lock.broadcast()
        }
    }
}

extension KernelsOnAsk {
    /// The kernel `name` of `library` with the function constants of `code`, named for a capture and
    /// the perf lane's table.
    static func build(
        _ name: String, _ code: [Int: UInt32], _ device: MTLDevice, _ library: MTLLibrary
    ) throws -> MTLComputePipelineState {
        try device.makeComputePipelineState(
            descriptor: descriptor(
                library.makeFunction(
                    name: name, constantValues: FlockPipelines.steerValues(code))),
            options: [], reflection: nil)
    }

    private static func descriptor(_ function: MTLFunction) -> MTLComputePipelineDescriptor {
        let descriptor = MTLComputePipelineDescriptor()
        descriptor.label = function.name
        descriptor.computeFunction = function
        return descriptor
    }

    /// Compiles `name` from `library`, each key by its `code`, before it returns, for tests and
    /// tools.
    static func now(
        _ name: String, _ device: MTLDevice, _ library: MTLLibrary,
        code: @escaping @Sendable (Key) -> [Int: UInt32]
    ) -> Compile {
        let library = FlockSteerPipelines.UncheckedLibrary(library: library)
        return { key, done in
            done(Result { try build(name, code(key), device, library.library) })
        }
    }

    /// The same through Metal's asynchronous calls, off every thread of the app.
    static func alongside(
        _ name: String, _ device: MTLDevice, _ library: MTLLibrary,
        code: @escaping @Sendable (Key) -> [Int: UInt32]
    ) -> Compile {
        let library = FlockSteerPipelines.UncheckedLibrary(library: library)
        return { key, done in
            library.library.makeFunction(
                name: name, constantValues: FlockPipelines.steerValues(code(key))
            ) {
                function, error in
                guard let function else {
                    done(.failure(error ?? VisualizerError(description: "no \(name)")))
                    return
                }
                device.makeComputePipelineState(descriptor: descriptor(function), options: []) {
                    pipeline, _, error in
                    done(
                        pipeline.map { .success($0) }
                            ?? .failure(error ?? VisualizerError(description: "no \(name)")))
                }
            }
        }
    }
}

/// The steer kernels without the code of a frame's idle features (ADR 0505). The frame steps
/// with the whole kernel until the lean one is ready, or for good if it doesn't compile.
struct FlockLeanSteers: Sendable {
    /// Starts the compile of a kernel without the code of the groups, calling `Done` when it
    /// ends: at once, or later on any thread.
    typealias Compile = @Sendable (LeanSteer, @escaping FlockSteerPipelines.Done) -> Void

    private let kernels: KernelsOnAsk<LeanSteer>

    /// `report` hears a kernel that didn't compile.
    init(
        waits: Bool = false, compile: @escaping Compile,
        report: @escaping @Sendable (String) -> Void = { logger.error("\($0, privacy: .public)") }
    ) {
        kernels = KernelsOnAsk(
            waits: waits, compile: compile,
            report: { key, error in
                report(
                    "the steer kernel \(key.kernel) without \(key.idle) didn't compile, so its "
                        + "frames step with the whole one: \(error)")
            })
    }

    /// `kernel` without the code of `idle`, and of every shape but `pair`'s, or nil while it
    /// compiles, which the first call starts, or if it didn't.
    func pipeline(
        _ kernel: SteerKernel, _ idle: SteerIdle, pair: ShapePair? = nil
    ) -> MTLComputePipelineState? {
        kernels.pipeline(LeanSteer(kernel: kernel, idle: idle, pair: pair))
    }

    /// While that compiles, the built one without the code of the most of `idle`'s groups, over the
    /// same particles and with the shapes of `pair`, or nil if there is none.
    func closest(
        _ kernel: SteerKernel, _ idle: SteerIdle, pair: ShapePair? = nil
    ) -> MTLComputePipelineState? {
        kernels.closest { key in
            key.kernel == kernel && idle.isSuperset(of: key.idle)
                && (key.pair == nil || key.pair == pair)
                && key.idle.contains(.packed) == idle.contains(.packed)
                ? key.idle.rawValue.nonzeroBitCount : nil
        }
    }
}
