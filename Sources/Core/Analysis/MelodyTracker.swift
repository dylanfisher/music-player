import Foundation

/// One hop's melody (ADR 0261).
package struct MelodyReading: Sendable, Equatable {
    /// The melody's pitch as a fractional MIDI key, 0 with none.
    package var key: Float
    /// 0 to 1: the contour's share of the hop's salience, times its motion, times its
    /// continuity. Published melody trackers get 65 to 75% of frames right on mostly sung
    /// melodies and fewer on instruments, so a reader leads with it only when confident.
    package var confidence: Float
    /// The contour's share of all the hop's salience, which says how far it stands over the
    /// rest; 0 with none, and where only a key was written.
    var share: Float = 0

    package init(key: Float, confidence: Float) {
        (self.key, self.confidence) = (key, confidence)
    }

    package static let none = MelodyReading(key: 0, confidence: 0)

    /// The pitch class, 0 for C to 11 for B; nil with no pitch.
    package var pitchClass: Int? {
        key > 0 ? Int(key.rounded()) % 12 : nil
    }
}

/// The melody, from the struck notes' 4096-point spectrum (ADR 0261): salience by harmonic
/// summation from 55 Hz to 1.76 kHz after an equal-loudness weighting, which keeps the bass
/// under the tune; each bin's slow mean taken off, so what holds still sinks; the salience's
/// peaks joined from hop to hop into contours; and the melody the strongest contour that
/// moves. A contour held within a few tens of cents for more than a few beats earns no more,
/// so a drone loses to a quieter line that moves. Values in, values out: one hop's spectrum
/// in, the reading out. Its buffers are made once, so a hop allocates nothing.
struct MelodyTracker {
    /// 55 Hz (A1) to 1.76 kHz, five octaves, in 10-cent bins, from 8 harmonics.
    static let lowestHz = 55.0
    static let binCount = 5 * HarmonicSalience.binsPerOctave
    static let harmonics = 8
    static let highestPeakHz = 5000.0
    /// The MIDI key of `lowestHz`.
    static let lowestKey = Float(69 + 12 * log2(lowestHz / 440))
    /// Each bin's mean follows over this long: the time so far until it reaches the top, so
    /// a drone from the first second sinks as fast as one that comes in later.
    static let meanSeconds = 2.0...20.0
    /// The salience's peaks a hop that may carry a contour: at least this share of the
    /// strongest, and this many at most.
    static let peakShare: Float = 0.2
    static let mostPeaks = 4
    /// A contour joins a peak within 80 cents of it, and ends after a gap this long.
    static let joinBins: Float = 8
    static let gapSeconds: Float = 0.1
    /// A contour within 60 cents of where it settled is still. Still past `stillSeconds`
    /// (four beats at 120 BPM: the tracker has no beat) it fades out over `fadeSeconds`.
    static let stillBins: Float = 6
    static let stillSeconds: Float = 2
    static let fadeSeconds: Float = 2
    /// The contour's share of the hop's salience over which the confidence rises.
    static let share: ClosedRange<Float> = 0.06...0.18
    /// The share of the contour's salience over its bin's mean from which the confidence
    /// rises, and where it is whole.
    static let fresh: ClosedRange<Float> = 0.2...0.5
    /// How fast the continuity follows whether a melody is heard: a contour at least
    /// `shortestSeconds` old, which noise's flickering peaks rarely make.
    static let continuitySeconds: Float = 0.3
    static let shortestSeconds: Float = 0.07
    /// Another contour takes the lead only this much stronger.
    static let leadMargin: Float = 1.2
    static let slots = 6

    struct Contour {
        var bin: Float = 0
        var salience: Float = 0
        var anchor: Float = 0
        var still: Float = 0
        var age: Float = 0
        var gap: Float = 0
        var isAlive = false
        /// Which hop's peak it took, -1 for none.
        var peak = -1

