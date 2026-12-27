import Accelerate
import Foundation

/// Live vocal detector output for one analysis frame (ADR 0262).
package struct VocalFeatures: Sendable, Equatable {
    /// Likelihood that a centered human voice is active, from 0 to 1.
    package var confidence: Float
    /// Tracked vocal fundamental frequency in Hz, or 0 when no pitched voice is tracked.
    package var pitchHz: Float
    /// Soft syllable swell pulse, from 0 to 1.
    package var syllable: Float
    /// Strength of 5–7 Hz pitch vibrato, from 0 to 1.
    package var vibrato: Float
    /// The voice's band as heard, whoever sounds in it: for where the map says someone sings, which
    /// `confidence` seldom hears on a mix.
    package var open = Open()

    package struct Open: Sendable, Equatable {
        /// The band's level, as a share of full scale's.
        package var band: Float = 0
        /// `syllable`, `vibrato` and `pitchHz`, none of them less for a doubtful voice.
        package var syllable: Float = 0
        package var vibrato: Float = 0
        package var pitchHz: Float = 0
        /// How open the sound is, from a hum's 0 to an "ah"'s 1, and how noisy, from a tone's 0 to a
        /// hiss's 1 (`VoiceSound`). Another instrument in the band reads as something too.
        package var openness: Float = 0
        package var noise: Float = 0

        package init() {}
    }

    static let zero = VocalFeatures(confidence: 0, pitchHz: 0, syllable: 0, vibrato: 0)
}

/// Detects a live centered human voice from each hop's mid and side power spectra (ADR 0262).
/// Combines four cues: energy concentration in 300 Hz–4 kHz, center-channel dominance (mid vs.
/// side), 5–7 Hz harmonic pitch vibrato, and 4–8 Hz syllable envelope modulation, gated by
/// harmonicity so noise and percussion do not trigger it. Buffers are allocated once.
final class VocalDetector {
    /// Vocal spectral band (300 Hz – 4 kHz).
    static let vocalRangeHz = 300.0...4_000.0
    /// Singing fundamental search range (A2 to ~Bb5).
    static let pitchRangeHz = 110.0...950.0
    /// Spectral peak search range covering fundamentals and vocal formants.
    static let peakRangeHz = 110.0...3_800.0
    /// Modulation analysis window duration (~3 cycles of 5 Hz vibrato / syllables).
    static let modulationWindowSeconds = 0.60
    static let maxModulationHops = 128
    private static let maxPeaks = 16
    private static let maxHarmonic = 12
    /// Minimum vocal-band mid power ratio (-60 dB under full-scale sine) to analyze.
    private static let floorPowerRatio: Float = 1e-6

    /// Modulation DFT probe frequencies (Hz).
    private static let vibratoInBandHz: [Double] = [5.0, 5.75, 6.5, 7.25]
    private static let vibratoOutBandHz: [Double] = [1.75, 2.75, 10.5, 13.5, 17.5]
    private static let syllableInBandHz: [Double] = [4.0, 5.0, 6.0, 7.0, 8.0]
    private static let syllableOutBandHz: [Double] = [1.5, 2.25, 11.5, 14.5, 18.5]

    private var binHz = 0.0
    private var totalBins = 1..<1
    private var vocalBins = 1..<1
    private var peakBins = 1..<1
    private var windowHops = 64

    /// Precomputed Hann-windowed cosine and sine tables (flattened: freqIndex * maxModulationHops + i).
    private var vibratoInCos: [Float]
    private var vibratoInSin: [Float]
    private var vibratoOutCos: [Float]
    private var vibratoOutSin: [Float]
    private var syllableInCos: [Float]
    private var syllableInSin: [Float]
    private var syllableOutCos: [Float]
    private var syllableOutSin: [Float]

    /// Fixed-capacity ring buffers and scratch arrays (zero per-hop allocation).
    private var pitchRing = [Float](repeating: 0, count: maxModulationHops)
    private var pitchValidRing = [Float](repeating: 0, count: maxModulationHops)
    private var envRing = [Float](repeating: 0, count: maxModulationHops)
    private var scratch = [Float](repeating: 0, count: maxModulationHops)
    private var ringWrite = 0
    private var hopsSeen = 0
    private var lastValidSemitones: Float?

