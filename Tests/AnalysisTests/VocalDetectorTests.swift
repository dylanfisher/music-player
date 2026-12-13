import Foundation
import Testing

@testable import Analysis

/// Deterministic PRNG for noise and percussion fixtures.
private struct SplitMix {
    var state: UInt64

    mutating func nextFloat() -> Float {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        let unit = Float(z >> 40) / Float(1 << 24)
        return unit * 2 - 1
    }
}

/// Summary of `VocalFeatures` collected over the steady-state portion of a fixture (after warmup).
private struct VocalMeasurement {
    var meanConfidence: Float
    var maxConfidence: Float
    var falsePositiveRate: Float
    var meanVibrato: Float
    var maxSyllable: Float
    var minSyllable: Float
    var meanPitchHz: Float
}

/// Feeds stereo `left` and `right` through a fresh `LiveAnalyzer` and collects `VocalFeatures`
/// after `warmupSeconds`, counting frames with `confidence >= threshold` as detections.
private func measureVocal(
    left: [Float], right: [Float], rate: Double = 48_000, warmupSeconds: Double = 0.8,
    threshold: Float = 0.5
) -> VocalMeasurement {
    let analyzer = LiveAnalyzer(trackers: false)
    let warmupSamples = Int(warmupSeconds * rate)
    var confidences: [Float] = []
    var vibratos: [Float] = []
    var syllables: [Float] = []
    var pitches: [Float] = []
    left.withUnsafeBufferPointer { lAll in
        right.withUnsafeBufferPointer { rAll in
            var offset = 0
            while offset < lAll.count {
                let count = min(LiveAnalyzer.hopSamples, lAll.count - offset)
                analyzer.addStereo(
                    left: UnsafeBufferPointer(rebasing: lAll[offset..<offset + count]),
                    right: UnsafeBufferPointer(rebasing: rAll[offset..<offset + count]),
                    sampleRateHz: rate)
                offset += count
                if offset >= warmupSamples {
                    let v = analyzer.features.vocal
                    confidences.append(v.confidence)
                    vibratos.append(v.vibrato)
                    syllables.append(v.syllable)
                    if v.pitchHz > 0 { pitches.append(v.pitchHz) }
                }
            }
        }
    }
    let n = max(1, confidences.count)
    let meanConf = confidences.reduce(0, +) / Float(n)
    let maxConf = confidences.max() ?? 0
    let fp = Float(confidences.filter { $0 >= threshold }.count) / Float(n)
    let meanVib = vibratos.reduce(0, +) / Float(n)
    let meanPitch = pitches.isEmpty ? 0 : pitches.reduce(0, +) / Float(pitches.count)
    return VocalMeasurement(
        meanConfidence: meanConf, maxConfidence: maxConf, falsePositiveRate: fp,
        meanVibrato: meanVib, maxSyllable: syllables.max() ?? 0, minSyllable: syllables.min() ?? 0,
        meanPitchHz: meanPitch)
}

/// Synthesizes a harmonic voice-like tone with optional vibrato (Hz, depth in semitones) and
/// syllable amplitude modulation (Hz, depth 0...1).
private func harmonicTone(
    f0: Double, seconds: Double, rate: Double = 48_000,
    vibratoHz: Double = 0, vibratoSemitones: Double = 0,
    syllableHz: Double = 0, syllableDepth: Double = 0
) -> [Float] {
    let frames = Int(seconds * rate)
    // Formant-weighted harmonic amplitudes (strong energy across 300 Hz - 3 kHz).
    let weights: [Double] = [0.45, 0.70, 0.55, 0.40, 0.28, 0.18]
    var phase = 0.0
    var out = [Float](repeating: 0, count: frames)
    for i in 0..<frames {
        let t = Double(i) / rate
        let instF0 =
            vibratoSemitones > 0
            ? f0 * pow(2.0, (vibratoSemitones * sin(2 * .pi * vibratoHz * t)) / 12.0) : f0
        phase += 2 * .pi * instF0 / rate
        var sample = 0.0
        for (hIndex, weight) in weights.enumerated() {
            sample += weight * sin(phase * Double(hIndex + 1))
        }
        let env =
            syllableDepth > 0
            ? (1.0 - 0.5 * syllableDepth) + 0.5 * syllableDepth * sin(2 * .pi * syllableHz * t)
            : 1.0
        out[i] = Float(0.22 * env * sample)
    }
    return out
}

