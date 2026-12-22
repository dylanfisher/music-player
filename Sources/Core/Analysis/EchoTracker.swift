import Foundation
import simd

/// A delay heard live (ADR 0506): the gap its repeats come at, how much each falls, and how
/// sure the reading is. A gap of 0 is none.
package struct EchoReading: Sendable, Equatable {
    /// A repeat struck in the hops of the last call to add samples: its level as a share of
    /// the hit it repeats, and the seconds since that hit.
    package struct Repeat: Sendable, Equatable {
        package var share: Float
        package var seconds: Float
    }

    package var gapSeconds: Float
    /// Each repeat's level over the one before, as an amplitude: 0.6 falls by 4.4 dB a repeat.
    package var feedback: Float
    package var confidence: Float
    package var heard: Repeat?

    package static let none = EchoReading(gapSeconds: 0, feedback: 0, confidence: 0)
}

/// Reads a delay from the mid and high bands' energy every hop. A hit is a peak of that energy
/// `riseRatio` over the amplitude `riseHops` before; its level and its colour are what the
/// bands rose by, so a held sound under it counts for neither. Three hits a gap apart, of one
/// colour (`alike`), each falling by a share in `feedbacks` and the two shares within
/// `agreement`, are a delay's chain. Each chain raises the confidence, which falls over
/// `holdSeconds` without one; once a delay is known, one hit a gap after a louder one of its
/// colour, fallen by its share, is a repeat too.
///
/// A steady pattern holds its level, so it never falls. A pattern of accents falls and then
/// climbs part of the way back a gap later, which a delay never does: that ends the reading and
/// keeps it from firming for `doubtSeconds`. Values in, values out.
package struct EchoTracker {
    /// The gaps read, in seconds: a 16th at 150 BPM to a half note at 120.
    static let gaps: ClosedRange<Double> = 0.1...1.0
    static let feedbacks: ClosedRange<Float> = 0.25...0.8
    /// The most two shares of a chain, or a share and the delay's, may differ by, as a ratio.
    static let agreement: Float = 1.35
    /// The least two hits' bands agree, as the cosine between them, to be of one colour.
    static let alike: Float = 0.9
    static let riseRatio: Float = 1.6
    static let riseHops = 6
    /// A hit is its energy's most over this many hops before and `lateHops` after: a snare's
    /// repeat is known before `DrumTracker`, which reports a snare `ringHops` late, hears it.
    static let peakHops = 3
    static let lateHops = 2
    /// The least power of a hit, as a share of full scale's: -60 dB.
    static let leastPower: Float = 1e-6
    /// Hits closer than this are one.
    package static let refractorySeconds = 0.05
    /// A repeat's time may be off by this share of the gap, or by `slackHops`, the larger.
    static let slack = 0.03
    static let slackHops = 2.5
    /// The hits remembered, and how long: two of the longest gap.
    static let keptHits = 32
    static let keptSeconds = 2.2
    /// The share of the way to whole a chain raises the confidence, and the seconds it falls
    /// over without one.
    static let raise: Float = 0.4
    static let holdSeconds = 6.0
    /// The confidence from which one hit a gap after another is a repeat.
    static let knownDelay: Float = 0.3
    /// A chain's gap within this share of the reading's is the same delay.
    static let sameGap: Float = 0.08
    /// A hit this much over the last repeat, and under this share of the hit it repeats, climbs
    /// back part of the way.
    static let climb: Float = 1.15
    static let shortOfWhole: Float = 0.9
    static let doubtSeconds = 10.0

    private struct Hit {
        var seconds: Double
        var amplitude: Float
        /// The amplitude each band rose by, of unit length.
        var colour: SIMD16<Float>
        /// The hit this one repeats.
        var origin: (seconds: Double, amplitude: Float)?
    }

    private let hopSeconds: Double
    private let fall: Float
    private let doubtFall: Float
    /// The newest hops' bands, and their sums, oldest first.
    private var bands: [SIMD16<Float>]
    private var powers: [Float]
    private var hits: [Hit] = []
    private var hops = 0
    /// How far the chains are taken for a pattern of accents, 1 just after a climb.
    private var doubt: Float = 0
    private(set) var reading = EchoReading.none

    init(hopSeconds: Double) {
        self.hopSeconds = hopSeconds
        fall = Float(exp(-hopSeconds / Self.holdSeconds))
        doubtFall = Float(exp(-hopSeconds / Self.doubtSeconds))
        let kept = Self.riseHops + 1 + Self.lateHops
        bands = [SIMD16<Float>](repeating: .zero, count: kept)
        powers = [Float](repeating: 0, count: kept)
        hits.reserveCapacity(Self.keptHits)
    }

    /// Steps one hop whose bands hold `power`, each a share of full scale's, those under the
    /// mids 0. The reading's `heard` is this hop's repeat.
    mutating func advance(power: SIMD16<Float>) -> EchoReading {
        hops += 1
        bands.removeFirst()
        bands.append(power)
        powers.removeFirst()
        powers.append(power.sum())
        doubt *= doubtFall
        reading.heard = nil
        reading.confidence *= fall
        if reading.confidence < 1e-3 { reading = .none }
        let middle = Self.riseHops
        let peak = powers[middle]
        guard peak >= Self.leastPower,
            peak >= powers[(middle - Self.peakHops)...].max()!,
            peak >= Self.riseRatio * Self.riseRatio * powers[0]
        else { return reading }
        let seconds = Double(hops - Self.lateHops) * hopSeconds
        if let last = hits.last, seconds - last.seconds < Self.refractorySeconds {
            return reading
        }
        let rise = simd_max(bands[middle] - bands[0], .zero)
        let amplitude = rise.sum().squareRoot()
        hits.removeAll { seconds - $0.seconds > Self.keptSeconds }
        if hits.count == Self.keptHits { hits.removeFirst() }
        hear(
            Hit(
                seconds: seconds, amplitude: amplitude,
                colour: rise.squareRoot() / amplitude, origin: nil))
        return reading
    }

    /// Reads `hit` against those before it and keeps it.
    private mutating func hear(_ hit: Hit) {
        var hit = hit
        if let chain = chain(endingWith: hit) {
            take(gap: chain.gap, feedback: chain.feedback)
            if reading.confidence > 0 { hit.origin = chain.origin }
        } else if reading.confidence >= Self.knownDelay {
            hit.origin = known(hit)
        }
        if let origin = hit.origin {
            reading.heard = EchoReading.Repeat(
                share: hit.amplitude / origin.amplitude,
                seconds: Float(hit.seconds - origin.seconds))
        } else if climbs(hit) {
            doubt = 1
            reading = .none
        }
        hits.append(hit)
    }

    private func slack(_ gap: Double) -> Double {
        max(Self.slack * gap, Self.slackHops * hopSeconds)
    }

    /// The share `later` fell by from `earlier`, where it is a fall a delay makes and the two
    /// are of one colour.
    private func fell(_ earlier: Hit, _ later: Hit) -> Float? {
        let share = later.amplitude / earlier.amplitude
        guard Self.feedbacks.contains(share),
            simd_dot(earlier.colour, later.colour) >= Self.alike
        else { return nil }
        return share
    }

    /// The chain `end` ends whose shares agree best.
    private func chain(
        endingWith end: Hit
    ) -> (gap: Float, feedback: Float, origin: (seconds: Double, amplitude: Float))? {
        var best: (gap: Float, feedback: Float, origin: (seconds: Double, amplitude: Float))?
        var least = Self.agreement
        for (index, middle) in hits.enumerated() {
            let gap = end.seconds - middle.seconds
            guard Self.gaps.contains(gap), let late = fell(middle, end) else { continue }
            for first in hits[..<index]
            where abs(middle.seconds - first.seconds - gap) <= slack(gap) {
                guard let early = fell(first, middle) else { continue }
                let misfit = max(late / early, early / late)
                guard misfit <= least else { continue }
                least = misfit
                best = (
                    Float((end.seconds - first.seconds) / 2), (late * early).squareRoot(),
                    first.origin ?? (first.seconds, first.amplitude)
                )
            }
        }
        return best
    }

    /// The hit that `hit` repeats by the delay already read, from one hit a gap before it.
    private func known(_ hit: Hit) -> (seconds: Double, amplitude: Float)? {
        let gap = Double(reading.gapSeconds)
        for before in hits.reversed()
        where abs(hit.seconds - before.seconds - gap) <= slack(gap) {
            guard let share = fell(before, hit),
                max(share / reading.feedback, reading.feedback / share) <= Self.agreement
            else { continue }
            return before.origin ?? (before.seconds, before.amplitude)
        }
        return nil
    }

    /// Whether `hit` comes a gap after a repeat of its colour, louder than it and short of the
    /// hit it repeats: a pattern's accent.
    private func climbs(_ hit: Hit) -> Bool {
        guard reading.gapSeconds > 0 else { return false }
        let gap = Double(reading.gapSeconds)
        return hits.contains { before in
            guard let origin = before.origin,
                abs(hit.seconds - before.seconds - gap) <= slack(gap)
            else { return false }
            return hit.amplitude > Self.climb * before.amplitude
                && hit.amplitude < Self.shortOfWhole * origin.amplitude
                && simd_dot(before.colour, hit.colour) >= Self.alike
        }
    }

    /// Folds a chain into the reading: one at the reading's gap firms it, another while the
    /// reading is unsure replaces it, another while it is sure weakens it.
    private mutating func take(gap: Float, feedback: Float) {
        let raise = Self.raise * (1 - doubt)
        if reading.gapSeconds > 0, abs(gap / reading.gapSeconds - 1) <= Self.sameGap {
            reading.gapSeconds += (gap - reading.gapSeconds) * Self.raise
            reading.feedback += (feedback - reading.feedback) * Self.raise
            reading.confidence += (1 - reading.confidence) * raise
        } else if reading.confidence < Self.raise {
            reading = EchoReading(gapSeconds: gap, feedback: feedback, confidence: raise)
        } else {
            reading.confidence *= 1 - Self.raise
        }
    }
}
