import Foundation

/// Bass returns (ADR 0437): the low band and the level stepping up at once after a stretch of
/// seconds whose low end was thinned out, while the music played on: the bass and the beat
/// coming back without the stop or the build a drop has, so the sections don't read a drop
/// there (Chubrub at 0:49). Read from the map's frames, 10 a second, only on a beat grid, as
/// risers and fake drops are: without a steady beat the same step is a forte after a soft
/// passage, which a string quartet or a jazz combo plays every minute.
enum BassReturns {
    /// The least the thinned stretch lasts, and the most of it the step is measured from.
    static let thinSeconds = 4.0
    static let longestThinSeconds = 8.0
    /// The seconds after the step its new low end is measured over.
    static let afterSeconds = 2.0
    /// The least rise of the low bands, and of the level, from the thinned stretch to the
    /// seconds after it, on the live analysis's scale: about 4 dB and 1.5 dB.
    static let leastStep: Float = 0.15
    static let leastLevelStep: Float = 0.05
    /// A smaller rise of the low bands is a return too when the map's intensity jumps with
    /// it as far as into a drop (`SectionFinder.dropJump`): the beat thinned with the bass
    /// for a few bars and both coming back, a short breakdown too short to be a section.
    static let leastStepWithJump: Float = 0.1
    /// Each second of the thinned stretch has a low end at least this far under the one after.
    static let thinMargin: Float = 0.08
    /// The step comes within a second: the second before it holds no more than this share of
    /// it, and the half second after it and the second second after each hold at least
    /// `heldShare`, so a swell over bars, or one loud note that rings away, is no return.
    static let earlyShare: Float = 0.25
    static let heldShare: Float = 0.75
    static let headSeconds = 0.5
    /// A return: the low end was at least as full as after the step within this many seconds
    /// before the thinned stretch. The bass entering for the first time is the music starting.
    static let reachSeconds = 30.0
    /// The low end after the step reaches the track's usual one, the median of its heard
    /// seconds, less this: a kick pattern changing in an outro over a thin low end isn't one.
    static let fullAllowance: Float = 0.05
    /// Two steps within a thinned stretch's least length are one return, the larger.
    static let mergeSeconds = 1.0

    /// The bass returns of a track, from `frames`, on `beat`, the drops of the map's own
    /// sections hitting at `drops`: each at the beat nearest its step, as sure as the step is
    /// over `leastStep`, sure at twice it. None where no beat plays; none within a bar of a drop
    /// or with a drop inside its thinned stretch, which is the drop's own.
    static func find(
        _ frames: MomentFinder.Frames, beat: TrackBeat, drops: [Double]
    ) -> [DeepMap.Moment] {
        guard let beatSeconds = beat.beatSeconds, frames.count > 0 else { return [] }
        let bar = beatSeconds * Double(beat.beatsPerBar)
        let full = usualLow(frames) - fullAllowance
        var found: [(frame: Int, step: Float, thin: Double)] = []
        for step in steps(frames) {
            let seconds = frames.seconds(step.frame)
            guard step.low >= full,
                !drops.contains(where: {
                    abs($0 - seconds) <= bar || ($0 < seconds && $0 >= seconds - step.thin)
                })
            else { continue }
            found.append((step.frame, step.step, step.thin))
        }
        return found.compactMap { step in
            let seconds = frames.seconds(step.frame)
            return beat.grid(at: seconds).map { grid in
                DeepMap.Moment(
                    kind: .bassReturn, seconds: grid.seconds(ofBeat: grid.nearestBeat(to: seconds)),
                    confidence: DeepMath.clamp((step.step - leastStep) / leastStep))
            }
        }
    }

    /// Each step of the low end after a thinned stretch, the largest within `mergeSeconds`
    /// of another, and one a thinned stretch's least length: its frame, the rise, the low end
    /// after it and the seconds of the stretch its rise is measured from.
    static func steps(_ frames: MomentFinder.Frames) -> [(
        frame: Int, step: Float, low: Float, thin: Double
    )] {
        let low = frames.low
        let level = frames.level
        let least = frames.frames(thinSeconds)
        let after = frames.frames(afterSeconds)
        let second = frames.frames(1)
        let head = frames.frames(headSeconds)
        let reach = frames.frames(reachSeconds)
        func mean(_ values: [Float], _ range: Range<Int>) -> Float { DeepMath.mean(values[range]) }
        var steps: [(frame: Int, step: Float, low: Float, thin: Double)] = []
        guard least + after < frames.count else { return [] }
        for frame in least..<(frames.count - after) {
            let now = mean(low, frame..<(frame + after))
            // The thinned stretch: back from the step a second at a time while each second's
            // low end is under the one after by the margin.
            var start = frame
            while start >= second, now - mean(low, (start - second)..<start) >= thinMargin {
                start -= second
            }
            guard frame - start >= least else { continue }
            let from = frame - min(frame - start, frames.frames(longestThinSeconds))
            let thin = mean(low, from..<frame)
            let rise = now - thin
            let jump =
                mean(frames.intensity, frame..<(frame + after))
                - mean(frames.intensity, from..<frame)
            guard
                rise >= leastStep || (rise >= leastStepWithJump && jump >= SectionFinder.dropJump),
                mean(level, frame..<(frame + after)) - mean(level, from..<frame) >= leastLevelStep,
                // Thinned, not stopped: a rest before the music comes back is a drop's.
                mean(level, from..<frame) >= IntensityMix.silentLevel,
                mean(low, (frame - second)..<frame) <= thin + earlyShare * rise,
                mean(low, frame..<(frame + head)) >= thin + heldShare * rise,
                mean(low, (frame + after / 2)..<(frame + after)) >= thin + heldShare * rise
            else { continue }
            // The bass was there before the stretch.
            let earliest = max(0, start - reach)
            guard
                stride(from: earliest, through: start - 2 * second, by: max(1, head)).contains(
                    where: { mean(low, $0..<($0 + 2 * second)) >= now - thinMargin })
            else { continue }
            let thinSeconds = frames.seconds(frame - from)
            if let last = steps.last, frame - last.frame <= frames.frames(mergeSeconds) {
                if rise > last.step { steps[steps.count - 1] = (frame, rise, now, thinSeconds) }
                continue
            }
            steps.append((frame, rise, now, thinSeconds))
        }
        var kept: [(frame: Int, step: Float, low: Float, thin: Double)] = []
        for step in steps where kept.last.map({ step.frame - $0.frame >= least }) ?? true {
            kept.append(step)
        }
        return kept
    }

    /// The median low end over the track's heard seconds, two at a time every half second.
    static func usualLow(_ frames: MomentFinder.Frames) -> Float {
        let window = frames.frames(2)
        guard frames.count > window else { return 0 }
        let lows = stride(from: 0, to: frames.count - window, by: max(1, frames.frames(0.5)))
            .compactMap { start -> Float? in
                let range = start..<(start + window)
                return DeepMath.mean(frames.level[range]) >= IntensityMix.silentLevel
                    ? DeepMath.mean(frames.low[range]) : nil
            }
        return DeepMath.percentile(lows, 0.5)
    }
}
