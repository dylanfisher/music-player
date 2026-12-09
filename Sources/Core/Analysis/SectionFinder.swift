import Foundation

/// Splits a song into its sections and names each one, from its map's frames (ADR 0249). A
/// boundary is where the frames' profiles (the 16 bands and the onset density) averaged over
/// the seconds before differ most from those after, snapped to the nearest beat; a kind comes
/// from the intensity across the section and its neighbors.
enum SectionFinder {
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
    static let breakdownUnder: Float = 0.15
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
    static let returnDistance: Float = 0.02
    /// What a frame's onset density weighs beside a band, so a part that only adds a beat
    /// still reads as a change.
    static let onsetWeight: Float = 0.5
    /// The seconds at each end of a section its profile leaves out, where the bands still move
    /// from the part before.
    static let profileTrimSeconds = 1.0

    /// The sections of a track of `intensity.count` frames `frameSeconds` long, each with its
    /// intensity, its hits a second and a profile of `dimensions` values, flat in `profiles`;
    /// with no drops unless `allowsDrops`.
    static func sections(
        profiles: [Float], dimensions: Int, intensity: [Float], hitRate: [Float],
        frameSeconds: Double, durationSeconds: Double, beats: BeatGrid?, allowsDrops: Bool,
        mergeShorterThan shortMerged: Double = shortestSeconds
    ) -> [SongSection] {
        let count = intensity.count
        let boundaries = boundaryFrames(
            profiles: profiles, dimensions: dimensions, count: count, frameSeconds: frameSeconds)
        var starts = [0.0]
        for frame in boundaries {
            var seconds = Double(frame) * frameSeconds
            if let beats, seconds >= beats.firstSeconds - beats.beatSeconds / 2,
                seconds <= beats.seconds(ofBeat: beats.count - 1) + beats.beatSeconds / 2
            {
                seconds = beats.seconds(ofBeat: beats.nearestBeat(to: seconds))
            }
            if seconds - starts[starts.count - 1] >= shortestSeconds,
                durationSeconds - seconds >= shortestSeconds / 2
            {
                starts.append(seconds)
            }
        }
        starts = merged(
            starts, profiles: profiles, dimensions: dimensions, intensity: intensity,
            frameSeconds: frameSeconds, durationSeconds: durationSeconds,
            shortestSeconds: shortMerged)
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
        // A part like the one just before it is the same part, not a return.
        for index in sections.indices where index >= 2 {
            let nearest = (0..<(index - 1)).map { ($0, distance(averages[$0], averages[index])) }
                .min { $0.1 < $1.1 }
            if let (earlier, gap) = nearest, gap < returnDistance {
                sections[index].returnOf = earlier
            }
        }
        return sections
    }

    private static func frames(start: Double, end: Double, frameSeconds: Double, count: Int)
        -> Range<Int>
    {
        let first = min(Int(start / frameSeconds), count - 1)
        let last = min(max(Int((end / frameSeconds).rounded(.up)), first + 1), count)
        return first..<last
    }

    /// `starts` without those that begin a part like the one before it, the most alike pair
    /// first, each merged part judged on its whole.
    static func merged(
        _ starts: [Double], profiles: [Float], dimensions: Int, intensity: [Float],
        frameSeconds: Double, durationSeconds: Double, shortestSeconds: Double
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
                let score = min(
                    abs(before.mean - after.mean) / mergeIntensity,
                    distance(before.average, after.average) / mergeDistance)
                // The first and last parts are an intro and an outro, which can be short.
                let beforeShort = index > 1 && after.start - before.start < shortestSeconds
                let afterShort =
                    index + 1 < parts.count
                    && parts[index + 1].start - after.start < shortestSeconds
                return beforeShort || afterShort ? score - 1_000 : score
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

    /// The frames where the profile changes most, each the largest change within the shortest
    /// section on either side.
    static func boundaryFrames(
        profiles: [Float], dimensions: Int, count: Int, frameSeconds: Double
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
        let threshold = max(leastChange, leastShareOfTypical * typical)
        let reach = Int(shortestSeconds / frameSeconds)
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
}