    /// Peak-finding and harmonic comb scratch buffers.
    private var peakHz = [Double](repeating: 0, count: maxPeaks)
    private var peakEnergy = [Float](repeating: 0, count: maxPeaks)
    private var matchedPower = [Float](repeating: 0, count: maxHarmonic + 1)
    private var matchedFreq = [Double](repeating: 0, count: maxHarmonic + 1)
    private var bestMatchedPower = [Float](repeating: 0, count: maxHarmonic + 1)
    private var bestMatchedFreq = [Double](repeating: 0, count: maxHarmonic + 1)

    /// Smoothing coefficients and running envelopes.
    private var confidenceAttack: Float = 0
    private var confidenceRelease: Float = 0
    private var vibratoAttack: Float = 0
    private var vibratoRelease: Float = 0
    private var syllableAttack: Float = 0
    private var syllableRelease: Float = 0
    private var fastEnvFollow: Float = 0
    private var slowEnvFollow: Float = 0
    private var pitchFollow: Float = 0
    private var fastEnv: Float = 0
    private var slowEnv: Float = 0

    private(set) var features = VocalFeatures.zero
    private let sound = VoiceSound()

    init() {
        vibratoInCos = [Float](
            repeating: 0, count: Self.vibratoInBandHz.count * Self.maxModulationHops)
        vibratoInSin = [Float](
            repeating: 0, count: Self.vibratoInBandHz.count * Self.maxModulationHops)
        vibratoOutCos = [Float](
            repeating: 0, count: Self.vibratoOutBandHz.count * Self.maxModulationHops)
        vibratoOutSin = [Float](
            repeating: 0, count: Self.vibratoOutBandHz.count * Self.maxModulationHops)
        syllableInCos = [Float](
            repeating: 0, count: Self.syllableInBandHz.count * Self.maxModulationHops)
        syllableInSin = [Float](
            repeating: 0, count: Self.syllableInBandHz.count * Self.maxModulationHops)
        syllableOutCos = [Float](
            repeating: 0, count: Self.syllableOutBandHz.count * Self.maxModulationHops)
        syllableOutSin = [Float](
            repeating: 0, count: Self.syllableOutBandHz.count * Self.maxModulationHops)
    }

    func configure(sampleRateHz: Double, fftPoints: Int, hopSamples: Int) {
        let bins = fftPoints / 2
        binHz = sampleRateHz / Double(fftPoints)
        let firstTotal = max(1, Int((30.0 / binHz).rounded(.up)))
        totalBins = firstTotal..<max(firstTotal, bins)
        let firstVocal = max(1, Int((Self.vocalRangeHz.lowerBound / binHz).rounded(.up)))
        let endVocal = min(bins, Int((Self.vocalRangeHz.upperBound / binHz).rounded(.up)))
        vocalBins = firstVocal..<max(firstVocal, endVocal)
        let firstPeak = max(1, Int((Self.peakRangeHz.lowerBound / binHz).rounded(.up)))
        let endPeak = min(bins - 1, Int((Self.peakRangeHz.upperBound / binHz).rounded(.up)))
        peakBins = firstPeak..<max(firstPeak, endPeak)

        let hopSeconds = Double(hopSamples) / sampleRateHz
        let hopRateHz = 1.0 / hopSeconds
        windowHops = min(
            Self.maxModulationHops,
            max(32, Int((Self.modulationWindowSeconds * hopRateHz).rounded())))

        buildBasis(
            frequencies: Self.vibratoInBandHz, hopRateHz: hopRateHz, cosOut: &vibratoInCos,
            sinOut: &vibratoInSin)
        buildBasis(
            frequencies: Self.vibratoOutBandHz, hopRateHz: hopRateHz, cosOut: &vibratoOutCos,
            sinOut: &vibratoOutSin)
        buildBasis(
            frequencies: Self.syllableInBandHz, hopRateHz: hopRateHz, cosOut: &syllableInCos,
            sinOut: &syllableInSin)
        buildBasis(
            frequencies: Self.syllableOutBandHz, hopRateHz: hopRateHz, cosOut: &syllableOutCos,
            sinOut: &syllableOutSin)

        func follow(_ seconds: Double) -> Float { Float(exp(-hopSeconds / seconds)) }
        confidenceAttack = follow(0.12)
        confidenceRelease = follow(0.30)
        vibratoAttack = follow(0.08)
        vibratoRelease = follow(0.20)
        syllableAttack = follow(0.02)
        syllableRelease = follow(0.09)
        fastEnvFollow = follow(0.018)
        slowEnvFollow = follow(0.18)
        pitchFollow = follow(0.015)
        sound.configure(binHz: binHz, bins: bins, hopSeconds: hopSeconds)

        reset()
    }

