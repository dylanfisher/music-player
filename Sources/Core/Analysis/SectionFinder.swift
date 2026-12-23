import Foundation

/// Splits a song into its sections and names each one, from its map's frames (ADR 0249). A
/// boundary is where the frames' profiles (the 16 bands and the onset density) averaged over
/// the seconds before differ most from those after, moved to the step of the music near it
/// (`SectionPlace`) and snapped to the nearest beat; a kind comes from the intensity across the
/// section and its neighbors.
package enum SectionFinder {
    /// The seconds averaged on each side of a boundary.
    static let sideSeconds = 6.0
    /// The shortest section, and for a calm track, whose changes are slow, a longer one.
    static let shortestSeconds = 8.0
    static let calmShortestSeconds = 25.0
    /// A boundary's change of profile is at least this, and this share of the 95th
    /// percentile of the changes: the largest is often a fade at either end.
    static let leastChange: Float = 0.05
    static let leastShareOfTypical: Float = 0.5
    /// Neighboring sections whose mean intensities differ by less than `mergeIntensity`, or
    /// whose profiles are nearer than `mergeDistance`, are one part: an ambient track's texture
    /// wanders past any threshold relative to its own noise without anyone hearing a new part.
    static let mergeIntensity: Float = 0.1
    static let mergeDistance: Float = 0.01
    /// The seconds at each end of a section its start and end intensity are read over.
    static let edgeSeconds = 3.0
    /// How much more intense than an intro or outro its neighbor is, and than a breakdown the
    /// part before it and a part after it.
    static let endsUnder: Float = 0.1
    package static let breakdownUnder: Float = 0.15
    /// A drop rises this far into a part at least this intense: a change that leads nowhere
    /// intense isn't one.
    static let dropRise: Float = 0.4
    static let dropIntensity: Float = 0.5
    /// Within the rise, a drop jumps this far from the end of the part before to its own start:
    /// a slow climb over parts isn't one.
    static let dropJump: Float = 0.2
    /// A part this much less intense than another is one the music was last as intense as.
    static let nearlyAsIntense: Float = 0.1
    /// An arrival rises as a drop does into a part this far above the track's median intensity,
    /// with no need of hits or a jump: a swell of a calm track.
    static let arrivalAboveMedian: Float = 0.2
    /// The most an arrival needs, so a track that is loud most of the time still has its
    /// peaks: "Breathe" spends half its length above 0.68 (ADR 0248).
    static let arrivalCeiling: Float = 0.7
    /// A drop has this many hits a second: a swell of an ambient texture is no drop.
    static let dropHits: Float = 0.5
    /// A build rises this far from its start to its end.
    static let buildRise: Float = 0.2
    /// Profiles nearer than this, as the root mean square of their difference, are one part
    /// returning.
    static let returnDistance: Float = 0.045
    /// Mean-centered band shape distance under which a slightly louder or softer repeat still
    /// matches its first occurrence.
    static let returnShapeDistance: Float = 0.032
    /// Tighter shape distance allowed when a final repeat shifts in overall loudness.
    static let returnLoudnessShiftedShape: Float = 0.022
    /// Maximum onset-density and mean-intensity difference for a returning section.
    static let returnOnsetDifference: Float = 0.12
    static let returnIntensityDifference: Float = 0.22
    /// Short quiet rest immediately preceding a drop (0.5–4 s).
    static let preDropRestMinSeconds = 0.5
    static let preDropRestMaxSeconds = 4.0
    /// How much quieter than the drop's opening level a pre-drop rest must be, and how much
    /// louder the audio right before the rest must be so a long breakdown isn't mistaken for one.
    static let preDropRestDropBelow: Float = 0.18
    static let preDropRestRebound: Float = 0.12
    /// Minimum peak intensity, window duration, and bridgeable dip for showcase peak stretches.
    static let peakStretchMinimumIntensity: Float = 0.72
    static let peakStretchFloorFromMax: Float = 0.15
    static let peakStretchMinSeconds = 4.0
    static let peakStretchBridgeSeconds = 1.5
    /// What a frame's onset density weighs beside a band, so a part that only adds a beat
    /// still reads as a change.
    static let onsetWeight: Float = 0.5
    /// The seconds at each end of a section its profile leaves out, where the bands still move
    /// from the part before.
    static let profileTrimSeconds = 1.0

    /// How near, in seconds, a boundary of the deep map's is the same as one of the profile's.
    static let replacedWithin = 4.0

    /// A section longer than this is read again on its own (ADR 0494): the whole song's
    /// threshold and merge join a long track's riff changes, swells and short drops into one.
    static let longSeconds = 90.0
    /// The seconds of intensity averaged on each side of a swell, and the least change of
    /// those means a swell's boundary has.
    static let swellSideSeconds = 16.0
    static let leastSwell: Float = 0.1
    /// The shortest part a long section is split into: four bars of four beats, and no
    /// shorter than `partSeconds`; `shortestSeconds` with no beat.
    static let partBeats = 16.0
    static let partSeconds = 6.0

    /// The sections of a track of `intensity.count` frames `frameSeconds` long, each with its
    /// intensity, its hits a second and a profile of `dimensions` values, flat in `profiles`;
    /// with no drops unless `allowsDrops`. `extra` are more boundaries, in seconds, which the
    /// deep map finds from what repeats (ADR 0274), and `confirmed` those of them repetition
    /// confirms, which no merge of alike neighbors removes: a verse and a chorus can share
    /// their bands and intensity and still be two parts.
    static func sections(
        profiles: [Float], dimensions: Int, intensity: [Float], hitRate: [Float],
        level: [Float] = [],
        frameSeconds: Double, durationSeconds: Double, beats: BeatGrid?, allowsDrops: Bool,
        mergeShorterThan shortMerged: Double = shortestSeconds,
        extra: [Double] = [], confirmed: [Double] = []
    ) -> [SongSection] {
        let count = intensity.count
        let place = SectionPlace(
            profiles: profiles, dimensions: dimensions,
            level: level.count == count ? level : intensity, frameSeconds: frameSeconds,
            beatSeconds: beats?.beatSeconds)
        let boundaries = boundaryFrames(
            profiles: profiles, dimensions: dimensions, count: count, frameSeconds: frameSeconds)
        // A boundary of the profile's near one of the deep map's keeps its place, which is the
        // change itself where the deep map's is the bar it falls in, and takes its confirmation.
        let found = boundaries.map { place.step(near: Double($0) * frameSeconds) }
        let extra = extra.map(place.step(near:))
        func nearest(_ extraSeconds: Double) -> Double? {
            found.filter { abs($0 - extraSeconds) < replacedWithin }
                .min { abs($0 - extraSeconds) < abs($1 - extraSeconds) }
        }
        let added = extra.filter { nearest($0) == nil }
        let confirmed = confirmed.map(place.step(near:)).map { nearest($0) ?? $0 }
        let candidates = (found + added).sorted()
        var starts = [0.0]
        var confirmedStarts: [Double] = []
        for candidate in candidates {
            let seconds = snapped(candidate, to: beats)
            if seconds - starts[starts.count - 1] >= shortestSeconds,
                durationSeconds - seconds >= shortestSeconds / 2
            {
                starts.append(seconds)
                if confirmed.contains(where: { abs($0 - candidate) < frameSeconds / 2 }) {
                    confirmedStarts.append(seconds)
                }
            }
        }
        starts = merged(
            starts, profiles: profiles, dimensions: dimensions, intensity: intensity,
            frameSeconds: frameSeconds, durationSeconds: durationSeconds,
            shortestSeconds: shortMerged, confirmed: confirmedStarts)
        starts = split(
            starts, profiles: profiles, dimensions: dimensions, intensity: intensity,
            frameSeconds: frameSeconds, durationSeconds: durationSeconds, beats: beats,
            allowsDrops: allowsDrops, shortestSeconds: shortMerged, place: place)
        if level.count == count {
            starts = advancePastLeadingRests(
                starts, level: level, frameSeconds: frameSeconds,
                durationSeconds: durationSeconds, beats: beats)
        }
        let ends = Array(starts.dropFirst()) + [durationSeconds]
        let spans = zip(starts, ends).map { start, end in
            frames(start: start, end: end, frameSeconds: frameSeconds, count: count)
        }
        func mean(_ range: Range<Int>) -> Float {
            range.isEmpty ? 0 : range.reduce(0) { $0 + intensity[$1] } / Float(range.count)
        }
        let edge = max(1, Int(edgeSeconds / frameSeconds))
        let means = spans.map(mean)
        let heads = spans.map { mean($0.lowerBound..<min($0.upperBound, $0.lowerBound + edge)) }
        let tails = spans.map { mean(max($0.lowerBound, $0.upperBound - edge)..<$0.upperBound) }
        let troughs = spans.map { span in span.map { intensity[$0] }.min() ?? 0 }
        let hits = spans.map { span in
            span.reduce(Float(0)) { $0 + hitRate[$1] } / Float(max(span.count, 1))
        }
        let last = spans.count - 1
        var sections: [SongSection] = []
        for index in spans.indices {
            // From the quietest point since the music was last nearly as intense as this part.
            var lowest = Float.infinity
            var earlier = index - 1
            while earlier >= 0, means[earlier] < means[index] - nearlyAsIntense {
                lowest = min(lowest, troughs[earlier])
                earlier -= 1
            }
            let rise = lowest.isFinite ? heads[index] - lowest : 0
            let kind: SongSection.Kind
            if index == 0, last > 0, means[0] < means[1] - endsUnder {
                kind = .intro
            } else if index == last, last > 0, means[last] < means[last - 1] - endsUnder {
                kind = .outro
            } else if index < last, tails[index] - heads[index] >= buildRise,
                means[index + 1] > means[index]
            {
                kind = .build
            } else if allowsDrops, rise >= dropRise, means[index] >= dropIntensity,
                heads[index] - tails[index - 1] >= dropJump, hits[index] >= dropHits
            {
                kind = .drop
            } else if index > 0, index < last,
                means[index] < means[before(index, sections)] - breakdownUnder,
                means[(index + 1)...].contains(where: { $0 > means[index] + breakdownUnder })
            {
                // A breakdown can span parts, each well under the part before it began.
                kind = .breakdown
            } else {
                kind = .main
            }
            sections.append(
                SongSection(
                    startSeconds: starts[index], endSeconds: ends[index], kind: kind,
                    intensity: means[index], rise: max(-1, min(1, rise))))
        }
        let drops = sections.indices.filter { sections[$0].kind == .drop }
            .sorted { sections[$0].rise > sections[$1].rise }
        for (rank, index) in drops.enumerated() { sections[index].dropRank = rank + 1 }
        let median = intensity.sorted()[count / 2]
        let arrivals = sections.indices.filter {
            sections[$0].kind != .drop && sections[$0].rise >= dropRise
                && sections[$0].intensity
                    >= max(dropIntensity, min(median + arrivalAboveMedian, arrivalCeiling))
        }.sorted { sections[$0].rise > sections[$1].rise }
        for (rank, index) in arrivals.enumerated() { sections[index].arrivalRank = rank + 1 }
        let trim = Int(profileTrimSeconds / frameSeconds)
        let averages = spans.map {
            profile(of: $0, trim: trim, profiles: profiles, dimensions: dimensions)
        }
        // Link each repeating section to the canonical first occurrence of that part, never to
        // the immediately preceding section or its root.
        let bandCount = max(1, dimensions - 1)
        for index in sections.indices where index >= 2 {
            let previousRoot = sections[index - 1].returnOf ?? (index - 1)
            var bestRoot: Int?
            var bestScore = Float.infinity
            for earlier in 0..<(index - 1) {
                let root = sections[earlier].returnOf ?? earlier
                guard root != previousRoot else { continue }
                let intensityGap = abs(means[earlier] - means[index])
                guard intensityGap <= returnIntensityDifference else { continue }
                let rawGap = distance(averages[earlier], averages[index])
                let shapeGap = centeredBandDistance(
                    averages[earlier], averages[index], bandCount: bandCount)
                let onsetGap =
                    dimensions > bandCount
                    ? abs(averages[earlier][bandCount] - averages[index][bandCount]) : 0
                let directMatch = rawGap < 0.02
                let profileMatch =
                    rawGap < returnDistance && shapeGap < returnShapeDistance
                    && onsetGap <= returnOnsetDifference
                let shiftedChorusMatch =
                    shapeGap < returnLoudnessShiftedShape && onsetGap <= 0.08
                    && intensityGap <= 0.20
                guard directMatch || profileMatch || shiftedChorusMatch else { continue }
                let score = shapeGap + 0.5 * rawGap + 0.2 * intensityGap
                if score < bestScore {
                    bestScore = score
                    bestRoot = root
                }
            }
            sections[index].returnOf = bestRoot
        }
        if level.count == count {
            for index in sections.indices where sections[index].kind == .drop {
                sections[index].preDropRestSeconds = preDropRest(
                    before: spans[index].lowerBound, startSeconds: sections[index].startSeconds,
                    level: level, frameSeconds: frameSeconds)
            }
        }
        return sections
    }

    /// Finds sustained high-intensity stretches in `intensity` that can host rare showcase
    /// sequences in the visualizer (ADR 0261).
    static func peakStretches(
        intensity: [Float], frameSeconds: Double, durationSeconds: Double
    ) -> [SongMap.PeakStretch] {
        guard !intensity.isEmpty else { return [] }
        let maxIntensity = intensity.max() ?? 0
        guard maxIntensity >= peakStretchMinimumIntensity else { return [] }
        let threshold = max(peakStretchMinimumIntensity, maxIntensity - peakStretchFloorFromMax)
        let bridgeFloor = threshold - 0.15
        let bridgeFrames = Int((peakStretchBridgeSeconds / frameSeconds).rounded())
        let minFrames = Int((peakStretchMinSeconds / frameSeconds).rounded())

        var rawRuns: [Range<Int>] = []
        var runStart: Int?
        for frame in intensity.indices {
            if intensity[frame] >= threshold {
                if runStart == nil { runStart = frame }
            } else if let start = runStart {
                rawRuns.append(start..<frame)
                runStart = nil
            }
        }
        if let start = runStart { rawRuns.append(start..<intensity.count) }
        guard !rawRuns.isEmpty else { return [] }

        var mergedRuns: [Range<Int>] = [rawRuns[0]]
        for next in rawRuns.dropFirst() {
            let previous = mergedRuns[mergedRuns.count - 1]
            let gap = previous.upperBound..<next.lowerBound
            if gap.count <= bridgeFrames, gap.allSatisfy({ intensity[$0] >= bridgeFloor }) {
                mergedRuns[mergedRuns.count - 1] = previous.lowerBound..<next.upperBound
            } else {
                mergedRuns.append(next)
            }
        }

        return mergedRuns.compactMap { run in
            guard run.count >= minFrames else { return nil }
            let start = Double(run.lowerBound) * frameSeconds
            let end = min(durationSeconds, Double(run.upperBound) * frameSeconds)
            guard end - start >= peakStretchMinSeconds else { return nil }
            let peak = run.map { intensity[$0] }.max() ?? threshold
            return SongMap.PeakStretch(startSeconds: start, endSeconds: end, peakIntensity: peak)
        }
    }

    /// When a section boundary lands at the start of a short quiet rest (0.4–4 s) immediately
    /// before a sharp jump in level, advances the boundary to the end of the rest so the drop
    /// starts when the audio hits rather than at the beginning of the silence. Not where the
    /// music steps up into the boundary and goes on climbing.
    private static func advancePastLeadingRests(
        _ starts: [Double], level: [Float], frameSeconds: Double, durationSeconds: Double,
        beats: BeatGrid?
    ) -> [Double] {
        guard starts.count > 1 else { return starts }
        var refined = starts
        let count = level.count
        let maxRestFrames = Int((preDropRestMaxSeconds / frameSeconds).rounded())
        let minRestFrames = max(1, Int((0.4 / frameSeconds).rounded()))
        let headFrames = max(1, Int((1.5 / frameSeconds).rounded()))
        for index in 1..<refined.count {
            let startFrame = min(Int(refined[index] / frameSeconds), count - 1)
            let nextSeconds = index + 1 < refined.count ? refined[index + 1] : durationSeconds
            let scanEnd = min(count, startFrame + maxRestFrames + headFrames)
            guard scanEnd > startFrame + minRestFrames else { continue }
            // Estimate the loud level just after any short leading rest.
            let postStart = min(count - 1, startFrame + maxRestFrames)
            let postEnd = min(count, postStart + headFrames)
            let postLevel =
                (postStart..<postEnd).reduce(Float(0)) { $0 + level[$1] }
                / Float(max(1, postEnd - postStart))
            let quietCeiling = postLevel - preDropRestDropBelow
            guard quietCeiling > 0, level[startFrame] <= quietCeiling else { continue }
            var cursor = startFrame
            let scanLimit = min(count, startFrame + maxRestFrames + 1)
            while cursor < scanLimit, level[cursor] <= quietCeiling {
                cursor += 1
            }
            let restFrames = cursor - startFrame
            guard restFrames >= minRestFrames, restFrames <= maxRestFrames, cursor < count,
                level[cursor] > quietCeiling
            else {
                continue
            }
            // A part that comes in and climbs is louder than the music before it; a rest isn't.
            func mean(_ range: Range<Int>) -> Float {
                range.reduce(0) { $0 + level[$1] } / Float(max(1, range.count))
            }
            guard
                mean(startFrame..<cursor)
                    < mean(max(0, startFrame - headFrames)..<startFrame) + preDropRestRebound
            else { continue }
            let afterEnd = min(count, cursor + headFrames)
            let afterLevel =
                (cursor..<afterEnd).reduce(Float(0)) { $0 + level[$1] }
                / Float(max(1, afterEnd - cursor))
            guard afterLevel - level[startFrame] >= preDropRestDropBelow else { continue }
            var candidate = Double(cursor) * frameSeconds
            if let beats, candidate >= beats.firstSeconds - beats.beatSeconds / 2,
                candidate <= beats.seconds(ofBeat: beats.count - 1) + beats.beatSeconds / 2
            {
                let snapped = beats.seconds(ofBeat: beats.nearestBeat(to: candidate))
                if abs(snapped - candidate) <= 0.25 { candidate = snapped }
            }
            if candidate > refined[index], nextSeconds - candidate >= shortestSeconds / 2 {
                refined[index] = candidate
            }
        }
        return refined
    }

    /// Detects a short (0.5–4 s) quiet dip or silence immediately preceding a drop frame.
    private static func preDropRest(
        before dropFrame: Int, startSeconds: Double, level: [Float], frameSeconds: Double
    ) -> Double? {
        let count = level.count
        guard dropFrame > 0, dropFrame < count else { return nil }
        let headFrames = max(1, Int((2.0 / frameSeconds).rounded()))
        let headEnd = min(count, dropFrame + headFrames)
        let dropHeadLevel =
            (dropFrame..<headEnd).reduce(Float(0)) { $0 + level[$1] }
            / Float(max(1, headEnd - dropFrame))
        let quietCeiling = dropHeadLevel - preDropRestDropBelow
        guard quietCeiling > 0 else { return nil }

        // Allow up to 0.2 s of beat-snap alignment right at the drop boundary.
        let tolerance = Int((0.2 / frameSeconds).rounded())
        var runEnd = dropFrame
        while runEnd > 0 && dropFrame - runEnd < tolerance && level[runEnd - 1] > quietCeiling {
            runEnd -= 1
        }
        guard runEnd > 0, level[runEnd - 1] <= quietCeiling else { return nil }

        let maxFrames = Int((preDropRestMaxSeconds / frameSeconds).rounded())
        var runStart = runEnd
        while runStart > 0 && level[runStart - 1] <= quietCeiling {
            runStart -= 1
            if runEnd - runStart > maxFrames { return nil }
        }
        let restFrames = runEnd - runStart
        let restSeconds = min(startSeconds, Double(restFrames) * frameSeconds)
        guard restSeconds >= preDropRestMinSeconds, restSeconds <= preDropRestMaxSeconds else {
            return nil
        }

        // Confirm the audio immediately before the rest was noticeably louder (a short rest, not
        // the tail of a long quiet breakdown).
        let preWindow = max(1, Int((2.0 / frameSeconds).rounded()))
        let preStart = max(0, runStart - preWindow)
        guard preStart < runStart else { return nil }
        let restMean =
            (runStart..<runEnd).reduce(Float(0)) { $0 + level[$1] } / Float(max(1, restFrames))
        let prePeak = (preStart..<runStart).map { level[$0] }.max() ?? 0
        guard prePeak - restMean >= preDropRestRebound else { return nil }
        return restSeconds
    }

    private static func frames(start: Double, end: Double, frameSeconds: Double, count: Int)
        -> Range<Int>
    {
        let first = min(Int(start / frameSeconds), count - 1)
        let last = min(max(Int((end / frameSeconds).rounded(.up)), first + 1), count)
        return first..<last
    }

    /// `starts` with each section longer than `longSeconds` split where its own profile or
    /// intensity changes most (ADR 0494). The changes are read against the section's own, not
    /// the whole track's, so a long track's riff change or swell is one even where its loudest
    /// change is far larger; the parts are then merged unless they differ in intensity or in the
    /// bands' shape, where the whole track's merge joins parts alike in either. A calm track's
    /// texture wanders without a new part, so its parts split only at its swells, each no
    /// shorter than `shortestSeconds`.
    static func split(
        _ starts: [Double], profiles: [Float], dimensions: Int, intensity: [Float],
        frameSeconds: Double, durationSeconds: Double, beats: BeatGrid?, allowsDrops: Bool,
        shortestSeconds: Double, place: SectionPlace
    ) -> [Double] {
        let shortest =
            shortestSeconds > Self.shortestSeconds
            ? shortestSeconds
            : beats.map { max(partSeconds, partBeats * $0.beatSeconds) } ?? Self.shortestSeconds
        let ends = Array(starts.dropFirst()) + [durationSeconds]
        var split: [Double] = []
        for (start, end) in zip(starts, ends) {
            split.append(start)
            guard end - start > longSeconds else { continue }
            let span = frames(
                start: start, end: end, frameSeconds: frameSeconds, count: intensity.count)
            let local = Array(intensity[span])
            // The changes of intensity, short (a drop's return) or slow (a swell).
            func changes(sideSeconds: Double) -> [Int] {
                boundaryFrames(
                    profiles: local, dimensions: 1, count: local.count,
                    frameSeconds: frameSeconds, sideSeconds: sideSeconds, least: leastSwell,
                    reachSeconds: shortest)
            }
            var found =
                changes(sideSeconds: sideSeconds) + changes(sideSeconds: swellSideSeconds)
            if allowsDrops {
                let flat = (span.lowerBound * dimensions)..<(span.upperBound * dimensions)
                found += boundaryFrames(
                    profiles: Array(profiles[flat]), dimensions: dimensions, count: span.count,
                    frameSeconds: frameSeconds, reachSeconds: shortest)
            }
            let inner = found.map {
                snapped(
                    place.step(near: Double(span.lowerBound + $0) * frameSeconds), to: beats)
            }
            .filter { $0 - start >= shortest && end - $0 >= shortest }
            let parts = merged(
                [start] + Set(inner).sorted(), profiles: profiles, dimensions: dimensions,
                intensity: intensity, frameSeconds: frameSeconds, durationSeconds: end,
                shortestSeconds: shortest, alikeInEither: false)
            split += parts.dropFirst()
        }
        return split
    }

    /// `seconds` moved to the nearest of `beats`, if it falls within them.
    private static func snapped(_ seconds: Double, to beats: BeatGrid?) -> Double {
        guard let beats, seconds >= beats.firstSeconds - beats.beatSeconds / 2,
            seconds <= beats.seconds(ofBeat: beats.count - 1) + beats.beatSeconds / 2
        else { return seconds }
        return beats.seconds(ofBeat: beats.nearestBeat(to: seconds))
    }

    /// `starts` without those that begin a part like the one before it, the most alike pair
    /// first, each merged part judged on its whole; those in `confirmed` only to remove a part
    /// shorter than `shortestSeconds`. Alike is alike in intensity or in profile, or with
    /// `alikeInEither` false, in both intensity and the bands' shape, as a return is.
    static func merged(
        _ starts: [Double], profiles: [Float], dimensions: Int, intensity: [Float],
        frameSeconds: Double, durationSeconds: Double, shortestSeconds: Double,
        confirmed: [Double] = [], alikeInEither: Bool = true
    ) -> [Double] {
        struct Part {
            var start: Double
            var count = 0
            var intensity: Float = 0
            var profile: [Float]
            var mean: Float { intensity / Float(max(count, 1)) }
            var average: [Float] { profile.map { $0 / Float(max(count, 1)) } }
        }
        let ends = Array(starts.dropFirst()) + [durationSeconds]
        var parts = zip(starts, ends).map { start, end -> Part in
            var part = Part(start: start, profile: [Float](repeating: 0, count: dimensions))
            for frame in frames(
                start: start, end: end, frameSeconds: frameSeconds, count: intensity.count)
            {
                part.count += 1
                part.intensity += intensity[frame]
                for dimension in 0..<dimensions {
                    part.profile[dimension] += profiles[frame * dimensions + dimension]
                }
            }
            return part
        }
        while parts.count > 1 {
            // A score under 1 is a pair alike enough to merge; a part shorter than the
            // shortest section joins the neighbor it is likelier to belong to, however unlike.
            let scores = (1..<parts.count).map { index -> Float in
                let before = parts[index - 1]
                let after = parts[index]
                let intensityScore = abs(before.mean - after.mean) / mergeIntensity
                // Within a long section a louder stretch of the same sound moves every band;
                // only a change of the bands' shape is a new part.
                let score =
                    alikeInEither
                    ? min(intensityScore, distance(before.average, after.average) / mergeDistance)
                    : max(
                        intensityScore,
                        centeredBandDistance(
                            before.average, after.average, bandCount: max(1, dimensions - 1))
                            / returnShapeDistance)
                // The first and last parts are an intro and an outro, which can be short.
                let beforeShort = index > 1 && after.start - before.start < shortestSeconds
                let afterShort =
                    index + 1 < parts.count
                    && parts[index + 1].start - after.start < shortestSeconds
                if beforeShort || afterShort { return score - 1_000 }
                let isConfirmed = confirmed.contains { abs($0 - after.start) < frameSeconds / 2 }
                return isConfirmed ? score + 1 : score
            }
            guard let best = scores.indices.min(by: { scores[$0] < scores[$1] }),
                scores[best] < 1
            else { break }
            let gone = parts.remove(at: best + 1)
            parts[best].count += gone.count
            parts[best].intensity += gone.intensity
            for dimension in 0..<dimensions {
                parts[best].profile[dimension] += gone.profile[dimension]
            }
        }
        return parts.map(\.start)
    }

    /// The section before the breakdown that ends just before `index`, or just before it.
    private static func before(_ index: Int, _ sections: [SongSection]) -> Int {
        var earlier = index - 1
        while earlier > 0, sections[earlier].kind == .breakdown { earlier -= 1 }
        return earlier
    }

    /// The frames where the profile, averaged over `sideSeconds` on each side, changes most,
    /// each the largest change within `reachSeconds` on either side and at least `least`.
    static func boundaryFrames(
        profiles: [Float], dimensions: Int, count: Int, frameSeconds: Double,
        sideSeconds: Double = sideSeconds, least: Float = leastChange,
        reachSeconds: Double = shortestSeconds
    ) -> [Int] {
        let side = Int(sideSeconds / frameSeconds)
        guard count > 2 * side else { return [] }
        // Running sums of each dimension, so a side's mean is two lookups.
        var sums = [Float](repeating: 0, count: (count + 1) * dimensions)
        for frame in 0..<count {
            for dimension in 0..<dimensions {
                sums[(frame + 1) * dimensions + dimension] =
                    sums[frame * dimensions + dimension] + profiles[frame * dimensions + dimension]
            }
        }
        var change = [Float](repeating: 0, count: count)
        for frame in side...(count - side) {
            var squared: Float = 0
            for dimension in 0..<dimensions {
                let before =
                    sums[frame * dimensions + dimension]
                    - sums[(frame - side) * dimensions + dimension]
                let after =
                    sums[(frame + side) * dimensions + dimension]
                    - sums[frame * dimensions + dimension]
                let difference = (after - before) / Float(side)
                squared += difference * difference
            }
            change[frame] = (squared / Float(dimensions)).squareRoot()
        }
        let sorted = change[side...(count - side)].sorted()
        let typical = sorted[Int(0.95 * Double(sorted.count - 1))]
        let threshold = max(least, leastShareOfTypical * typical)
        let reach = Int(reachSeconds / frameSeconds)
        return (side...(count - side)).filter { frame in
            guard change[frame] >= threshold else { return false }
            let window = max(0, frame - reach)...min(count - 1, frame + reach)
            // The first of equal values wins, so a flat top gives one boundary.
            return window.allSatisfy { other in
                change[other] < change[frame] || (change[other] == change[frame] && other >= frame)
            }
        }
    }

    private static func profile(
        of span: Range<Int>, trim: Int, profiles: [Float], dimensions: Int
    ) -> [Float] {
        var mean = [Float](repeating: 0, count: dimensions)
        let trim = span.count > 4 * trim ? trim : 0
        let frames = (span.lowerBound + trim)..<(span.upperBound - trim)
        for frame in frames {
            for dimension in 0..<dimensions {
                mean[dimension] += profiles[frame * dimensions + dimension]
            }
        }
        return mean.map { $0 / Float(max(frames.count, 1)) }
    }

    private static func distance(_ a: [Float], _ b: [Float]) -> Float {
        let squared = zip(a, b).reduce(Float(0)) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }
        return (squared / Float(a.count)).squareRoot()
    }

    /// Root mean square distance between the first `bandCount` values after subtracting each
    /// vector's mean, so a level-shifted repeat keeps a small shape distance.
    private static func centeredBandDistance(_ a: [Float], _ b: [Float], bandCount: Int) -> Float {
        let n = min(bandCount, min(a.count, b.count))
        guard n > 0 else { return 0 }
        var meanA: Float = 0
        var meanB: Float = 0
        for i in 0..<n {
            meanA += a[i]
            meanB += b[i]
        }
        meanA /= Float(n)
        meanB /= Float(n)
        var squared: Float = 0
        for i in 0..<n {
            let d = (a[i] - meanA) - (b[i] - meanB)
            squared += d * d
        }
        return (squared / Float(n)).squareRoot()
    }
}