/// Wide detuned stereo synth pad (uncorrelated chorused chords across L and R).
private func wideStereoPad(seconds: Double, rate: Double = 48_000) -> (
    left: [Float], right: [Float]
) {
    let frames = Int(seconds * rate)
    let leftNotes = [220.0, 277.18, 329.63, 440.0, 659.25]
    let rightNotes = [221.8, 275.40, 332.10, 437.5, 663.0]
    var left = [Float](repeating: 0, count: frames)
    var right = [Float](repeating: 0, count: frames)
    for i in 0..<frames {
        let t = Double(i) / rate
        var l = 0.0
        var r = 0.0
        for (idx, hz) in leftNotes.enumerated() {
            l += sin(2 * .pi * hz * t + Double(idx) * 0.7)
        }
        for (idx, hz) in rightNotes.enumerated() {
            r += sin(2 * .pi * hz * t + Double(idx) * 2.1 + 1.4)
        }
        left[i] = Float(0.12 * l)
        right[i] = Float(0.12 * r)
    }
    return (left, right)
}

/// Centered kick, snare, and hi-hat drum loop at 120 BPM (8 Hz 16th-note hats, 2 Hz kicks/snares).
private func drumLoop(seconds: Double, rate: Double = 48_000) -> [Float] {
    let frames = Int(seconds * rate)
    var rng = SplitMix(state: 0x1234_5678)
    var out = [Float](repeating: 0, count: frames)
    let sixteenth = Int(rate / 8.0)  // 120 BPM 16th note = 125 ms (8 Hz)
    for i in 0..<frames {
        let step = i / sixteenth
        let pos = Double(i % sixteenth) / rate
        var sample = 0.0
        // Kick on beats 1 and 3 (steps 0, 8 mod 16): fast pitch drop 130 -> 48 Hz.
        if step % 8 == 0 {
            let env = exp(-pos * 18.0)
            let freq = 48.0 + 85.0 * exp(-pos * 35.0)
            sample += 0.65 * env * sin(2 * .pi * freq * pos)
        }
        // Snare on beats 2 and 4 (steps 4, 12 mod 16): broadband noise + 190 Hz body.
        if step % 8 == 4 {
            let noiseEnv = exp(-pos * 22.0)
            let bodyEnv = exp(-pos * 30.0)
            sample += 0.45 * noiseEnv * Double(rng.nextFloat())
            sample += 0.25 * bodyEnv * sin(2 * .pi * 190.0 * pos)
        }
        // Hi-hat on every 16th note (high-passed noise via first-order difference).
        let hatEnv = exp(-pos * 55.0)
        let n1 = Double(rng.nextFloat())
        let n2 = Double(rng.nextFloat())
        sample += 0.22 * hatEnv * (n1 - n2)
        out[i] = Float(sample)
    }
    return out
}

/// Centered white noise fixture.
private func whiteNoise(seconds: Double, rate: Double = 48_000) -> [Float] {
    var rng = SplitMix(state: 0xDEAD_BEEF)
    return (0..<Int(seconds * rate)).map { _ in 0.25 * rng.nextFloat() }
}

/// Centered pink noise (1/f) fixture using Paul Kellet's filter.
private func pinkNoise(seconds: Double, rate: Double = 48_000) -> [Float] {
    var rng = SplitMix(state: 0xCAFE_BABE)
    var b0: Float = 0
    var b1: Float = 0
    var b2: Float = 0
    var b3: Float = 0
    var b4: Float = 0
    var b5: Float = 0
    var b6: Float = 0
    return (0..<Int(seconds * rate)).map { _ in
        let w = rng.nextFloat()
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        let pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.08
        b6 = w * 0.115926
        return pink
    }
}

