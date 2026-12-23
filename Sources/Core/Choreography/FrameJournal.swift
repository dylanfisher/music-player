import Foundation
import Log

private let logger = moduleLogger()

/// The last seconds of the visualizer's frames and what happened between them (ADR 0423), in a
/// ring that never grows, so a frame costs one store. A frame whose interval is longer than
/// `longIntervals` of the screen's asks for a dump of the `dumpSeconds` before it and the
/// `followSeconds` after, at most once each `dumpEverySeconds`, which names what came before it:
/// a look change, a map that took long to take, a screen change that restarted the link, a
/// thinning step, a rebuild, a tile list that grew, a capture, a steer kernel that became ready
/// or failed.
package struct FrameJournal: Sendable {
    /// A frame's CPU time by what took it, in seconds, its wait for a drawable in none: the
    /// live analysis, the director's step, the uniforms and the encoding, and the rest.
    package struct CPU: Equatable, Sendable {
        package var analysis = 0.0
        package var director = 0.0
        package var encoding = 0.0
        package var rest = 0.0
        package var total: Double { analysis + director + encoding + rest }

        package init(
            analysis: Double = 0, director: Double = 0, encoding: Double = 0, rest: Double = 0
        ) {
            (self.analysis, self.director) = (analysis, director)
            (self.encoding, self.rest) = (encoding, rest)
        }
    }

    /// What a frame did, whole: the seconds from its start to the next frame's, and the CPU time
    /// and the wait for a drawable that filled them, so a long frame's cause is on its own line.
    package struct Frame: Equatable, Sendable {
        package var interval: Double
        package var cpu: CPU
        package var drawableWait: Double
        /// What main posted taken after the frame, a map or its layers among it.
        package var inputs: Double
        /// The GPU's span of the last frame it had reported, and the part of it after the frame
        /// before had ended (its own), each nil before one.
        package var gpu: Double?
        package var gpuOwn: Double?
        /// How many frames were on the GPU when it was committed, itself among them, nil if it
        /// wasn't.
        package var inFlight: Int?
        /// Its drawable's ID, nil if it took none, and when that reached the screen, on the
        /// frames' clock: nil until Metal says, 0 if it was skipped, as `presentedTime` is.
        package var drawable: Int?
        package var presented: Double?
        package var thinning: Int
        package var particles: Int
        package var headroom: Float
        /// How many times the director's look had changed.
        package var look: Int

        package init(
            interval: Double, cpu: CPU, drawableWait: Double, inputs: Double = 0, gpu: Double?,
            gpuOwn: Double?, inFlight: Int?, drawable: Int? = nil, thinning: Int, particles: Int,
            headroom: Float, look: Int
        ) {
            (self.interval, self.cpu, self.drawableWait) = (interval, cpu, drawableWait)
            (self.inputs, self.gpu, self.gpuOwn) = (inputs, gpu, gpuOwn)
            (self.inFlight, self.drawable) = (inFlight, drawable)
            (self.thinning, self.particles) = (thinning, particles)
            (self.headroom, self.look) = (headroom, look)
        }
    }

    package enum Event: Equatable, Sendable {
        /// The director's look changed to the one named.
        case look(String)
        /// A map, or a map with its sound layers, arrived, and taking it took `seconds`.
        case map(seconds: Double)
        case layers(seconds: Double)
        /// The screens changed, and whether the display link restarted (ADR 0422).
        case screen(restarted: Bool)
        case thinning(from: Int, to: Int)
        /// The particles were made again for a new count.
        case rebuild(particles: Int)
        /// The tiles' lists grew to hold `entries` in all.
        case tiles(entries: Int)
        case capture
        /// How many steer kernels are ready and how many failed, when either changed.
        case kernels(ready: Int, failed: Int)
        /// The density count read nothing, or no number, while the flock played (ADR 0423).
        case emptyCount(EmptyCount)
        /// So many particles weren't finite after a step and were put back (`LostWatch`).
        case lost(particles: Int)
        /// What the steps that lost them had, recorded with `lost`.
        case lostStep(LostStep)
        /// The track changed, or started again.
        case track
        /// The playback was sought.
        case seek
        /// The playback paused or resumed.
        case paused(Bool)
        /// Sound values, or the frame's time, that weren't finite numbers and were replaced,
        /// by name (`MendedWatch`).
        case notFinite([String])
        /// Frames are held `seconds` apart from now on, or nil, at the display's rate again
        /// (`FramePacer`).
        case pacing(seconds: Double?)
        /// A frame's command buffer ended in an error, which the GPU reported as `text`.
        case commandFailed(String)
    }

    /// What a count that read nothing found: the count's occupancy and lit share, the last
    /// step's seconds, the steer kernel's name, the mingle's share (nil with none), the
    /// particles and the density field's thinning, and the screen changes heard.
    package struct EmptyCount: Equatable, Sendable {
        package var occupancy: Float
        package var lit: Float?
        package var step: Float
        package var kernel: String
        package var mingle: Float?
        package var particles: Int
        package var thinning: Int
        package var screenChanges: Int

        package init(
            occupancy: Float, lit: Float?, step: Float, kernel: String, mingle: Float?,
            particles: Int, thinning: Int, screenChanges: Int
        ) {
            (self.occupancy, self.lit, self.step, self.kernel) = (occupancy, lit, step, kernel)
            (self.mingle, self.particles) = (mingle, particles)
            (self.thinning, self.screenChanges) = (thinning, screenChanges)
        }
    }

    /// What was found when particles were lost: how many of the drawn, the steer kernel, the
    /// last density count's occupancy, nil before one, the lanes of the last steps that weren't
    /// finite (`LostSteps`), none if all were, and the seconds since each change (`since`).
    package struct LostStep: Equatable, Sendable {
        package var lost: Int
        package var drawn: Int
        package var kernel: String
        package var occupancy: Float?
        package var lanes: [String]
        package var since: String

        package init(
            lost: Int, drawn: Int, kernel: String, occupancy: Float?, lanes: [String],
            since: String
        ) {
            (self.lost, self.drawn, self.kernel) = (lost, drawn, kernel)
            (self.occupancy, self.lanes, self.since) = (occupancy, lanes, since)
        }
    }

    package enum Entry: Equatable, Sendable {
        case frame(Frame)
        case event(Event)
    }

    /// An entry and when it happened, on the frames' clock: for a frame, when the next one
    /// started, so what happened during it stands above its line.
    package struct Stamped: Equatable, Sendable {
        package var time: Double
        package var entry: Entry
    }

    /// The entries about the frame or the event at `end` that asked for them.
    package struct Dump: Equatable, Sendable {
        package var entries: [Stamped]
        package var end: Double
    }

    /// About 5 s of frames at 120 a second, and the events between them.
    package static let capacity = 1024
    static let longIntervals = 3.0
    static let dumpSeconds = 3.0
    static let dumpEverySeconds = 5.0
    /// How long a long frame's dump waits, for the screen to have shown the frames that were
    /// in flight and for the frames that caught up.
    static let followSeconds = 0.1
    /// How many entries back a drawable's frame is looked for: far more than are in flight.
    static let presentReach = 64

    private var ring = [Stamped](
        repeating: Stamped(time: 0, entry: .event(.capture)), count: capacity)
    private var next = 0
    private var count = 0
    private var lastDump = -Double.infinity
    /// When the long frame whose dump waits ended.
    private var waiting: Double?
    /// When each change `since` names last happened.
    private var changed: [String: Double] = [:]
    static let changes = [
        "rebuild", "thinning change", "new look", "track change", "seek", "pause",
    ]

    package init() {}

    package mutating func record(_ event: Event, at time: Double) {
        store(Stamped(time: time, entry: .event(event)))
    }

    /// Records `frame`, ended at `time`, and returns the dump of the long frame
    /// `followSeconds` before, once: a frame asks for one when its interval is longer than
    /// `longIntervals` of `nominal` and no dump was made in the `dumpEverySeconds` before.
    package mutating func record(_ frame: Frame, at time: Double, nominal: Double) -> Dump? {
        store(Stamped(time: time, entry: .frame(frame)))
        if frame.interval > Self.longIntervals * nominal, time - lastDump >= Self.dumpEverySeconds {
            lastDump = time
            waiting = time
        }
        guard let waiting, time - waiting >= Self.followSeconds else { return nil }
        return takeWaiting()
    }

    /// The dump that waits for the frames after a long one, now, for frames that stop; nil with
    /// none waiting.
    package mutating func takeWaiting() -> Dump? {
        guard let end = waiting else { return nil }
        waiting = nil
        return Dump(entries: entries(since: end - Self.dumpSeconds), end: end)
    }

    /// Records `event` as one that asks for a dump, at `time`, and returns the dump of the last
    /// `dumpSeconds`: nil if one was made in the `dumpEverySeconds` before, as a long frame's.
    package mutating func recordDumping(_ event: Event, at time: Double) -> Dump? {
        store(Stamped(time: time, entry: .event(event)))
        guard time - lastDump >= Self.dumpEverySeconds else { return nil }
        lastDump = time
        return Dump(entries: entries(since: time - Self.dumpSeconds), end: time)
    }

    /// Notes that the screen showed `drawable` at `time`, or skipped it, 0, on its frame, which
    /// was recorded a few frames before.
    package mutating func presented(_ drawable: Int, at time: Double) {
        for back in 1...Self.presentReach where back <= count {
            let index = (next - back + Self.capacity) % Self.capacity
            guard case .frame(var frame) = ring[index].entry, frame.drawable == drawable else {
                continue
            }
            frame.presented = time
            ring[index].entry = .frame(frame)
            return
        }
    }

    /// The entries at or after `start`, oldest first.
    package func entries(since start: Double) -> [Stamped] {
        let first = (next - count + Self.capacity) % Self.capacity
        return (0..<count).map { ring[(first + $0) % Self.capacity] }.filter { $0.time >= start }
    }

    /// How long before `time` each of `changes` last happened, however long ago: what a loss
    /// of particles came after.
    package func since(_ time: Double) -> String {
        Self.changes.map { name in
            name + " " + (changed[name].map { String(format: "%.1f s", time - $0) } ?? "never")
        }.joined(separator: ", ")
    }

    private static func change(_ event: Event) -> String? {
        switch event {
        case .rebuild: "rebuild"
        case .thinning: "thinning change"
        case .look: "new look"
        case .track: "track change"
        case .seek: "seek"
        case .paused: "pause"
        default: nil
        }
    }

    private mutating func store(_ stamped: Stamped) {
        if case .event(let event) = stamped.entry, let name = Self.change(event) {
            changed[name] = stamped.time
        }
        ring[next] = stamped
        next = (next + 1) % Self.capacity
        count = min(count + 1, Self.capacity)
    }
}

