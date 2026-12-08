import Playback

/// A track's place in the ring buffer. It keeps the track's file open, so a seek back into it
/// after decoding moved on doesn't open the file again, which on a NAS costs a round trip or two.
struct Segment {
    let track: Track
    var item: OutputItem { track.item }
    /// The count of bytes written when its first byte went in.
    let startByte: UInt64
    /// Where in the file it starts, after a seek.
    let startSeconds: Double
    let durationSeconds: Double
    let signal: TrackSignal

    func info(_ stream: RenderStream) -> TrackInfo {
        TrackInfo(durationSeconds: durationSeconds, outputFormat: stream.outputFormat)
    }
}
