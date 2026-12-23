import Foundation

/// The GPU time of the last frame, which a command buffer's completion handler records on a
/// Metal thread and the tuning panel reads on the main one, how many frames are on the GPU, and
/// when the screen showed the last few, until the frames take it.
/// `lock` guards its state, so it's safe to share.
final class GPUTimes: @unchecked Sendable {
    /// A frame's GPU span, from its start to its end; the part of it after the frame before
    /// had ended, its own (ADR 0423), which is the span unless frames overlap; and when its
    /// completion was heard.
    struct Sample {
        var seconds: Double
        var own: Double
        var at: Double
    }

    /// When the screen showed a drawable, by its ID; 0 when it skipped it, as `presentedTime`.
    typealias Presented = (drawable: Int, at: Double)
    /// More than the drawables a layer has, so none is lost between two frames.
    static let mostPresented = 16

    private let lock = NSLock()
    private var last: Sample?
    private var presented: [Presented] = {
        var made: [Presented] = []
        made.reserveCapacity(mostPresented)
        return made
    }()
    private var lastEnd: Double?
    /// The scene's span and own time of a frame whose last pass hasn't completed.
    private var scene = (seconds: 0.0, own: 0.0)
    /// The other displays' own time since the last frame's (ADR 0533), which the next adds.
    private var others = 0.0
    private var inFlight = 0
    private var failure: String?

    /// Counts a frame about to be committed, and returns how many are then on the GPU, it
    /// among them; each is counted off when `record` hears it complete.
    func committing() -> Int {
        lock.withLock {
            inFlight += 1
            return inFlight
        }
    }

    /// Records a frame that ran on the GPU from `start` to `end`, heard complete at `at` on the
    /// clock the view's frames use.
    func record(start: Double, end: Double, at: Double, error: Error? = nil) {
        lock.withLock {
            let own = ran(from: start, to: end, error) + takeOthers()
            inFlight -= 1
            last = Sample(seconds: end - start, own: own, at: at)
        }
    }

    /// Records the scene of a frame whose last pass is on a command buffer of its own. A queue's
    /// buffers complete in the order they were committed, so `recordTone` finds it, or the next
    /// frame's writes over it.
    func recordScene(start: Double, end: Double, error: Error? = nil) {
        lock.withLock { scene = (end - start, ran(from: start, to: end, error)) }
    }

    /// Records the last pass of the frame whose scene was recorded before, and with it the
    /// frame, both added up: between them the GPU may wait for a drawable.
    func recordTone(start: Double, end: Double, at: Double, error: Error? = nil) {
        lock.withLock {
            let own = ran(from: start, to: end, error) + takeOthers()
            inFlight -= 1
            last = Sample(seconds: scene.seconds + end - start, own: scene.own + own, at: at)
        }
    }

    /// Records what another display's view of a frame took, so the frames are paced by all the
    /// GPU does for them.
    func recordOther(start: Double, end: Double, error: Error? = nil) {
        lock.withLock { others += ran(from: start, to: end, error) }
    }

    /// The other displays' time, counted once. Called under `lock`.
    private func takeOthers() -> Double {
        defer { others = 0 }
        return others
    }

    /// Counts off a frame whose scene was committed and whose last pass won't be.
    func dropped() { lock.withLock { inFlight -= 1 } }

    /// The part of a buffer's span after the buffer before had ended. Called under `lock`.
    private func ran(from start: Double, to end: Double, _ error: Error?) -> Double {
        if let error { failure = "\(error)" }
        defer { lastEnd = end }
        return end - max(start, lastEnd ?? start)
    }

    /// What a frame's command buffer that ended in an error reported, once, nil after it has
    /// been taken or with none.
    func takeFailure() -> String? {
        lock.withLock {
            defer { failure = nil }
            return failure
        }
    }

    /// Notes when the screen showed `drawable`, or 0 when it skipped it; `sample(presented:)`
    /// takes it.
    func presented(_ drawable: Int, at time: Double) {
        lock.withLock {
            if presented.count < Self.mostPresented { presented.append((drawable, time)) }
        }
    }

    /// The last frame's times, and in place of what `heard` held, the drawables the screen
    /// showed since the last call: one lock for both, and no allocation in an array with room
    /// for `mostPresented`.
    func sample(presented heard: inout [Presented]) -> Sample? {
        heard.removeAll(keepingCapacity: true)
        return lock.withLock {
            heard.append(contentsOf: presented)
            presented.removeAll(keepingCapacity: true)
            return last
        }
    }

    var seconds: Double? { sample?.seconds }

    /// The last frame's times.
    var sample: Sample? {
        lock.withLock { last }
    }
}

/// The GPU time of each of the flock's passes, which `FlockRenderer` records while it's set,
/// each pass on a command buffer of its own (ADR 0251); for the performance clip. `lock`
/// guards `seconds`.
final class PassTimes: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds: [String: [Double]] = [:]

    func record(_ pass: String, _ time: Double) {
        lock.lock()
        seconds[pass, default: []].append(time)
        lock.unlock()
    }

    /// The times recorded since the last call, by pass.
    func drain() -> [String: [Double]] {
        lock.lock()
        defer {
            seconds = [:]
            lock.unlock()
        }
        return seconds
    }
}
