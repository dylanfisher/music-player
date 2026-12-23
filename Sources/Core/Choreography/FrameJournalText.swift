import Foundation

/// The display the frames are shown on (ADR 0423): its shortest interval between frames in
/// seconds, the longest it can hold one, the same on a display with one rate, the step between
/// the two it can update at, 0 for any time, and whether the window fills it.
package struct FrameDisplay: Equatable, Sendable {
    package var refresh: Double
    package var longest: Double
    package var granularity: Double
    package var isFullScreen: Bool

    package init(refresh: Double, longest: Double, granularity: Double, isFullScreen: Bool) {
        (self.refresh, self.longest) = (refresh, longest)
        (self.granularity, self.isFullScreen) = (granularity, isFullScreen)
    }

    /// Whether the display can hold a frame for other than whole refreshes.
    var isAdaptive: Bool {
        longest > refresh * 1.01 && granularity < refresh * 0.99
    }

    var text: String {
        String(format: "%.0f Hz", 1 / refresh)
            + (isAdaptive ? String(format: " adaptive to %.0f", 1 / longest) : "")
            + (isFullScreen ? ", full screen" : ", in a window")
    }
}

/// A dump of the frame journal as text (ADR 0423).
extension FrameJournal {
    /// What stands above a dump: the look on screen, the display, and which of the frames' ways
    /// that can be switched off are on.
    package struct Heading: Equatable, Sendable {
        package var look: String
        package var display: FrameDisplay
        package var switches: String

        package init(look: String, display: FrameDisplay, switches: String) {
            (self.look, self.display, self.switches) = (look, display, switches)
        }

        var text: String { "\(look), \(display.text), \(switches)" }
    }

    /// The frames this close before the long one have a line each, as do those after it.
    static let nearSeconds = 0.25
    /// The frames further back share a line, at most this long, between two events.
    static let stretchSeconds = 1.0
    /// A frame longer than this many refreshes counts as late in a stretch's line.
    static let lateIntervals = 1.5

    /// `dump` as lines, each with its time from the long frame's end: an event's name and
    /// values; a frame's times in milliseconds (`line`); or, further than `nearSeconds` before
    /// the end, a stretch of frames with no event or long frame among them (`stretch`). What
    /// the frames drew with is printed when it changes.
    package static func text(_ dump: Dump, refresh: Double) -> String {
        var lines: [String] = []
        var frames: [(time: Double, frame: Frame)] = []
        var shown: Double?
        var drawing = ""
        func ago(_ time: Double) -> String { String(format: "%7.3f s ", time - dump.end) }
        func add(_ line: String, _ time: Double, _ frame: Frame) {
            let now = Self.drawing(frame)
            lines.append(ago(time) + line + (now == drawing ? "" : "; " + now))
            drawing = now
        }
        /// How long the frame shown before `frame` was up, once the screen showed both.
        func before(_ frame: Frame) -> Double? {
            guard let at = frame.presented, at > 0 else { return nil }
            defer { shown = at }
            return shown.map { at - $0 }
        }
        func flush() {
            defer { frames = [] }
            guard frames.count > 2, let last = frames.last else {
                for (time, frame) in frames {
                    add(
                        line(frame, start: time - frame.interval, before: before(frame)), time,
                        frame)
                }
                return
            }
            let up = frames.compactMap { before($0.frame) }
            add(stretch(frames.map(\.frame), up: up, refresh: refresh), last.time, last.frame)
        }
        for stamped in dump.entries {
            switch stamped.entry {
            case .event(let event):
                flush()
                lines.append(ago(stamped.time) + description(event))
            case .frame(let frame):
                let alone =
                    frame.interval > longIntervals * refresh
                    || stamped.time > dump.end - nearSeconds
                if alone || stamped.time - (frames.first?.time ?? stamped.time) > stretchSeconds
                    || frames.last.map({ Self.drawing($0.frame) != Self.drawing(frame) }) ?? false
                {
                    flush()
                }
                frames.append((stamped.time, frame))
                if alone { flush() }
            }
        }
        flush()
        return lines.joined(separator: "\n")
    }