/// Vocal stand-ins (centered harmonic voice with 5-7 Hz vibrato and 4-8 Hz syllable swells) score
/// high confidence, track fundamental pitch, pulse on syllables, and separate cleanly from all
/// non-vocal stand-ins.
@Test func vocalStandInSeparatesCleanlyFromNonVocalFixtures() {
    let rate = 48_000.0
    let seconds = 2.5

    // 1. Vocal stand-in (E4 = 330 Hz, 6.0 Hz vibrato ±0.35 semitones, 5.5 Hz syllable swells).
    let vocalSignal = harmonicTone(
        f0: 330, seconds: seconds, rate: rate,
        vibratoHz: 6.0, vibratoSemitones: 0.35,
        syllableHz: 5.5, syllableDepth: 0.60)
    let vocal = measureVocal(left: vocalSignal, right: vocalSignal, rate: rate)

    // 2. Vocal stand-in mixed over a wide stereo pad (realistic stereo song context).
    let pad = wideStereoPad(seconds: seconds, rate: rate)
    let mixL = zip(vocalSignal, pad.left).map { $0 + 0.35 * $1 }
    let mixR = zip(vocalSignal, pad.right).map { $0 + 0.35 * $1 }
    let vocalInMix = measureVocal(left: mixL, right: mixR, rate: rate)

    // 3. Hard-panned synth (same vocal-like modulation, panned left).
    let silence = [Float](repeating: 0, count: vocalSignal.count)
    let pannedLeft = measureVocal(left: vocalSignal, right: silence, rate: rate)

    // 4. Strongly panned synth (80% right: L = 0.2, R = 0.8).
    let pannedRight = measureVocal(
        left: vocalSignal.map { 0.2 * $0 }, right: vocalSignal.map { 0.8 * $0 }, rate: rate)

    // 5. Wide stereo pad alone.
    let widePad = measureVocal(left: pad.left, right: pad.right, rate: rate)

    // 6. Centered kick / snare / hi-hat percussion loop.
    let drums = drumLoop(seconds: seconds, rate: rate)
    let percussion = measureVocal(left: drums, right: drums, rate: rate)

    // 7. Centered white noise.
    let white = whiteNoise(seconds: seconds, rate: rate)
    let whiteResult = measureVocal(left: white, right: white, rate: rate)

    // 8. Centered pink noise.
    let pink = pinkNoise(seconds: seconds, rate: rate)
    let pinkResult = measureVocal(left: pink, right: pink, rate: rate)

    // 9. Steady unmodulated centered instrument (same harmonics, no vibrato, no syllables).
    let steady = harmonicTone(f0: 330, seconds: seconds, rate: rate)
    let steadyResult = measureVocal(left: steady, right: steady, rate: rate)

    // 10. Sustained vibrato-only vocal (held vowel, 6 Hz vibrato, no syllable swells).
    let vibratoOnlySig = harmonicTone(
        f0: 330, seconds: seconds, rate: rate, vibratoHz: 6.0, vibratoSemitones: 0.35)
    let vibratoOnly = measureVocal(left: vibratoOnlySig, right: vibratoOnlySig, rate: rate)

    // 11. Rhythmic syllable-only vocal (5.5 Hz syllables, no vibrato).
    let syllableOnlySig = harmonicTone(
        f0: 330, seconds: seconds, rate: rate, syllableHz: 5.5, syllableDepth: 0.60)
    let syllableOnly = measureVocal(left: syllableOnlySig, right: syllableOnlySig, rate: rate)

    // Positive detections.
    #expect(vocal.meanConfidence > 0.80, "vocal mean confidence: \(vocal.meanConfidence)")
    #expect(vocal.meanVibrato > 0.65, "vocal vibrato: \(vocal.meanVibrato)")
    #expect(vocal.maxSyllable > 0.45, "vocal syllable peak: \(vocal.maxSyllable)")
    #expect(vocal.minSyllable < 0.20, "vocal syllable trough: \(vocal.minSyllable)")
    #expect(abs(vocal.meanPitchHz - 330) < 8, "vocal pitch: \(vocal.meanPitchHz) Hz")
    #expect(
        vocalInMix.meanConfidence > 0.65, "vocal-in-mix confidence: \(vocalInMix.meanConfidence)")
    #expect(
        vibratoOnly.meanConfidence > 0.50,
        "vibrato-only confidence: \(vibratoOnly.meanConfidence)")
    #expect(
        syllableOnly.meanConfidence > 0.40,
        "syllable-only confidence: \(syllableOnly.meanConfidence)")

    // Non-vocal rejections (low confidence and 0% false positives above 0.5).
    #expect(pannedLeft.maxConfidence < 0.05, "panned left max: \(pannedLeft.maxConfidence)")
    #expect(pannedLeft.falsePositiveRate == 0)

    #expect(pannedRight.maxConfidence < 0.05, "panned right max: \(pannedRight.maxConfidence)")
    #expect(pannedRight.falsePositiveRate == 0)

    #expect(widePad.maxConfidence < 0.05, "wide pad max: \(widePad.maxConfidence)")
    #expect(widePad.falsePositiveRate == 0)

    #expect(percussion.maxConfidence < 0.05, "percussion max: \(percussion.maxConfidence)")
    #expect(percussion.falsePositiveRate == 0)

    #expect(whiteResult.maxConfidence < 0.05, "white noise max: \(whiteResult.maxConfidence)")
    #expect(whiteResult.falsePositiveRate == 0)

    #expect(pinkResult.maxConfidence < 0.05, "pink noise max: \(pinkResult.maxConfidence)")
    #expect(pinkResult.falsePositiveRate == 0)

    #expect(
        steadyResult.maxConfidence < 0.05, "steady instrument max: \(steadyResult.maxConfidence)")
    #expect(steadyResult.falsePositiveRate == 0)
    #expect(steadyResult.meanPitchHz == 0, "steady instrument pitch: \(steadyResult.meanPitchHz)")
}

