import Foundation
import Metadata

/// The maps being made, one for each file as its stamp describes it, so every ask for a file
/// while its map is made waits for that one map (ADR 0421). When the last ask is cancelled, a
/// map whose fetch has ended, and whose deep map isn't stored yet, runs on to its store as a
/// straggler, its layers' read stopped, and ends there; at most one does at a time. Any other
/// is cancelled, and the last ask waits for it to stop. Safe to use from any thread; `flying`
/// is guarded by `lock`.
final class MapFlights: @unchecked Sendable {
    /// What an ask found: a map it waits for, or one that is ending, which it waits out
    /// before it looks again.
    enum Joined {
        case started(Flight, UUID)
        case joined(Flight, UUID)
        case ending(Flight)
    }

    private struct Key: Hashable {
        var path: String
        var stamp: FileStamp
    }

    private let lock = NSLock()
    private var flying: [Key: Flight] = [:]
    private let stragglers = Stragglers()

    /// Joins the map of `path` being made, or starts one, which `start` runs; the ask is
    /// counted in until it leaves. `first` hears the latest part at once and each after it,
    /// and `progress` each share.
    func join(
        path: String, stamp: FileStamp, progress: @escaping @Sendable (Double) -> Void,
        first: @escaping @Sendable (SongMap) -> Void, start: (Flight) -> Task<Void, Never>
    ) -> Joined {
        let key = Key(path: path, stamp: stamp)
        let (joined, new): (Joined, Flight?) = lock.withLock {
            if let flight = flying[key] {
                guard let id = flight.join(progress: progress, first: first) else {
                    return (.ending(flight), nil)
                }
                return (.joined(flight, id), nil)
            }
            let flight = Flight(stragglers: stragglers)
            flying[key] = flight
            // A new flight is open, so its first ask always joins.
            return (.started(flight, flight.join(progress: progress, first: first)!), flight)
        }
        new?.start(start(new!))
        return joined
    }

    /// Ends `flight`, the map of `path` as `stamp` describes it, with `result`.
    func land(
        _ flight: Flight, path: String, stamp: FileStamp, _ result: Result<SongMap, any Error>
    ) {
        lock.withLock {
            let key = Key(path: path, stamp: stamp)
            if flying[key] === flight { flying[key] = nil }
        }
        flight.land(result)
    }

    /// Whether a skipped map runs on now. `running` is guarded by `lock`.
    final class Stragglers: @unchecked Sendable {
        /// Skipped maps that may run on at once.
        static let most = 1

        private let lock = NSLock()
        private var running = 0

        /// Takes a place for a straggler, false when none is left.
        func claim() -> Bool {
            lock.withLock {
                guard running < Self.most else { return false }
                running += 1
                return true
            }
        }

        func release() { lock.withLock { running -= 1 } }

        var count: Int { lock.withLock { running } }
    }

    /// Straggling maps running now.
    var stragglerCount: Int { stragglers.count }

    /// The asks waiting for a map, over every map being made.
    var waitingCount: Int {
        lock.withLock { flying.values.reduce(0) { $0 + $1.waitingCount } }
    }

    /// One map being made and the asks waiting for it. Every field is guarded by `lock`.
    final class Flight: @unchecked Sendable {
        private struct Waiter {
            var progress: (@Sendable (Double) -> Void)?
            var first: (@Sendable (SongMap) -> Void)?
            var done: CheckedContinuation<SongMap, any Error>?
            /// Cancelled: it hears nothing more, and waits only for a cancelled map to stop.
            var left = false
        }

        private let lock = NSLock()
        private let stragglers: Stragglers
        private var waiters: [UUID: Waiter] = [:]
        /// The last part handed on, which an ask that joins later hears first.
        private var latest: SongMap?
        private var fetched = false
        private var deepStored = false
        private var straggling = false
        /// No ask joins once the last has left.
        private var closed = false
        private var cancelled = false
        private var work: Task<Void, Never>?
        private var stopLayers: () -> Void = {}
        private var result: Result<SongMap, any Error>?
        private var endings: [CheckedContinuation<Void, Never>] = []

