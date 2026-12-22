import Foundation

/// One hop's acid sweep (ADR 0261).
package struct SweepReading: Sendable, Equatable {
    /// The resonance's frequency, and the bass's pitch, in Hz; 0 with none. The bass's needs no
    /// resonance, only its own first harmonic among the loudest: a lead alone, over the bass's
    /// range, reads as the bass an octave or more under it, which isn't there.
    package var resonanceHz: Float
    package var bassHz: Float
    /// How far the resonance stands over the harmonics' trend, in dB, eased.
    package var prominenceDB: Float
    /// How far the resonance has moved in the last two seconds, in octaves, followed in Hz
    /// across the bass's note changes.
    package var extentOctaves: Float
    /// The time the resonance takes to go up and back, in seconds; 0 unknown.
    package var cycleSeconds: Float
    /// 0 to `trust`: a resonance that stands out and moves smoothly, whatever the notes
    /// under it.
    package var confidence: Float

    /// The most the confidence reaches, under `TrackerRun.leading`, so the sweep cannot
    /// lead: on the corpus the tracker finds steady chords as often as acid sweeps (ADR
    /// 0261), so it is a hint.
    package static let trust: Float = 0.4

    package static let none = SweepReading(
        resonanceHz: 0, bassHz: 0, prominenceDB: 0, extentOctaves: 0, cycleSeconds: 0,
        confidence: 0)

    /// The cycle counted in beats of `beatSeconds`; 0 unknown.
    package func cycleBeats(beatSeconds: Double) -> Float {
        beatSeconds > 0 ? cycleSeconds / Float(beatSeconds) : 0
    }
}

/// The acid sweep, from the bass (ADR 0261): the bass's pitch from harmonic-summation
/// salience with no loudness weighting, the levels at its harmonics, and the resonance as
/// where those levels stand furthest over their straight-line trend in log frequency, in Hz:
/// a filter's resonance stays where it is as the notes change under it, so an acid line's
/// sixteenths count, and moves only as the filter does. A sine has no harmonics, a plain
/// sawtooth none over its trend, and a fixed filter under a gliding pitch a resonance that
/// stays where it is. No published tracker was found to follow. Values in, values out;
/// its buffers are made once.
struct SweepTracker {
    /// The bass's salience from 30 Hz up four octaves, its pitch from 30 to 250 Hz.
    static let lowestHz = 30.0
    static let binCount = 4 * HarmonicSalience.binsPerOctave
    static let bassHz = 30.0...250.0
    static let harmonics = 8
    static let highestPeakHz = 5000.0
    /// The harmonics read: up to this many, and at least `fewestHarmonics` within
    /// `harmonicRangeDB` of the loudest, or there is nothing to sweep.
    static let mostHarmonics = 48
    static let fewestHarmonics = 6
    static let harmonicRangeDB: Float = 60
    /// The first or second harmonic is within this of the loudest.
    static let fundamentalRangeDB: Float = 30
    /// How far under the level at a pitch those of an octave below it stand at most, for that
    /// one to be the bass's.
    static let octaveRangeDB: Float = 15
    /// A resonance this far over the trend counts, and the confidence rises over
    /// `prominence` and the extent over `extent`.
    static let leastProminenceDB: Float = 3
    static let prominence: ClosedRange<Float> = 3...8
    static let extent: ClosedRange<Float> = 0.3...0.8
    static let prominenceSeconds: Float = 0.3
    /// A sweep is read on most of the last two seconds' hops, and moves smoothly: its extent
    /// over the path it took, which a sweep up and back holds near a half and a resonance
    /// jumping between harmonics far under.
    static let coverage: ClosedRange<Float> = 0.4...0.7
    static let straightness: ClosedRange<Float> = 0.15...0.35
    /// The extent is over the last `extentSeconds`, the cycle over the last `cycleSeconds`.
    static let extentSeconds = 2.0
    static let cycleSeconds = 8.0
    /// The extent is the travel of the medians of this many equal windows of the
    /// `extentSeconds`, so a hop or a few that read another harmonic, under half a window,
    /// move no median and no extent; a window with fewer counted hops than `fewestInWindow`
    /// has none.
    static let extentWindows = 8
    static let fewestInWindow = 3
    /// The resonance crosses its mean by this much, in octaves, to count a crossing.
    static let crossingOctaves: Float = 0.15
    /// The resonances of the last few counted hops, whose median is the one followed.
    static let medianOf = 5

