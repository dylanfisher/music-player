import Testing

@testable import Choreography

/// Even pacing over budget (ADR 0524), over runs of GPU times shown on a simulated display.
@Suite struct FramePacerTests {
    private static let refresh = 1.0 / 120
    private static let fixed = FrameDisplay(
        refresh: refresh, longest: refresh, granularity: refresh, isFullScreen: true)

    /// A frame rate limit is a whole number of refreshes, and none where the display is no faster.
    @Test func aLimitHoldsWholeRefreshes() throws {
        for (limit, hertz, held) in [
            (60, 120.0, 2.0), (30, 120, 4), (60, 144, 3), (120, 240, 2), (30, 59.94, 2),
            (60, 119.88, 2),
        ] {
            let hold = try #require(FramePacer.limit(to: limit, refresh: 1 / hertz))
            #expect(abs(hold.interval * hertz - held) < 1e-6, "\(limit) at \(hertz)")
        }
        for (limit, hertz) in [(60, 60.0), (60, 60.02), (60, 59.94), (120, 60)] {
            #expect(FramePacer.limit(to: limit, refresh: 1 / hertz) == nil)
        }
        #expect(FramePacer.limit(to: nil, refresh: Self.refresh) == nil)
    }

    /// At 30 on a 120 Hz display one tick in four draws; without a limit each does.
    @Test func aLimitSkipsTicksEvenly() {
        func drawn(_ limit: Int?) -> [Int] {
            let (pacer, hold) = (
                FramePacer(), FramePacer.limit(to: limit, refresh: Self.refresh)
            )
            var last: Double?
            return (0..<12).filter { tick in
                let now = Double(tick) * Self.refresh
                guard pacer.isDue(now: now, last: last, refresh: Self.refresh, limit: hold) else {
                    return false
                }
                last = now
                return true
            }
        }
        #expect(drawn(30) == [0, 4, 8] && drawn(nil) == Array(0..<12))
    }

    /// What a run came to: when each frame reached the screen, and each change of the hold.
    private struct Run {
        var shown: [Double] = []
        var holds: [(at: Double, hold: FramePacer.Hold?)] = []

        /// The seconds each frame was up, for those shown between two times.
        func up(_ from: Double, _ to: Double) -> [Double] {
            let kept = shown.filter { $0 >= from && $0 < to }
            return zip(kept.dropFirst(), kept).map { $0 - $1 }
        }
    }

    /// `seconds` of frames of `cost` GPU seconds, given the time and the frame's number, as the
    /// app runs them on `display`: a tick each refresh, dropped while a frame runs; one of
    /// `drawables`, back once the frame after the one it held is shown, waited for by the last
    /// pass, or with `takesFirst` by the whole frame; the GPU one frame after another; and each
    /// shown at a refresh, or on an adaptive display once the one before was up a refresh, after
    /// the least time the pacer asked. Without `paces`, no pacer.
    private static func run(
        _ seconds: Double, on display: FrameDisplay = fixed, paces: Bool = true,
        drawables: Int = 3, takesFirst: Bool = false,
        cost: (_ now: Double, _ frame: Int, _ held: Bool) -> Double
    ) -> Run {
        var (pacer, run) = (FramePacer(), Run())
        var (gpuFree, now, frame) = (0.0, 0.0, 0)
        var last: Double?
        var ends: [(own: Double, at: Double)] = []
        while now < seconds {
            // The next tick, or the one kept while the last frame ran.
            let tick = max(now, (now / refresh).rounded(.down) * refresh)
            guard pacer.isDue(now: tick, last: last, refresh: refresh) else {
                now = tick + refresh
                continue
            }
            if paces, let done = ends.last(where: { $0.at <= tick }) {
                let before = pacer.hold
                let hold = pacer.step(
                    own: done.own, sampledAt: done.at, display: display, now: tick)
                if hold != before { run.holds.append((tick, hold)) }
            }
            last = tick
            var drawable = tick
            if run.shown.count >= drawables {
                drawable = max(drawable, run.shown[run.shown.count - drawables + 1])
            }
            let own = cost(tick, frame, pacer.hold != nil)
            let encoded = (takesFirst ? drawable : tick) + 0.001
            let tone = 0.0004
            let end = max(max(encoded, gpuFree) + own - tone, drawable) + tone
            gpuFree = end
            ends.append((own, end))
            let before = run.shown.last ?? 0
            let ready = max(end, before + max(pacer.hold?.minimum ?? 0, refresh * 0.75))
            let adapts = display.isAdaptive && display.isFullScreen
            run.shown.append(
                adapts
                    ? max(ready, before + refresh)
                    : (ready / refresh - 1e-6).rounded(.up) * refresh)
            frame += 1
            now = max(drawable, encoded, tick + refresh)
        }
        return run
    }

    /// Costs about `mean`, as a frame's do: a tenth either way, and a sort's more each 16th.
    private static func about(_ mean: Double, _ frame: Int) -> Double {
        mean * (1 + 0.1 * (Double(frame * 7 % 11) / 5 - 1)) + (frame % 16 == 0 ? 0.0005 : 0)
    }

