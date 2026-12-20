import Foundation

/// The volume pulsing in time with the beat, or steadily out of time with it (ADR 0274): one
/// measure for a family. In each window each band group's unsmoothed level is folded over two
/// beats of the grid; the share of its variance the fold keeps says whether it is locked to
/// the beat, and the fold's shape names it:
/// - a dip after each beat that recovers through it, at one beat, is sidechain pumping;
/// - a square wave on the 8ths or 16ths, on half the time, is a trance gate;
/// - a near sine in the low band, at a beat's whole number of parts, is a wobble.
/// A level not locked to the beat that still swings at one rate (its modulation spectrum has
/// one tall peak) is a tremolo, or in the low band a beating like a Reese bass's.
package enum PulseReader {
    static let windowSeconds = 8.0
    /// The windows running a pulse not locked to the beat must hold for.
    static let leastFreeWindows = 2
    /// The bins the two-beat fold has.
    static let foldBins = 64
    /// The fold keeps at least this share of the level's variance to be locked to the beat.
    static let lockedShare: Float = 0.25
    /// The least depth of a pulse, in dB, and the depth at which it is sure.
    static let leastDepthDB: Float = 3
    package static let sureDepthDB: Float = 9
    /// The share of a gate's cycle above its middle: a gate is on about half the time, a hat
    /// a short part of it.
    static let gateDuty: ClosedRange<Float> = 0.3...0.7
    /// A sine's share of the fold's variance from which a wobble or gate is that shape.
    static let shapeShare: Float = 0.45
    /// The rates a modulation not locked to the beat is looked for at, and how much taller
    /// than the spectrum's median its peak must be.
    static let freeRates = 1.5...12.0
    static let freeRateStep = 0.05
    static let peakOverMedian: Float = 15
    /// The level of a group under which it is too quiet to read, on the bands' scale.
    static let quietLevel: Float = 0.2
    /// A pulse less sure than this isn't kept.
    static let leastConfidence: Float = 0.1
    /// Below this the windows' level is decimated to a sample every this many hops.
    static let decimation = 4

    static let dbScale = -LiveAnalyzer.floorDB

    /// The pulses of a track from its hops, on `grid` where it has one.
    static func pulses(_ input: DeepMapInput, grid: BeatGrid?, durationSeconds: Double)
        -> [DeepMap.Pulse]
    {
        let windowHops = Int(windowSeconds / input.hopSeconds)
        guard windowHops > 0 else { return [] }
        var found: [DeepMap.Pulse] = []
        var first = 0
        while first + windowHops <= input.hopCount {
            let hops = first..<(first + windowHops)
            var pulsesHere: [DeepMap.Pulse] = []
            for group in 0..<4 {
                if let pulse = read(group: group, hops: hops, input, grid: grid) {
                    pulsesHere.append(pulse)
                }
            }
            // Groups pulsing the same way at the same rate are one pulse.
            for pulse in pulsesHere {
                if let same = found.indices.last(where: {
                    found[$0].startSeconds == pulse.startSeconds && found[$0].kind == pulse.kind
                        && abs(found[$0].rateHz / pulse.rateHz - 1) < 0.05
                }) {
                    found[same].groups |= pulse.groups
                    found[same].depthDB = max(found[same].depthDB, pulse.depthDB)
                    found[same].confidence = max(found[same].confidence, pulse.confidence)
                } else {
                    found.append(pulse)
                }
            }
            first += windowHops
        }
        return joined(found, durationSeconds: durationSeconds)
    }

    /// Neighboring windows' pulses of one kind and rate as one.
    private static func joined(_ pulses: [DeepMap.Pulse], durationSeconds: Double)
        -> [DeepMap.Pulse]
    {
        var spans: [DeepMap.Pulse] = []
        var counts: [Int] = []
        for pulse in pulses.sorted(by: { $0.startSeconds < $1.startSeconds }) {
            if let index = spans.indices.last(where: {
                spans[$0].kind == pulse.kind && abs(spans[$0].rateHz / pulse.rateHz - 1) < 0.05
                    && abs(spans[$0].endSeconds - pulse.startSeconds) < 0.5
            }) {
                counts[index] += 1
                let n = Float(counts[index])
                spans[index].endSeconds = pulse.endSeconds
                spans[index].groups |= pulse.groups
                spans[index].depthDB += (pulse.depthDB - spans[index].depthDB) / n
                spans[index].confidence += (pulse.confidence - spans[index].confidence) / n
            } else {
                spans.append(pulse)
                counts.append(1)
            }
        }
        // A tremolo or a beating held for one window only is a passing note's, not an effect's.
        let held = zip(spans, counts).filter { span, count in
            span.periodBeats != nil || count >= leastFreeWindows
        }.map(\.0)
        return held.map {
            var span = $0
            span.endSeconds = min(span.endSeconds, durationSeconds)
            return span
        }.filter { $0.endSeconds > $0.startSeconds }
    }

    /// The pulse of band group `group` over `hops`, if it has one.
    private static func read(
        group: Int, hops: Range<Int>, _ input: DeepMapInput, grid: BeatGrid?
    ) -> DeepMap.Pulse? {
        let level = hops.map { input.groupLevel(group, hop: $0) }
        guard DeepMath.mean(level) >= quietLevel else { return nil }
        // Less the level's slow course, so a swell isn't a pulse.
        let trend = centeredMean(level, radius: Int(1 / input.hopSeconds))
        let wave = zip(level, trend).map { $0 - $1 }
        let variance = wave.reduce(0) { $0 + $1 * $1 } / Float(wave.count)
        guard variance > 1e-7 else { return nil }
        let start = input.seconds(ofHop: hops.lowerBound)
        let end = input.seconds(ofHop: hops.upperBound)
        if let grid, start >= grid.firstSeconds,
            end <= grid.seconds(ofBeat: grid.count - 1),
            let locked = lockedPulse(
                group: group, wave: wave, variance: variance, hops: hops, input, grid: grid)
        {
            return locked
        }
        return freePulse(group: group, wave: wave, hops: hops, input, grid: grid)
    }

    private static func lockedPulse(
        group: Int, wave: [Float], variance: Float, hops: Range<Int>, _ input: DeepMapInput,
        grid: BeatGrid
    ) -> DeepMap.Pulse? {
        var sums = [Float](repeating: 0, count: foldBins)
        var counts = [Float](repeating: 0, count: foldBins)
        for (offset, hop) in hops.enumerated() {
            var phase = ((input.seconds(ofHop: hop) - grid.firstSeconds) / grid.beatSeconds / 2)
                .truncatingRemainder(dividingBy: 1)
            if phase < 0 { phase += 1 }
            let bin = min(foldBins - 1, Int(phase * Double(foldBins)))
            sums[bin] += wave[offset]
            counts[bin] += 1
        }
        guard !counts.contains(0) else { return nil }
        let fold = zip(sums, counts).map { $0 / $1 }
        let foldMean = DeepMath.mean(fold)
        let centered = fold.map { $0 - foldMean }
        let foldVariance = centered.reduce(0) { $0 + $1 * $1 } / Float(foldBins)
        let share = foldVariance / variance
        let depth = ((fold.max() ?? 0) - (fold.min() ?? 0)) * dbScale
        guard share >= lockedShare, depth >= leastDepthDB, foldVariance > 0 else { return nil }
        // Each harmonic's share of the fold's variance: harmonic h has a period of 2/h beats.
        let harmonics = [1, 2, 3, 4, 6, 8]
        let shares = harmonics.map { h -> Float in
            var re: Float = 0
            var im: Float = 0
            for (bin, value) in centered.enumerated() {
                let angle = 2 * Float.pi * Float(h * bin) / Float(foldBins)
                re += value * cos(angle)
                im += value * sin(angle)
            }
            let amplitude = 2 * (re * re + im * im).squareRoot() / Float(foldBins)
            return amplitude * amplitude / 2 / foldVariance
        }
        let strongest = shares.indices.max { shares[$0] < shares[$1] }!
        let h = harmonics[strongest]
        let periodBeats = 2 / Double(h)
        let rateHz = 1 / (periodBeats * grid.beatSeconds)
        let sure = DeepMath.clamp((depth - leastDepthDB) / (sureDepthDB - leastDepthDB))
        let locked = DeepMath.clamp((share - lockedShare) / (1 - lockedShare) * 2)
        // The fold over one beat: a sidechain is low just after the beat and recovers.
        let half = foldBins / 2
        let beatFold = (0..<half).map { (fold[$0] + fold[$0 + half]) / 2 }
        let early = DeepMath.mean(beatFold[Int(0.05 * Double(half))..<Int(0.3 * Double(half))])
        let late = DeepMath.mean(beatFold[Int(0.55 * Double(half))..<Int(0.9 * Double(half))])
        let recovery = (late - early) * dbScale
        let duty = dutyCycle(fold, harmonic: h)
        let kind: DeepMap.Pulse.Kind
        var confidence = locked * sure
        if h == 2, group <= 2, recovery >= 0.5 * depth {
            kind = .sidechain
        } else if h == 4 || h == 8, group >= 1, gateDuty.contains(duty),
            shares[strongest] >= shapeShare
        {
            kind = .gate
            confidence *= DeepMath.clamp(shares[strongest] / 0.8)
        } else if group == 0, h != 2, gateDuty.contains(duty), shares[strongest] >= shapeShare {
            kind = .wobble
            confidence *= DeepMath.clamp(shares[strongest] / 0.8)
        } else {
            return nil
        }
        let start = input.seconds(ofHop: hops.lowerBound)
        return DeepMap.Pulse(
            startSeconds: max(0, start), endSeconds: input.seconds(ofHop: hops.upperBound),
            kind: kind, groups: 1 << group, depthDB: depth, periodBeats: periodBeats,
            rateHz: rateHz, confidence: confidence)
    }

    /// The share of one cycle of harmonic `h` that the fold, folded again onto that cycle,
    /// spends above the middle of its range.
    private static func dutyCycle(_ fold: [Float], harmonic h: Int) -> Float {
        let cycle = foldBins / h
        guard cycle >= 4 else { return 0 }
        let one = (0..<cycle).map { bin in
            stride(from: bin, to: foldBins, by: cycle).reduce(Float(0)) { $0 + fold[$1] }
                / Float(h)
        }
        let middle = ((one.max() ?? 0) + (one.min() ?? 0)) / 2
        return Float(one.filter { $0 > middle }.count) / Float(cycle)
    }

    /// A steady modulation not locked to the beat: one tall peak in the level's modulation
    /// spectrum, read by Goertzel's method on the level decimated.
    private static func freePulse(
        group: Int, wave: [Float], hops: Range<Int>, _ input: DeepMapInput, grid: BeatGrid?
    ) -> DeepMap.Pulse? {
        let decimated = stride(from: 0, to: wave.count - decimation + 1, by: decimation).map {
            DeepMath.mean(wave[$0..<($0 + decimation)])
        }
        // Less its mean and under a Hann window, so neither the level nor the beat's peaks
        // spill into the rates beside them.
        let level = DeepMath.mean(decimated[...])
        let count = decimated.count
        let samples = decimated.enumerated().map { index, value in
            (value - level)
                * Float(0.5 - 0.5 * cos(2 * Double.pi * Double(index) / Double(max(count - 1, 1))))
        }
        let sampleSeconds = input.hopSeconds * Double(decimation)
        let rates = Array(
            stride(from: freeRates.lowerBound, through: freeRates.upperBound, by: freeRateStep))
        let powers = rates.map { goertzel(samples, hz: $0, sampleSeconds: sampleSeconds) }
        // A rate at a whole number of the beat's parts is the beat's, which the fold reads:
        // the tallest peak is looked for among the others, and must be taller than the rates
        // beside it, so the shoulder of a beat's peak isn't one.
        let free = rates.indices.filter { index in
            guard let grid else { return true }
            let beatHz = 1 / grid.beatSeconds
            return [0.25, 0.5, 1, 1.5, 2, 3, 4].allSatisfy {
                abs(rates[index] / (beatHz * $0) - 1) >= 0.04
            }
        }
        guard let peak = free.max(by: { powers[$0] < powers[$1] }),
            peak > 0, peak < rates.count - 1,
            powers[peak] >= powers[peak - 1], powers[peak] >= powers[peak + 1]
        else { return nil }
        let median = DeepMath.percentile(powers, 0.5)
        let ratio = powers[peak] / max(median, 1e-12)
        // The Hann window halves a steady wave's amplitude.
        let amplitude = 4 * powers[peak].squareRoot() / Float(samples.count)
        let depth = 2 * amplitude * dbScale
        guard ratio >= peakOverMedian, depth >= leastDepthDB else { return nil }
        let rate = rates[peak]
        let kind: DeepMap.Pulse.Kind = group == 0 ? .beating : .tremolo
        let confidence =
            DeepMath.clamp((ratio - peakOverMedian) / (3 * peakOverMedian))
            * DeepMath.clamp((depth - leastDepthDB) / (sureDepthDB - leastDepthDB))
        return DeepMap.Pulse(
            startSeconds: max(0, input.seconds(ofHop: hops.lowerBound)),
            endSeconds: input.seconds(ofHop: hops.upperBound), kind: kind, groups: 1 << group,
            depthDB: depth, periodBeats: nil, rateHz: rate, confidence: confidence)
    }

    /// The power of `samples` at `hz`.
    private static func goertzel(_ samples: [Float], hz: Double, sampleSeconds: Double) -> Float {
        let coefficient = Float(2 * cos(2 * Double.pi * hz * sampleSeconds))
        var s1: Float = 0
        var s2: Float = 0
        for sample in samples {
            let s0 = sample + coefficient * s1 - s2
            s2 = s1
            s1 = s0
        }
        return max(0, s1 * s1 + s2 * s2 - coefficient * s1 * s2)
    }
}
