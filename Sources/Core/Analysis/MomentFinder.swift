import Foundation

/// Single moments, tension and the shape of a whole track, from its frames and peaks
/// (ADR 0274).
enum MomentFinder {
    /// The frames' values the moments are read from, 10 a second.
    struct Frames {
        var level: [Float]
        var low: [Float]
        var intensity: [Float]
        var onsetRate: [Float]
        /// 16 bands a frame, flat.
        var bands: [Float]
        var frameSeconds: Double
        var count: Int { level.count }

        func seconds(_ frame: Int) -> Double { Double(frame) * frameSeconds }
        func frames(_ seconds: Double) -> Int { Int((seconds / frameSeconds).rounded()) }

        func band(_ frame: Int, _ band: Int) -> Float {
            bands[frame * LiveAnalyzer.bandCount + band]
        }
    }

    /// A riser climbs the bands' centroid by this many bands a second, or the highs' level by
    /// this much a second, over at least `riserSeconds`, along a line that explains this much
    /// of its course.
    static let riserBandsPerSecond: Float = 0.2
    static let riserHighPerSecond: Float = 0.015
    static let riserSeconds = 4.0
    static let tensionFit: Float = 0.6
    /// A sweep empties the low bands by this much a second, over at least `sweepSeconds`,
    /// while the mids move by under half as much.
    static let sweepLowPerSecond: Float = 0.03
    static let sweepSeconds = 2.0
    /// And empties them by at least this much in all, over at least `sweepLeastSeconds`.
    static let sweepFall: Float = 0.2
    static let sweepLeastSeconds = 4.0
    /// A roll's hits a stretch at least this many times the stretch's before, twice running.
    static let rollGrowth: Float = 1.6
    /// How near a roll's hits can be: a 32nd at 140 BPM is 54 ms.
    static let rollReachSeconds = 0.025
    /// A riser climbs at least this many bands, or the highs this far, in all; and each third
    /// of it climbs at least this share of that, so a step isn't one.
    static let riserBands: Float = 1.5
    static let riserHigh: Float = 0.1
    static let riserThirdShare: Float = 0.2
    /// A jump into energy, its size, and how soon it must fall back to be a fake.
    static let jumpEnergy: Float = 0.12
    static let fakeWithinSeconds = 8.0
    static let fallBackShare: Float = 0.7
    /// The seconds before a jump that are its build: no second of them may be within half a
    /// jump of the energy after it, so a beat cut out and back in, as an outro stutters, is no
    /// drop.
    static let buildSeconds = 8.0
    /// A rest before a drop: starting within `restReachSeconds` of a drop's start, at least
    /// `restSeconds` of energy `restFallDB` under the build's, then the music back. The energy
    /// is on the level's dB scale, so the fall is in dB: a mastered drum and bass track's rest
    /// with the bass out and a roll playing falls 10 dB, nowhere near silence.
    static let restReachSeconds = 4.0
    static let restSeconds = 0.5
    static let restFallDB: Float = 6
    /// A stop: the level this far under the seconds around it, for this long.
    static let stopDrop: Float = 0.25
    /// How far before the end a fade can start.
    static let fadeReachSeconds = 30.0
    static let stopSeconds = 0.3...3.0
    /// A fill: the last bar of a phrase with this many times the phrase's hits a bar.
    static let fillGrowth: Float = 1.6

