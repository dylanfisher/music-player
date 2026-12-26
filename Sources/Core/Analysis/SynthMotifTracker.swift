import Accelerate
import Foundation

/// Live acid filter-sweep and persistent repeating synth motif features for one frame (ADR 0261).
public struct SynthFeatures: Sendable, Equatable {
    /// Log-scaled frequency (0 to 1 over 200 Hz–4.5 kHz) of the sharpest resonant filter peak.
    package var acidFrequency: Float
    /// Peak-to-local-floor sharpness (0 to 1) of the resonant filter peak.
    public var acidResonance: Float
    /// Signed rate of resonant frequency change (-1 to +1; positive = sweeping up).
    package var acidSweepVelocity: Float
    /// How far the resonance has travelled lately, in octaves a second (`ResonanceTravel`).
    package var acidTravel: Float
    /// Confidence (0 to 1) that a persistent narrowband synth motif is present.
    public var motifConfidence: Float
    /// Log-scaled frequency (0 to 1 over 150 Hz–5 kHz) of the persistent synth motif.
    public var motifFrequency: Float
    /// Tonal prominence / sharpness (0 to 1) of the persistent synth motif.
    var motifResonance: Float
    /// Pulse (0 to 1) firing when the persistent synth shifts cleanly to a new note/frequency.
    package var motifChanged: Float

    public static let zero = SynthFeatures(
        acidFrequency: 0, acidResonance: 0, acidSweepVelocity: 0, acidTravel: 0,
        motifConfidence: 0, motifFrequency: 0, motifResonance: 0, motifChanged: 0)
}

/// The acid line as Acid Rise answers it live and the map stores its course (ADR 0465, ADR
/// 0496), one reading for both, so the course and the live value are on the same scale.
extension SynthFeatures {
    /// The resonance over which there is a line to hear, from none to whole.
    static let acidHeard: ClosedRange<Float> = 0.15...0.4
    /// The resonance's travel, in octaves a second, over which it is an acid line's, from none to
    /// whole (ADR 0631).
    static let acidTravelled: ClosedRange<Float> = 0.1...0.4
    /// How far a whole sweep up or down moves the opening past where the resonance is.
    static let acidSweepShare: Float = 0.5

    /// How far the line is an acid line, 0 to 1: how far its resonance stands out, by how far it
    /// travels. A held tone stands out and stays where it is.
    package var acidHeardShare: Float {
        SongCharacter.smooth(acidResonance, Self.acidHeard)
            * SongCharacter.smooth(acidTravel, Self.acidTravelled)
    }

    /// Where the filter is, 0 closed to 1 open, pushed on by its sweep.
    package var acidOpening: Float {
        min(max(acidFrequency + Self.acidSweepShare * acidSweepVelocity, 0), 1)
    }

    /// The line's openness: where the filter is, as far as the resonance is heard, 0 to 1.
    package var acidLine: Float { acidHeardShare * acidOpening }
}

/// Tracks resonant acid filter sweeps (200 Hz–4.5 kHz) and persistent narrowband synth motifs
/// (150 Hz–5 kHz) from each hop's power spectrum (ADR 0261). Buffers are allocated once;
/// per-hop updates allocate nothing.
final class SynthMotifTracker {
    static let acidRangeHz = 200.0...4_500.0
    static let motifRangeHz = 150.0...5_000.0
    /// Minimum peak power in dB relative to full-scale sine to consider as a synth peak.
    private static let floorDB: Float = -60
    /// Neighboring bin windows for local spectral floor (wider exclusion for resonant filter
    /// skirts in the acid band; tighter exclusion for narrowband synth tones).
    private static let acidFloorOuterBins = 16
    private static let acidFloorInnerBins = 5
    private static let floorOuterBins = 12
    private static let floorInnerBins = 3
    /// Minimum hold time before a narrowband peak counts as a persistent synth motif.
    private static let minMotifHoldSeconds = 0.16
    /// Maximum gap between alternating notes of a repeating motif before memory expires.
    private static let motifMemorySeconds = 4.5
    /// Normalized log-frequency tolerance for holding the same note (~1 semitone) and minimum
    /// shift to fire `motifChanged` (~1.5 semitones).
    private static let holdToleranceNorm: Float = 0.018
    private static let stepThresholdNorm: Float = 0.025
    /// Sweep speed (normalized frequency units/sec) that maps to `acidSweepVelocity = ±1`.
    private static let fullSweepSpeed: Float = 0.65

