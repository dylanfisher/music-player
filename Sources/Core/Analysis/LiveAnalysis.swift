import Playback

/// What a live display calls once a frame: the features of what the output has played, as of
/// now (ADR 0243). One thread uses it, and one at a time reads an output.
public final class LiveAnalysis {
    /// No samples for this long is a pause or a gap rather than the wait between two of the
    /// device's IO cycles, so silence fills it from then on.
    static let quietSeconds = 0.1
    /// The most silence one call adds, so a call after a long wait does bounded work.
    static let maxSilenceSeconds = 0.5
    /// The most played audio one call analyzes. A longer backlog, after a stall of the caller,
    /// is read but its older part skipped, so a call does bounded work.
    static let maxBacklogSeconds = 0.5
    /// Samples moved per read.
    static let readSamples = 4096

    private let audio: (any PlayedAudio)?
    private let analyzer = LiveAnalyzer()
    private let leftBuffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: readSamples)
    private let rightBuffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: readSamples)
    /// The newest of what's been read and not yet analyzed, at most `maxBacklogSeconds` of it.
    private var leftBacklog: [Float] = []
    private var rightBacklog: [Float] = []
    private var backlogRateHz = 0.0
    /// Samples the last call handed to the analyzer.
    private(set) var lastAnalyzedSamples = 0
    private var skipped = false
    private var lastHeard: Double?
    private var lastCall: Double?

    /// Reads `audio` once tapping; nil, an output with nothing to tap, shows nothing.
    public init(_ audio: (any PlayedAudio)?) {
        self.audio = audio
    }

    deinit {
        if isTapping { audio?.tapStereo(false) }
        leftBuffer.deallocate()
        rightBuffer.deallocate()
    }

    /// Whether the output copies what it plays for this, which costs it a little: turn it on
    /// only while the features are drawn. Off by default.
    public var isTapping = false {
        didSet {
            guard isTapping != oldValue else { return }
            audio?.tapStereo(isTapping)
            forget()
        }
    }

    /// The features of what has played up to `now`, seconds on any steady clock.
    public func features(now: Double) -> LiveFeatures {
        defer { lastCall = now }
        guard isTapping, let audio else { return .untapped }
        var heard = false
        lastAnalyzedSamples = 0
        leftBacklog.removeAll(keepingCapacity: true)
        rightBacklog.removeAll(keepingCapacity: true)
        while true {
            guard let read = audio.readPlayedStereo(intoLeft: leftBuffer, right: rightBuffer) else {
                forget()
                return .untapped
            }
            if read.count > 0 {
                stage(
                    left: UnsafeBufferPointer(rebasing: leftBuffer[..<read.count]),
                    right: UnsafeBufferPointer(rebasing: rightBuffer[..<read.count]),
                    read.sampleRateHz)
                heard = true
            }
            if read.count < leftBuffer.count { break }
        }
        analyzeBacklog()
        if heard {
            lastHeard = now
        } else if let lastHeard, let lastCall, now - lastHeard >= Self.quietSeconds {
            let from = max(lastCall, lastHeard + Self.quietSeconds)
            analyzer.addSilence(seconds: min(now - from, Self.maxSilenceSeconds))
        }
        return analyzer.features
    }

    /// Keeps the newest `maxBacklogSeconds` of `left`/`right` and what was staged before,
    /// dropping the older part and, with it, what the analyzer holds, which no longer leads to
    /// what follows.
    private func stage(
        left: UnsafeBufferPointer<Float>, right: UnsafeBufferPointer<Float>, _ rateHz: Double
    ) {
        if rateHz != backlogRateHz {
            analyzeBacklog()
            backlogRateHz = rateHz
        }
        let capacity = Int(Self.maxBacklogSeconds * rateHz)
        leftBacklog.append(contentsOf: left)
        rightBacklog.append(contentsOf: right)
        if leftBacklog.count > capacity {
            let drop = leftBacklog.count - capacity
            leftBacklog.removeFirst(drop)
            rightBacklog.removeFirst(drop)
            skipped = true
        }
    }

    private func analyzeBacklog() {
        defer {
            leftBacklog.removeAll(keepingCapacity: true)
            rightBacklog.removeAll(keepingCapacity: true)
        }
        guard !leftBacklog.isEmpty else { return }
        if skipped { analyzer.reset() }
        skipped = false
        leftBacklog.withUnsafeBufferPointer { left in
            rightBacklog.withUnsafeBufferPointer { right in
                analyzer.addStereo(left: left, right: right, sampleRateHz: backlogRateHz)
            }
        }
        lastAnalyzedSamples += leftBacklog.count
    }

    private func forget() {
        analyzer.reset()
        lastHeard = nil
    }
}
