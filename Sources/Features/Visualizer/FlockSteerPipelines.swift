import Choreography
import Foundation
import Log
import Metal

private let logger = moduleLogger()

/// The steer kernel's pipelines, one a `SteerKernel` (ADR 0284): the plain one, compiled before
/// the flock draws, and the others, compiled alongside through Metal's asynchronous
/// compiles, each filling its slot when it is done. A frame takes the ready one or hears that it
/// isn't ready, and never waits on a compile; the director picks only what `ready` holds. A
/// kernel that doesn't compile is logged as an error once and stays out of `ready` for good, as
/// the HDR accents do (ADR 0257): the flock draws on with the others.
///
/// `lock` guards `slots` and `ready`; the rest is immutable.
final class FlockSteerPipelines: @unchecked Sendable {
    /// Called once with a kernel's pipeline or why it didn't compile, on any thread.
    typealias Done = @Sendable (Result<MTLComputePipelineState, Error>) -> Void
    /// Starts a kernel's compile, calling `Done` when it ends: at once, or later on any thread.
    typealias Compile = @Sendable (SteerKernel, @escaping Done) -> Void

    private enum Slot {
        case compiling
        case built(MTLComputePipelineState)
        case failed
    }

    private let lock = NSLock()
    private var slots: [SteerKernel: Slot] = [:]
    private var readyKernels: Set<SteerKernel> = []
    private let report: @Sendable (String) -> Void

    /// Takes `plain`, the plain kernel's pipeline, and starts `compile` once for each of the
    /// others, in `SteerKernel.ordered`'s order. `report` hears a kernel that didn't compile.
    init(
        plain: MTLComputePipelineState, compile: Compile,
        report: @escaping @Sendable (String) -> Void = { logger.error("\($0, privacy: .public)") }
    ) {
        self.report = report
        let plainKernel = SteerKernel(.plain)
        let others = SteerKernel.ordered.filter { $0 != plainKernel }
        slots[plainKernel] = .built(plain)
        readyKernels = [plainKernel]
        for kernel in others { slots[kernel] = .compiling }
        for kernel in others {
            compile(kernel) { [self] made in finish(kernel, made) }
        }
    }

    /// The kernels whose pipelines are ready.
    var ready: Set<SteerKernel> { lock.withLock { readyKernels } }

    /// The kernels the director may count on (ADR 0363): those ready, and a pinned kernel that
    /// failed while the rebuilt forms' kernel with every guide, with its mingle's code or not
    /// as the pinned one, is ready, since `FlockPipelines.steer(for:)` steps with that one in
    /// its place. Without it a lone form whose pinned kernel failed would never be picked.
    var usable: Set<SteerKernel> {
        lock.withLock {
            readyKernels.union(
                slots.compactMap { kernel, slot in
                    guard case .failed = slot, kernel.pinned != nil,
                        readyKernels.contains(SteerKernel(kernel.variant, mingle: kernel.mingle))
                    else { return nil }
                    return kernel
                })
        }
    }

    /// How many kernels are ready and how many failed, for the frame journal (ADR 0423).
    var counts: (ready: Int, failed: Int) {
        lock.withLock {
            var failed = 0
            for case .failed in slots.values { failed += 1 }
            return (readyKernels.count, failed)
        }
    }

    /// Whether every kernel is ready: none compiling, none failed.
    var isComplete: Bool { lock.withLock { readyKernels.count == SteerKernel.all.count } }

    /// Whether no kernel still compiles: each is ready or failed.
    var isSettled: Bool {
        lock.withLock {
            !slots.values.contains {
                if case .compiling = $0 { return true }
                return false
            }
        }
    }

    /// The kernel's pipeline, or nil while it compiles or if it didn't.
    func pipeline(_ kernel: SteerKernel) -> MTLComputePipelineState? {
        lock.withLock {
            guard case .built(let pipeline) = slots[kernel] else { return nil }
            return pipeline
        }
    }

    private func finish(_ kernel: SteerKernel, _ made: Result<MTLComputePipelineState, Error>) {
        lock.withLock {
            guard case .compiling = slots[kernel] else {
                preconditionFailure("the steer kernel \(kernel) compiled twice")
            }
            switch made {
            case .success(let pipeline):
                slots[kernel] = .built(pipeline)
                readyKernels.insert(kernel)
            case .failure:
                slots[kernel] = .failed
            }
        }
        if case .failure(let error) = made, !(error is ReportedWithAnother) {
            report(
                "the steer kernel \(kernel.variant)\(kernel.pinned.map { " pinned to \($0)" } ?? "")"
                    + "\(kernel.mingle ? " with a mingle" : "") "
                    + "didn't compile, so the director never picks what needs it: \(error)")
        }
    }

