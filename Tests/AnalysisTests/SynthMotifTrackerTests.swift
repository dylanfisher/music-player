import Foundation
import Testing

@testable import Analysis

/// Deterministic PRNG for noise fixtures.
private struct NoiseRNG {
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

/// Feeds `samples` hop-by-hop into a fresh `LiveAnalyzer` and calls `onHop` with `(time, synth)`.
private func runSynth(
    _ samples: [Float], rate: Double = 48_000,
    onHop: (Double, SynthFeatures) -> Void
) {
    let analyzer = LiveAnalyzer(trackers: false)
    samples.withUnsafeBufferPointer { all in
        var offset = 0
        while offset < all.count {
            let count = min(LiveAnalyzer.hopSamples, all.count - offset)
            analyzer.add(
                UnsafeBufferPointer(rebasing: all[offset..<offset + count]), sampleRateHz: rate)
            offset += count
            onHop(Double(offset) / rate, analyzer.features.synth)
        }
    }
}

/// Generates a TB-303-style acid sawtooth through a resonant 2-pole state-variable low-pass
/// filter whose cutoff sweeps exponentially from `startCutoffHz` to `endCutoffHz`.
func acidFilterSweep(
    noteHz: Double = 65.41, startCutoffHz: Double, endCutoffHz: Double, q: Double = 8.0,
    seconds: Double, rate: Double = 48_000
) -> [Float] {
    let frames = Int(seconds * rate)
    var out = [Float](repeating: 0, count: frames)
    var sawPhase = 0.0
    var low = 0.0
    var band = 0.0
    let damp = 1.0 / q
    for i in 0..<frames {
        let progress = Double(i) / Double(max(1, frames - 1))
        let cutoff = startCutoffHz * pow(endCutoffHz / startCutoffHz, progress)
        let f = min(0.85, 2 * sin(.pi * cutoff / rate))
        sawPhase += noteHz / rate
        if sawPhase >= 1.0 { sawPhase -= 1.0 }
        let saw = 2.0 * sawPhase - 1.0
        // Two-step oversampled Chamberlin SVF keeps resonance stable up to 4.5 kHz.
        for _ in 0..<2 {
            let halfF = f * 0.5
            low += halfF * band
            let high = saw - low - damp * band
            band += halfF * high
        }
        out[i] = Float(0.08 * low)
    }
    return out
}

/// A line of 16ths at 125 BPM, each a sawtooth whose resonant filter falls from its accent's
/// height to `closedHz` within the note, as a TB-303's envelope does. `opening` scales both by how
/// far into the line, 0 to 1, a note is, as a hand on the cutoff does.
func acidLine(
    seconds: Double, rate: Double = 48_000, closedHz: Double = 300,
    opening: (Double) -> Double = { _ in 1 }
) -> [Float] {
    let note = 60.0 / 125 / 4
    let peaks = [1_800.0, 2_600, 1_400, 3_200]
    let keys = [65.41, 65.41, 77.78, 65.41, 98.0]
    var line: [Float] = []
    for index in 0..<Int(seconds / note) {
        let open = opening(Double(index) * note / seconds)
        line += acidFilterSweep(
            noteHz: keys[index % keys.count], startCutoffHz: peaks[index % peaks.count] * open,
            endCutoffHz: closedHz * open, q: 9, seconds: note, rate: rate)
    }
    return line
}

/// Notes of a struck string, each a new pitch, four a second: partials that ring where they are
/// and die away.
func jumpingPiano(seconds: Double, rate: Double = 48_000) -> [Float] {
    let keys = [60, 67, 72, 64, 79, 55, 76, 69]
    let note = 0.25
    return (0..<Int(seconds * rate)).map { index in
        let time = Double(index) / rate
        let place = Int(time / note)
        let hz = 440 * pow(2, Double(keys[place % keys.count] - 69) / 12)
        let since = time - Double(place) * note
        return Float(
            (1...6).reduce(0.0) { sum, partial in
                sum + sin(2 * .pi * hz * Double(partial) * since) / Double(partial * partial)
            } * 0.3 * exp(-6 * since) * min(since / 0.004, 1))
    }
}

/// A line whose filter glides through each note reads as an acid line; a resonant tone held still,
/// a struck piano that jumps from note to note and one filter left where it is don't, though each
/// is as resonant (ADR 0631). Fails if the resonance alone is the reading, or a jump counts as
/// travel.
@Test func theAcidLineIsTheResonanceByHowFarItTravels() {
    /// The mean of the reading and of the resonance from 4 s on.
    func read(_ samples: [Float]) -> (heard: Float, resonance: Float, travel: Float) {
        var sums = SIMD4<Float>.zero
        runSynth(samples, rate: 48_000) { time, synth in
            guard time >= 4 else { return }
            sums += SIMD4(synth.acidHeardShare, synth.acidResonance, synth.acidTravel, 1)
        }
        return (sums.x / sums.w, sums.y / sums.w, sums.z / sums.w)
    }
    let line = read(acidLine(seconds: 12))
    let still = read(
        (0..<12 * 48_000).map { Float(0.3 * sin(2 * .pi * 880 * Double($0) / 48_000)) })
    let piano = read(jumpingPiano(seconds: 12))
    let parked = read(acidFilterSweep(startCutoffHz: 900, endCutoffHz: 900, q: 9, seconds: 12))
    #expect(line.heard > 0.5, "\(line)")
    #expect(still.heard < 0.02 && still.resonance > 0.5, "\(still)")
    #expect(piano.heard < 0.1 && piano.resonance > 0.5, "\(piano)")
    #expect(parked.heard < 0.02, "\(parked)")
}

/// A resonant low-to-high TB-303 filter sweep tracks rising `acidFrequency`, high `acidResonance`,
/// and positive `acidSweepVelocity`; a high-to-low sweep yields negative `acidSweepVelocity`.
@Test func resonantFilterSweepTracksFrequencyResonanceAndVelocity() {
    let rate = 48_000.0
    let upSamples = acidFilterSweep(
        startCutoffHz: 300, endCutoffHz: 3_400, q: 9.0, seconds: 2.0, rate: rate)

    var earlyFreqs: [Float] = []
    var lateFreqs: [Float] = []
    var midResonances: [Float] = []
    var midVelocities: [Float] = []
    runSynth(upSamples, rate: rate) { time, synth in
        if time >= 0.25 && time <= 0.50 { earlyFreqs.append(synth.acidFrequency) }
        if time >= 1.50 && time <= 1.85 { lateFreqs.append(synth.acidFrequency) }
        if time >= 0.35 && time <= 1.75 {
            midResonances.append(synth.acidResonance)
            midVelocities.append(synth.acidSweepVelocity)
        }
    }
    let earlyMean = earlyFreqs.reduce(0, +) / Float(max(1, earlyFreqs.count))
    let lateMean = lateFreqs.reduce(0, +) / Float(max(1, lateFreqs.count))
    let meanRes = midResonances.reduce(0, +) / Float(max(1, midResonances.count))
    let meanVel = midVelocities.reduce(0, +) / Float(max(1, midVelocities.count))

    #expect(earlyMean < 0.35, "early acid frequency: \(earlyMean)")
    #expect(lateMean > 0.68, "late acid frequency: \(lateMean)")
    #expect(lateMean - earlyMean > 0.45, "frequency rise: \(earlyMean) -> \(lateMean)")
    #expect(meanRes > 0.55, "mean acid resonance: \(meanRes)")
    #expect(meanVel > 0.25, "upward sweep velocity: \(meanVel)")

    let downSamples = acidFilterSweep(
        startCutoffHz: 3_400, endCutoffHz: 300, q: 9.0, seconds: 2.0, rate: rate)
    var downVelocities: [Float] = []
    runSynth(downSamples, rate: rate) { time, synth in
        if time >= 0.35 && time <= 1.75 {
            downVelocities.append(synth.acidSweepVelocity)
        }
    }
    let meanDownVel = downVelocities.reduce(0, +) / Float(max(1, downVelocities.count))
    #expect(meanDownVel < -0.25, "downward sweep velocity: \(meanDownVel)")
}

/// Repeating 4-beat alternating synth tones over a soft ambient pad produce high
/// `motifConfidence`, track each note's normalized frequency, and fire `motifChanged` pulses on
/// every note transition.
@Test func repeatingFourBeatSynthMotifTracksConfidenceFrequencyAndChanges() {
    let rate = 48_000.0
    let segmentSeconds = 2.0  // 4 beats at 120 BPM
    let notes = [440.0, 659.25, 440.0, 659.25]
    let totalSeconds = segmentSeconds * Double(notes.count)
    let frames = Int(totalSeconds * rate)
    var samples = [Float](repeating: 0, count: frames)

    // Soft ambient chord pad underneath.
    let padFreqs = [196.0, 246.94, 293.66]
    for i in 0..<frames {
        let t = Double(i) / rate
        var pad = 0.0
        for hz in padFreqs { pad += 0.03 * sin(2 * .pi * hz * t) }
        let seg = min(notes.count - 1, Int(t / segmentSeconds))
        let localT = t - Double(seg) * segmentSeconds
        let fade = min(1.0, localT / 0.02, (segmentSeconds - localT) / 0.02)
        let lead = 0.30 * fade * sin(2 * .pi * notes[seg] * t)
        samples[i] = Float(pad + lead)
    }

    var steadyConf: [Float] = []
    var steadyRes: [Float] = []
    var seg0Freqs: [Float] = []
    var seg1Freqs: [Float] = []
    var changeTimes: [Double] = []
    var lastChanged: Float = 0

    runSynth(samples, rate: rate) { time, synth in
        if time >= 0.5 && time <= totalSeconds - 0.1 {
            steadyConf.append(synth.motifConfidence)
            steadyRes.append(synth.motifResonance)
        }
        if time >= 0.8 && time <= 1.8 { seg0Freqs.append(synth.motifFrequency) }
        if time >= 2.8 && time <= 3.8 { seg1Freqs.append(synth.motifFrequency) }
        if synth.motifChanged == 1 && lastChanged < 1 {
            changeTimes.append(time)
        }
        lastChanged = synth.motifChanged
    }

    let meanConf = steadyConf.reduce(0, +) / Float(max(1, steadyConf.count))
    let meanRes = steadyRes.reduce(0, +) / Float(max(1, steadyRes.count))
    let freq0 = seg0Freqs.reduce(0, +) / Float(max(1, seg0Freqs.count))
    let freq1 = seg1Freqs.reduce(0, +) / Float(max(1, seg1Freqs.count))
    let expected0 = Float(log2(440.0 / 150.0) / log2(5_000.0 / 150.0))
    let expected1 = Float(log2(659.25 / 150.0) / log2(5_000.0 / 150.0))

    #expect(meanConf > 0.70, "motif mean confidence: \(meanConf)")
    #expect(meanRes > 0.70, "motif mean resonance: \(meanRes)")
    #expect(abs(freq0 - expected0) < 0.03, "440 Hz norm: \(freq0) vs \(expected0)")
    #expect(abs(freq1 - expected1) < 0.03, "659 Hz norm: \(freq1) vs \(expected1)")
    #expect(changeTimes.count == 3, "expected 3 note changes, got \(changeTimes)")
    for (actual, expected) in zip(changeTimes, [2.0, 4.0, 6.0]) {
        #expect(
            actual >= expected && actual <= expected + 0.35,
            "change at \(actual) s vs expected ~\(expected) s")
    }
}