    func reset() {
        pitchRing.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        pitchValidRing.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        envRing.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        ringWrite = 0
        hopsSeen = 0
        lastValidSemitones = nil
        fastEnv = 0
        slowEnv = 0
        features = .zero
        sound.reset()
    }

    /// Processes one hop's mid and side power spectra (`fftPoints / 2` bins each).
    func update(
        midPower: UnsafeBufferPointer<Float>,
        sidePower: UnsafeBufferPointer<Float>,
        fullScalePower: Float
    ) {
        guard !vocalBins.isEmpty, !totalBins.isEmpty, fullScalePower > 0 else { return }

        var vocalMid: Float = 0
        var vocalSide: Float = 0
        var totalMid: Float = 0
        vDSP_sve(
            midPower.baseAddress! + vocalBins.lowerBound, 1, &vocalMid,
            vDSP_Length(vocalBins.count))
        vDSP_sve(
            sidePower.baseAddress! + vocalBins.lowerBound, 1, &vocalSide,
            vDSP_Length(vocalBins.count))
        vDSP_sve(
            midPower.baseAddress! + totalBins.lowerBound, 1, &totalMid,
            vDSP_Length(totalBins.count))

        let vocalRatio = vocalMid / fullScalePower
        let vocalAmp = sqrt(max(vocalRatio, 0))
        fastEnv = vocalAmp + (fastEnv - vocalAmp) * fastEnvFollow
        slowEnv = vocalAmp + (slowEnv - vocalAmp) * slowEnvFollow

        // Cue 1: energy concentration in 300 Hz - 4 kHz.
        let vocalShare = totalMid > 1e-20 ? vocalMid / totalMid : 0
        let vocalBandScore = smoothstep(0.18, 0.55, vocalShare)

        // Cue 2: center-channel dominance in the vocal band (0.5 is hard-panned, 1.0 is centered).
        let vocalStereoTotal = vocalMid + vocalSide
        let midDominance = vocalStereoTotal > 1e-20 ? vocalMid / vocalStereoTotal : 0
        let centerScore = smoothstep(0.74, 0.92, midDominance)

        // Harmonicity and instantaneous pitch tracking.
        let harmonic =
            vocalRatio > Self.floorPowerRatio
            ? trackHarmonicPitch(midPower: midPower, vocalMidEnergy: vocalMid)
            : (pitchHz: 0.0, harmonicRatio: Float(0), matchedCount: 0)
        let multiHarmonicFactor: Float = harmonic.matchedCount >= 2 ? 1.0 : 0.45
        let tonalityScore =
            smoothstep(0.28, 0.62, harmonic.harmonicRatio) * multiHarmonicFactor

        // Push current hop's pitch and vocal envelope into the modulation rings.
        if tonalityScore > 0.35 && harmonic.pitchHz > 0 {
            let semitones = Float(12 * log2(harmonic.pitchHz / 440.0))
            if let previous = lastValidSemitones, abs(semitones - previous) > 1.5 {
                // Shift existing ring entries across a melody jump so a note change doesn't
                // inject a broadband step into the vibrato spectrum.
                let jump = semitones - previous
                for index in 0..<windowHops where pitchValidRing[index] > 0 {
                    pitchRing[index] += jump
                }
            }
            pitchRing[ringWrite] = semitones
            pitchValidRing[ringWrite] = 1
            lastValidSemitones = semitones
        } else {
            pitchRing[ringWrite] = lastValidSemitones ?? 0
            pitchValidRing[ringWrite] = 0
        }
        envRing[ringWrite] = vocalAmp
        ringWrite = (ringWrite + 1) % windowHops
        hopsSeen = min(hopsSeen + 1, windowHops)

        // Cue 3 & 4: 5-7 Hz pitch vibrato and 4-8 Hz syllable modulation once the ring has filled
        // at least half its window.
        let rawVibrato: Float
        let rawSyllableMod: Float
        if hopsSeen >= windowHops / 2 && vocalRatio > Self.floorPowerRatio {
            rawVibrato = measureVibrato()
            rawSyllableMod = measureSyllableModulation()
        } else {
            rawVibrato = 0
            rawSyllableMod = 0
        }

        let base = vocalBandScore * centerScore * tonalityScore
        let modulation = min(
            1, 0.65 * rawVibrato + 0.55 * rawSyllableMod + 0.35 * rawVibrato * rawSyllableMod)
        let targetConfidence = vocalRatio > Self.floorPowerRatio ? base * modulation : 0
        let confCoeff =
            targetConfidence > features.confidence ? confidenceAttack : confidenceRelease
        features.confidence =
            targetConfidence + (features.confidence - targetConfidence) * confCoeff

        let targetVibrato = rawVibrato * base
        let vibCoeff = targetVibrato > features.vibrato ? vibratoAttack : vibratoRelease
        features.vibrato = targetVibrato + (features.vibrato - targetVibrato) * vibCoeff

        // Soft syllable swell pulse synced to rising vocal-band energy while a voice is detected.
        let swell = max(0, (fastEnv - slowEnv) / max(slowEnv, 1e-4))
        let openSyllable = min(1, swell * 2.2)
        let targetSyllable = openSyllable * features.confidence
        let sylCoeff = targetSyllable > features.syllable ? syllableAttack : syllableRelease
        features.syllable = targetSyllable + (features.syllable - targetSyllable) * sylCoeff

        func follow(_ value: inout Float, _ target: Float, _ up: Float, _ down: Float) {
            value = target + (value - target) * (target > value ? up : down)
        }
        features.open.band = fastEnv
        follow(&features.open.syllable, openSyllable, syllableAttack, syllableRelease)
        follow(&features.open.vibrato, rawVibrato * tonalityScore, vibratoAttack, vibratoRelease)
        features.open.pitchHz = tonalityScore > 0.35 ? Float(harmonic.pitchHz) : 0
        sound.update(
            midPower, voice: vocalMid, tonality: tonalityScore,
            isHeard: vocalRatio > Self.floorPowerRatio)
        (features.open.openness, features.open.noise) = (sound.openness, sound.noise)

        if base > 0.25 && harmonic.pitchHz > 0 && (modulation > 0.15 || features.confidence >= 0.10)
        {
            let detected = Float(harmonic.pitchHz)
            if features.pitchHz == 0 || abs(detected - features.pitchHz) / features.pitchHz > 0.15 {
                features.pitchHz = detected
            } else {
                features.pitchHz = detected + (features.pitchHz - detected) * pitchFollow
            }
        } else if features.confidence < 0.05 {
            features.pitchHz = 0
        }
    }

