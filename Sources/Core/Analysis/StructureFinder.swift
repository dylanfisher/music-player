import Accelerate
import Foundation

/// What repeats in a track (ADR 0274), from a self-similarity matrix of its units (the bars, or
/// with no grid steady blocks), each described by its pitch classes, its bands and its rhythm.
/// From the research's three families: novelty, a checkerboard kernel along the diagonal at a
/// short and a long scale; repetition, the structure features of Serrà and others (each unit's
/// row of the matrix by lag, smoothed, whose change marks where what repeats changes); and
/// homogeneity, sections given one letter when their stretches of the matrix match.
enum StructureFinder {
    /// The blocks a track without bars is cut into.
    static let blockSeconds = 2.0
    /// The checkerboard's half-widths, in units.
    static let shortKernel = 4
    static let longKernel = 12
    /// The structure features' smoothing along time, in units, and the share of each row's
    /// nearest units counted as recurring.
    static let structureSmoothing = 4
    static let recurringShare = 0.1
    /// A boundary candidate: a peak of the combined novelty at least this many standard
    /// deviations over its mean, and confirmed by repetition when the structure features'
    /// novelty there is in its top share.
    static let candidateDeviations: Float = 0.5
    static let confirmedShare = 0.25
    /// Two sections share a letter when their stretches of the matrix are this many standard
    /// deviations over its mean, and are the same, not a prime, from `sameDeviations`.
    static let letterDeviations: Float = 0.9
    static let sameDeviations: Float = 1.6
    static let primeIntensity: Float = 0.1

    /// The units' features and their self-similarity.
    struct Units {
        /// The seconds each unit starts at, and the end of the last.
        var starts: [Double]
        var end: Double
        /// Unit-length rows of the features, `dimensions` each.
        var features: [Float]
        var dimensions: Int
        /// The cosine similarity of each pair, `count` by `count`.
        var similarity: [Float]
        var count: Int { starts.count }

        func similarity(_ a: Int, _ b: Int) -> Float { similarity[a * count + b] }

        /// The unit `seconds` falls in.
        func unit(at seconds: Double) -> Int {
            min(max((starts.lastIndex { $0 <= seconds } ?? 0), 0), count - 1)
        }
    }

    /// The starts of the units: the bars where there are bars, else blocks.
    static func unitStarts(
        grid: BeatGrid?, bars: DeepMap.Bars?, durationSeconds: Double
    ) -> [Double] {
        if let grid, let bars {
            var starts: [Double] = []
            var bar = 0
            while bars.beat(ofBar: bar) < grid.count {
                starts.append(grid.seconds(ofBeat: bars.beat(ofBar: bar)))
                bar += 1
            }
            if starts.count >= 8 {
                // Before the first downbeat and after the grid, blocks, so the units cover
                // what has no bars.
                var head = Array(stride(from: 0, to: starts[0] - 0.5, by: blockSeconds))
                let barSeconds = grid.beatSeconds * Double(bars.beatsPerBar)
                var tail = Array(
                    stride(
                        from: starts[starts.count - 1] + barSeconds, to: durationSeconds - 0.5,
                        by: blockSeconds))
                if head.count == 1, starts[0] < 1 { head = [] }
                if tail.last.map({ durationSeconds - $0 < 0.5 }) ?? false { tail.removeLast() }
                return head + starts + tail
            }
        }
        return Array(
            stride(from: 0, to: max(durationSeconds - blockSeconds / 2, 0.1), by: blockSeconds))
    }

    /// The units' features from the frames and hops, and their similarity.
    static func units(
        starts: [Double], end: Double, input: DeepMapInput, frameSeconds: Double
    ) -> Units {
        let frames = input.chroma.count / 12
        let bandCount = LiveAnalyzer.bandCount
        let dimensions = 12 + bandCount + 12
        var meanBands = [Float](repeating: 0, count: bandCount)
        for frame in 0..<frames {
            for band in 0..<bandCount { meanBands[band] += input.bands[frame * bandCount + band] }
        }
        meanBands = meanBands.map { $0 / Float(max(frames, 1)) }
        let fluxMeans = [input.lowFlux, input.midFlux, input.highFlux].map {
            max(DeepMath.mean($0), 1e-6)
        }
        var features = [Float](repeating: 0, count: starts.count * dimensions)
        let ends = Array(starts.dropFirst()) + [end]
        for unit in starts.indices {
            let first = min(frames - 1, max(0, Int(starts[unit] / frameSeconds)))
            let last = min(frames, max(first + 1, Int(ends[unit] / frameSeconds)))
            var chroma = [Float](repeating: 0, count: 12)
            var bands = [Float](repeating: 0, count: bandCount)
            for frame in first..<last {
                for pitch in 0..<12 { chroma[pitch] += input.chroma[frame * 12 + pitch] }
                for band in 0..<bandCount { bands[band] += input.bands[frame * bandCount + band] }
            }
            let count = Float(last - first)
            bands = bands.enumerated().map { $1 / count - meanBands[$0] }
            // The rhythm: each onset group's flux in each quarter of the unit.
            var rhythm = [Float](repeating: 0, count: 12)
            let length = ends[unit] - starts[unit]
            for (group, flux) in [input.lowFlux, input.midFlux, input.highFlux].enumerated() {
                for quarter in 0..<4 {
                    let from = input.hop(at: starts[unit] + length * Double(quarter) / 4)
                    let to = max(
                        from + 1, input.hop(at: starts[unit] + length * Double(quarter + 1) / 4))
                    rhythm[group * 4 + quarter] =
                        DeepMath.mean(flux[from..<min(to, flux.count)]) / fluxMeans[group]
                }
            }
            let row =
                DeepMath.normalized(chroma) + DeepMath.normalized(bands)
                + DeepMath.normalized(rhythm)
            for dimension in 0..<dimensions {
                features[unit * dimensions + dimension] = row[dimension] / Float(3).squareRoot()
            }
        }
        let n = starts.count
        var similarity = [Float](repeating: 0, count: n * n)
        var transposed = [Float](repeating: 0, count: n * dimensions)
        vDSP_mtrans(features, 1, &transposed, 1, vDSP_Length(dimensions), vDSP_Length(n))
        vDSP_mmul(
            features, 1, transposed, 1, &similarity, 1, vDSP_Length(n), vDSP_Length(n),
            vDSP_Length(dimensions))
        return Units(
            starts: starts, end: end, features: features, dimensions: dimensions,
            similarity: similarity)
    }