    private var binHz = 0.0
    private var hopSeconds = 0.0
    private var scanBins = 1..<1
    private var acidBins = 1..<1
    private var motifBins = 1..<1
    private var logPower: [Float]
    /// Nil until the rate is known.
    private var travel: ResonanceTravel?

    /// Smoothing coefficients.
    private var resAttack: Float = 0
    private var resRelease: Float = 0
    private var freqFollow: Float = 0
    private var velFollow: Float = 0
    private var velDecay: Float = 0
    private var motifConfAttack: Float = 0
    private var motifConfRelease: Float = 0
    private var motifResAttack: Float = 0
    private var motifResRelease: Float = 0
    private var motifChangeDecay: Float = 0

    /// Running state for acid tracking and persistent motif tracking.
    private var hasAcidFreq = false
    private var lastAcidFreq: Float = 0
    private var hasCandidate = false
    private var candidateFreq: Float = 0
    private var candidateHoldSeconds = 0.0
    private var hasActiveMotif = false
    private var activeMotifFreq: Float = 0
    private var activeMotifSilenceSeconds = 0.0

    private(set) var features = SynthFeatures.zero

    init(fftPoints: Int = LiveAnalyzer.points) {
        logPower = [Float](repeating: -120, count: fftPoints / 2)
    }

    func configure(sampleRateHz: Double, fftPoints: Int, hopSamples: Int) {
        let bins = fftPoints / 2
        if logPower.count != bins {
            logPower = [Float](repeating: -120, count: bins)
        }
        binHz = sampleRateHz / Double(fftPoints)
        hopSeconds = Double(hopSamples) / sampleRateHz

        let nyquistLimit = max(Self.motifRangeHz.lowerBound, sampleRateHz * 0.5 - 2 * binHz)
        let acidFirst = max(2, Int((Self.acidRangeHz.lowerBound / binHz).rounded(.up)))
        let acidEnd = min(
            bins - 2, Int((min(Self.acidRangeHz.upperBound, nyquistLimit) / binHz).rounded(.up)))
        acidBins = acidFirst..<max(acidFirst, acidEnd)

        let motifFirst = max(2, Int((Self.motifRangeHz.lowerBound / binHz).rounded(.up)))
        let motifEnd = min(
            bins - 2, Int((min(Self.motifRangeHz.upperBound, nyquistLimit) / binHz).rounded(.up)))
        motifBins = motifFirst..<max(motifFirst, motifEnd)

        let scanFirst = max(1, motifFirst - Self.acidFloorOuterBins)
        let scanEnd = min(bins, motifEnd + Self.acidFloorOuterBins)
        scanBins = scanFirst..<max(scanFirst, scanEnd)

        func follow(_ seconds: Double) -> Float { Float(exp(-hopSeconds / seconds)) }
        resAttack = follow(0.025)
        resRelease = follow(0.12)
        freqFollow = follow(0.02)
        velFollow = follow(0.055)
        velDecay = follow(0.08)
        motifConfAttack = follow(0.12)
        motifConfRelease = follow(0.40)
        motifResAttack = follow(0.06)
        motifResRelease = follow(0.25)
        motifChangeDecay = follow(0.12)
        travel = ResonanceTravel(
            rangeHz: Self.acidRangeHz, binHz: binHz, bins: bins, hopSeconds: hopSeconds)
        reset()
    }

    func reset() {
        logPower.withUnsafeMutableBufferPointer { $0.update(repeating: -120) }
        travel?.reset()
        hasAcidFreq = false
        lastAcidFreq = 0
        hasCandidate = false
        candidateFreq = 0
        candidateHoldSeconds = 0
        hasActiveMotif = false
        activeMotifFreq = 0
        activeMotifSilenceSeconds = 0
        features = .zero
    }