    /// A frame's line. Its interval is its CPU time, its wait for a drawable, what main posted
    /// and the idle time until the next frame started. The GPU's times are the last frame's it
    /// had reported: the span holds the wait behind the frame before when frames overlap, its
    /// own doesn't. Shown is when the screen had it, from its start, and how long the frame
    /// before was up until then.
    private static func line(_ f: Frame, start: Double, before: Double?) -> String {
        let ms = { (seconds: Double?) in seconds.map { String(format: "%.1f", $0 * 1000) } ?? "-" }
        let idle = f.interval - f.cpu.total - f.drawableWait - f.inputs
        let screen =
            switch f.presented {
            case nil: f.drawable == nil ? "no drawable" : "not shown yet"
            case 0: "skipped by the screen"
            case let at?: "shown at \(ms(at - start)), the one before up \(ms(before))"
            }
        return "frame \(ms(f.interval)) ms: cpu \(ms(f.cpu.total)) (analysis "
            + "\(ms(f.cpu.analysis)), director \(ms(f.cpu.director)), encoding "
            + "\(ms(f.cpu.encoding)), rest \(ms(f.cpu.rest))), wait \(ms(f.drawableWait)), "
            + "inputs \(ms(f.inputs)), idle \(ms(idle)); gpu \(ms(f.gpu)), own \(ms(f.gpuOwn)), "
            + "in flight \(f.inFlight.map(String.init) ?? "-"); " + screen
    }

    /// The line of `frames` in a row: each time's mean and worst, and `up`, how long the screen
    /// held each.
    private static func stretch(_ frames: [Frame], up: [Double], refresh: Double) -> String {
        func spread(_ values: [Double]) -> String {
            guard let worst = values.max() else { return "-" }
            let mean = values.reduce(0, +) / Double(values.count)
            return String(format: "%.1f/%.1f", mean * 1000, worst * 1000)
        }
        let intervals = frames.map(\.interval)
        let late = intervals.filter { $0 > lateIntervals * refresh }.count
        let flights = frames.compactMap(\.inFlight)
        let skipped = frames.filter { $0.presented == 0 }.count
        return "\(frames.count) frames, mean/worst ms: \(spread(intervals)), \(late) late; cpu "
            + "\(spread(frames.map(\.cpu.total))), wait \(spread(frames.map(\.drawableWait))), "
            + "own gpu \(spread(frames.compactMap(\.gpuOwn))), in flight "
            + "\(flights.min() ?? 0) to \(flights.max() ?? 0); up \(spread(up)), "
            + "\(up.filter { $0 > lateIntervals * refresh }.count) late, \(skipped) skipped"
    }

    private static func drawing(_ f: Frame) -> String {
        "thinning \(f.thinning), \(f.particles) particles, headroom "
            + String(format: "%.2f", f.headroom) + ", look \(f.look)"
    }

    static func description(_ event: Event) -> String {
        switch event {
        case .look(let name): "the look changed to \(name)"
        case .map(let seconds): String(format: "map taken in %.1f ms", seconds * 1000)
        case .layers(let seconds): String(format: "layers taken in %.1f ms", seconds * 1000)
        case .screen(let restarted): "screen changed, link \(restarted ? "restarted" : "kept")"
        case .thinning(let from, let to): "thinning \(from) to \(to)"
        case .rebuild(let particles): "rebuilt for \(particles) particles"
        case .tiles(let entries): "tile lists grew to \(entries) entries"
        case .capture: "capture"
        case .kernels(let ready, let failed): "steer kernels: \(ready) ready, \(failed) failed"
        case .emptyCount(let c):
            "the density count read nothing: occupancy \(c.occupancy), lit "
                + "\(c.lit.map { "\($0)" } ?? "-"), step \(c.step) s, kernel \(c.kernel), "
                + "mingle \(c.mingle.map { "\($0)" } ?? "-"), \(c.particles) particles, "
                + "thinning \(c.thinning), \(c.screenChanges) screen changes"
        case .lost(let particles):
            "\(particles) particles were no longer finite and were put back"
        case .lostStep(let l):
            "lost \(l.lost) of \(l.drawn) drawn, kernel \(l.kernel), occupancy "
                + (l.occupancy.map { $0.isFinite ? "\($0)" : "not a number" } ?? "-")
                + "; since the last: \(l.since); "
                + (l.lanes.isEmpty
                    ? "every lane of the last steps was finite"
                    : "not finite: " + l.lanes.joined(separator: "; "))
        case .track: "the track changed"
        case .seek: "sought"
        case .paused(let paused): paused ? "playback paused" : "playback resumed"
        case .notFinite(let names):
            "no finite number for \(names.joined(separator: ", ")): the last one was kept"
        case .pacing(let seconds):
            seconds.map { String(format: "frames held %.1f ms apart", $0 * 1000) }
                ?? "frames back at the display's rate"
        case .commandFailed(let text): "a command buffer failed: \(text)"
        }
    }
}
