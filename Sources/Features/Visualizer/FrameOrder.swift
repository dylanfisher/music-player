import Metal

/// Holds each frame off the GPU until the one before it is done (ADR 0580). Frames read what the
/// last one wrote, so they hardly overlap anyway. But one that starts in the last quarter
/// millisecond of another can have Metal's driver wire 380 MB of its own memory first, with the GPU
/// idle for the 10 to 40 ms that takes.
///
/// The frames' thread alone uses it.
final class FrameOrder {
    /// Shared, not a plain event, so the CPU can let the next frame go when a buffer fails.
    private let event: any MTLSharedEvent
    /// What the last buffer committed signals.
    private(set) var committed: UInt64 = 0

    /// Nil where the GPU has no such event: frames then start as soon as they can.
    init?(device: any MTLDevice) {
        guard let event = device.makeSharedEvent() else { return nil }
        self.event = event
    }

    /// Has `commands`, with nothing encoded yet, wait for every buffer committed before.
    func start(_ commands: any MTLCommandBuffer) {
        commands.encodeWaitForEvent(event, value: committed)
    }

    /// Commits `commands`, with everything encoded, and has the next frame wait for it.
    func commit(_ commands: any MTLCommandBuffer) {
        committed += 1
        commands.encodeSignalEvent(event, value: committed)
        // A buffer that fails may never reach its signal. Setting a lower value than the event
        // has does nothing.
        commands.addCompletedHandler { [event, committed] done in
            if done.status == .error { event.signaledValue = committed }
        }
        commands.commit()
    }
}
