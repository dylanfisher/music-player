/// The audio an output has played, as mono samples, for a live display (ADR 0243). Nothing is
/// copied until `tap(true)`. One reader at a time, on one thread.
public protocol PlayedAudio: AnyObject, Sendable {
    /// Starts or stops copying what the output queues. A stop drops what was copied.
    func tap(_ on: Bool)
    /// Moves the samples that have played since the last call into `samples`, oldest first, as
    /// many as fit; call again while it fills `samples`. Nil while nothing that has played was
    /// copied: the tap is off or has just turned on, nothing is loaded, or the stream is one
    /// that is never copied, such as DoP. A count of 0 is a pause, or audio not yet played.
    func readPlayed(into samples: UnsafeMutableBufferPointer<Float>) -> PlayedSamples?
}

/// How many samples a read moved, and their rate, which changes with the output's format.
public struct PlayedSamples: Sendable, Equatable {
    public var count: Int
    public var sampleRateHz: Double

    public init(count: Int, sampleRateHz: Double) {
        self.count = count
        self.sampleRateHz = sampleRateHz
    }
}
