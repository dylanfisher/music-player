import Foundation

/// Texture and space from a track's hops (ADR 0274).
/// - Reverb: how far a hit's band group falls in the 150 ms after it, against how far it rose
///   from what sounded before: a dry hit falls back all the way, one in a large room a few dB.
///   Read as the seconds a fall at that rate takes to cover 60 dB.
/// - Grain: soft, narrow spikes in the highs off the beat's 16ths, as vinyl crackle gives, and
///   a floor in the highs that never empties, as hiss gives.
enum TextureReader {
    /// The hits read for reverb are this far from the next in their group, and among the
    /// strongest share of its peaks.
    static let hitGapSeconds = 0.35
    static let strongShare = 0.6
    /// How long after a hit its fall is read.
    static let fallSeconds = 0.15
    /// The least rise of a hit, in dB, for its fall to say anything.
    static let leastRiseDB: Float = 10
    /// The hits for a sure reading.
    static let sureHits: Float = 20
    /// A crackle's spike: at least this many dB over the level this far on each side, and no
    /// more than this, which a hit is.
    static let spikeDB: ClosedRange<Float> = 4...18
    static let spikeSideSeconds = 0.035
    /// Crackles a second for full grain.
    static let fullCrackle: Float = 4
    /// A spike this near a 16th, in beats, may be a hat.
    static let sixteenthReach = 0.06

    static let dbScale = -LiveAnalyzer.floorDB

    static func reverb(_ input: DeepMapInput) -> (seconds: Float, confidence: Float) {
        var estimates: [Float] = []
        let fallHops = Int((fallSeconds / input.hopSeconds).rounded())
        let preHops = max(2, Int((0.03 / input.hopSeconds).rounded()))
        for (group, flux) in [(2, input.midFlux), (3, input.highFlux)] {
            let peaks = BeatGrid.peaks(
                flux, firstSeconds: input.firstHopSeconds, hopSeconds: input.hopSeconds)
            guard peaks.times.count >= 4 else { continue }
            let strong = DeepMath.percentile(peaks.strengths, 1 - strongShare)
            for index in peaks.times.indices where peaks.strengths[index] >= strong {
                let time = peaks.times[index]
                let next = index + 1 < peaks.times.count ? peaks.times[index + 1] : .infinity
                let last = index > 0 ? peaks.times[index - 1] : -.infinity
                guard next - time >= hitGapSeconds, time - last >= 0.1 else { continue }
                let hop = input.hop(at: time)
                guard hop >= preHops, hop + fallHops + preHops < input.hopCount else { continue }
                var top = hop
                for candidate in hop...(hop + preHops)
                where input.groupLevel(group, hop: candidate) > input.groupLevel(group, hop: top) {
                    top = candidate
                }
                let peak = input.groupLevel(group, hop: top)
                let before = input.groupLevel(group, hop: hop - preHops)
                let after = input.groupLevel(group, hop: top + fallHops)
                let rise = (peak - before) * dbScale
                guard rise >= leastRiseDB else { continue }
                let fall = min(max((peak - after) * dbScale, 0.5), rise)
                estimates.append(60 * Float(fallSeconds) / fall)
            }
        }
        guard estimates.count >= 3 else { return (0, 0) }
        let median = DeepMath.percentile(estimates, 0.5)
        let spread =
            (DeepMath.percentile(estimates, 0.75) - DeepMath.percentile(estimates, 0.25))
            / max(median, 1e-3)
        let confidence =
            DeepMath.clamp(Float(estimates.count) / sureHits) * DeepMath.clamp(1.5 - spread)
        return (min(median, 20), confidence)
    }

    static func grain(_ input: DeepMapInput, grid: BeatGrid?) -> (
        grain: Float, confidence: Float, cracklesPerSecond: Float
    ) {
        let side = max(2, Int((spikeSideSeconds / input.hopSeconds).rounded()))
        guard input.hopCount > 4 * side else { return (0, 0, 0) }
        let high = (0..<input.hopCount).map { input.groupLevel(3, hop: $0) }
        let heard = (0..<input.hopCount).filter { hop in
            (0..<4).contains { input.groupLevel($0, hop: hop) >= 0.3 }
        }
        guard heard.count > input.hopCount / 4 else { return (0, 0, 0) }
        var spikesByWindow: [Int: Int] = [:]
        let windowHops = Int(10 / input.hopSeconds)
        var spikes = 0
        var hop = side
        while hop < input.hopCount - side {
            let around = max(high[hop - side], high[hop + side])
            let rise = (high[hop] - around) * dbScale
            let isPeak = high[hop] >= high[hop - 1] && high[hop] > high[hop + 1]
            guard isPeak, spikeDB.contains(rise) else {
                hop += 1
                continue
            }
            var offGrid = true
            if let grid {
                let beats = (input.seconds(ofHop: hop) - grid.firstSeconds) / grid.beatSeconds
                let sixteenths = beats * 4
                offGrid = abs(sixteenths - sixteenths.rounded()) / 4 > sixteenthReach
            }
            if offGrid {
                spikes += 1
                spikesByWindow[hop / windowHops, default: 0] += 1
            }
            hop += side
        }
        // Off the 16ths only part of the time is searched: what a random crackle would leave.
        let searched = grid == nil ? 1 : 1 - Float(sixteenthReach * 2 * 4)
        let seconds = Float(heard.count) * Float(input.hopSeconds)
        let rate = Float(spikes) / searched / seconds
        let heardHigh = heard.map { high[$0] }
        let floorGap =
            (DeepMath.percentile(heardHigh, 0.5) - DeepMath.percentile(heardHigh, 0.1))
            * dbScale
        // A floor within 6 dB of the median never empties; a gap of 20 dB or more does.
        let floorScore = DeepMath.clamp((20 - floorGap) / 14)
        let crackle = DeepMath.clamp(rate / fullCrackle)
        let grain = DeepMath.clamp(0.7 * crackle + 0.3 * floorScore * crackle.squareRoot())
        let windows = (0..<max(1, input.hopCount / windowHops)).map {
            Float(spikesByWindow[$0, default: 0])
        }
        let median = DeepMath.percentile(windows, 0.5)
        let steady =
            Float(
                windows.filter { median > 0 && $0 >= median / 2 && $0 <= median * 2 }
                    .count) / Float(windows.count)
        let confidence = rate < 0.3 ? DeepMath.clamp(0.5 + Float(windows.count) / 20) : steady
        return (grain, confidence, rate)
    }
}