    private var salience: HarmonicSalience
    private let hopSeconds: Double
    private var harmonicLevels = [Float](repeating: 0, count: mostHarmonics + 2)
    private var residual = [Float](repeating: 0, count: mostHarmonics + 2)
    private var prominence: Float = 0
    private let prominenceKeep: Float
    private var recent = [Float](repeating: 0, count: medianOf)
    private var recentCount = 0
    private var sorted = [Float](repeating: 0, count: medianOf)
    /// The followed resonance, in octaves over 1 Hz, of each hop of the last
    /// `cycleSeconds`, nan for a hop that didn't count.
    private var history: [Float]
    private var newest = 0
    private var windowValues: [Float]
    private var reading = SweepReading.none
    private var coverage: Float = 0
    private var straightness: Float = 0

    init(
        rateHz: Double, points: Int = StruckNotes.points, hopSamples: Int = StruckNotes.hopSamples
    ) {
        salience = HarmonicSalience(
            rateHz: rateHz, points: points, lowestHz: Self.lowestHz, binCount: Self.binCount,
            harmonics: Self.harmonics, highestPeakHz: Self.highestPeakHz, loudnessWeighted: false,
            needsProminence: false)
        hopSeconds = Double(hopSamples) / rateHz
        prominenceKeep = Float(exp(-hopSeconds / Double(Self.prominenceSeconds)))
        history = [Float](
            repeating: .nan, count: max(1, Int((Self.cycleSeconds / hopSeconds).rounded())))
        windowValues = [Float](
            repeating: 0, count: Int(Self.extentSeconds / hopSeconds) / Self.extentWindows + 1)
    }

    /// Hears one hop's `spectrum`, a power spectrum of `points` as `PowerSpectrum` gives it.
    mutating func advance(
        spectrum: UnsafeBufferPointer<Float>, fullScalePower: Float
    ) -> SweepReading {
        salience.compute(power: spectrum, fullScalePower: fullScalePower)
        newest = (newest + 1) % history.count
        history[newest] = .nan
        reading.bassHz = 0
        let found = resonance()
        prominence =
            prominence * prominenceKeep + (found?.prominenceDB ?? 0) * (1 - prominenceKeep)
        if let found {
            history[newest] = followed(log2(found.resonanceHz))
        } else {
            recentCount = 0
        }
        reading.resonanceHz = found?.resonanceHz ?? 0
        reading.prominenceDB = prominence
        measureMotion()
        reading.confidence =
            SweepReading.trust
            * smoothstep(Self.prominence.lowerBound, Self.prominence.upperBound, prominence)
            * smoothstep(Self.extent.lowerBound, Self.extent.upperBound, reading.extentOctaves)
            * smoothstep(Self.coverage.lowerBound, Self.coverage.upperBound, coverage)
            * smoothstep(Self.straightness.lowerBound, Self.straightness.upperBound, straightness)
        return reading
    }

    /// The median of the last `medianOf` counted resonances with `octaves` added.
    private mutating func followed(_ octaves: Float) -> Float {
        for index in stride(from: Self.medianOf - 1, to: 0, by: -1) {
            recent[index] = recent[index - 1]
        }
        recent[0] = octaves
        recentCount = min(recentCount + 1, Self.medianOf)
        for index in 0..<recentCount {
            var place = index
            while place > 0 && sorted[place - 1] > recent[index] {
                sorted[place] = sorted[place - 1]
                place -= 1
            }
            sorted[place] = recent[index]
        }
        return sorted[recentCount / 2]
    }

    /// The resonance over the bass's harmonics this hop, nil with too few harmonics or a
    /// resonance that doesn't stand out; the bass's pitch goes to `reading`.
    private mutating func resonance() -> (resonanceHz: Float, prominenceDB: Float)? {
        let values = salience.values
        let low = Int(salience.bin(ofHz: Self.bassHz.lowerBound).rounded(.up))
        let high = Int(salience.bin(ofHz: Self.bassHz.upperBound))
        var best = low
        for bin in low...high where values[bin] > values[best] { best = bin }
        guard values[best] > 0, best > 0, best < Self.binCount - 1 else { return nil }
        let (a, b, c) = (values[best - 1], values[best], values[best + 1])
        let offset = parabolicOffset(a, b, c)
        let bass = salience.hz(ofBin: Double(best) + Double(offset))
        let count = min(Self.mostHarmonics, Int(Self.highestPeakHz / bass))
        guard count >= Self.fewestHarmonics else { return nil }
        var loudest: Float = -200
        for index in 0..<count {
            harmonicLevels[index] = salience.level(atHz: bass * Double(index + 1))
            loudest = max(loudest, harmonicLevels[index])
        }
        // A straight line through the present harmonics' levels over log2 of their number.
        let least = loudest - Self.harmonicRangeDB
        var (n, sx, sy, sxx, sxy): (Float, Float, Float, Float, Float) = (0, 0, 0, 0, 0)
        for index in 0..<count where harmonicLevels[index] >= least {
            let x = log2(Float(index + 1))
            n += 1
            sx += x
            sy += harmonicLevels[index]
            sxx += x * x
            sxy += x * harmonicLevels[index]
        }
        // The bass's own first or second harmonic is there, or the pitch is a lower one's
        // harmonics' common divisor, as an arpeggio's notes share one.
        guard n >= Float(Self.fewestHarmonics), n * sxx - sx * sx > 0,
            max(harmonicLevels[0], harmonicLevels[1]) >= loudest - Self.fundamentalRangeDB
        else { return nil }
        if harmonicLevels[0] >= loudest - Self.fundamentalRangeDB {
            reading.bassHz = Float(isAnOctaveUp(bass) ? bass / 2 : bass)
        }
        let slope = (n * sxy - sx * sy) / (n * sxx - sx * sx)
        let start = (sy - slope * sx) / n
        var peak = -1
        for index in 0..<count {
            residual[index] =
                harmonicLevels[index] >= least
                ? harmonicLevels[index] - (start + slope * log2(Float(index + 1))) : -100
            if index >= 1, peak < 0 || residual[index] > residual[peak] { peak = index }
        }
        guard peak >= 1, residual[peak] >= Self.leastProminenceDB else { return nil }
        var place = Float(peak)
        if peak + 1 < count {
            let (a, b, c) = (residual[peak - 1], residual[peak], residual[peak + 1])
            place += parabolicOffset(a, b, c)
        }
        return (Float(bass) * (place + 1), residual[peak])
    }