    /// Finds the dominant harmonic fundamental in `pitchRangeHz` and its share of vocal-band power.
    private func trackHarmonicPitch(
        midPower: UnsafeBufferPointer<Float>, vocalMidEnergy: Float
    ) -> (pitchHz: Double, harmonicRatio: Float, matchedCount: Int) {
        var peakCount = 0
        for bin in peakBins {
            let center = midPower[bin]
            guard center > midPower[bin - 1] && center >= midPower[bin + 1] else { continue }
            let energy = midPower[bin - 1] + center + midPower[bin + 1]
            // Parabolic peak frequency interpolation on log-power bins.
            let a = log(max(midPower[bin - 1], 1e-20))
            let b = log(max(center, 1e-20))
            let c = log(max(midPower[bin + 1], 1e-20))
            let offset = parabolicOffset(a, b, c)
            let freq = (Double(bin) + Double(offset)) * binHz

            if peakCount < Self.maxPeaks {
                peakHz[peakCount] = freq
                peakEnergy[peakCount] = energy
                peakCount += 1
            } else {
                var smallest = 0
                for index in 1..<Self.maxPeaks where peakEnergy[index] < peakEnergy[smallest] {
                    smallest = index
                }
                if energy > peakEnergy[smallest] {
                    peakHz[smallest] = freq
                    peakEnergy[smallest] = energy
                }
            }
        }
        guard peakCount > 0 else { return (0, 0, 0) }

        // Insertion-sort peaks descending by energy (at most 16 items).
        for i in 1..<peakCount {
            let hz = peakHz[i]
            let energy = peakEnergy[i]
            var j = i - 1
            while j >= 0 && peakEnergy[j] < energy {
                peakHz[j + 1] = peakHz[j]
                peakEnergy[j + 1] = peakEnergy[j]
                j -= 1
            }
            peakHz[j + 1] = hz
            peakEnergy[j + 1] = energy
        }

        var bestScore: Float = 0
        var bestVocalEnergy: Float = 0
        var bestCount = 0
        let candidatePeaks = min(peakCount, 6)
        for p in 0..<candidatePeaks {
            for divisor in 1...5 {
                let candidate = peakHz[p] / Double(divisor)
                guard Self.pitchRangeHz.contains(candidate) else { continue }
                for m in 1...Self.maxHarmonic {
                    matchedPower[m] = 0
                    matchedFreq[m] = 0
                }
                for q in 0..<peakCount {
                    let harmonicIndex = Int((peakHz[q] / candidate).rounded())
                    guard harmonicIndex >= 1 && harmonicIndex <= Self.maxHarmonic else { continue }
                    let expected = Double(harmonicIndex) * candidate
                    guard abs(peakHz[q] - expected) / expected < 0.038 else { continue }
                    if peakEnergy[q] > matchedPower[harmonicIndex] {
                        matchedPower[harmonicIndex] = peakEnergy[q]
                        matchedFreq[harmonicIndex] = peakHz[q]
                    }
                }
                var totalMatched: Float = 0
                var vocalMatched: Float = 0
                var count = 0
                var highest = 1
                for m in 1...Self.maxHarmonic where matchedPower[m] > 0 {
                    totalMatched += matchedPower[m]
                    if Self.vocalRangeHz.contains(matchedFreq[m]) {
                        vocalMatched += matchedPower[m]
                    }
                    count += 1
                    highest = m
                }
                // Favor dense harmonic series over subharmonics with missing odd harmonics.
                let density = Float(count) / Float(highest)
                let score = totalMatched * (0.65 + 0.35 * density)
                if score > bestScore {
                    bestScore = score
                    bestVocalEnergy = vocalMatched
                    bestCount = count
                    for m in 1...Self.maxHarmonic {
                        bestMatchedPower[m] = matchedPower[m]
                        bestMatchedFreq[m] = matchedFreq[m]
                    }
                }
            }
        }
        guard bestScore > 0 else { return (0, 0, 0) }

        var weightedFreq = 0.0
        var weightSum = 0.0
        for m in 1...Self.maxHarmonic where bestMatchedPower[m] > 0 {
            let weight = Double(bestMatchedPower[m])
            weightedFreq += (bestMatchedFreq[m] / Double(m)) * weight
            weightSum += weight
        }
        let refinedPitch = weightSum > 0 ? weightedFreq / weightSum : 0
        let harmonicRatio = min(1, bestVocalEnergy / max(vocalMidEnergy, 1e-20))
        return (refinedPitch, harmonicRatio, bestCount)
    }

