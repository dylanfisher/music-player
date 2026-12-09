/// The audio an output has played, as mono or stereo samples, for a live display (ADR 0243,
/// ADR 0262). Nothing is copied until `tap(true)` or `tapStereo(true)`. One reader at a time,
/// on one thread.
public protocol PlayedAudio: AnyObject, Sendable {
    /// Starts or stops copying what the output queues as mono samples. A stop drops what was
    /// copied.
    func tap(_ on: Bool)
    /// Starts or stops copying what the output queues as stereo left and right frames. A stop
    /// drops what was copied. Outputs that only tap mono fall back to `tap(_:)`.
    func tapStereo(_ on: Bool)
    /// Moves the samples that have played since the last call into `samples`, oldest first, as
    /// many as fit; call again while it fills `samples`. Nil while nothing that has played was
    /// copied: the tap is off or has just turned on, nothing is loaded, or the stream is one
    /// that is never copied, such as DoP. A count of 0 is a pause, or audio not yet played.
    func readPlayed(into samples: UnsafeMutableBufferPointer<Float>) -> PlayedSamples?
    /// Moves the stereo frames that have played since the last call into `left` and `right`,
    /// oldest first, as many as fit in the shorter buffer; call again while it fills them. Nil
    /// while nothing that has played was copied. Outputs that only tap mono duplicate mono into
    /// both channels.
    func readPlayedStereo(
        intoLeft left: UnsafeMutableBufferPointer<Float>,
        right: UnsafeMutableBufferPointer<Float>
    ) -> PlayedSamples?
}

extension PlayedAudio {
    public func tapStereo(_ on: Bool) {
        tap(on)
    }

    public func readPlayedStereo(
        intoLeft left: UnsafeMutableBufferPointer<Float>,
        right: UnsafeMutableBufferPointer<Float>
    ) -> PlayedSamples? {
        let count = min(left.count, right.count)
        let mono = UnsafeMutableBufferPointer(rebasing: left[..<count])
        guard let read = readPlayed(into: mono) else { return nil }
        if read.count > 0 {
            right.baseAddress?.update(from: left.baseAddress!, count: read.count)
        }
        return read
    }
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