        var motion: Float {
            1 - min(max((still - MelodyTracker.stillSeconds) / MelodyTracker.fadeSeconds, 0), 1)
        }
    }

    private var salience: HarmonicSalience
    private var mean: [Float]
    private var residual: [Float]
    private var contours = [Contour](repeating: Contour(), count: slots)
    private var peakBins = [Float](repeating: 0, count: mostPeaks)
    private var peakValues = [Float](repeating: 0, count: mostPeaks)
    private var peakTaken = [Bool](repeating: false, count: mostPeaks)
    private var lead: Int?
    private var continuity: Float = 0
    private var elapsed = 0.0
    private let hopSeconds: Float
    private let continuityKeep: Float

    init(
        rateHz: Double, points: Int = StruckNotes.points, hopSamples: Int = StruckNotes.hopSamples
    ) {
        salience = HarmonicSalience(
            rateHz: rateHz, points: points, lowestHz: Self.lowestHz, binCount: Self.binCount,
            harmonics: Self.harmonics, highestPeakHz: Self.highestPeakHz, loudnessWeighted: true,
            skipsBassPartials: true)
        mean = [Float](repeating: 0, count: Self.binCount)
        residual = [Float](repeating: 0, count: Self.binCount)
        hopSeconds = Float(Double(hopSamples) / rateHz)
        continuityKeep = exp(-hopSeconds / Self.continuitySeconds)
    }

    /// Hears one hop's `spectrum`, a power spectrum of `points` as `PowerSpectrum` gives it.
    mutating func advance(
        spectrum: UnsafeBufferPointer<Float>, fullScalePower: Float
    ) -> MelodyReading {
        salience.compute(power: spectrum, fullScalePower: fullScalePower)
        elapsed += Double(hopSeconds)
        let follow =
            hopSeconds
            / Float(min(max(elapsed, Self.meanSeconds.lowerBound), Self.meanSeconds.upperBound))
        var total: Float = 0
        var strongest: Float = 0
        let values = salience.values
        for bin in 0..<Self.binCount {
            let value = values[bin]
            residual[bin] = max(value - mean[bin], 0)
            mean[bin] += (value - mean[bin]) * follow
            strongest = max(strongest, residual[bin])
        }
        // The hop's salience: its peaks', so a broad hump counts once.
        for bin in 1..<(Self.binCount - 1)
        where residual[bin] > residual[bin - 1] && residual[bin] >= residual[bin + 1] {
            total += residual[bin]
        }
        findPeaks(strongest)
        joinContours()
        let heard = chooseLead()
        let held = heard && contours[lead!].age >= Self.shortestSeconds
        continuity = continuity * continuityKeep + (held ? 1 - continuityKeep : 0)
        guard let lead, heard, total > 0 else { return .none }
        let contour = contours[lead]
        let raw = peakValues[contour.peak] / total
        let share = smoothstep(Self.share.lowerBound, Self.share.upperBound, raw)
        // How much of the salience there is new: a held chord's beating lifts its residual a
        // little over its mean, which a note just struck stands far over.
        let bin = min(max(Int(contour.bin.rounded()), 0), Self.binCount - 1)
        let fresh = smoothstep(
            Self.fresh.lowerBound, Self.fresh.upperBound,
            values[bin] > 0 ? residual[bin] / values[bin] : 0)
        var reading = MelodyReading(
            key: Self.lowestKey + contour.bin / 10,
            confidence: share * fresh * contour.motion * continuity)
        reading.share = raw
        return reading
    }

