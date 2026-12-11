import CoreGraphics
import CoreVideo

/// What asks for the visualizer's frames: `tick` once each refresh, on a thread of the ticks'
/// own, from `start` until `stop` (ADR 0278). `DisplayTicks` follows a screen; the tests tick
/// from a timer.
protocol FrameTicks: AnyObject {
    func start(_ tick: @escaping @Sendable () -> Void)
    func stop()
}

/// Ticks from a `CVDisplayLink`, on the link's own thread, at the refresh rate of the display
/// it follows. One path for every macOS the app runs on: `CVDisplayLink` is deprecated from
/// macOS 15, which warns only once the deployment target is 15.
final class DisplayTicks: FrameTicks {
    private let link: CVDisplayLink

    init() throws {
        var made: CVDisplayLink?
        let status = CVDisplayLinkCreateWithActiveCGDisplays(&made)
        guard status == kCVReturnSuccess, let made else {
            throw VisualizerError(description: "Couldn't make a display link: CVReturn \(status).")
        }
        link = made
    }

    deinit {
        CVDisplayLinkStop(link)
    }

    /// Ticks at `display`'s refresh from now on, after the window moved to it.
    func follow(display: CGDirectDisplayID) {
        CVDisplayLinkSetCurrentCGDisplay(link, display)
    }

    func start(_ tick: @escaping @Sendable () -> Void) {
        CVDisplayLinkSetOutputHandler(link) { _, _, _, _, _ in
            tick()
            return kCVReturnSuccess
        }
        if !CVDisplayLinkIsRunning(link) { CVDisplayLinkStart(link) }
    }

    func stop() {
        CVDisplayLinkStop(link)
    }
}
