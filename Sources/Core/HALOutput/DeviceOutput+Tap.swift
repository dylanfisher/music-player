import HALRender
import Playback

/// The live tap (ADR 0243): `RenderStream` copies what it writes and discards to the ring this
/// gives, and the stream changing drops the last one's.
extension DeviceOutput {
    public var playedAudio: (any PlayedAudio)? { tap }

    /// The tap's ring for what's written to `stream`, while the tap is on and can read it.
    func tapRing(_ stream: RenderStream) -> TapRing? {
        tap.ring(for: stream) { [control] session, stereo in
            stream.tapFormat.flatMap { format in
                TapRing(format, session: session, owner: stream, stereo: stereo) {
                    control.consumed?() ?? HALRenderConsumedBytes(stream.render)
                }
            }
        }
    }
}
