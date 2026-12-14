import Choreography
import Foundation
import Log
import Metal

private let logger = moduleLogger()

/// The steer kernel's pipelines, one a `SteerKernel` (ADR 0284): the plain one, compiled before
/// the flock draws, and the other nineteen, compiled alongside through Metal's asynchronous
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

    /// Whether every kernel is ready: none compiling, none failed.
    var isComplete: Bool { lock.withLock { readyKernels.count == SteerKernel.all.count } }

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
        if case .failure(let error) = made {
            report(
                "the steer kernel \(kernel.variant)\(kernel.mingle ? " with a mingle" : "") "
                    + "didn't compile, so the director never picks what needs it: \(error)")
        }
    }

    /// Compiles a kernel from `library` through Metal's asynchronous calls, which hand the
    /// compile to the system's compiler service, several at once, off every thread of the app.
    /// The rebuilt forms' kernel (ADR 0351, 0352) first compiles `source` again, with their
    /// macro, into a library of its own.
    static func compiler(device: MTLDevice, library: MTLLibrary, source: String) -> Compile {
        let library = UncheckedLibrary(library: library)
        return { kernel, done in
            guard kernel.variant != .rebuilt else {
                device.makeLibrary(source: source, options: FlockPipelines.rebuiltOptions()) {
                    rebuilt, error in
                    guard let rebuilt else {
                        done(.failure(error ?? VisualizerError(description: "no rebuilt library")))
                        return
                    }
                    compile(kernel, from: UncheckedLibrary(library: rebuilt), device, done)
                }
                return
            }
            compile(kernel, from: library, device, done)
        }
    }

    /// Compiles `kernel` from `library` through Metal's asynchronous calls.
    private static func compile(
        _ kernel: SteerKernel, from library: UncheckedLibrary, _ device: MTLDevice,
        _ done: @escaping Done
    ) {
        library.library.makeFunction(
            name: FlockPipelines.steerName,
            constantValues: FlockPipelines.steerConstants(kernel)
        ) { function, error in
            guard let function else {
                done(.failure(error ?? VisualizerError(description: "no steer function")))
                return
            }
            device.makeComputePipelineState(function: function) { pipeline, error in
                if let pipeline {
                    done(.success(pipeline))
                } else {
                    done(.failure(error ?? VisualizerError(description: "no steer pipeline")))
                }
            }
        }
    }

    /// A library, immutable once made, which Metal's header doesn't mark as sendable.
    private struct UncheckedLibrary: @unchecked Sendable {
        let library: MTLLibrary
    }
}