    static func tension(_ frames: Frames) -> [DeepMap.Moment] {
        let window = max(3, frames.frames(riserSeconds))
        let smoothedCentroid = centeredMean(centroids(frames), radius: frames.frames(0.5))
        let high = centeredMean(
            (0..<frames.count).map { frame in
                DeepMath.mean((11..<16).map { frames.band(frame, $0) })
            }, radius: frames.frames(0.5))
        let mids = centeredMean(
            (0..<frames.count).map { frame in
                DeepMath.mean((5..<11).map { frames.band(frame, $0) })
            }, radius: frames.frames(0.5))
        let low = centeredMean(frames.low, radius: frames.frames(0.5))
        let perSecond = Float(1 / frames.frameSeconds)
        var moments: [DeepMap.Moment] = []
        var riser: (start: Int, end: Int, fit: Float)?
        var sweep: (start: Int, end: Int, fit: Float)?
        let step = max(1, frames.frames(0.5))
        var frame = 0
        while frame + window <= frames.count {
            let range = frame..<(frame + window)
            let centroid = DeepMath.trend(smoothedCentroid[range])
            let highTrend = DeepMath.trend(high[range])
            let climbing =
                (centroid.slope * perSecond >= riserBandsPerSecond && centroid.fit >= tensionFit)
                || (highTrend.slope * perSecond >= riserHighPerSecond
                    && highTrend.fit >= tensionFit)
            let rising = climbing && frames.level[range].min()! >= IntensityMix.silentLevel
            if rising {
                let fit = max(centroid.fit, highTrend.fit)
                riser =
                    riser.map { ($0.start, range.upperBound, max($0.fit, fit)) }
                    ?? (range.lowerBound, range.upperBound, fit)
            } else if let found = riser {
                if climbs(found, smoothedCentroid, riserBands) || climbs(found, high, riserHigh) {
                    moments.append(moment(.riser, found, frames))
                }
                riser = nil
            }
            let sweepRange = frame..<min(frames.count, frame + frames.frames(sweepSeconds) + 1)
            let lowTrend = DeepMath.trend(low[sweepRange])
            let midTrend = DeepMath.trend(mids[sweepRange])
            if lowTrend.slope * perSecond <= -sweepLowPerSecond, lowTrend.fit >= 0.7,
                abs(midTrend.slope) < abs(lowTrend.slope) / 2
            {
                sweep =
                    sweep.map { ($0.start, sweepRange.upperBound, max($0.fit, lowTrend.fit)) }
                    ?? (sweepRange.lowerBound, sweepRange.upperBound, lowTrend.fit)
            } else if let found = sweep {
                if empties(found, low, frames) {
                    moments.append(moment(.filterSweep, found, frames))
                }
                sweep = nil
            }
            frame += step
        }
        if let riser,
            climbs(riser, smoothedCentroid, riserBands) || climbs(riser, high, riserHigh)
        {
            moments.append(moment(.riser, riser, frames))
        }
        if let sweep, empties(sweep, low, frames) {
            moments.append(moment(.filterSweep, sweep, frames))
        }
        return moments
    }

    /// Whether a sweep over `span` lasts `sweepLeastSeconds` and empties `low` by `sweepFall`,
    /// its first second against its last.
    private static func empties(
        _ span: (start: Int, end: Int, fit: Float), _ low: [Float], _ frames: Frames
    ) -> Bool {
        let end = min(span.end, low.count)
        let second = frames.frames(1)
        guard end - span.start >= frames.frames(sweepLeastSeconds) else { return false }
        let first = DeepMath.mean(low[span.start..<(span.start + second)])
        let last = DeepMath.mean(low[(end - second)..<end])
        return first - last >= sweepFall
    }

    /// Whether `values` climb at least `least` over the span, each third by at least
    /// `riserThirdShare` of the whole.
    private static func climbs(
        _ span: (start: Int, end: Int, fit: Float), _ values: [Float], _ least: Float
    ) -> Bool {
        let end = min(span.end, values.count)
        let third = (end - span.start) / 3
        guard third >= 1 else { return false }
        let means = (0..<3).map { part in
            DeepMath.mean(values[(span.start + part * third)..<(span.start + (part + 1) * third)])
        }
        let whole = values[end - 1] - values[span.start]
        return whole >= least && means[1] - means[0] >= riserThirdShare * whole
            && means[2] - means[1] >= riserThirdShare * whole
    }

    private static func moment(
        _ kind: DeepMap.Moment.Kind, _ span: (start: Int, end: Int, fit: Float), _ frames: Frames
    ) -> DeepMap.Moment {
        let end = min(span.end, frames.count - 1)
        return DeepMap.Moment(
            kind: kind, seconds: frames.seconds(span.start),
            endSeconds: max(frames.seconds(end), frames.seconds(span.start) + frames.frameSeconds),
            confidence: DeepMath.clamp((span.fit - tensionFit) / (1 - tensionFit)))
    }