/// Vocal confidence rises on a singing phrase and disperses cleanly in silence gaps, and tracks
/// pitch across a melody step without falsely spiking vibrato on a steady pitch jump.
@Test func vocalTracksPitchAcrossRegistersAndDispersesInSilence() {
    let rate = 44_100.0
    for targetHz in [220.0, 440.0, 587.33] {
        let sig = harmonicTone(
            f0: targetHz, seconds: 2.0, rate: rate,
            vibratoHz: 5.8, vibratoSemitones: 0.35,
            syllableHz: 5.0, syllableDepth: 0.55)
        let measured = measureVocal(left: sig, right: sig, rate: rate)
        #expect(measured.meanConfidence > 0.75, "\(targetHz) Hz conf: \(measured.meanConfidence)")
        #expect(
            abs(measured.meanPitchHz - Float(targetHz)) / Float(targetHz) < 0.03,
            "\(targetHz) Hz tracked \(measured.meanPitchHz)")
    }

    // Confidence disperses cleanly in a silence gap.
    let analyzer = LiveAnalyzer(trackers: false)
    let phrase = harmonicTone(
        f0: 330, seconds: 1.5, rate: rate,
        vibratoHz: 6.0, vibratoSemitones: 0.35,
        syllableHz: 5.5, syllableDepth: 0.55)
    phrase.withUnsafeBufferPointer { buf in
        analyzer.addStereo(left: buf, right: buf, sampleRateHz: rate)
    }
    #expect(analyzer.features.vocal.confidence > 0.75)
    analyzer.addSilence(seconds: 1.5)
    #expect(analyzer.features.vocal.confidence < 0.05)
    #expect(analyzer.features.vocal.pitchHz == 0)
    #expect(analyzer.features.vocal.syllable < 0.05)
    #expect(analyzer.features.vocal.vibrato < 0.05)
}