/// Broadband white noise and bare low kick drums keep acid and motif features near 0.
@Test func broadbandNoiseAndBareKicksStayNearZero() {
    let rate = 48_000.0
    var rng = NoiseRNG(state: 0xABCD_EF01)
    let white = (0..<Int(2.5 * rate)).map { _ in 0.25 * rng.nextFloat() }
    var maxNoiseAcidRes: Float = 0
    var maxNoiseVel: Float = 0
    var maxNoiseMotif: Float = 0
    var maxNoiseChange: Float = 0
    runSynth(white, rate: rate) { _, synth in
        maxNoiseAcidRes = max(maxNoiseAcidRes, synth.acidResonance)
        maxNoiseVel = max(maxNoiseVel, abs(synth.acidSweepVelocity))
        maxNoiseMotif = max(maxNoiseMotif, synth.motifConfidence)
        maxNoiseChange = max(maxNoiseChange, synth.motifChanged)
    }
    #expect(maxNoiseAcidRes < 0.12, "white noise acidResonance: \(maxNoiseAcidRes)")
    #expect(maxNoiseVel < 0.05, "white noise acidSweepVelocity: \(maxNoiseVel)")
    #expect(maxNoiseMotif < 0.05, "white noise motifConfidence: \(maxNoiseMotif)")
    #expect(maxNoiseChange == 0, "white noise motifChanged: \(maxNoiseChange)")

    // Bare 128 BPM kick drum loop (50–110 Hz).
    var kicks = [Float](repeating: 0, count: Int(3.0 * rate))
    let beat = 60.0 / 128.0
    var t = 0.2
    while t < 2.8 {
        let start = Int(t * rate)
        let end = min(kicks.count, start + Int(0.5 * rate))
        for i in start..<end {
            let local = Double(i - start) / rate
            let phase = 2 * .pi * (50 * local + 60 * 0.03 * (1 - exp(-local / 0.03)))
            kicks[i] += Float(0.8 * exp(-local / 0.08) * sin(phase))
        }
        t += beat
    }
    var maxKickAcidRes: Float = 0
    var maxKickMotif: Float = 0
    var maxKickChange: Float = 0
    runSynth(kicks, rate: rate) { _, synth in
        maxKickAcidRes = max(maxKickAcidRes, synth.acidResonance)
        maxKickMotif = max(maxKickMotif, synth.motifConfidence)
        maxKickChange = max(maxKickChange, synth.motifChanged)
    }
    #expect(maxKickAcidRes < 0.05, "bare kick acidResonance: \(maxKickAcidRes)")
    #expect(maxKickMotif < 0.05, "bare kick motifConfidence: \(maxKickMotif)")
    #expect(maxKickChange == 0, "bare kick motifChanged: \(maxKickChange)")
}