    /// Each frame's centroid over the bands, as a band index.
    private static func centroids(_ frames: Frames) -> [Float] {
        (0..<frames.count).map { frame in
            var weighted: Float = 0
            var total: Float = 0
            for band in 0..<LiveAnalyzer.bandCount {
                let value = frames.band(frame, band)
                weighted += value * Float(band)
                total += value
            }
            return total > 1e-6 ? weighted / total : 0
        }
    }

    /// Rolls: stretches of a beat's worth of mid hits growing by `rollGrowth` twice running,
    /// in steps of a bar where there are bars, else of 2 s.
    static func rolls(
        midPeaks: [Double], grid: BeatGrid?, bars: DeepMap.Bars?, durationSeconds: Double
    ) -> [DeepMap.Moment] {
        let stepSeconds = grid.map { $0.beatSeconds * Double(bars?.beatsPerBar ?? 4) } ?? 2
        let start =
            grid.flatMap { grid in bars.map { grid.seconds(ofBeat: $0.firstDownbeat) } }
            ?? 0
        var moments: [DeepMap.Moment] = []
        // Without bars the steps can start anywhere: a few starts within one, the first roll
        // each finds kept.
        let offsets = bars == nil ? [0, 0.25, 0.5, 0.75] : [0.0]
        for offset in offsets {
            let first = start + offset * stepSeconds
            let count = Int((durationSeconds - first) / stepSeconds)
            guard count >= 3 else { continue }
            var hits = [Float](repeating: 0, count: count)
            for time in midPeaks where time >= first {
                let index = Int((time - first) / stepSeconds)
                if index < count { hits[index] += 1 }
            }
            var index = 2
            while index < count {
                guard hits[index - 2] >= 2, hits[index - 1] >= rollGrowth * hits[index - 2],
                    hits[index] >= rollGrowth * hits[index - 1]
                else {
                    index += 1
                    continue
                }
                var end = index
                while end + 1 < count, hits[end + 1] >= rollGrowth * hits[end] { end += 1 }
                let growth = hits[end] / hits[index - 2]
                let roll = DeepMap.Moment(
                    kind: .roll, seconds: first + Double(index - 2) * stepSeconds,
                    endSeconds: first + Double(end + 1) * stepSeconds,
                    confidence: DeepMath.clamp((growth - 2.5) / 4))
                if !moments.contains(where: {
                    roll.seconds < $0.endSeconds! && $0.seconds < roll.endSeconds!
                }) {
                    moments.append(roll)
                }
                index = end + 3
            }
        }
        return moments.sorted { $0.seconds < $1.seconds }
    }

