import Analysis
import Choreography
import Foundation

/// Whether the picture moves with the music, as a number (ADR 0273): m(t) against the
/// analysis's onset curve, and the same m(t) against another track's onsets as a null. No
/// published measure of this is validated, so it is a band and an alarm, never a target, and
/// with the null it can't be won by making everything pulse.
struct PictureFollowsMusic: Equatable {
    /// The lags searched, and the window an onset and a motion peak count as together in.
    static let maxLagSeconds = 0.25
    static let togetherSeconds = 0.05
    /// A motion peak is a local maximum over `togetherSeconds` either side, this many times the
    /// mean m of the half second around it.
    static let peakOver: Float = 1.2
    static let peakContextSeconds = 0.5

    /// The cross-correlation's peak and its lag in seconds, the picture after the sound when
    /// positive.
    var peak: Double
    var lag: Double
    /// The share of onsets with a motion peak within `togetherSeconds`, and of motion peaks with
    /// an onset.
    var onsetsMoved: Double
    var movesOnset: Double

    /// The onset curve of `features`, each frame's rise of the three groups' onsets summed, and
    /// the frames an onset starts in.
    static func onsets(_ features: [LiveFeatures]) -> (curve: [Float], starts: [Int]) {
        var curve = [Float](repeating: 0, count: features.count)
        var starts: [Int] = []
        for frame in features.indices.dropFirst() {
            let now = features[frame].onsets
            let before = features[frame - 1].onsets
            var rise: Float = 0
            var starting = false
            for group in 0..<3 {
                rise += max(now[group] - before[group], 0)
                starting = starting || DirectorTrace.isOnset(now[group], after: before[group])
            }
            curve[frame] = rise
            if starting { starts.append(frame) }
        }
        return (curve, starts)
    }

    /// The local maxima of `motion` that stand over their surroundings.
    static func peaks(_ motion: [Float], framesPerSecond: Double) -> [Int] {
        let near = max(Int(togetherSeconds * framesPerSecond), 1)
        let context = max(Int(peakContextSeconds * framesPerSecond / 2), near)
        var sums = [Double](repeating: 0, count: motion.count + 1)
        for (index, m) in motion.enumerated() { sums[index + 1] = sums[index] + Double(m) }
        var peaks: [Int] = []
        for frame in motion.indices {
            let low = max(frame - context, 0)
            let high = min(frame + context, motion.count - 1)
            let mean = Float((sums[high + 1] - sums[low]) / Double(high - low + 1))
            guard motion[frame] > mean * peakOver else { continue }
            let window = max(frame - near, 0)...min(frame + near, motion.count - 1)
            if window.allSatisfy({ motion[$0] <= motion[frame] }),
                peaks.last.map({ frame - $0 > near }) ?? true
            {
                peaks.append(frame)
            }
        }
        return peaks
    }

    /// `motion` against an onset curve and its starts, at `framesPerSecond`, over the frames
    /// both have.
    static func measure(
        motion: [Float], curve: [Float], starts: [Int], framesPerSecond: Double
    ) -> PictureFollowsMusic {
        let count = min(motion.count, curve.count)
        let maxLag = Int(maxLagSeconds * framesPerSecond)
        var best = (r: -Double.infinity, lag: 0)
        for lag in -maxLag...maxLag {
            let from = max(0, -lag)
            let to = min(count, count - lag)
            guard to - from > 10 else { continue }
            let r = Scorecard.correlation(
                (from..<to).map { Double(motion[$0 + lag]) }, (from..<to).map { Double(curve[$0]) })
            if r > best.r { best = (r, lag) }
        }
        let peaks = peaks(Array(motion.prefix(count)), framesPerSecond: framesPerSecond)
        let onsets = starts.filter { $0 < count }
        let near = Int(togetherSeconds * framesPerSecond)
        func share(_ of: [Int], within: [Int]) -> Double {
            guard !of.isEmpty else { return 0 }
            let sorted = within.map(Double.init)
            let hits = of.filter { frame in
                MotionCurve.nearest(sorted, to: Double(frame)).map {
                    abs($0 - Double(frame)) <= Double(near)
                } ?? false
            }
            return Double(hits.count) / Double(of.count)
        }
        return PictureFollowsMusic(
            peak: best.r.isFinite ? best.r : 0, lag: Double(best.lag) / framesPerSecond,
            onsetsMoved: share(onsets, within: peaks), movesOnset: share(peaks, within: onsets))
    }
}