    private func measureVibrato() -> Float {
        var validSum: Float = 0
        var pitchSum: Float = 0
        for i in 0..<windowHops {
            let index = (ringWrite + i) % windowHops
            let valid = pitchValidRing[index]
            validSum += valid
            if valid > 0 { pitchSum += pitchRing[index] }
        }
        let validFraction = validSum / Float(windowHops)
        guard validFraction >= 0.5 else { return 0 }
        let mean = pitchSum / validSum
        for i in 0..<windowHops {
            let index = (ringWrite + i) % windowHops
            scratch[i] = pitchValidRing[index] > 0 ? (pitchRing[index] - mean) : 0
        }
        let inPeak = peakAmplitude(
            in: scratch, count: Self.vibratoInBandHz.count, cosTable: vibratoInCos,
            sinTable: vibratoInSin)
        let outPeak = peakAmplitude(
            in: scratch, count: Self.vibratoOutBandHz.count, cosTable: vibratoOutCos,
            sinTable: vibratoOutSin)
        // Typical vocal vibrato spans ±15 to ±80 cents (±0.15 to ±0.80 semitones).
        let amplitudeScore = smoothstep(0.08, 0.25, inPeak)
        let selectivity = smoothstep(0.45, 0.75, inPeak / max(inPeak + outPeak, 1e-6))
        let coverage = smoothstep(0.5, 0.85, validFraction)
        return amplitudeScore * selectivity * coverage
    }

