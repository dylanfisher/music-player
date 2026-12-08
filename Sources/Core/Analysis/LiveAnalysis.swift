import Playback

/// What a live display calls once a frame: the features of what the output has played, as of
/// now (ADR 0243). One thread uses it, and one at a time reads an output.
public final class LiveAnalysis {
    /// No samples for this long is a pause or a gap rather than the wait between two of the
    /// device's IO cycles, so silence fills it from then on.
    static let quietSeconds = 0.1
    /// The most silence one call adds, so a call after a long wait does bounded work.
    static let maxSilenceSeconds = 0.5
    /// Samples moved per read.
    static let readSamples = 4096

    private let audio: (any PlayedAudio)?
    private let analyzer = LiveAnalyzer()
    private let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: readSamples)
    private var lastHeard: Double?
    private var lastCall: Double?

    /// Reads `audio` once tapping; nil, an output with nothing to tap, shows nothing.
    public init(_ audio: (any PlayedAudio)?) {
        self.audio = audio
    }

    deinit {
        if isTapping { audio?.tap(false) }
        buffer.deallocate()
    }

    /// Whether the output copies what it plays for this, which costs it a little: turn it on
    /// only while the features are drawn. Off by default.
    public var isTapping = false {
        didSet {
            guard isTapping != oldValue else { return }
            audio?.tap(isTapping)
            forget()
        }
    }

    /// The features of what has played up to `now`, seconds on any steady clock.
    public func features(now: Double) -> LiveFeatures {
        defer { lastCall = now }
        guard isTapping, let audio else { return .untapped }
        var heard = false
        while true {
            guard let read = audio.readPlayed(into: buffer) else {
                forget()
                return .untapped
            }
            if read.count > 0 {
                analyzer.add(
                    UnsafeBufferPointer(rebasing: buffer[..<read.count]),
                    sampleRateHz: read.sampleRateHz)
                heard = true
            }
            if read.count < buffer.count { break }
        }
        if heard {
            lastHeard = now
        } else if let lastHeard, let lastCall, now - lastHeard >= Self.quietSeconds {
            let from = max(lastCall, lastHeard + Self.quietSeconds)
            analyzer.addSilence(seconds: min(now - from, Self.maxSilenceSeconds))
        }
        return analyzer.features
    }

    private func forget() {
        analyzer.reset()
        lastHeard = nil
    }
}
