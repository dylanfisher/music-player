import Foundation
import Testing

/// A suite or test that runs on a thread with a 64 MB stack. Swift Testing runs a test on a
/// pool thread with 512 KB, and a debug build's `Director.step`, `onBeat` and `makeUniforms`
/// frames alone come to 425 KB (ADR 0288), so a test that steps the director or draws a frame
/// can overflow it with a stack guard crash that names nothing. The trait sends the test's
/// synchronous and nonisolated work there; a test on the main actor stays on main, whose stack
/// is 8 MB. Before macOS 15, which has no task executors, the test runs where it would. It also
/// holds a place at `TestGate.shared` while it runs, so a run's many tests don't all have their
/// renderers on the GPU at once.
public struct LargeStackTrait: SuiteTrait, TestTrait, TestScoping {
    public let isRecursive = true

    public func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        // A suite's own scope runs nothing but its tests'; only a test case takes a place.
        guard testCase != nil else { return try await run(function) }
        try await TestGate.shared.holding { try await run(function) }
    }

    private func run(_ function: @Sendable () async throws -> Void) async throws {
        guard #available(macOS 15, *) else { return try await function() }
        try await withTaskExecutorPreference(LargeStackExecutor.shared) { try await function() }
    }
}

extension Trait where Self == LargeStackTrait {
    public static var largeStack: LargeStackTrait { LargeStackTrait() }
}

/// Runs each job on a thread of its own with a 64 MB stack. The stack is reserved, not
/// committed. Sendable because it holds no state: nothing here needs a lock.
@available(macOS 15, *)
final class LargeStackExecutor: TaskExecutor, @unchecked Sendable {
    static let shared = LargeStackExecutor()

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        let thread = Thread { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
        thread.stackSize = 64 << 20
        thread.start()
    }
}