    private func measureSyllableModulation() -> Float {
        var sum: Float = 0
        for i in 0..<windowHops {
            let value = envRing[(ringWrite + i) % windowHops]
            scratch[i] = value
            sum += value
        }
        let mean = sum / Float(windowHops)
        guard mean >= 1e-3 else { return 0 }
        let invMean = 1 / mean
        for i in 0..<windowHops {
            scratch[i] = (scratch[i] - mean) * invMean
        }
        let inPeak = peakAmplitude(
            in: scratch, count: Self.syllableInBandHz.count, cosTable: syllableInCos,
            sinTable: syllableInSin)
        let outPeak = peakAmplitude(
            in: scratch, count: Self.syllableOutBandHz.count, cosTable: syllableOutCos,
            sinTable: syllableOutSin)
        let depthScore = smoothstep(0.12, 0.35, inPeak)
        let selectivity = smoothstep(0.45, 0.72, inPeak / max(inPeak + outPeak, 1e-6))
        return depthScore * selectivity
    }

    private func peakAmplitude(
        in signal: [Float], count: Int, cosTable: [Float], sinTable: [Float]
    ) -> Float {
        let length = vDSP_Length(windowHops)
        var peak: Float = 0
        signal.withUnsafeBufferPointer { sig in
            cosTable.withUnsafeBufferPointer { cosines in
                sinTable.withUnsafeBufferPointer { sines in
                    for f in 0..<count {
                        let offset = f * Self.maxModulationHops
                        var real: Float = 0
                        var imag: Float = 0
                        vDSP_dotpr(
                            sig.baseAddress!, 1, cosines.baseAddress! + offset, 1, &real, length)
                        vDSP_dotpr(
                            sig.baseAddress!, 1, sines.baseAddress! + offset, 1, &imag, length)
                        let amp = hypot(real, imag)
                        if amp > peak { peak = amp }
                    }
                }
            }
        }
        return peak
    }

    private func buildBasis(
        frequencies: [Double], hopRateHz: Double, cosOut: inout [Float], sinOut: inout [Float]
    ) {
        var windowSum = 0.0
        for i in 0..<windowHops {
            let phase = 2 * Double.pi * Double(i) / Double(max(1, windowHops - 1))
            windowSum += 0.5 * (1 - cos(phase))
        }
        let scale = windowSum > 0 ? 2.0 / windowSum : 0
        for (fIndex, hz) in frequencies.enumerated() {
            let offset = fIndex * Self.maxModulationHops
            let omega = 2 * Double.pi * hz / hopRateHz
            for i in 0..<windowHops {
                let winPhase = 2 * Double.pi * Double(i) / Double(max(1, windowHops - 1))
                let weight = 0.5 * (1 - cos(winPhase)) * scale
                cosOut[offset + i] = Float(weight * cos(omega * Double(i)))
                sinOut[offset + i] = Float(weight * sin(omega * Double(i)))
            }
        }
    }
}