/// Whether a density count that reads nothing is new (ADR 0423): the count's occupancy of the
/// grid is 0 or not a number while the flock plays, which asks once, at its onset, not each
/// frame it goes on, and again after the count has read something.
package struct EmptyCountWatch: Sendable {
    private var empty = false

    package init() {}

    /// Whether `occupancy`, the last count's, nil before the first, is the onset of an empty
    /// one; `playing` is false while paused, when the flock isn't stepped.
    package mutating func onset(occupancy: Float?, playing: Bool) -> Bool {
        guard playing, let occupancy else { return false }
        let nothing = !(occupancy > 0)
        defer { empty = nothing }
        return nothing && !empty
    }
}

/// Whether particles put back because they weren't finite are news (ADR 0423): the flock's own
/// total, which only grows, has grown since the frame before and hadn't then, so a force that
/// loses them on every frame asks once.
package struct LostWatch: Sendable {
    private var total = 0
    private var growing = false

    package init() {}

    /// How many were lost since the frame before when that is an onset, else nil. A lower
    /// `total` is a new flock's.
    package mutating func onset(total now: Int) -> Int? {
        let since = now < total ? now : now - total
        defer { (total, growing) = (now, since > 0) }
        return since > 0 && !growing ? since : nil
    }
}

/// Whether values replaced because they weren't finite numbers are news (ADR 0423): some were
/// on this frame and none on the one before, so a source that goes on giving them asks once.
package struct MendedWatch: Sendable {
    private var mending = false

    package init() {}

    /// What to journal for a frame that replaced `names`, nil but at an onset.
    package mutating func onset(_ names: [String]) -> FrameJournal.Event? {
        defer { mending = !names.isEmpty }
        return names.isEmpty || mending ? nil : .notFinite(names)
    }
}

