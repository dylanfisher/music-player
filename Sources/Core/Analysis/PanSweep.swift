import Foundation

/// A sound sweeping from side to side (ADR 0506), as an auto-pan moves it: how many times a
/// second, half its swing on the pan's -1 to 1, how sure, and where it is now from the sweep's
/// middle. All 0 for none.
package struct PanMotion: Sendable, Equatable {
    package var rateHz: Float = 0
    package var depth: Float = 0
    package var confidence: Float = 0
    package var offset: Float = 0

    package static let none = PanMotion()
}

/// Reads an auto-pan from one band group's live pan every hop. The pan is measured from its own
/// slow mean; each time it passes `hysteresis` to the other side is a crossing, and
/// `leastCrossings` of them, evenly spaced and with a swing of `depths`, are a sweep. The pan
/// must also glide: hats on one side and a snare in the middle turn it from side to side as
/// evenly, but it jumps at each hit. A sweep that stops is forgotten after `staleSpans` of its
/// spacing. Values in, values out.
struct PanSweep {
    /// The sweeps read, in Hz. Over 1.5 a glide is as steep as a jump the pan's own ease lets
    /// through (`LiveAnalyzer.panSeconds`), and too fast to follow with the eye.
    static let rates: ClosedRange<Float> = 0.1...1.5
    static let middleSeconds = 3.0
    static let hysteresis: Float = 0.04
    static let leastCrossings = 5
    /// The most a span may differ from their mean, as a share of it.
    static let evenness: Float = 0.25
    /// The swing over which a sweep counts, from none to whole.
    static let depths: ClosedRange<Float> = 0.05...0.15
    /// The hops a glide's slope is taken over, and the most it may be of a sine's steepest.
    static let glideHops = 8
    static let steepest: Float = 2.2
    static let staleSpans: Float = 1.5

    private let hopSeconds: Float
    private let middleFollow: Float
    private var middle: Float?
    private var side: Float = 0
    /// The last `glideHops` pans, a ring, and the row the next writes.
    private var recent = [Float](repeating: 0, count: glideHops)
    private var newest = 0
    /// Since the last crossing: the furthest from the middle, and the steepest slope a second.
    private var swing: Float = 0
    private var slope: Float = 0
    /// The last crossings' times, with the swing and slope before each.
    private var crossings: [(seconds: Float, swing: Float, slope: Float)] = []
    private var seconds: Float = 0
    private(set) var motion = PanMotion.none

    init(hopSeconds: Double) {
        self.hopSeconds = Float(hopSeconds)
        middleFollow = Float(exp(-hopSeconds / Self.middleSeconds))
        crossings.reserveCapacity(Self.leastCrossings)
    }

    /// Steps one hop of the group's `pan`; with nothing `heard` the pan says nothing.
    mutating func advance(pan: Float, heard: Bool) -> PanMotion {
        seconds += hopSeconds
        if heard { follow(pan) }
        if motion.rateHz > 0, let last = crossings.last,
            seconds - last.seconds > Self.staleSpans / (2 * motion.rateHz)
        {
            motion = .none
            crossings.removeAll(keepingCapacity: true)
        }
        return motion
    }

    private mutating func follow(_ pan: Float) {
        guard let before = middle else {
            middle = pan
            for index in recent.indices { recent[index] = pan }
            return
        }
        let middle = pan + (before - pan) * middleFollow
        self.middle = middle
        let offset = pan - middle
        swing = max(swing, abs(offset))
        slope = max(slope, abs(pan - recent[newest]) / (Float(Self.glideHops) * hopSeconds))
        recent[newest] = pan
        newest = (newest + 1) % Self.glideHops
        if (side >= 0 && offset < -Self.hysteresis) || (side <= 0 && offset > Self.hysteresis) {
            side = offset > 0 ? 1 : -1
            if crossings.count == Self.leastCrossings { crossings.removeFirst() }
            crossings.append((seconds, swing, slope))
            (swing, slope) = (0, 0)
            judge()
        }
        motion.offset = motion.confidence > 0 ? offset : 0
    }

    /// Reads the sweep from the last crossings. The first one's swing is from before them.
    private mutating func judge() {
        motion = .none
        guard crossings.count == Self.leastCrossings else { return }
        let spans = Float(crossings.count - 1)
        let mean = (crossings.last!.seconds - crossings[0].seconds) / spans
        var (uneven, depth, slope): (Float, Float, Float) = (0, 0, 0)
        for index in 1..<crossings.count {
            let span = crossings[index].seconds - crossings[index - 1].seconds
            uneven = max(uneven, abs(span / mean - 1))
            depth += crossings[index].swing / spans
            slope += crossings[index].slope / spans
        }
        let rate = 1 / (2 * mean)
        guard uneven <= Self.evenness, Self.rates.contains(rate),
            slope <= Self.steepest * 2 * .pi * rate * depth
        else { return }
        let sure = smoothstep(Self.depths.lowerBound, Self.depths.upperBound, depth)
        motion = PanMotion(
            rateHz: rate, depth: depth, confidence: sure * (1 - uneven), offset: 0)
    }
}

/// Reads a mix opening wide (ADR 0506): how far the width of the last second is over its level
/// of the seconds before, 0 to 1, falling back as the new width becomes the usual one. Silence
/// has no width, so it is left out. Values in, values out.
struct Widening {
    static let recentSeconds = 1.0
    static let baseSeconds = 8.0
    /// The rise over which a widening counts, from none to whole.
    static let rises: ClosedRange<Float> = 0.04...0.15

    private let recentShare: Float
    private let baseShare: Float
    /// The width of the last second and of the seconds before, each the mean of what was heard
    /// while that is shorter, and the hops heard.
    private var recent: Float = 0
    private var base: Float = 0
    private var heardHops: Float = 0

    init(hopSeconds: Double) {
        recentShare = Float(1 - exp(-hopSeconds / Self.recentSeconds))
        baseShare = Float(1 - exp(-hopSeconds / Self.baseSeconds))
    }

    mutating func advance(width: Float, heard: Bool) -> Float {
        if heard {
            heardHops += 1
            recent += (width - recent) * max(recentShare, 1 / heardHops)
            base += (width - base) * max(baseShare, 1 / heardHops)
        }
        return smoothstep(Self.rises.lowerBound, Self.rises.upperBound, recent - base)
    }
}