    /// Whether `bass` is the second harmonic of the pitch sounding: the salience sums no peak
    /// under about 65 Hz, so a bass lower than that can read an octave up. Its own first and
    /// third harmonics then stand near the level at `bass`, where a kick has the first alone.
    private func isAnOctaveUp(_ bass: Double) -> Bool {
        bass / 2 >= Self.bassHz.lowerBound
            && min(salience.level(atHz: bass / 2), salience.level(atHz: 1.5 * bass))
                >= harmonicLevels[0] - Self.octaveRangeDB
    }

    /// From the lowest to the highest of the medians of the counted hops in each of the
    /// `extentWindows` windows of the last `extentHops`, in octaves; 0 with fewer than two
    /// windows read.
    private mutating func travelOfWindowMedians(extentHops: Int) -> Float {
        let size = extentHops / Self.extentWindows
        var (low, high): (Float, Float) = (.infinity, -.infinity)
        for window in 0..<Self.extentWindows {
            var count = 0
            for back in (window * size)..<((window + 1) * size) {
                let value = history[(newest - back + history.count) % history.count]
                guard !value.isNaN else { continue }
                var place = count
                while place > 0 && windowValues[place - 1] > value {
                    windowValues[place] = windowValues[place - 1]
                    place -= 1
                }
                windowValues[place] = value
                count += 1
            }
            guard count >= Self.fewestInWindow else { continue }
            let median = windowValues[count / 2]
            low = min(low, median)
            high = max(high, median)
        }
        return high > low ? high - low : 0
    }

    /// The extent over the last `extentSeconds` and the cycle over the whole history.
    private mutating func measureMotion() {
        let extentHops = Int(Self.extentSeconds / hopSeconds)
        var (sum, counted): (Float, Int) = (0, 0)
        var (path, covered): (Float, Int) = (0, 0)
        var previous: Float?
        for back in 0..<history.count {
            let value = history[(newest - back + history.count) % history.count]
            guard !value.isNaN else { continue }
            if back < extentHops {
                if let previous { path += abs(value - previous) }
                previous = value
                covered += 1
            }
            sum += value
            counted += 1
        }
        reading.extentOctaves = travelOfWindowMedians(extentHops: extentHops)
        coverage = Float(covered) / Float(extentHops)
        straightness = path > 0 ? reading.extentOctaves / path : 0
        reading.cycleSeconds = 0
        guard counted > 0 else { return }
        let mean = sum / Float(counted)
        var crossings = 0
        var side = 0
        var first: Int?
        var last = 0
        for back in stride(from: history.count - 1, through: 0, by: -1) {
            let value = history[(newest - back + history.count) % history.count]
            guard !value.isNaN else { continue }
            let now =
                value > mean + Self.crossingOctaves
                ? 1 : value < mean - Self.crossingOctaves ? -1 : 0
            guard now != 0, now != side else { continue }
            if side != 0 {
                crossings += 1
                if first == nil { first = back }
                last = back
            }
            side = now
        }
        // Two crossings a cycle, timed from the first to the last.
        guard crossings >= 3, let first else { return }
        let seconds = 2 * Double(first - last) * hopSeconds / Double(crossings - 1)
        reading.cycleSeconds = Float(seconds)
    }
}