    /// Processes one hop's mid power spectrum (`fftPoints / 2` bins).
    func update(power: UnsafeBufferPointer<Float>, fullScalePower: Float) {
        guard !acidBins.isEmpty, !motifBins.isEmpty, fullScalePower > 0 else { return }

        let invFullScale = 1.0 / fullScalePower
        logPower.withUnsafeMutableBufferPointer { db in
            for bin in scanBins {
                db[bin] = 10 * log10(max(power[bin] * invFullScale, 1e-12))
            }
        }

        updateAcidSweep()
        travel?.advance(power: power, fullScalePower: fullScalePower, floorDB: Self.floorDB)
        features.acidTravel = travel?.octavesASecond ?? 0
        updatePersistentMotif()
    }

    private func updateAcidSweep() {
        var maxAcidDB: Float = -120
        for bin in acidBins where logPower[bin] > maxAcidDB {
            maxAcidDB = logPower[bin]
        }

        var bestSharpness: Float = 0
        var bestScore: Float = 0
        var bestHz = 0.0

        if maxAcidDB > Self.floorDB {
            for bin in acidBins {
                let center = logPower[bin]
                guard center > logPower[bin - 1], center >= logPower[bin + 1],
                    center >= maxAcidDB - 18.0
                else { continue }
                let prominence =
                    center
                    - localFloorDB(
                        around: bin, inner: Self.acidFloorInnerBins, outer: Self.acidFloorOuterBins)
                let sharpness = smoothstep(12.5, 22.5, prominence)
                guard sharpness > 0 else { continue }
                let levelFactor = max(0.2, 1.0 + 0.025 * (center - maxAcidDB))
                let score = sharpness * levelFactor
                if score > bestScore {
                    bestScore = score
                    bestSharpness = sharpness
                    bestHz = interpolatedHz(bin: bin)
                }
            }
        }

        let resCoeff = bestSharpness > features.acidResonance ? resAttack : resRelease
        features.acidResonance =
            bestSharpness + (features.acidResonance - bestSharpness) * resCoeff

        if bestSharpness > 0.25 && bestHz > 0 {
            let normFreq = Self.normalizeLog(bestHz, range: Self.acidRangeHz)
            if hasAcidFreq {
                let previousSmoothed = features.acidFrequency
                features.acidFrequency =
                    normFreq + (features.acidFrequency - normFreq) * freqFollow
                let jump = abs(normFreq - lastAcidFreq)
                if jump < 0.25 {
                    let speed = (features.acidFrequency - previousSmoothed) / Float(hopSeconds)
                    let targetVel =
                        min(1, max(-1, speed / Self.fullSweepSpeed)) * features.acidResonance
                    features.acidSweepVelocity =
                        targetVel + (features.acidSweepVelocity - targetVel) * velFollow
                } else {
                    features.acidSweepVelocity *= velDecay
                }
            } else {
                features.acidFrequency = normFreq
                features.acidSweepVelocity *= velDecay
            }
            lastAcidFreq = normFreq
            hasAcidFreq = true
        } else {
            features.acidSweepVelocity *= velDecay
            if features.acidResonance < 0.10 {
                hasAcidFreq = false
                if features.acidResonance < 0.02 { features.acidFrequency *= resRelease }
            }
        }
    }