/// A 2.5 s silent gap between two motif notes lets confidence decay to 0 for display gating yet
/// preserves motif memory so the returning shifted note still fires `motifChanged` and snaps its
/// frequency cleanly.
@Test func motifChangedFiresAcrossTwoAndAHalfSecondSilentGap() {
    let rate = 48_000.0
    let totalSeconds = 4.5
    let frames = Int(totalSeconds * rate)
    var samples = [Float](repeating: 0, count: frames)
    for i in 0..<Int(1.0 * rate) {
        let t = Double(i) / rate
        let fade = min(1.0, t / 0.02, (1.0 - t) / 0.02)
        samples[i] = Float(0.30 * fade * sin(2 * .pi * 440.0 * t))
    }
    // 2.5 s silence from 1.0 s to 3.5 s, then 659.25 Hz from 3.5 s to 4.5 s.
    for i in Int(3.5 * rate)..<frames {
        let t = Double(i) / rate
        let local = t - 3.5
        let fade = min(1.0, local / 0.02, (1.0 - local) / 0.02)
        samples[i] = Float(0.30 * fade * sin(2 * .pi * 659.25 * t))
    }

    var minGapConfidence: Float = 1
    var firedAtReentry = false
    var reentryFreq: Float = 0
    runSynth(samples, rate: rate) { time, synth in
        if time >= 3.0 && time <= 3.45 {
            minGapConfidence = min(minGapConfidence, synth.motifConfidence)
        }
        if time >= 3.5 && synth.motifChanged == 1 {
            firedAtReentry = true
            reentryFreq = synth.motifFrequency
        }
    }
    let expectedSecond = Float(log2(659.25 / 150.0) / log2(5_000.0 / 150.0))
    #expect(minGapConfidence == 0, "expected confidence to decay to 0 in 2.5 s gap")
    #expect(firedAtReentry, "expected motifChanged to fire across 2.5 s gap")
    #expect(abs(reentryFreq - expectedSecond) < 0.03, "snapped freq: \(reentryFreq)")
}