    /// The checkerboard novelty along the diagonal at half-width `kernel`, tapered by a
    /// Gaussian.
    static func novelty(_ units: Units, kernel: Int) -> [Float] {
        let n = units.count
        var weights: [Float] = []
        for a in -kernel..<kernel {
            for b in -kernel..<kernel {
                let x = (Float(a) + 0.5) / Float(kernel)
                let y = (Float(b) + 0.5) / Float(kernel)
                let sign: Float = (a < 0) == (b < 0) ? 1 : -1
                weights.append(sign * exp(-2 * (x * x + y * y)))
            }
        }
        return (0..<n).map { i in
            var sum: Float = 0
            var index = 0
            for a in -kernel..<kernel {
                for b in -kernel..<kernel {
                    defer { index += 1 }
                    let p = i + a
                    let q = i + b
                    guard p >= 0, q >= 0, p < n, q < n else { continue }
                    sum += weights[index] * units.similarity(p, q)
                }
            }
            return max(0, sum)
        }
    }

    /// The novelty of the structure features: where what each unit repeats changes.
    static func structureNovelty(_ units: Units) -> [Float] {
        let n = units.count
        guard n > 2 * structureSmoothing else { return [Float](repeating: 0, count: n) }
        // Recurrence: a pair is recurring when each is among the other's nearest.
        let nearest = max(2, Int(recurringShare * Double(n)))
        var thresholds = [Float](repeating: 0, count: n)
        for i in 0..<n {
            var row = (0..<n).filter { abs($0 - i) > 1 }.map { units.similarity(i, $0) }
            row.sort(by: >)
            thresholds[i] = row[min(nearest, row.count - 1)]
        }
        // Each unit's recurrence by circular lag, smoothed along time by a box.
        var lag = [Float](repeating: 0, count: n * n)
        for i in 0..<n {
            for l in 0..<n {
                let j = (i + l) % n
                let s = units.similarity(i, j)
                if l > 1, l < n - 1, s >= thresholds[i], s >= thresholds[j] { lag[i * n + l] = 1 }
            }
        }
        var smooth = [Float](repeating: 0, count: n * n)
        for i in 0..<n {
            let lo = max(0, i - structureSmoothing)
            let hi = min(n - 1, i + structureSmoothing)
            for l in 0..<n {
                var sum: Float = 0
                for k in lo...hi { sum += lag[k * n + l] }
                smooth[i * n + l] = sum / Float(hi - lo + 1)
            }
        }
        var change = [Float](repeating: 0, count: n)
        for i in 1..<n {
            var sum: Float = 0
            for l in 0..<n {
                let d = smooth[i * n + l] - smooth[(i - 1) * n + l]
                sum += d * d
            }
            change[i] = sum
        }
        return change
    }

    /// The boundary candidates, as times: the peaks of the two scales' novelty and the
    /// structure features', and which of them repetition confirms.
    static func boundaries(_ units: Units, minimumGap: Double) -> (
        all: [Double], confirmed: [Double]
    ) {
        let n = units.count
        guard n > 2 * shortKernel else { return ([], []) }
        let short = scaled(novelty(units, kernel: shortKernel))
        let long = scaled(novelty(units, kernel: min(longKernel, n / 3)))
        let structure = scaled(structureNovelty(units))
        let combined = (0..<n).map { (short[$0] + long[$0]) / 2 * 0.6 + structure[$0] * 0.4 }
        let mean = DeepMath.mean(combined)
        let deviation = DeepMath.standardDeviation(combined)
        let structureTop = DeepMath.percentile(structure, 1 - confirmedShare)
        var all: [Double] = []
        var confirmed: [Double] = []
        for i in 1..<n where combined[i] >= mean + candidateDeviations * deviation {
            let seconds = units.starts[i]
            let neighbors = units.starts.indices.filter {
                abs(units.starts[$0] - seconds) < minimumGap && $0 != i
            }
            guard
                neighbors.allSatisfy({
                    combined[$0] < combined[i] || ($0 > i && combined[$0] == combined[i])
                })
            else { continue }
            all.append(seconds)
            let repeats = (max(0, i - 1)...min(n - 1, i + 1)).map { structure[$0] }.max() ?? 0
            if repeats >= structureTop, structureTop > 0, short[i] + long[i] > 0.4 {
                confirmed.append(seconds)
            }
        }
        return (all, confirmed)
    }

