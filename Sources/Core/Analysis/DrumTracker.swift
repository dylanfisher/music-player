import Foundation

/// One hop's drum hits (ADR 0261): each the strength of a hit found at this hop, 0 to 1, 0
/// for none, with how sure the tracker is of it.
package struct DrumReading: Sendable, Equatable {
    package var kick: Float
    package var snare: Float
    package var hat: Float
    package var kickConfidence: Float
    package var snareConfidence: Float
    package var hatConfidence: Float
    /// How long before this hop the snare and the hat struck: each is reported once it is
    /// sure, the kick at once.
    package var snareLateSeconds: Float = 0
    package var hatLateSeconds: Float = 0
    /// A tom's strength, 0 for none, its pitch in Hz and its step in semitones from the last
    /// tom of its run, 0 for a run's first; and a clap's strength, 0 for none
    /// (`TomClapTracker`, ADR 0475). Each is reported once judged, a tom about 0.1 s late.
    package var tom: Float = 0
    var tomPitchHz: Float = 0
    package var tomStep: Float = 0
    package var clap: Float = 0
    /// How long before this hop the tom and the clap struck.
    package var tomLateSeconds: Float = 0
    package var clapLateSeconds: Float = 0

    /// A hit this sure is heard as one: the reading sheet's lane and the picture's per-hit
    /// figure count it. The snare's most is 0.5, so a hit needs less.
    package static let heard: Float = 0.25

    /// Whether a kick, or a snare, is heard at this hop.
    package var isKick: Bool { kick > 0 && kickConfidence >= Self.heard }
    var isSnare: Bool { snare > 0 && snareConfidence >= Self.heard }

    /// The hits a bar a drum's course reads as 1 (ADR 0504): one on every sixteenth.
    package static let fullHits: Float = 16

    package static let none = DrumReading(
        kick: 0, snare: 0, hat: 0, kickConfidence: 0, snareConfidence: 0, hatConfidence: 0)

    /// The stronger of each hit here and in `other`: the hits of several hops heard at once.
    func merged(with other: DrumReading) -> DrumReading {
        let stronger = other.tom > tom ? other : self
        return DrumReading(
            kick: max(kick, other.kick), snare: max(snare, other.snare), hat: max(hat, other.hat),
            kickConfidence: max(kickConfidence, other.kickConfidence),
            snareConfidence: max(snareConfidence, other.snareConfidence),
            hatConfidence: max(hatConfidence, other.hatConfidence),
            snareLateSeconds: max(snareLateSeconds, other.snareLateSeconds),
            hatLateSeconds: max(hatLateSeconds, other.hatLateSeconds), tom: stronger.tom,
            tomPitchHz: stronger.tomPitchHz, tomStep: stronger.tomStep, clap: max(clap, other.clap),
            tomLateSeconds: stronger.tomLateSeconds,
            clapLateSeconds: max(clapLateSeconds, other.clapLateSeconds))
    }
}

