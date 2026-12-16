import CoreGraphics
import CoreVideo
import Log

private let logger = moduleLogger()

/// What asks for the visualizer's frames: `tick` once each refresh, on a thread of the ticks'
/// own, from `start` until `stop` (ADR 0278). `DisplayTicks` follows a screen; the tests tick
/// from a timer.
protocol FrameTicks: AnyObject {
    func start(_ tick: @escaping @Sendable () -> Void)
    func stop()
}

/// A display's refresh, which `DisplayTicks` drives: a `CVDisplayLink`, or a test's stand-in.
protocol DisplayLink: FrameTicks {
    /// Ticks at `display`'s refresh from now on.
    func follow(display: CGDirectDisplayID)
}

/// Makes a display link: nil while no display is active (all asleep), so there is nothing to
/// draw to; throws for any other failure.
typealias DisplayLinkMaker = () throws -> (any DisplayLink)?

/// Ticks at the refresh of the display the window is on, from a link it makes once a display
/// is active (ADR 0278). Until then it ticks nothing: a sleeping display isn't an error. After
/// a display wakes or the screens change, `displaysChanged` makes the link if there was none,
/// and restarts it only when it was just made, a display woke, or the window's display or its
/// refresh changed: the screens' parameters change with each step of the screen's brightness,
/// and a restart there drops frames (ADR 0422).
final class DisplayTicks: FrameTicks {
    private let makeLink: DisplayLinkMaker
    private var link: (any DisplayLink)?
    /// The display the window was last on.
    private var display: CGDirectDisplayID?
    /// Whether the window moved to another display since the link last restarted.
    private var moved = false
    /// What each tick calls, from `start` until `stop`.
    private var tick: (@Sendable () -> Void)?

    /// Throws when the link can't be made with a display active.
    init(makeLink: @escaping DisplayLinkMaker = CoreVideoLink.make) throws {
        self.makeLink = makeLink
        link = try makeLink()
        if link == nil {
            logger.notice("no display is active: the visualizer's ticks wait for one")
        }
    }

    /// Ticks at `display`'s refresh from now on, after the window moved to it; the same
    /// display again changes nothing.
    func follow(display: CGDirectDisplayID) {
        guard display != self.display else { return }
        self.display = display
        moved = true
        link?.follow(display: display)
    }

    func start(_ tick: @escaping @Sendable () -> Void) {
        self.tick = tick
        link?.start(tick)
    }

    func stop() {
        tick = nil
        link?.stop()
    }

    /// Makes the link if no display was active before, and restarts it if it's ticking and it
    /// was just made, a display `woke`, the window moved to another display, or its display's
    /// refresh changed, `refreshed`. A link running when its display slept isn't documented to
    /// resume on its own; any other change of the screens, as each step of the brightness is,
    /// leaves it ticking. Returns whether it restarted the link.
    @discardableResult func displaysChanged(woke: Bool, refreshed: Bool) -> Bool {
        var restart = woke || refreshed || moved
        moved = false
        if link == nil {
            restart = true
            do {
                link = try makeLink()
            } catch {
                logger.error(
                    "nothing draws: \(String(describing: error), privacy: .public)")
                return false
            }
            guard let link else { return false }
            if let display { link.follow(display: display) }
        }
        guard restart, let link, let tick else { return false }
        link.stop()
        link.start(tick)
        return true
    }
}

/// Ticks from a `CVDisplayLink`, on the link's own thread, at the refresh rate of the display
/// it follows. One path for every macOS the app runs on: `CVDisplayLink` is deprecated from
/// macOS 15, which warns only once the deployment target is 15.
final class CoreVideoLink: DisplayLink {
    private let link: CVDisplayLink

    private init(link: CVDisplayLink) {
        self.link = link
    }

    /// A link for the active displays, or nil when none is: a link can't be made while every
    /// display sleeps (`kCVReturnInvalidArgument`).
    static func make() throws -> (any DisplayLink)? {
        var made: CVDisplayLink?
        let status = CVDisplayLinkCreateWithActiveCGDisplays(&made)
        if status == kCVReturnSuccess, let made { return CoreVideoLink(link: made) }
        // Checked after the failure, so a display that slept in between isn't an error.
        var active: UInt32 = 0
        if CGGetActiveDisplayList(0, nil, &active) == .success, active == 0 { return nil }
        throw VisualizerError(description: "Couldn't make a display link: CVReturn \(status).")
    }

    deinit {
        CVDisplayLinkStop(link)
    }

    func follow(display: CGDirectDisplayID) {
        let status = CVDisplayLinkSetCurrentCGDisplay(link, display)
        guard status != kCVReturnSuccess else { return }
        logger.error("the display link couldn't follow display \(display): CVReturn \(status)")
    }

    func start(_ tick: @escaping @Sendable () -> Void) {
        let handled = CVDisplayLinkSetOutputHandler(link) { _, _, _, _, _ in
            tick()
            return kCVReturnSuccess
        }
        if handled != kCVReturnSuccess {
            logger.error("the display link took no handler, so nothing draws: CVReturn \(handled)")
        }
        guard !CVDisplayLinkIsRunning(link) else { return }
        let started = CVDisplayLinkStart(link)
        if started != kCVReturnSuccess {
            logger.error("the display link didn't start, so nothing draws: CVReturn \(started)")
        }
    }

    func stop() {
        CVDisplayLinkStop(link)
    }
}