    /// Jumps into energy out of a build that fall back within `fakeWithinSeconds`; for each
    /// drop of `sections` how likely it is a fake, as likely as neither the energy nor the
    /// intensity after it is more than the build's before it, the intensity only where the low
    /// bands come back; and the rests before the drops, as stops. A drop's boundary can fall before its rest, so what follows it is read from
    /// where the music comes back. A mastered track's build can be as loud as its drop, so the
    /// intensity, which hears the drums and the bass come in, counts too.
    static func fakeDrops(_ frames: Frames, sections: [SongSection]) -> (
        moments: [DeepMap.Moment], sectionFakes: [Float?], rests: [DeepMap.Moment]
    ) {
        let energy = (0..<frames.count).map { (frames.level[$0] + frames.low[$0]) / 2 }
        let before = frames.frames(2)
        let head = frames.frames(1)
        let within = frames.frames(fakeWithinSeconds)
        var moments: [DeepMap.Moment] = []
        var frame = before
        while frame + within + head < frames.count {
            let was = DeepMath.mean(energy[(frame - before)..<frame])
            let now = DeepMath.mean(energy[frame..<(frame + head)])
            let jump = now - was
            let build = max(0, frame - frames.frames(buildSeconds))..<frame
            let builtUp = stride(from: build.lowerBound, to: build.upperBound, by: head).allSatisfy
            {
                DeepMath.mean(energy[$0..<min(frame, $0 + head)]) < now - jump / 2
            }
            guard jump >= jumpEnergy, builtUp else {
                frame += 1
                continue
            }
            // Falls back: some later second within the reach is back near what it was, and
            // the second after that stays there.
            var fellAt: Int?
            for later in stride(from: frame + head, to: frame + within, by: max(1, head / 2)) {
                let after = DeepMath.mean(energy[later..<min(frames.count, later + head)])
                if now - after >= fallBackShare * jump {
                    fellAt = later
                    break
                }
            }
            if let fellAt {
                let stays = DeepMath.mean(energy[fellAt..<min(frames.count, fellAt + 2 * head)])
                if now - stays >= fallBackShare * jump {
                    moments.append(
                        DeepMap.Moment(
                            kind: .fakeDrop, seconds: frames.seconds(frame),
                            endSeconds: frames.seconds(fellAt),
                            confidence: DeepMath.clamp((jump - jumpEnergy) / jumpEnergy)))
                    frame = fellAt + head
                    continue
                }
            }
            frame += within / 2
        }
        var rests: [DeepMap.Moment] = []
        let fakes: [Float?] = sections.map { section in
            guard section.kind == .drop else { return nil }
            var start = frames.frames(section.startSeconds)
            let buildRange = max(0, start - frames.frames(8))..<max(1, start)
            let build = DeepMath.mean(energy[buildRange])
            let rest = build - restFallDB / -LiveAnalyzer.floorDB
            // A rest that starts inside the section's start: the drop is where the music comes
            // back, which can be after the reach.
            var quiet = 0
            var restStart: Int?
            let reach = start + frames.frames(restReachSeconds)
            for frame in start..<min(frames.count, reach + frames.frames(fakeWithinSeconds)) {
                if energy[frame] < rest {
                    if quiet == 0 {
                        if frame >= reach { break }
                        restStart = frame
                    }
                    quiet += 1
                } else if quiet >= frames.frames(restSeconds), let restStart {
                    rests.append(
                        DeepMap.Moment(
                            kind: .stop, seconds: frames.seconds(restStart),
                            endSeconds: frames.seconds(frame),
                            // Sure from twice the least fall.
                            confidence: DeepMath.clamp(
                                (build - DeepMath.mean(energy[restStart..<frame]))
                                    / (2 * (build - rest)))))
                    start = frame
                    break
                } else {
                    quiet = 0
                }
            }
            let afterRange =
                min(start, frames.count - 1)..<min(frames.count, start + frames.frames(8))
            // The intensity hears drums come back without the bass too, which is no drop: it
            // counts only where the low bands are back within a rest's fall of the build's.
            let bassBack =
                DeepMath.mean(frames.low[afterRange])
                >= DeepMath.mean(frames.low[buildRange]) - restFallDB / -LiveAnalyzer.floorDB
            let energyRise = DeepMath.mean(energy[afterRange]) - build
            let rise =
                bassBack
                ? max(
                    energyRise,
                    DeepMath.mean(frames.intensity[afterRange])
                        - DeepMath.mean(frames.intensity[buildRange])) : energyRise
            return DeepMath.clamp(1 - rise / jumpEnergy)
        }
        return (moments, fakes, rests)
    }