    /// Compiles a kernel from `library` through Metal's asynchronous calls, which hand the
    /// compile to the system's compiler service, several at once, off every thread of the app.
    /// The rebuilt forms' kernels (ADR 0351, 0352, 0363), with every guide or pinned to one,
    /// and their mingle twins, come from `source` compiled again, with their macro, into a
    /// library of their own, once for all of them.
    static func compiler(device: MTLDevice, library: MTLLibrary, source: String) -> Compile {
        let compile = leanCompiler(device: device, library: library, source: source)
        return { kernel, done in compile(kernel, [], done) }
    }

    /// `compiler(device:library:source:)` for a kernel without the code of its idle features
    /// (ADR 0505). It compiles the rebuilt forms' library again, at the first of their kernels.
    static func leanCompiler(device: MTLDevice, library: MTLLibrary, source: String)
        -> FlockLeanSteers.Compile
    {
        let library = UncheckedLibrary(library: library)
        let rebuilt = SharedLibrary { made in
            device.makeLibrary(source: source, options: FlockPipelines.rebuiltOptions()) {
                library, error in
                made(
                    library.map { .success(UncheckedLibrary(library: $0)) }
                        ?? .failure(error ?? VisualizerError(description: "no rebuilt library")))
            }
        }
        return { kernel, idle, done in
            guard kernel.variant != .rebuilt else {
                rebuilt.use { made in
                    switch made {
                    case .success(let library): compile(kernel, idle, from: library, device, done)
                    case .failure(let error): done(.failure(error))
                    }
                }
                return
            }
            compile(kernel, idle, from: library, device, done)
        }
    }

    /// A library compiled once, on its first use, for every kernel that uses it: each hears it,
    /// at once if it's made, or when it is. If it didn't compile, the first to hear gets why,
    /// and the rest `ReportedWithAnother`, so the failure is reported once and every kernel
    /// from it is marked failed.
    ///
    /// `lock` guards `made`, `started`, `waiting` and `failureHeard`; `make` is immutable.
    private final class SharedLibrary: @unchecked Sendable {
        typealias Made = Result<UncheckedLibrary, Error>
        private let lock = NSLock()
        private let make: (@escaping @Sendable (Made) -> Void) -> Void
        private var made: Made?
        private var started = false
        private var waiting: [(Made) -> Void] = []
        private var failureHeard = false

        init(make: @escaping (@escaping @Sendable (Made) -> Void) -> Void) { self.make = make }

        func use(_ hear: @escaping (Made) -> Void) {
            let (start, ready): (Bool, Made?) = lock.withLock {
                if let made { return (false, heard(made)) }
                waiting.append(hear)
                defer { started = true }
                return (!started, nil)
            }
            if let ready { hear(ready) }
            if start { make { [self] made in finish(made) } }
        }

        private func finish(_ made: Made) {
            let heard = lock.withLock {
                self.made = made
                defer { waiting = [] }
                return waiting.map { ($0, self.heard(made)) }
            }
            for (hear, made) in heard { hear(made) }
        }

        /// What a kernel hears of `made`; called under the lock.
        private func heard(_ made: Made) -> Made {
            guard case .failure = made, failureHeard else {
                if case .failure = made { failureHeard = true }
                return made
            }
            return .failure(ReportedWithAnother())
        }
    }

    /// A failure already reported with another kernel's, of a library they share.
    private struct ReportedWithAnother: Error {}

    /// Compiles `kernel` without the code of `idle` from `library` through Metal's asynchronous
    /// calls.
    private static func compile(
        _ kernel: SteerKernel, _ idle: SteerIdle, from library: UncheckedLibrary,
        _ device: MTLDevice,
        _ done: @escaping Done
    ) {
        library.library.makeFunction(
            name: FlockPipelines.steerName,
            constantValues: FlockPipelines.steerConstants(kernel, idle: idle)
        ) { function, error in
            guard let function else {
                done(.failure(error ?? VisualizerError(description: "no steer function")))
                return
            }
            device.makeComputePipelineState(
                descriptor: FlockPipelines.steerDescriptor(function, device), options: []
            ) { pipeline, _, error in
                if let pipeline {
                    done(.success(pipeline))
                } else {
                    done(.failure(error ?? VisualizerError(description: "no steer pipeline")))
                }
            }
        }
    }

    /// A library, immutable once made, which Metal's header doesn't mark as sendable.
    struct UncheckedLibrary: @unchecked Sendable {
        let library: MTLLibrary
    }
}
