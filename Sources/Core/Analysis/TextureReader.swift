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
    /// The reverb's course: how far around a second its hits are taken from, the least of them
    /// and the most their quartiles may lie apart, as a share of the median, for the second to
    /// be read, and the seconds a reading must hold and a gap last.
    static let courseRadius = 8.0
    static let courseHits = 4
    static let courseSpread: Float = 1
    static let courseHeldSeconds = 4
    /// A crackle's spike: at least this many dB over the level this far on each side, and no
    /// more than this, which a hit is.
    static let spikeDB: ClosedRange<Float> = 4...18
    static let spikeSideSeconds = 0.035
    /// Crackles a second for full grain.
    static let fullCrackle: Float = 4
    /// A spike this near a 16th, in beats, may be a hat.
    static let sixteenthReach = 0.06

    static let dbScale = -LiveAnalyzer.floorDB

    /// A hit's fall, as the seconds it would take to cover 60 dB, with the hit's band group
    /// (2 the mids, 3 the highs) and its flux.
    private struct Fall {
        var time: Double
        var seconds: Float
        var group: Int
        var flux: Float
    }

    /// The reverb of the whole track, with its confidence, and its course over it, nil where
    /// too few hits fall alone to read any part.
    static func reverb(
        _ input: DeepMapInput, durationSeconds: Double
    ) -> (seconds: Float, confidence: Float, course: Course?) {
        var falls: [Fall] = []
        var strongs: [Int: Float] = [:]
        for (group, flux) in [(2, input.midFlux), (3, input.highFlux)] {
            let peaks = BeatGrid.peaks(
                flux, firstSeconds: input.firstHopSeconds, hopSeconds: input.hopSeconds)
            guard peaks.times.count >= 4 else { continue }
            strongs[group] = DeepMath.percentile(peaks.strengths, 1 - strongShare)
            falls += self.falls(input, group: group, peaks: peaks)
        }
        let whole = median(falls.filter { $0.flux >= strongs[$0.group]! }.map(\.seconds))
        let course = course(falls, durationSeconds: durationSeconds)
        guard let whole else { return (0, 0, course) }
        let confidence =
            DeepMath.clamp(Float(whole.count) / sureHits) * DeepMath.clamp(1.5 - whole.spread)
        return (min(whole.median, 20), confidence, course)
    }

    /// The falls of the hits among `peaks` that ring alone and rise far enough.
    private static func falls(
        _ input: DeepMapInput, group: Int, peaks: (times: [Double], strengths: [Float])
    ) -> [Fall] {
        let fallHops = Int((fallSeconds / input.hopSeconds).rounded())
        let preHops = max(2, Int((0.03 / input.hopSeconds).rounded()))
        var falls: [Fall] = []
        for index in peaks.times.indices {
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
            falls.append(
                Fall(
                    time: time, seconds: 60 * Float(fallSeconds) / fall, group: group,
                    flux: peaks.strengths[index]))
        }
        return falls
    }

    /// The median of `seconds`, how far its quartiles lie apart as a share of it, and how many
    /// there are; nil under three.
    private static func median(
        _ seconds: [Float]
    ) -> (median: Float, spread: Float, count: Int)? {
        guard seconds.count >= 3 else { return nil }
        let median = DeepMath.percentile(seconds, 0.5)
        let spread =
            (DeepMath.percentile(seconds, 0.75) - DeepMath.percentile(seconds, 0.25))
            / max(median, 1e-3)
        return (median, spread, seconds.count)
    }

    /// The reverb's course (ADR 0506): each second the median fall of the hits within
    /// `courseRadius` of it, on `DeepMap.reverbScale`, where there are `courseHits` that agree.
    /// The hits are taken by their strength among those around them, not the track's: a quiet
    /// verse's hits are its own.
    private static func course(_ falls: [Fall], durationSeconds: Double) -> Course? {
        let falls = falls.sorted { $0.time < $1.time }
        let count = SoundLayers.secondCount(durationSeconds: durationSeconds)
        var values = [Float](repeating: 0, count: count)
        var heard = [Bool](repeating: false, count: count)
        var (first, past) = (0, 0)
        for second in 0..<count {
            let middle = Double(second) + 0.5
            while first < falls.count, falls[first].time < middle - courseRadius { first += 1 }
            while past < falls.count, falls[past].time <= middle + courseRadius { past += 1 }
            let near = falls[first..<max(first, past)]
            var strong: [Float] = []
            for group in 2...3 {
                let own = near.filter { $0.group == group }
                guard !own.isEmpty else { continue }
                let least = DeepMath.percentile(own.map(\.flux), 1 - strongShare)
                strong += own.filter { $0.flux >= least }.map(\.seconds)
            }
            guard let part = median(strong), part.count >= courseHits, part.spread <= courseSpread
            else { continue }
            values[second] = DeepMap.reverbScale(part.median)
            heard[second] = true
        }
        return Course(
            values: values, heard: heard, heldSeconds: courseHeldSeconds,
            durationSeconds: durationSeconds)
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
        let confidence = rate < 0.3 ? DeepMath.clamp(Float(windows.count) / 20) : steady
        return (grain, confidence, rate)
    }
}