    /// A stop, the quietest point, where the closing fade begins, and the last chord.
    static func levelMoments(_ frames: Frames, peaks: [(Double, Float)]) -> [DeepMap.Moment] {
        let heard = frames.level.indices.filter { frames.level[$0] >= IntensityMix.silentLevel }
        guard let first = heard.first, let last = heard.last, last - first > frames.frames(20)
        else { return [] }
        var moments: [DeepMap.Moment] = []
        let around = centeredMean(frames.level, radius: frames.frames(2))
        var frame = first + frames.frames(5)
        while frame < last - frames.frames(5) {
            guard around[frame] - frames.level[frame] >= stopDrop else {
                frame += 1
                continue
            }
            var end = frame
            while end < last, around[frame] - frames.level[end] >= stopDrop * 0.8 { end += 1 }
            let seconds = Double(end - frame) * frames.frameSeconds
            if stopSeconds.contains(seconds),
                frames.level[min(end + 2, last)] >= around[frame] - 0.1
            {
                moments.append(
                    DeepMap.Moment(
                        kind: .stop, seconds: frames.seconds(frame),
                        endSeconds: frames.seconds(end),
                        confidence: DeepMath.clamp((around[frame] - frames.level[frame]) / 0.4)))
            }
            frame = end + 1
        }
        let smooth = centeredMean(frames.level, radius: frames.frames(1.5))
        let inner =
            (first + frames.frames(5))..<max(first + frames.frames(5) + 1, last - frames.frames(5))
        if let quiet = inner.min(by: { smooth[$0] < smooth[$1] }) {
            let median = DeepMath.percentile(heard.map { smooth[$0] }, 0.5)
            moments.append(
                DeepMap.Moment(
                    kind: .quietest, seconds: frames.seconds(quiet),
                    confidence: DeepMath.clamp((median - smooth[quiet]) / 0.2)))
        }
        // The fade: from the last time the level was near its top of the last `fadeReach`
        // seconds, falling along a line to the end.
        let tail = max(first, last - frames.frames(fadeReachSeconds))...last
        let top = tail.map { smooth[$0] }.max()!
        if let start = tail.last(where: { smooth[$0] >= top - 0.03 }),
            last - start >= frames.frames(4), top - smooth[last] >= 0.15
        {
            let trend = DeepMath.trend(smooth[start...last])
            if trend.slope < 0, trend.fit >= 0.7 {
                moments.append(
                    DeepMap.Moment(
                        kind: .fadeStart, seconds: frames.seconds(start),
                        confidence: DeepMath.clamp((trend.fit - 0.7) / 0.3)))
            }
        } else if let final = peaks.last(where: { $0.0 < frames.seconds(last) - 1.5 }),
            frames.seconds(last) - final.0 <= 12
        {
            // No fade: the last hit, if the track rings on after it with no other, as sure as
            // what follows it is quieter.
            let after = peaks.filter { $0.0 > final.0 + 0.2 }
            let loudestAfter = after.map(\.1).max() ?? 0
            if loudestAfter < final.1 * 0.3 {
                moments.append(
                    DeepMap.Moment(
                        kind: .lastChord, seconds: final.0,
                        confidence: DeepMath.clamp(1 - loudestAfter / (final.1 * 0.3))))
            }
        }
        return moments
    }

    /// The hardest hit past the opening, as sure as it stands over the track's other hard hits. The
    /// first sound out of silence measures harder than any hit of the song.
    static func largestHit(peaks: [(Double, Float)]) -> DeepMap.Moment? {
        let past = peaks.filter { $0.0 >= DeepMap.Moment.opening }
        guard peaks.count >= 4, let top = past.max(by: { $0.1 < $1.1 }) else { return nil }
        let typical = DeepMath.percentile(peaks.map(\.1), 0.95)
        return DeepMap.Moment(
            kind: .largestHit, seconds: top.0,
            confidence: DeepMath.clamp(top.1 / max(typical, 1e-6) - 1))
    }

    /// Fills: the last bar of each phrase with `fillGrowth` times the phrase's hits a bar.
    static func fills(
        hits: [Double], grid: BeatGrid, bars: DeepMap.Bars
    ) -> [DeepMap.Moment] {
        let barSeconds = grid.beatSeconds * Double(bars.beatsPerBar)
        let barCount = (grid.count - bars.firstDownbeat) / bars.beatsPerBar
        guard barCount >= bars.phraseBars * 2 else { return [] }
        let start = grid.seconds(ofBeat: bars.firstDownbeat)
        var perBar = [Float](repeating: 0, count: barCount)
        for time in hits where time >= start {
            let bar = Int((time - start) / barSeconds)
            if bar < barCount { perBar[bar] += 1 }
        }
        var moments: [DeepMap.Moment] = []
        var phraseStart = bars.phraseFirstBar
        while phraseStart + bars.phraseBars <= barCount {
            let last = phraseStart + bars.phraseBars - 1
            let others = DeepMath.mean(perBar[phraseStart..<last])
            if others >= 2, perBar[last] >= fillGrowth * others {
                moments.append(
                    DeepMap.Moment(
                        kind: .fill, seconds: start + Double(last) * barSeconds,
                        endSeconds: start + Double(last + 1) * barSeconds,
                        confidence: DeepMath.clamp((perBar[last] / others - fillGrowth) / 1.5)))
            }
            phraseStart += bars.phraseBars
        }
        return moments
    }