        init(stragglers: Stragglers) {
            self.stragglers = stragglers
        }

        /// The asks that haven't left.
        var waitingCount: Int { lock.withLock { waiters.values.filter { !$0.left }.count } }

        /// Counts an ask in, nil once the map is ending, handing it the latest part.
        fileprivate func join(
            progress: @escaping @Sendable (Double) -> Void,
            first: @escaping @Sendable (SongMap) -> Void
        ) -> UUID? {
            let joined: (UUID, SongMap?)? = lock.withLock {
                guard !closed, result == nil else { return nil }
                let id = UUID()
                waiters[id] = Waiter(progress: progress, first: first)
                return (id, latest)
            }
            if let handed = joined?.1 { first(handed) }
            return joined?.0
        }

        fileprivate func start(_ task: Task<Void, Never>) {
            let cancel = lock.withLock {
                work = task
                return cancelled
            }
            if cancel { task.cancel() }
        }

        /// The map, for the ask `id`. A cancel leaves (see the type).
        func wait(_ id: UUID) async throws -> SongMap {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { done in
                    let now: Result<SongMap, any Error>? = lock.withLock {
                        if let result { return result }
                        guard waiters[id] != nil else { return .failure(CancellationError()) }
                        waiters[id]?.done = done
                        return nil
                    }
                    if let now { done.resume(with: now) }
                }
            } onCancel: {
                leave(id)
            }
        }

        /// The ask `id` was cancelled.
        private func leave(_ id: UUID) {
            var resume: CheckedContinuation<SongMap, any Error>?
            var cancelWork = false
            var stop: () -> Void = {}
            lock.withLock {
                guard var waiter = waiters[id], !waiter.left, result == nil else { return }
                waiter.left = true
                waiter.progress = nil
                waiter.first = nil
                let othersWait = waiters.contains { $0.key != id && !$0.value.left }
                if !othersWait {
                    closed = true
                    if fetched, !deepStored, stragglers.claim() {
                        straggling = true
                        stop = stopLayers
                    } else {
                        cancelled = true
                        cancelWork = true
                    }
                }
                if cancelWork {
                    // The last ask waits for the map to stop, so it leaves no copy behind.
                    waiters[id] = waiter
                } else {
                    waiters[id] = nil
                    resume = waiter.done
                }
            }
            resume?.resume(throwing: CancellationError())
            stop()
            if cancelWork { lock.withLock { work }?.cancel() }
        }

        /// Waits until the map has ended.
        func ended() async {
            await withCheckedContinuation { ending in
                let now = lock.withLock {
                    guard result == nil else { return true }
                    endings.append(ending)
                    return false
                }
                if now { ending.resume() }
            }
        }

        /// The file's bytes are local now, fetched or not.
        func fetchEnded() { lock.withLock { fetched = true } }

        /// `stop` stops the layers' read, at once if the map already straggles.
        func layers(stop: @escaping () -> Void) {
            let now = lock.withLock {
                stopLayers = stop
                return straggling
            }
            if now { stop() }
        }

        /// The deep map is made and being stored; false when the map straggles, which then
        /// ends at the store.
        func deepMapStored() -> Bool {
            lock.withLock {
                deepStored = true
                return !straggling
            }
        }

        func hand(_ map: SongMap) {
            let listeners = lock.withLock {
                latest = map
                return waiters.values.compactMap(\.first)
            }
            for first in listeners { first(map) }
        }

        func progress(_ share: Double) {
            let listeners = lock.withLock { waiters.values.compactMap(\.progress) }
            for progress in listeners { progress(share) }
        }

        fileprivate func land(_ result: Result<SongMap, any Error>) {
            let (waiting, ending, straggled) = lock.withLock {
                self.result = result
                defer {
                    waiters = [:]
                    endings = []
                }
                return (waiters.values.map { ($0.done, $0.left) }, endings, straggling)
            }
            if straggled { stragglers.release() }
            for (done, left) in waiting {
                if left {
                    done?.resume(throwing: CancellationError())
                } else {
                    done?.resume(with: result)
                }
            }
            for ending in ending { ending.resume() }
        }
    }
}