    private func updatePersistentMotif() {
        var bestDB: Float = -120
        var bestSharpness: Float = 0
        var bestHz = 0.0

        for bin in motifBins {
            let center = logPower[bin]
            guard center > Self.floorDB, center > logPower[bin - 1], center >= logPower[bin + 1]
            else { continue }
            let prominence = center - localFloorDB(around: bin)
            let sharpness = smoothstep(12.0, 26.0, prominence)
            guard sharpness > 0.30 else { continue }
            if center > bestDB {
                bestDB = center
                bestSharpness = sharpness
                bestHz = interpolatedHz(bin: bin)
            }
        }

        var firedChange = false
        if bestSharpness > 0.30 && bestHz > 0 {
            let normFreq = Self.normalizeLog(bestHz, range: Self.motifRangeHz)
            if hasCandidate && abs(normFreq - candidateFreq) <= Self.holdToleranceNorm {
                candidateHoldSeconds += hopSeconds
                candidateFreq = candidateFreq * 0.9 + normFreq * 0.1
            } else {
                candidateFreq = normFreq
                candidateHoldSeconds = hopSeconds
                hasCandidate = true
            }

            if candidateHoldSeconds >= Self.minMotifHoldSeconds {
                if hasActiveMotif && activeMotifSilenceSeconds < Self.motifMemorySeconds
                    && abs(candidateFreq - activeMotifFreq) >= Self.stepThresholdNorm
                {
                    features.motifChanged = 1
                    firedChange = true
                    features.motifFrequency = candidateFreq
                } else if !hasActiveMotif || features.motifConfidence == 0 {
                    features.motifFrequency = candidateFreq
                } else {
                    features.motifFrequency =
                        candidateFreq + (features.motifFrequency - candidateFreq) * freqFollow
                }
                activeMotifFreq = candidateFreq
                hasActiveMotif = true
                activeMotifSilenceSeconds = 0

                let confCoeff =
                    bestSharpness > features.motifConfidence ? motifConfAttack : motifConfRelease
                features.motifConfidence =
                    bestSharpness + (features.motifConfidence - bestSharpness) * confCoeff
                let resCoeff =
                    bestSharpness > features.motifResonance ? motifResAttack : motifResRelease
                features.motifResonance =
                    bestSharpness + (features.motifResonance - bestSharpness) * resCoeff
            } else {
                // Holding a new candidate during a transition: gently decay until confirmed.
                activeMotifSilenceSeconds += hopSeconds
                features.motifConfidence *= motifConfRelease
                features.motifResonance *= motifResRelease
            }
        } else {
            hasCandidate = false
            candidateHoldSeconds = 0
            activeMotifSilenceSeconds += hopSeconds
            features.motifConfidence *= motifConfRelease
            features.motifResonance *= motifResRelease
            if features.motifConfidence < 0.02 {
                features.motifConfidence = 0
                features.motifResonance = 0
            }
            if activeMotifSilenceSeconds >= Self.motifMemorySeconds {
                hasActiveMotif = false
            }
        }

        if !firedChange {
            features.motifChanged *= motifChangeDecay
            if features.motifChanged < 0.005 { features.motifChanged = 0 }
        }
    }

    /// Mean dB level in the local neighborhood around `bin`, excluding `±(inner - 1)` bins of the
    /// peak itself.
    private func localFloorDB(
        around bin: Int, inner: Int = SynthMotifTracker.floorInnerBins,
        outer: Int = SynthMotifTracker.floorOuterBins
    ) -> Float {
        let lowStart = max(scanBins.lowerBound, bin - outer)
        let lowEnd = max(lowStart, bin - inner + 1)
        let highStart = min(scanBins.upperBound, bin + inner)
        let highEnd = min(scanBins.upperBound, bin + outer + 1)
        var sum: Float = 0
        var count = 0
        for i in lowStart..<lowEnd {
            sum += logPower[i]
            count += 1
        }
        for i in highStart..<highEnd {
            sum += logPower[i]
            count += 1
        }
        return count > 0 ? sum / Float(count) : Self.floorDB
    }

    /// Parabolic sub-bin frequency interpolation on `logPower`.
    private func interpolatedHz(bin: Int) -> Double {
        let a = logPower[bin - 1]
        let b = logPower[bin]
        let c = logPower[bin + 1]
        let offset = parabolicOffset(a, b, c)
        return (Double(bin) + Double(offset)) * binHz
    }

    private static func normalizeLog(_ hz: Double, range: ClosedRange<Double>) -> Float {
        let clamped = min(range.upperBound, max(range.lowerBound, hz))
        let denom = log2(range.upperBound / range.lowerBound)
        return Float(log2(clamped / range.lowerBound) / denom)
    }
}