    /// The loudness range in dB, the arc and how sure, and the middle of the most intense
    /// 10 s.
    static func shape(
        _ frames: Frames, sections: [SongSection], letters: [Int], hasGrid: Bool
    ) -> (rangeDB: Float, arc: DeepMap.Arc, confidence: Float, peakSeconds: Double) {
        let smooth = centeredMean(frames.level, radius: frames.frames(1.5))
        let heard = frames.level.indices.filter { frames.level[$0] >= IntensityMix.silentLevel }
        let range =
            (DeepMath.percentile(heard.map { smooth[$0] }, 0.95)
                - DeepMath.percentile(heard.map { smooth[$0] }, 0.1)) * -LiveAnalyzer.floorDB
        let intensity = centeredMean(frames.intensity, radius: frames.frames(5))
        let peak = intensity.indices.max { intensity[$0] < intensity[$1] } ?? 0
        let segments = (0..<10).map { segment in
            DeepMath.mean(
                frames.intensity[
                    (segment * frames.count / 10)..<max(
                        segment * frames.count / 10 + 1, (segment + 1) * frames.count / 10)])
        }
        let top = segments.max()!
        let bottom = segments.min()!
        let topIndex = segments.firstIndex(of: top)!
        let rate = DeepMath.mean(frames.onsetRate)
        if top - bottom < 0.2 {
            let flatness = DeepMath.clamp((0.2 - (top - bottom)) / 0.1)
            return !hasGrid && rate < 1.5
                ? (range, .drone, flatness, frames.seconds(peak))
                : (range, .plateau, flatness, frames.seconds(peak))
        }
        let rising = spearman(segments)
        if topIndex >= 7, rising >= 0.7 {
            return (range, .ramp, DeepMath.clamp((rising - 0.7) / 0.3), frames.seconds(peak))
        }
        if (3...6).contains(topIndex), segments[0] <= top - 0.25, segments[9] <= top - 0.25 {
            let depth = top - max(segments[0], segments[9])
            return (range, .arch, DeepMath.clamp((depth - 0.25) * 2), frames.seconds(peak))
        }
        let long = sections.filter { $0.endSeconds - $0.startSeconds >= 20 }.map(\.intensity)
            .sorted()
        var levels: [Float] = []
        for value in long where levels.last.map({ value - $0 >= 0.12 }) ?? true {
            levels.append(value)
        }
        if levels.count >= 3 {
            return (
                range, .terraces, DeepMath.clamp(Float(levels.count - 2) * 0.3),
                frames.seconds(peak)
            )
        }
        if sections.count >= 3, Set(letters).count == letters.count {
            return (range, .throughComposed, 0.5, frames.seconds(peak))
        }
        return (range, .other, 0.3, frames.seconds(peak))
    }

    /// The rank correlation of `values` with their order.
    private static func spearman(_ values: [Float]) -> Float {
        let ranks = values.indices.sorted { values[$0] < values[$1] }
        var rank = [Float](repeating: 0, count: values.count)
        for (position, index) in ranks.enumerated() { rank[index] = Float(position) }
        let n = Float(values.count)
        let d2 = rank.enumerated().reduce(Float(0)) {
            $0 + ($1.1 - Float($1.0)) * ($1.1 - Float($1.0))
        }
        return 1 - 6 * d2 / (n * (n * n - 1))
    }
}