/// The drums, from the live analysis's 1024-point spectrum every 256 samples (ADR 0261): the
/// kick from the low band's rise with the sustained bass masked out, each bin's median over
/// the last 0.4 s taken off (FitzGerald's harmonic part); the hats as `AccentTracker` finds
/// them, less one that is a snare's; and a snare or clap from a mid body and a 2 to 8 kHz
/// burst rising together, at low confidence, since a snare's body and noise are what other
/// sounds have too; a snare may land with a kick. Values in, values out; its buffers are made once.
package struct DrumTracker {
    static let kickHz = 30.0...150.0
    static let bodyHz = 150.0...600.0
    static let burstHz = 2000.0...8000.0
    /// The span each band's median is over: longer than a hit, shorter than a held note.
    static let medianSeconds = 0.4
    /// A hit's rise is over this many hops, so one that rises over two counts whole.
    static let riseHops = 2
    /// A rise this much over its recent mean, and at least the minimum, is a hit.
    static let thresholdRatio: Float = 1.6
    static let kickMinimum: Float = 0.04
    static let bodyMinimum: Float = 0.06
    static let burstMinimum: Float = 0.06
    static let thresholdSeconds = 0.5
    /// A struck bass note's harmonics rise from 300 Hz to 1 kHz with its lows, a kick's thud
    /// barely: a low rise is a kick only if the power gained there is under this share of the
    /// power gained in the lows (−10 dB), or if a snare's noise gains at least `snareShare`
    /// of it, so the rise there is the snare's, and the lows gain more than the snare's body
    /// above them: a snare struck alone reaches into the lows too, but its body outgains them.
    /// While a snare's burst has risen within `ringHops`, the lows must outgain the body however
    /// little the harmonics gain: a loud body near 180 Hz leaks into the lows and has few.
    static let harmonicsHz = 300.0...1000.0
    static let harmonicShare: Float = 0.1
    static let snareShare: Float = 2
    /// After a kick or a snare, the same waits this long.
    package static let refractorySeconds = 0.09
    /// Under -60 dB a band is quiet, and its flicker no hit.
    static let quiet = LiveAnalyzer.scaled(1e-6)
    /// A kick is loud in the lows: under -30 dB they hold none, and a tone's splatter there
    /// as its note changes is no kick.
    static let quietKick = LiveAnalyzer.scaled(1e-3)
    /// A snare's body and burst rise within this many hops of each other.
    static let togetherHops = 2
    /// How long a snare's burst must ring to be one, in hops of 5.8 ms: a kick's click and a
    /// hat have faded by then. The snare and the hats are reported this late.
    static let ringHops = 4
    /// A hat waits this long, as long as a snare it might be part of takes to be found.
    static let hatHops = ringHops + 2 * togetherHops + 1
    /// The most each confidence reaches: the snare is the hard one, and the kick stays under
    /// `TrackerRun.leading`, a hint, since a sequenced bass with no drums still strikes kicks
    /// (ADR 0261).
    package static let kickTrust: Float = 0.4
    static let hatTrust: Float = 0.7
    static let snareTrust: Float = 0.5
    /// A kick's rise, in the live analysis's 0-to-1 dB scale, at which its strength is whole.
    static let fullKick: Float = 0.5

    private let kickBins: Range<Int>
    private let bodyBins: Range<Int>
    private let burstBins: Range<Int>
    private let medianHops: Int
    private let hopSeconds: Float
    /// The power over the last `medianHops` of each kick bin, then of the body and the burst
    /// bands, a ring per row.
    private var lowHistory: [Float]
    private var lowNewest = 0
    private var lowFilled = 0
    private var scratch: [Float]
    /// The masked low energy of the last `riseHops + 1` hops, on the 0-to-1 scale.
    private var kickLevels: [Float]
    /// How far the body and the burst stood over their medians the last `riseHops + 1` hops.
    private var bandLevels: [Float]
    private var means = SIMD3<Float>.zero
    private let thresholdFollow: Float
    private let refractoryHops: Int
    private var kickQuiet = 0
    private var snareQuiet = 0
    /// Hops since the body rose and the burst rose, capped.
    private var sinceBody = Int.max / 2
    private var sinceBurst = Int.max / 2
    private var bodyRise: Float = 0
    /// Hops since a snare's onset or a hat began waiting, nil for none, and the snare's rise.
    private var pendingSnare: Int?
    private var pendingHat: Int?
    private var pendingRise: Float = 0
    private var burstRise: Float = 0
    private let harmonicBins: Range<Int>
    /// Each bin's power up to the burst band's top, the last `riseHops + 1` hops, a ring of
    /// rows, and the row the next hop writes.
    private var powers: [Float]
    private var powerNewest = 0

    init(
        rateHz: Double, points: Int = LiveAnalyzer.points, hopSamples: Int = LiveAnalyzer.hopSamples
    ) {
        let binHz = rateHz / Double(points)
        func bins(_ range: ClosedRange<Double>) -> Range<Int> {
            let first = max(1, Int((range.lowerBound / binHz).rounded()))
            return
                first..<max(
                    first + 1, min(points / 2, Int((range.upperBound / binHz).rounded()) + 1))
        }
        kickBins = bins(Self.kickHz)
        bodyBins = bins(Self.bodyHz)
        burstBins = bins(Self.burstHz)
        harmonicBins = bins(Self.harmonicsHz)
        powers = [Float](repeating: 0, count: burstBins.upperBound * (Self.riseHops + 1))
        let hopSeconds = Double(hopSamples) / rateHz
        self.hopSeconds = Float(hopSeconds)
        medianHops = max(3, Int((Self.medianSeconds / hopSeconds).rounded()))
        lowHistory = [Float](repeating: 0, count: (kickBins.count + 2) * medianHops)
        scratch = [Float](repeating: 0, count: medianHops)
        kickLevels = [Float](repeating: 0, count: Self.riseHops + 1)
        bandLevels = [Float](repeating: 0, count: 2 * (Self.riseHops + 1))
        thresholdFollow = Float(exp(-hopSeconds / Self.thresholdSeconds))
        refractoryHops = Int((Self.refractorySeconds / hopSeconds).rounded(.up))
    }

    /// Hears one hop's `spectrum`, a power spectrum of `points` as `PowerSpectrum` gives it,
    /// and whether `AccentTracker` found a hat in it.
    mutating func advance(
        spectrum: UnsafeBufferPointer<Float>, fullScalePower: Float, hat: Bool
    ) -> DrumReading {
        var reading = DrumReading.none
        let kick = kickRise(spectrum, fullScalePower)
        let body = rise(spectrum, fullScalePower, bins: bodyBins, band: 0)
        let burst = rise(spectrum, fullScalePower, bins: burstBins, band: 1)
        let bodyThreshold = max(Self.bodyMinimum, means[1] * Self.thresholdRatio)
        let burstThreshold = max(Self.burstMinimum, means[2] * Self.thresholdRatio)
        sinceBody += 1
        sinceBurst += 1
        if body > bodyThreshold {
            sinceBody = 0
            bodyRise = max(bodyRise, body / bodyThreshold)
        }
        if burst > burstThreshold {
            sinceBurst = 0
            burstRise = max(burstRise, burst / burstThreshold)
        }
        if sinceBody > Self.togetherHops { bodyRise = 0 }
        if sinceBurst > Self.togetherHops { burstRise = 0 }
        let kickThreshold = max(Self.kickMinimum, means[0] * Self.thresholdRatio)
        let lowLed = shapeOfAKick(spectrum)
        if kick > kickThreshold, lowLed, kickQuiet == 0 {
            reading.kick = min(kick / Self.fullKick, 1)
            reading.kickConfidence = Self.kickTrust * smoothstep(1, 2, kick / kickThreshold)
            kickQuiet = refractoryHops
        }
        kickQuiet = max(0, kickQuiet - 1)
        // A snare's noise rings on where a kick's click and a hat are already gone: one whose
        // body and burst rose together is a snare only if the burst still stands
        // `ringHops` later, and a hat found at its onset is the snare's.
        if let waited = pendingSnare {
            // The hop both passed their thresholds in may catch only the start of the rise.
            pendingRise = max(pendingRise, min(bodyRise, burstRise))
            if waited >= Self.ringHops {
                pendingSnare = nil
                if bandLevels[Self.riseHops + 1] >= Self.burstMinimum / 2 {
                    reading.snare = smoothstep(1, 2, pendingRise)
                    reading.snareConfidence = Self.snareTrust * smoothstep(1, 2, pendingRise)
                    reading.snareLateSeconds = Float(waited) * hopSeconds
                    snareQuiet = refractoryHops + 1
                    pendingHat = nil
                }
            } else {
                pendingSnare = waited + 1
            }
        } else if sinceBody <= Self.togetherHops, sinceBurst <= Self.togetherHops, snareQuiet == 0 {
            pendingSnare = 1
            pendingRise = min(bodyRise, burstRise)
        }
        snareQuiet = max(0, snareQuiet - 1)
        if let hatWaited = pendingHat {
            if hatWaited >= Self.hatHops {
                reading.hat = 1
                reading.hatConfidence = Self.hatTrust
                reading.hatLateSeconds = Float(hatWaited) * hopSeconds
                pendingHat = nil
            } else {
                pendingHat = hatWaited + 1
            }
        }
        // A hat while a snare rings is its noise again.
        if hat, pendingHat == nil, snareQuiet == 0 { pendingHat = 1 }
        means = means * thresholdFollow + SIMD3(kick, body, burst) * (1 - thresholdFollow)
        return reading
    }

    /// The low energy's rise over `riseHops` with the sustained part masked out: how far the
    /// kick bins' power stands over the sum of their medians of the last `medianSeconds`, on
    /// the 0-to-1 scale, so a held bass, however loud, stands at 0.
    private mutating func kickRise(_ spectrum: UnsafeBufferPointer<Float>, _ full: Float) -> Float {
        // The kick is read first each hop: it moves the rings on.
        lowNewest = (lowNewest + 1) % medianHops
        lowFilled = min(lowFilled + 1, medianHops)
        var power: Float = 0
        var sustained: Float = 0
        for (row, bin) in kickBins.enumerated() {
            lowHistory[row * medianHops + lowNewest] = spectrum[bin] / full
            power += spectrum[bin] / full
            sustained += median(row)
        }
        for index in stride(from: Self.riseHops, to: 0, by: -1) {
            kickLevels[index] = kickLevels[index - 1]
        }
        kickLevels[0] = max(
            LiveAnalyzer.scaled(power) - max(LiveAnalyzer.scaled(sustained), Self.quietKick), 0)
        return max(kickLevels[0] - kickLevels[Self.riseHops], 0)
    }

    /// The median of row `row`'s history so far.
    private mutating func median(_ row: Int) -> Float {
        for index in 0..<lowFilled {
            let value = lowHistory[row * medianHops + (lowNewest - index + medianHops) % medianHops]
            var place = index
            while place > 0 && scratch[place - 1] > value {
                scratch[place] = scratch[place - 1]
                place -= 1
            }
            scratch[place] = value
        }
        return scratch[lowFilled / 2]
    }

    /// Whether the power gained over the last `riseHops` is a kick's: nearly all in the lows,
    /// or with a snare's noise gaining as much as the harmonics; and, by that noise or with a
    /// snare's burst just risen, the lows gaining more than the body over them. Each bin's gain
    /// counts on its own, so a new note's partials count while the last note's fade.
    private mutating func shapeOfAKick(_ spectrum: UnsafeBufferPointer<Float>) -> Bool {
        let width = burstBins.upperBound
        let newest = powerNewest
        powerNewest = (powerNewest + 1) % (Self.riseHops + 1)
        // The ring's next row is the oldest, `riseHops` back.
        let oldest = powerNewest
        func gain(_ bins: Range<Int>) -> Float {
            var sum: Float = 0
            for bin in bins {
                sum += max(spectrum[bin] - powers[oldest * width + bin], 0)
            }
            return sum
        }
        let low = gain(kickBins)
        let harmonics = gain(harmonicBins)
        let noise = gain(burstBins)
        let body = gain(kickBins.upperBound..<bodyBins.upperBound)
        for bin in 0..<width { powers[newest * width + bin] = spectrum[bin] }
        if sinceBurst <= Self.ringHops, body > low { return false }
        return harmonics <= low * Self.harmonicShare
            || (noise >= harmonics * Self.snareShare && body <= low)
    }

    /// The rise over `riseHops` of how far the summed power of `bins` stands over its median
    /// of the last `medianSeconds`, on the 0-to-1 scale: a band's level against itself, so
    /// neither a held tone's flicker in a short window nor a hat's faint lows lift it the way
    /// a snare does.
    private mutating func rise(
        _ spectrum: UnsafeBufferPointer<Float>, _ full: Float, bins: Range<Int>, band: Int
    ) -> Float {
        var sum: Float = 0
        for bin in bins { sum += spectrum[bin] }
        let row = kickBins.count + band
        lowHistory[row * medianHops + lowNewest] = sum / full
        let base = band * (Self.riseHops + 1)
        for index in stride(from: Self.riseHops, to: 0, by: -1) {
            bandLevels[base + index] = bandLevels[base + index - 1]
        }
        bandLevels[base] = max(
            LiveAnalyzer.scaled(sum / full) - max(LiveAnalyzer.scaled(median(row)), Self.quiet), 0)
        return max(bandLevels[base] - bandLevels[base + Self.riseHops], 0)
    }
}