    /// Frames that fit are never held, nor ones that spike now and then or sit near the budget;
    /// frames over it are held at half the rate, evenly, where they came by turns, with two
    /// drawables as with three; frames that fit again are let go at once. Two drawables taken
    /// first would even them, but halve the rate of some frames that fit. Fails
    /// with no hold, a hold off the display's refreshes, or one that lingers.
    @Test func framesOverBudgetAreHeldEvenlyAndLetGoAtOnce() throws {
        let fits = Self.run(20) { _, frame, _ in frame % 97 == 0 ? 0.020 : Self.about(0.0072, frame)
        }
        #expect(fits.holds.isEmpty)
        #expect(Self.run(20) { _, frame, _ in Self.about(0.0088, frame) }.holds.isEmpty)

        let over = { (now: Double, frame: Int, _: Bool) in
            Self.about(now < 4 ? 0.0118 : 0.0060, frame)
        }
        let even = { (up: [Double]) in up.allSatisfy { abs($0 - 2 * Self.refresh) < 1e-6 } }
        for drawables in [3, 2] {
            let free = Self.run(4, paces: false, drawables: drawables, cost: over).up(2, 4)
            #expect(free.contains { $0 < 1.5 * Self.refresh })
            #expect(free.contains { $0 > 1.5 * Self.refresh })
        }
        let two = Self.run(4, paces: false, drawables: 2, takesFirst: true, cost: over).up(2, 4)
        let fitting = { (_: Double, frame: Int, _: Bool) in Self.about(0.0072, frame) }
        let halved = Self.run(4, paces: false, drawables: 2, takesFirst: true, cost: fitting)
        #expect(halved.up(2, 4).contains { $0 > 1.5 * Self.refresh })
        #expect(even(two) && !fits.up(2, 4).contains { $0 > 1.5 * Self.refresh })
        let held = Self.run(6, cost: over)
        #expect(held.holds.count == 2)
        let began = try #require(held.holds.first)
        #expect(began.at > FramePacer.overSeconds && began.at < 2)
        #expect(even(held.up(2, 4)), "\(held.up(2, 4))")
        let ended = try #require(held.holds.last)
        #expect(ended.hold == nil && ended.at < 4.3, "let go at \(ended.at)")
        #expect(held.up(4.5, 6).allSatisfy { abs($0 - Self.refresh) < 1e-6 })
    }

    /// Frames that drift about the budget change the hold a few times, not each second; and a
    /// GPU that slows its clock while held, so that a cheap frame looks dear, is found out by a
    /// try. Fails if the band or the tries' wait is taken out.
    @Test func theHoldDoesntFlapAndDoesntLastForNothing() {
        let near = Self.run(60) { now, frame, _ in
            // 8.2 to 10.2 ms and back, every 3 s.
            let turn = abs((now / 3).truncatingRemainder(dividingBy: 1) * 2 - 1)
            return Self.about(0.0082 + 0.002 * turn, frame)
        }
        #expect(near.holds.count <= 10, "\(near.holds.map(\.at))")
        // Over for 4 s, then 6 ms at the full clock, which reads 9 held.
        let slowed = Self.run(12) { now, frame, held in
            Self.about(now < 4 ? 0.0118 : held ? 0.009 : 0.006, frame)
        }
        #expect(slowed.holds.last?.hold == nil)
        #expect((slowed.holds.last?.at ?? 0) < 4 + FramePacer.trySeconds)
        // Always over: the tries get rarer.
        let always = Self.run(60) { _, frame, _ in Self.about(0.0118, frame) }
        let tries = always.holds.filter { $0.hold == nil }.map(\.at)
        #expect(tries.count >= 2 && tries.count <= 4, "\(tries)")
    }

    /// An adaptive display filled by the window is held between its rates; in a window, or with
    /// one rate, by whole refreshes, a 60 Hz one at 30. Fails if either takes the other's way.
    @Test func anAdaptiveDisplayIsHeldBetweenItsRates() throws {
        var adaptive = FrameDisplay(
            refresh: Self.refresh, longest: 1.0 / 47, granularity: 0, isFullScreen: true)
        let over = { (_: Double, frame: Int, _: Bool) in Self.about(0.0105, frame) }
        let run = Self.run(4, on: adaptive, cost: over)
        let interval = try #require(run.holds.last?.hold).interval
        #expect(interval > 0.0112 && interval < 0.0125, "\(interval)")
        let up = run.up(2.5, 4)
        #expect((up.max() ?? 1) - (up.min() ?? 0) < 0.0005, "\(up)")
        adaptive.isFullScreen = false
        #expect(
            Self.run(4, on: adaptive, cost: over).holds.last?.hold?.interval == 2 * Self.refresh)
        let slow = FrameDisplay(
            refresh: 1.0 / 60, longest: 1.0 / 60, granularity: 1.0 / 60, isFullScreen: true)
        var pacer = FramePacer()
        for frame in 0..<120 {
            let now = Double(frame) / 40
            _ = pacer.step(own: 0.022, sampledAt: now, display: slow, now: now)
        }
        #expect(pacer.hold?.interval == 2.0 / 60)
    }
}