/// Switching from stereo input with strong side energy to mono input at the same sample rate
/// clears stale side power so mono vocal detection is not corrupted.
@Test func switchingFromStereoToMonoAtSameRateClearsSidePower() {
    let rate = 48_000.0
    let analyzer = LiveAnalyzer(trackers: false)
    // Populate `sidePower` with strong out-of-phase vocal-band energy.
    let loudSide = harmonicTone(f0: 330, seconds: 0.5, rate: rate).map { $0 * 2 }
    let inverted = loudSide.map { -$0 }
    loudSide.withUnsafeBufferPointer { left in
        inverted.withUnsafeBufferPointer { right in
            analyzer.addStereo(left: left, right: right, sampleRateHz: rate)
        }
    }
    #expect(analyzer.features.stereo.width > 0.9)

    // Switch to mono at the exact same sample rate with a vocal stand-in.
    let vocal = harmonicTone(
        f0: 330, seconds: 2.0, rate: rate,
        vibratoHz: 6.0, vibratoSemitones: 0.35,
        syllableHz: 5.5, syllableDepth: 0.60)
    vocal.withUnsafeBufferPointer { mono in
        analyzer.add(mono, sampleRateHz: rate)
    }
    #expect(analyzer.features.stereo == .zero)
    #expect(
        analyzer.features.vocal.confidence > 0.80,
        "stale sidePower corrupted mono vocal confidence: \(analyzer.features.vocal.confidence)")
}

/// A sawtooth's first 20 harmonics on `f0`, with `vibratoHz` vibrato of `semitones`: a lead
/// synth or bowed string with vibrato, a voice's cues without a voice.
private func sawtoothVibrato(
    f0: Double, seconds: Double, rate: Double, vibratoHz: Double, semitones: Double
) -> [Float] {
    var phase = 0.0
    return (0..<Int(seconds * rate)).map { index in
        let t = Double(index) / rate
        let hz = f0 * pow(2, semitones * sin(2 * .pi * vibratoHz * t) / 12)
        phase += 2 * .pi * hz / rate
        var sample = 0.0
        for harmonic in 1...20 where Double(harmonic) * hz < rate / 2 {
            sample += sin(phase * Double(harmonic)) / Double(harmonic)
        }
        return Float(0.2 * sample)
    }
}

/// The centre mask (ADR 0320) keeps a bin as loud in both channels, drops one in one channel
/// alone or panned 80 to 20, and keeps one panned 60 to 40; mid and side alike.
@Test func theCentreMaskKeepsTheCentreBinByBin() {
    let mask = CentreMask(bins: 4)
    let left: [Float] = [1, 1, 0.36, 0.64]
    let right: [Float] = [1, 0, 0.16, 0.04]
    mask.apply(
        midPower: [2, 2, 2, 2], sidePower: [1, 1, 1, 1], leftPower: left, rightPower: right)
    #expect(mask.mid == [2, 0, 2, 0])
    #expect(mask.side == [1, 0, 1, 0])
}

/// A centred voice beside a louder instrument with vibrato panned hard left reads as a voice
/// once each bin is weighed by how centred it is (it read 0.006 before the mask), and the
/// instrument alone still reads none.
@Test func aVoiceBesideAHardPannedInstrumentReadsAsAVoice() {
    let rate = 48_000.0
    let seconds = 2.5
    let voice = harmonicTone(
        f0: 330, seconds: seconds, rate: rate, vibratoHz: 6.0, vibratoSemitones: 0.35,
        syllableHz: 5.5, syllableDepth: 0.60)
    let lead = sawtoothVibrato(
        f0: 196, seconds: seconds, rate: rate, vibratoHz: 6.5, semitones: 0.4)
    let beside = measureVocal(left: zip(voice, lead).map { $0 + 2 * $1 }, right: voice, rate: rate)
    #expect(beside.meanConfidence > 0.7, "voice beside the lead: \(beside.meanConfidence)")
    #expect(abs(beside.meanPitchHz - 330) < 10, "voice's pitch: \(beside.meanPitchHz)")
    let silence = [Float](repeating: 0, count: lead.count)
    let alone = measureVocal(left: lead.map { 2 * $0 }, right: silence, rate: rate)
    #expect(alone.maxConfidence < 0.05, "the lead alone: \(alone.maxConfidence)")
}
