import Accelerate
import Foundation

/// How far a filter's resonance travels (ADR 0631): in octaves a second, over about two bars. The
/// resonance is the peak that stands furthest out of the spectrum's envelope, whose bands are too
/// wide to tell one harmonic from the next. While the peak moves without a break, within a note or
/// from one to the next, each `countedOctaves` it has gone counts, so a sung slide or a peak's
/// flicker counts for little and a held tone for nothing. A piano's peak jumps from note to note,
/// and a jump counts for nothing either. Values in, values out; its buffers are made once.
struct ResonanceTravel {
    static let bandsPerOctave = 6
    /// The power is averaged over this long: within one window a low note's harmonics beat.
    static let evenSeconds = 0.023
    /// How far the peak stands over the envelope between a half and one and a half octaves away,
    /// in dB, from nothing to a whole resonance.
    static let prominenceDB: ClosedRange<Float> = 3...12
    /// A peak this far under the envelope's top isn't the line's, and one closer counts for more.
    static let rangeDB: Float = 18
    static let quieterShare: Float = 0.025
    static let quietestShare: Float = 0.2
    /// The least a peak stands out to be followed.
    static let leastHeard: Float = 0.05
    /// Further than this in one hop is a jump.
    static let jumpOctaves: Float = 0.15
    /// How far the peak goes from where it last counted to count again.
    static let countedOctaves: Float = 0.3
    /// The seconds the travel is averaged over, two bars at 120 BPM.
    static let overSeconds = 4.0

    /// The travel now, in octaves a second.
    private(set) var octavesASecond: Float = 0

    private let bandCount: Int
    /// Each band's first bin, its count of bins, and where its weights start in `weights`.
    private var spans: [(first: Int, count: Int, at: Int)] = []
    private var weights: [Float] = []
    /// The bands' power the last hops, a row a hop, the slot of the newest, and their mean in dB.
    private var rows: [Float]
    private let rowCount: Int
    private var newest = 0
    private var levels: [Float]
    private let hopSeconds: Float
    private let keep: Float
    /// Where the peak was the last hop, nil with none, and where it last counted, in octaves.
    private var last: Float?
    private var counted: Float = 0

    init(rangeHz: ClosedRange<Double>, binHz: Double, bins: Int, hopSeconds: Double) {
        let octaves = log2(rangeHz.upperBound / rangeHz.lowerBound)
        bandCount = Int(octaves * Double(Self.bandsPerOctave))
        for band in 0..<bandCount {
            let middle =
                rangeHz.lowerBound * pow(2, (Double(band) + 0.5) / Double(Self.bandsPerOctave))
                / binHz
            // At least a bin and a half to each side, or a low band would hold one harmonic.
            let reach = max(middle * (pow(2, 1 / Double(Self.bandsPerOctave)) - 1), 1.5)
            let first = min(max(1, Int((middle - reach).rounded(.up))), bins - 1)
            let end = max(min(Int(middle + reach) + 1, bins), first + 1)
            let shares = (first..<end).map { Float(max(1 - abs(Double($0) - middle) / reach, 0)) }
            let sum = max(shares.reduce(0, +), 1e-6)
            spans.append((first, shares.count, weights.count))
            weights += shares.map { $0 / sum }
        }
        rowCount = max(1, Int((Self.evenSeconds / hopSeconds).rounded()))
        rows = [Float](repeating: 0, count: rowCount * bandCount)
        levels = [Float](repeating: 0, count: bandCount)
        self.hopSeconds = Float(hopSeconds)
        keep = Float(exp(-hopSeconds / Self.overSeconds))
    }

    /// Forgets what was heard, as at a seek.
    mutating func reset() {
        rows.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        (octavesASecond, last) = (0, nil)
    }

    /// Hears one hop's `power` spectrum; under `floorDB` there is nothing to follow.
    mutating func advance(
        power: UnsafeBufferPointer<Float>, fullScalePower: Float, floorDB: Float
    ) {
        newest = (newest + 1) % rowCount
        for band in 0..<bandCount {
            let span = spans[band]
            var sum: Float = 0
            weights.withUnsafeBufferPointer { weights in
                vDSP_dotpr(
                    power.baseAddress! + span.first, 1, weights.baseAddress! + span.at, 1, &sum,
                    vDSP_Length(span.count))
            }
            rows[newest * bandCount + band] = sum
        }
        var loudest: Float = -200
        for band in 0..<bandCount {
            var sum: Float = 0
            for row in 0..<rowCount { sum += rows[row * bandCount + band] }
            levels[band] = 10 * log10(max(sum / Float(rowCount) / fullScalePower, 1e-12))
            loudest = max(loudest, levels[band])
        }
        let peak = loudest > floorDB ? resonance(loudest: loudest) : nil
        octavesASecond *= keep
        guard let peak else {
            last = nil
            return
        }
        if let last, abs(peak.octaves - last) < Self.jumpOctaves {
            let gone = abs(peak.octaves - counted)
            if gone > Self.countedOctaves {
                octavesASecond += peak.heard * gone / hopSeconds * (1 - keep)
                counted = peak.octaves
            }
        } else {
            counted = peak.octaves
        }
        last = peak.octaves
    }

    /// The peak that stands out furthest: where it is, in octaves over the range's low end, and
    /// how far it stands out, 0 to 1; nil with none.
    private func resonance(loudest: Float) -> (octaves: Float, heard: Float)? {
        var best: (octaves: Float, heard: Float)?
        for band in 1..<bandCount - 1 {
            let level = levels[band]
            guard level > levels[band - 1], level >= levels[band + 1],
                level > loudest - Self.rangeDB
            else { continue }
            var sum: Float = 0
            var count: Float = 0
            for side in (Self.bandsPerOctave / 2 + 1)...(Self.bandsPerOctave * 3 / 2) {
                if band >= side { (sum, count) = (sum + levels[band - side], count + 1) }
                if band + side < bandCount { (sum, count) = (sum + levels[band + side], count + 1) }
            }
            let heard =
                smoothstep(
                    Self.prominenceDB.lowerBound, Self.prominenceDB.upperBound,
                    level - sum / max(count, 1))
                * max(Self.quietestShare, 1 + Self.quieterShare * (level - loudest))
            guard heard > max(best?.heard ?? 0, Self.leastHeard) else { continue }
            let offset = parabolicOffset(levels[band - 1], level, levels[band + 1])
            best = ((Float(band) + offset) / Float(Self.bandsPerOctave), heard)
        }
        return best
    }
}
