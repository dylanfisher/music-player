import Foundation

/// A counting gate: at most `limit` holders at once, the rest waiting in the order they came.
/// `.largeStack` takes one for each test it runs, so only that many tests that draw frames have
/// their renderers' buffers on the GPU at one time (ADR 0341).
actor TestGate {
    /// Every test the trait scopes shares this one. TEST_GPU_PLACES sets its places, fewer where
    /// many at once have hung the GPU (scripts/test).
    static let shared = TestGate(
        limit: ProcessInfo.processInfo.environment["TEST_GPU_PLACES"].flatMap(Int.init)
            ?? TestGate.defaultLimit)

    /// Sixteen, about the cores: eight made a full run 65% slower and 32 bounded the buffers
    /// little (ADR 0341).
    static let defaultLimit = 16

    private let limit: Int
    private var held = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) {
        precondition(limit > 0, "a gate of \(limit)")
        self.limit = limit
    }

    func acquire() async {
        if held < limit {
            held += 1
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Hands the place to the longest waiter, or frees it.
    func release() {
        if waiting.isEmpty {
            held -= 1
        } else {
            waiting.removeFirst().resume()
        }
    }

    /// Runs `body` holding a place.
    func holding<T: Sendable>(_ body: @Sendable () async throws -> T) async rethrows -> T {
        await acquire()
        do {
            let value = try await body()
            release()
            return value
        } catch {
            release()
            throw error
        }
    }
}
