import Foundation
import Testing

@testable import Analysis

/// Deterministic PRNG for high-passed hat bursts.
private struct HatRNG {
    var state: UInt64

    mutating func nextDouble() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        let unit = Double(z >> 40) / Double(1 << 24)
        return unit * 2 - 1
    }
}

/// Adds a crisp high-passed hi-hat burst (dominated by 5–14 kHz) at `seconds`.
private func addHat(
    to samples: inout [Float], at seconds: Double, rate: Double, gain: Double,
    decaySeconds: Double = 0.015, rng: inout HatRNG
) {
    let start = max(0, Int(seconds * rate))
    let length = Int(decaySeconds * 5 * rate)
    let end = min(samples.count, start + length)
    guard start < end else { return }
    // Second-order differencing strongly favors 6–14 kHz over lows and mids.
    var prev1 = 0.0
    var prev2 = 0.0
    for i in start..<end {
        let t = Double(i - start) / rate
        let white = rng.nextDouble()
        let hp = (white - 2 * prev1 + prev2) * 0.25
        prev2 = prev1
        prev1 = white
        samples[i] += Float(gain * exp(-t / decaySeconds) * hp)
    }
}

/// Adds a pure low kick drum (110 Hz falling to 50 Hz) at `seconds`.
private func addKick(to samples: inout [Float], at seconds: Double, rate: Double, gain: Double) {
    let start = max(0, Int(seconds * rate))
    let end = min(samples.count, start + Int(0.5 * rate))
    guard start < end else { return }
    for i in start..<end {
        let t = Double(i - start) / rate
        let phase = 2 * .pi * (50 * t + 60 * 0.03 * (1 - exp(-t / 0.03)))
        samples[i] += Float(gain * exp(-t / 0.08) * sin(phase))
    }
}

/// Feeds `samples` hop-by-hop into a fresh `LiveAnalyzer` and calls `onHop` with `(time, accents)`.
private func runAccents(
    _ samples: [Float], rate: Double = 48_000,
    onHop: (Double, AccentFeatures) -> Void
) {
    let analyzer = LiveAnalyzer(trackers: false)
    samples.withUnsafeBufferPointer { all in
        var offset = 0
        while offset < all.count {
            let count = min(LiveAnalyzer.hopSamples, all.count - offset)
            analyzer.add(
                UnsafeBufferPointer(rebasing: all[offset..<offset + count]), sampleRateHz: rate)
            offset += count
            onHop(Double(offset) / rate, analyzer.features.accents)
        }
    }
}

/// Steady 8th-note (4/s) and 16th-note (8/s) hi-hat patterns track their rate accurately and keep
/// accent strength low when every hit has equal level.
@Test(arguments: [(4.0, "8th"), (8.0, "16th")])
func steadyHiHatsTrackRateWithLowAccentStrength(hitsPerSecond: Double, label: String) {
    let rate = 48_000.0
    let seconds = 3.5
    var samples = [Float](repeating: 0, count: Int(seconds * rate))
    var rng = HatRNG(state: 0x1122_3344)
    let step = 1.0 / hitsPerSecond
    var t = 0.2
    while t < seconds - 0.1 {
        addHat(to: &samples, at: t, rate: rate, gain: 0.25, rng: &rng)
        t += step
    }

    var pulseFires = 0
    var steadyRates: [Float] = []
    var steadyAccents: [Float] = []
    runAccents(samples, rate: rate) { time, accents in
        if accents.hiHatPulse == 1 { pulseFires += 1 }
        if time >= 1.8 {
            steadyRates.append(accents.hiHatRate)
            steadyAccents.append(accents.accentStrength)
        }
    }
    let meanRate = steadyRates.reduce(0, +) / Float(max(1, steadyRates.count))
    let maxAccent = steadyAccents.max() ?? 0
    let expectedHits = Int((seconds - 0.3) * hitsPerSecond)
    #expect(abs(pulseFires - expectedHits) <= 2, "\(label): fired \(pulseFires) vs \(expectedHits)")
    #expect(
        abs(meanRate - Float(hitsPerSecond)) < 0.8,
        "\(label): mean rate \(meanRate) vs \(hitsPerSecond)")
    #expect(maxAccent < 0.20, "\(label): steady hats had max accent \(maxAccent)")
}