    /// `values` over their largest.
    private static func scaled(_ values: [Float]) -> [Float] {
        let top = values.max() ?? 0
        return top > 0 ? values.map { $0 / top } : values
    }

    /// The letters of `sections`: each the letter of the earlier section its stretch of the
    /// matrix matches best, if well enough, prime where it matches less or is louder or softer,
    /// else a new one; and the refrain, the letter that returns most, the most intense on a tie.
    static func letters(_ units: Units, sections: [SongSection]) -> (
        letters: [(letter: Int, prime: Bool, confidence: Float)], refrain: Int?,
        refrainConfidence: Float
    ) {
        let n = units.count
        var offDiagonal: [Float] = []
        for i in 0..<n {
            for j in (i + 2)..<max(i + 2, n) { offDiagonal.append(units.similarity(i, j)) }
        }
        let mean = DeepMath.mean(offDiagonal)
        let deviation = max(DeepMath.standardDeviation(offDiagonal), 1e-4)
        let spans = sections.map {
            units.unit(
                at: $0.startSeconds)..<max(
                    units.unit(at: $0.startSeconds) + 1, units.unit(at: $0.endSeconds - 0.01) + 1)
        }
        var result: [(letter: Int, prime: Bool, confidence: Float)] = []
        var nextLetter = 0
        for (index, span) in spans.enumerated() {
            var best: (earlier: Int, score: Float)?
            for earlier in 0..<index {
                let score = (match(units, spans[earlier], span) - mean) / deviation
                if score > best?.score ?? -.infinity { best = (earlier, score) }
            }
            if let best, best.score >= letterDeviations {
                let louder = abs(sections[best.earlier].intensity - sections[index].intensity)
                let prime = best.score < sameDeviations || louder >= primeIntensity
                result.append(
                    (
                        result[best.earlier].letter, prime,
                        DeepMath.clamp((best.score - letterDeviations) / 1.5 + 0.3)
                    ))
            } else {
                let margin = best.map { letterDeviations - $0.score } ?? letterDeviations
                result.append((nextLetter, false, DeepMath.clamp(margin / 1.5 + 0.3)))
                nextLetter += 1
            }
        }
        var counts: [Int: Int] = [:]
        var loudness: [Int: Float] = [:]
        for (index, entry) in result.enumerated() {
            counts[entry.letter, default: 0] += 1
            loudness[entry.letter] = max(loudness[entry.letter] ?? 0, sections[index].intensity)
        }
        let returning = counts.filter { $0.value >= 2 }.keys.sorted {
            (counts[$0]!, loudness[$0]!) > (counts[$1]!, loudness[$1]!)
        }
        guard let refrain = returning.first else { return (result, nil, 0) }
        let runnerUp = returning.dropFirst().first
        let lead =
            runnerUp.map {
                Float(counts[refrain]! - counts[$0]!) * 0.25 + (loudness[refrain]! - loudness[$0]!)
            } ?? 1
        let members = result.indices.filter { result[$0].letter == refrain }
        let sure = DeepMath.mean(members.map { result[$0].confidence })
        return (result, refrain, DeepMath.clamp((0.4 + lead) * sure))
    }

    /// How alike two stretches are: the mean similarity along the diagonal from their starts,
    /// over the shorter, at the best of a few offsets, since a part can return a unit early.
    private static func match(_ units: Units, _ a: Range<Int>, _ b: Range<Int>) -> Float {
        let length = min(a.count, b.count)
        var best: Float = -1
        for offset in -1...1 {
            var sum: Float = 0
            var count = 0
            for k in 0..<length {
                let p = a.lowerBound + k
                let q = b.lowerBound + k + offset
                guard q >= 0, q < units.count, p < units.count, abs(p - q) > 1 else { continue }
                sum += units.similarity(p, q)
                count += 1
            }
            if count > 0 { best = max(best, sum / Float(count)) }
        }
        return best
    }

    /// For each unit, how far it is from the nearest unit before it, against the track's
    /// spread of those distances: 1 for the first units.
    static func surprise(_ units: Units) -> [Float] {
        let n = units.count
        var distances = [Float](repeating: 1, count: n)
        for i in 2..<max(2, n) {
            var nearest: Float = 2
            for j in 0..<(i - 1) { nearest = min(nearest, 1 - units.similarity(i, j)) }
            distances[i] = nearest
        }
        let top = max(DeepMath.percentile(Array(distances.dropFirst(2)), 0.95), 1e-4)
        return distances.enumerated().map { $0 < 2 ? 1 : DeepMath.clamp($1 / top) }
    }
}