/// Where a frame journal's dumps go (ADR 0423): the unified log, at notice, and in a
/// development build `visualizer-frames.log` in the development folder, beside the snapshots'
/// folder, which only grows: each dump is appended, nothing in it rewritten. Each dump is
/// written on a queue of its own, off the frames' thread, in the order asked.
package struct FrameLog: Sendable {
    package static let fileName = "visualizer-frames.log"
    private static let queue = DispatchQueue(label: "FrameLog", qos: .utility)

    /// The file appended to, nil for the unified log alone.
    package let file: URL?

    package init(file: URL?) {
        self.file = file
    }

    /// The log beside `snapshots`' folder.
    package static func beside(_ snapshots: VisualizerSnapshots) -> FrameLog {
        FrameLog(
            file: snapshots.folder.deletingLastPathComponent().appendingPathComponent(
                fileName, isDirectory: false))
    }

    /// Writes `dump`, of a frame that ended at `taken`, under `heading`, then calls `done` with
    /// what went wrong, if anything, on the queue.
    package func dump(
        _ dump: FrameJournal.Dump, heading: FrameJournal.Heading, taken: Date = Date(),
        then done: @escaping @Sendable ((any Error)?) -> Void = { _ in }
    ) {
        let file = file
        Self.queue.async {
            let text =
                "a long frame at \(taken.formatted(.iso8601)), \(heading.text):\n"
                + FrameJournal.text(dump, refresh: heading.display.refresh)
            logger.notice("\(text, privacy: .public)")
            guard let file else { return done(nil) }
            do {
                try Self.append(text + "\n\n", to: file)
                done(nil)
            } catch {
                let problem = String(describing: error)
                logger.error("couldn't append to the frame log: \(problem, privacy: .private)")
                done(error)
            }
        }
    }

    /// Returns once every dump asked for has been written, for a test.
    package static func finishWriting() { queue.sync {} }

    /// Appends `text` to `file`, made if it isn't there; opened to append, so nothing already
    /// in it can be overwritten.
    private static func append(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(file.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard descriptor >= 0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: file.path])
        }
        defer { close(descriptor) }
        let bytes = Array(text.utf8)
        let written = bytes.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
        guard written == bytes.count else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: file.path])
        }
    }
}
