/// Holds an even lower rate while the GPU can't make the display's (ADR 0524), where frames would
/// come 8 and 17 ms apart by turns. It reads each frame's own GPU time: over the budget for
/// `overSeconds`, it holds frames for the next interval the display can show evenly; the moment
/// they fit again it lets go. A GPU with time to spare lowers its clock and takes longer for the
/// same frame, so a held rate would seem needed for good: every so often it tries the full rate,
/// less often each time that fails.
package struct FramePacer: Sendable {
    /// What a held frame keeps to: the seconds between frames, and the least time Metal shows
    /// the frame before for.
    package struct Hold: Equatable, Sendable {
        package var interval: Double
        package var minimum: Double
        /// Whether a tick is skipped until the interval has passed. On an adaptive display the
        /// frames start at each tick, and the drawables hold them back.
        var skipsTicks: Bool
    }

    /// How much of each frame's time goes into the average, as `FeatureScale`'s.
    static let averageShare = 0.1
    /// The average over this many refreshes is over the budget. On a fixed display the next even
    /// rate is half, so a frame a little over, which misses one refresh in seven, isn't worth it.
    static let fixedOver = 1.15
    static let adaptiveOver = 1.0
    /// How long it must be over: longer than `FeatureScale` takes to give up what it can.
    static let overSeconds = 1.5
    /// The frames fit again once this many in a row are under this share of a refresh.
    static let fitFrames = 8
    static let fitShare = 0.9
    /// What a held interval leaves over the average, for the frames that take longer, and how
    /// far the average may fall before an adaptive display's interval follows it.
    static let headroom = 1.1
    static let slack = 0.85
    /// How long a hold lasts before the full rate is tried, doubling to the longest each time
    /// it fails, and the frames a try lasts before it is judged.
    static let trySeconds = 5.0
    static let longestTrySeconds = 40.0
    static let tryFrames = 20
    /// Ends the wait for the display's next refresh a quarter early, so rounding can't miss it.
    static let refreshSlack = 0.25

    package private(set) var hold: Hold?
    private var average: Double?
    private var lastSample = -Double.infinity
    private var overSince: Double?
    private var fitting = 0
    private var heldAt = 0.0
    private var tryAfter = trySeconds
    /// The frames left of a try of the full rate, nil with none on.
    private var trying: Int?

    package init() {}

    /// Forgets the frames so far, for a hidden window or another display.
    package mutating func reset() { self = FramePacer() }

    /// What at most `framesPerSecond` holds each frame to: as many whole refreshes as that takes,
    /// so 60 on a 144 Hz display is an even 48. Nil without a limit, and where the display is no
    /// faster; one a little over, as 60.02 Hz is over 60, isn't.
    package static func limit(to framesPerSecond: Int?, refresh: Double) -> Hold? {
        guard let framesPerSecond, refresh > 0 else { return nil }
        let refreshes = (1 / (Double(framesPerSecond) * refresh) - 0.05).rounded(.up)
        guard refreshes > 1 else { return nil }
        return hold(refreshes: refreshes, of: refresh)
    }

    /// The longer of the hold and `limit`.
    package func hold(within limit: Hold?) -> Hold? {
        guard let hold, let limit else { return hold ?? limit }
        return limit.interval > hold.interval ? limit : hold
    }

    /// Whether a frame at the tick `now` is due, the last having started at `last`.
    package func isDue(now: Double, last: Double?, refresh: Double, limit: Hold? = nil) -> Bool {
        guard let hold = hold(within: limit), hold.skipsTicks, let last else { return true }
        // Early by most of a refresh, so a frame that started late doesn't cost the next its tick.
        return now - last >= hold.interval - refresh * 0.75
    }

    /// Takes a frame's `own` GPU time, reported at `sampledAt`, a sample already taken passed
    /// over, and gives what the frame at `now` keeps to on `display`: nil for its full rate.
    package mutating func step(
        own: Double, sampledAt: Double, display: FrameDisplay, now: Double
    ) -> Hold? {
        guard sampledAt > lastSample, own.isFinite, display.refresh > 0 else { return hold }
        lastSample = sampledAt
        let average = self.average.map { $0 + (own - $0) * Self.averageShare } ?? own
        self.average = average
        fitting = own < display.refresh * Self.fitShare ? fitting + 1 : 0
        // Only a window that fills an adaptive display is shown off its refreshes.
        let adapts = display.isAdaptive && display.isFullScreen
        let isOver = average > display.refresh * (adapts ? Self.adaptiveOver : Self.fixedOver)
        if let held = hold {
            if fitting >= Self.fitFrames {
                release()
                tryAfter = Self.trySeconds
            } else if now - heldAt >= tryAfter {
                release()
                trying = Self.tryFrames
            } else if average > held.interval
                || adapts && average * Self.headroom < held.interval * Self.slack
            {
                hold = Self.hold(average, display, adapts: adapts)
            }
            return hold
        }
        if let left = trying {
            trying = left > 1 ? left - 1 : nil
            guard left == 1 else { return nil }
            if isOver {
                tryAfter = min(tryAfter * 2, Self.longestTrySeconds)
                begin(average, display, adapts: adapts, now: now)
            } else {
                tryAfter = Self.trySeconds
            }
            return hold
        }
        guard isOver else {
            overSince = nil
            return nil
        }
        if let overSince, now - overSince >= Self.overSeconds {
            begin(average, display, adapts: adapts, now: now)
        } else if overSince == nil {
            overSince = now
        }
        return hold
    }

    private mutating func begin(
        _ average: Double, _ display: FrameDisplay, adapts: Bool, now: Double
    ) {
        hold = Self.hold(average, display, adapts: adapts)
        (heldAt, overSince, fitting) = (now, nil, 0)
    }

    /// Back to the full rate; the average starts over, since the clock rises with it.
    private mutating func release() { (hold, average, overSince, fitting) = (nil, nil, nil, 0) }

    private static func hold(refreshes: Double, of refresh: Double) -> Hold {
        Hold(
            interval: refreshes * refresh, minimum: (refreshes - refreshSlack) * refresh,
            skipsTicks: true)
    }

    /// The shortest interval over `average` that `display` shows evenly.
    private static func hold(_ average: Double, _ display: FrameDisplay, adapts: Bool) -> Hold {
        let wanted = average * headroom
        guard adapts else {
            // Whole refreshes: anything between comes out as one and the other by turns.
            let refreshes = max((wanted / display.refresh).rounded(.up), 2)
            return hold(refreshes: refreshes, of: display.refresh)
        }
        let step = display.granularity
        let interval = step > 0 ? (wanted / step).rounded(.up) * step : wanted
        let kept = min(max(interval, display.refresh), max(display.longest, display.refresh))
        return Hold(interval: kept, minimum: kept, skipsTicks: false)
    }
}