/// Accenting every 4th or 8th hi-hat hit spikes `accentStrength` on the accented hits while
/// keeping unaccented background ticks low.
@Test(arguments: [4, 8])
func periodicAccentedHatsSpikeAccentStrength(period: Int) {
    let rate = 48_000.0
    let seconds = 4.0
    var samples = [Float](repeating: 0, count: Int(seconds * rate))
    var rng = HatRNG(state: 0x5566_7788)
    let step = 0.125  // 16th notes at 120 BPM (8 hits/sec)
    var hitIndex = 0
    var accentedTimes: [Double] = []
    var regularTimes: [Double] = []
    var t = 0.2
    while t < seconds - 0.1 {
        let isAccented = hitIndex > 0 && hitIndex.isMultiple(of: period)
        if isAccented {
            addHat(to: &samples, at: t, rate: rate, gain: 0.72, decaySeconds: 0.035, rng: &rng)
            if t >= 1.2 { accentedTimes.append(t) }
        } else {
            addHat(to: &samples, at: t, rate: rate, gain: 0.20, decaySeconds: 0.012, rng: &rng)
            if t >= 1.2 { regularTimes.append(t) }
        }
        hitIndex += 1
        t += step
    }

    var history: [(time: Double, accents: AccentFeatures)] = []
    runAccents(samples, rate: rate) { time, accents in
        history.append((time, accents))
    }

    func peakAccent(near target: Double) -> Float {
        history.filter { $0.time >= target && $0.time <= target + 0.05 }
            .map(\.accents.accentStrength).max() ?? 0
    }

    let accentedPeaks = accentedTimes.map(peakAccent)
    let regularPeaks = regularTimes.map(peakAccent)
    let meanAccented = accentedPeaks.reduce(0, +) / Float(max(1, accentedPeaks.count))
    let meanRegular = regularPeaks.reduce(0, +) / Float(max(1, regularPeaks.count))
    #expect(meanAccented > 0.70, "every-\(period) accented mean: \(meanAccented)")
    #expect(meanRegular < 0.25, "every-\(period) regular mean: \(meanRegular)")
    #expect(meanAccented - meanRegular > 0.50, "separation: \(meanAccented) vs \(meanRegular)")
}

/// Silence and a bass-only kick loop with no hats produce zero hi-hat pulses, rate, and accents.
@Test func silenceAndBareKicksProduceNoHiHatAccents() {
    let rate = 48_000.0
    let silence = [Float](repeating: 0, count: Int(2.0 * rate))
    var maxSilencePulse: Float = 0
    var maxSilenceRate: Float = 0
    var maxSilenceAccent: Float = 0
    runAccents(silence, rate: rate) { _, accents in
        maxSilencePulse = max(maxSilencePulse, accents.hiHatPulse)
        maxSilenceRate = max(maxSilenceRate, accents.hiHatRate)
        maxSilenceAccent = max(maxSilenceAccent, accents.accentStrength)
    }
    #expect(maxSilencePulse == 0)
    #expect(maxSilenceRate == 0)
    #expect(maxSilenceAccent == 0)

    // 128 BPM bass-only kick loop for 3 seconds.
    var kicks = [Float](repeating: 0, count: Int(3.0 * rate))
    let beat = 60.0 / 128.0
    var t = 0.2
    while t < 2.8 {
        addKick(to: &kicks, at: t, rate: rate, gain: 0.8)
        t += beat
    }
    var maxKickPulse: Float = 0
    var maxKickRate: Float = 0
    var maxKickAccent: Float = 0
    runAccents(kicks, rate: rate) { _, accents in
        maxKickPulse = max(maxKickPulse, accents.hiHatPulse)
        maxKickRate = max(maxKickRate, accents.hiHatRate)
        maxKickAccent = max(maxKickAccent, accents.accentStrength)
    }
    #expect(maxKickPulse == 0, "bare kick pulse: \(maxKickPulse)")
    #expect(maxKickRate == 0, "bare kick rate: \(maxKickRate)")
    #expect(maxKickAccent == 0, "bare kick accent: \(maxKickAccent)")
}