    /// The strongest few local maxima of the residual salience, placed by a parabola.
    private mutating func findPeaks(_ strongest: Float) {
        for index in 0..<Self.mostPeaks {
            peakValues[index] = 0
            peakTaken[index] = false
        }
        guard strongest > 0 else { return }
        let least = strongest * Self.peakShare
        for bin in 1..<(Self.binCount - 1) {
            let value = residual[bin]
            guard value >= least, value > residual[bin - 1], value >= residual[bin + 1],
                value > peakValues[Self.mostPeaks - 1]
            else { continue }
            let (a, c) = (residual[bin - 1], residual[bin + 1])
            let offset = parabolicOffset(a, value, c)
            var place = Self.mostPeaks - 1
            while place > 0 && peakValues[place - 1] < value {
                peakValues[place] = peakValues[place - 1]
                peakBins[place] = peakBins[place - 1]
                place -= 1
            }
            peakValues[place] = value
            peakBins[place] = Float(bin) + offset
        }
    }

    /// Each living contour, strongest first, takes the nearest free peak within `joinBins`;
    /// a peak left over starts a contour in a free slot, or in place of a weaker one.
    private mutating func joinContours() {
        for index in contours.indices { contours[index].peak = -1 }
        for _ in 0..<Self.slots {
            var best: Int?
            for index in contours.indices where contours[index].isAlive && contours[index].peak < 0
            {
                if best == nil || contours[index].salience > contours[best!].salience {
                    best = index
                }
            }
            guard let index = best else { break }
            var nearest: Int?
            for peak in 0..<Self.mostPeaks where peakValues[peak] > 0 && !peakTaken[peak] {
                let distance = abs(peakBins[peak] - contours[index].bin)
                if distance <= Self.joinBins,
                    nearest == nil || distance < abs(peakBins[nearest!] - contours[index].bin)
                {
                    nearest = peak
                }
            }
            if let nearest {
                peakTaken[nearest] = true
                contours[index].peak = nearest
            } else {
                // Marks it as looked at this hop.
                contours[index].peak = Self.mostPeaks
            }
        }
        for index in contours.indices where contours[index].isAlive {
            var contour = contours[index]
            if contour.peak < Self.mostPeaks {
                contour.bin = peakBins[contour.peak]
                contour.salience += (peakValues[contour.peak] - contour.salience) * 0.3
                contour.gap = 0
                contour.age += hopSeconds
                if abs(contour.bin - contour.anchor) <= Self.stillBins {
                    contour.still += hopSeconds
                } else {
                    contour.anchor = contour.bin
                    contour.still = 0
                }
            } else {
                contour.peak = -1
                contour.gap += hopSeconds
                contour.salience *= 0.8
                if contour.gap > Self.gapSeconds {
                    contour.isAlive = false
                    if lead == index { lead = nil }
                }
            }
            contours[index] = contour
        }
        for peak in 0..<Self.mostPeaks where peakValues[peak] > 0 && !peakTaken[peak] {
            var slot = contours.firstIndex { !$0.isAlive }
            if slot == nil {
                let weakest = contours.indices.min {
                    contours[$0].salience < contours[$1].salience
                }!
                if contours[weakest].salience < peakValues[peak] { slot = weakest }
            }
            guard let slot else { continue }
            if lead == slot { lead = nil }
            contours[slot] = Contour(
                bin: peakBins[peak], salience: peakValues[peak], anchor: peakBins[peak], still: 0,
                age: 0, gap: 0, isAlive: true, peak: peak)
        }
    }

    /// The contour heard this hop whose salience, times its motion, is the strongest, the
    /// current lead kept unless another beats it by `leadMargin`; whether there is one.
    private mutating func chooseLead() -> Bool {
        var best: Int?
        var bestScore: Float = 0
        for index in contours.indices where contours[index].isAlive && contours[index].peak >= 0 {
            let score = contours[index].salience * contours[index].motion
            if score > bestScore {
                best = index
                bestScore = score
            }
        }
        guard let best else {
            lead = nil
            return false
        }
        if let lead, contours[lead].isAlive, contours[lead].peak >= 0,
            contours[lead].salience * contours[lead].motion * Self.leadMargin >= bestScore
        {
            return true
        }
        lead = best
        return true
    }
}
