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
    var rawValue: UInt8

    /// The piano's notes and the melody's path.
    static let notes = SteerIdle(rawValue: 1)
    /// The snare's throw. The hat stays in every kernel, on in most busy music.
    static let drums = SteerIdle(rawValue: 2)
    /// The mirror, the lightning, the species' populations, the flock's hold on itself and the
    /// travelling kick, off by default, so a snare doesn't bring its code in. The filaments and
    /// the species, on through calm music, stay in every kernel, and a macro-event too.
    static let rare = SteerIdle(rawValue: 4)
    /// The older formations (ADR 0248).
    static let forms = SteerIdle(rawValue: 8)

    /// The voice's figure and the stereo image, apart from the notes, since a wide mix is on
    /// far longer than a piano plays.
    static let sides = SteerIdle(rawValue: 16)

    /// Not a group: the kernel runs over the body's particles alone, by `PackedFlock`'s list.
    static let packed = SteerIdle(rawValue: 32)

    /// Every group, in the order of the kernel's constants from `steerNotes`.
    static let groups: [SteerIdle] = [.notes, .drums, .rare, .forms, .sides]

    init(rawValue: UInt8) { self.rawValue = rawValue }

    /// The groups idle in `u`, each by its own features alone, so a kernel has 31 lean ones at
    /// most and 32 over `packed`, each compiled when a frame first asks. Some looks' own code the
    /// compiler rounds otherwise by a unit in the last place without a group's (ADR 0536).
    init(_ u: FlockUniforms) {
        self = []
        let notes = [u.notes.0, u.notes.1, u.notes.2, u.notes.3]
        if notes.allSatisfy({ $0.w <= 0 }), u.melodyPath.w <= 0 { insert(.notes) }
        if u.voice.w <= 0, max(u.voiceShape.w, u.spoken.1.w) <= 0,
            u.stereoSides.w <= 0, u.stereoSide.w == 0,
            u.stereoLight.x <= 0,
            u.stereoLight.y <= 0, u.stereoLight.z == 0
        {
            insert(.sides)
        }
        if u.snare.x == 0, u.snare.y == 0, u.snare.z <= 0 { insert(.drums) }
        if u.fold.x <= 0, u.lightning.x <= 0, u.population.x <= 0, u.selfHold.x <= 0,
            u.kickTravel.x <= 0
        {
            insert(.rare)
        }
        if u.form == .zero { insert(.forms) }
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
    typealias Compile =
        @Sendable (SteerKernel, SteerIdle, @escaping FlockSteerPipelines.Done) -> Void

    private struct Key: Hashable {
        var kernel: SteerKernel
        var idle: SteerIdle
    }

    private let kernels: KernelsOnAsk<Key>

    /// `report` hears a kernel that didn't compile.
    init(
        waits: Bool = false, compile: @escaping Compile,
        report: @escaping @Sendable (String) -> Void = { logger.error("\($0, privacy: .public)") }
    ) {
        kernels = KernelsOnAsk(
            waits: waits, compile: { compile($0.kernel, $0.idle, $1) },
            report: { key, error in
                report(
                    "the steer kernel \(key.kernel) without \(key.idle) didn't compile, so its "
                        + "frames step with the whole one: \(error)")
            })
    }

    /// `kernel` without the code of `idle`, or nil while it compiles, which the first call
    /// starts, or if it didn't.
    func pipeline(_ kernel: SteerKernel, _ idle: SteerIdle) -> MTLComputePipelineState? {
        kernels.pipeline(Key(kernel: kernel, idle: idle))
    }
}
