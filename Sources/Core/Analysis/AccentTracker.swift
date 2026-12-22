import Accelerate
import Foundation

/// Live hi-hat and high-frequency percussive accent features for one frame (ADR 0261).
public struct AccentFeatures: Sendable, Equatable {
    /// Sharp pulse (0 to 1) firing on high-frequency percussive transients (5–14 kHz).
    public var hiHatPulse: Float
    /// Recent high-frequency percussive hit rate in hits per second.
    public var hiHatRate: Float
    /// How much the latest hit stood out above recent high-band hits (0 to 1), decaying after.
    public var accentStrength: Float

    public static let zero = AccentFeatures(hiHatPulse: 0, hiHatRate: 0, accentStrength: 0)

    /// The rate, in hits a second, from which the hats are a layer of their own: under the 2 a
    /// second of offbeat hats at 120 BPM, which measured 2.0 on the tenth of PCB's "Delay
    /// Offset" with hats, so offbeat hats count down to 105 BPM.
    package static let layerHatRate: Float = 1.75
    /// The rate the hats' course reads as 1 (ADR 0504): sixteenths at 180 BPM.
    static let fullHatRate: Float = 12

    /// The rate, 0 to 1, as the map stores its course and the director reads it live.
    package var hatShare: Float { min(hiHatRate / Self.fullHatRate, 1) }
}

/// Tracks sharp high-frequency percussive transients (5–14 kHz) and periodic accent strength
/// from each hop's power spectrum (ADR 0261). Buffers are allocated once; per-hop updates
/// allocate nothing.
final class AccentTracker {
    /// Frequency band dominated by closed/open hi-hats, rides, and crisp claps.
    static let bandRangeHz = 5_000.0...14_000.0
    /// Minimum high-band power ratio (-65 dB under full-scale sine) to trigger a hit.
    private static let floorPowerRatio: Float = 3.16e-7
    /// Minimum normalized high-band flux and adaptive ratio above recent mean flux.
    private static let minimumFlux: Float = 0.035
    private static let thresholdRatio: Float = 1.65
    /// Refractory period between hits (~22 hits/sec ceiling, covering 16th hats at 174 BPM+).
    private static let refractorySeconds = 0.045
    /// Window over which `hiHatRate` counts recent hits.
    static let rateWindowSeconds = 1.5
    private static let maxHitHistory = 64
    private static let strengthHistoryCount = 12

    private var highBins = 1..<1
    private var previousHighScaled: [Float]
    private var hopSeconds = 0.0
    private var elapsedSeconds = 0.0
    private var meanFlux: Float = 0
    private var fluxFollow: Float = 0
    private var pulseDecay: Float = 0
    private var accentDecay: Float = 0
    private var rateFollow: Float = 0
    private var refractoryHops = 0
    private var quietHops = 0
    private var peakFollowHops = 0
    private var activeHitPeakAmp: Float = 0
    private var activeHitBaseline: Float = 0
    private var lastStrengthIndex = -1

    /// Fixed-capacity ring buffers and scratch array (zero per-hop allocation).
    private var hitTimes = [Double](repeating: -1, count: maxHitHistory)
    private var hitTimeWrite = 0
    private var hitStrengths = [Float](repeating: 0, count: strengthHistoryCount)
    private var strengthWrite = 0
    private var strengthCount = 0
    private var sortScratch = [Float](repeating: 0, count: strengthHistoryCount)

    private(set) var features = AccentFeatures.zero

    init(fftPoints: Int = LiveAnalyzer.points) {
        previousHighScaled = [Float](repeating: 0, count: fftPoints / 2)
    }

    func configure(sampleRateHz: Double, fftPoints: Int, hopSamples: Int) {
        let bins = fftPoints / 2
        if previousHighScaled.count != bins {
            previousHighScaled = [Float](repeating: 0, count: bins)
        }
        let binHz = sampleRateHz / Double(fftPoints)
        let nyquistLimit = max(Self.bandRangeHz.lowerBound, sampleRateHz * 0.5 - binHz)
        let upperHz = min(Self.bandRangeHz.upperBound, nyquistLimit)
        let first = max(1, Int((Self.bandRangeHz.lowerBound / binHz).rounded(.up)))
        let end = min(bins, Int((upperHz / binHz).rounded(.up)))
        highBins = first..<max(first, end)

        hopSeconds = Double(hopSamples) / sampleRateHz
        func follow(_ seconds: Double) -> Float { Float(exp(-hopSeconds / seconds)) }
        fluxFollow = follow(0.35)
        pulseDecay = follow(0.075)
        accentDecay = follow(0.085)
        rateFollow = follow(0.15)
        refractoryHops = max(1, Int((Self.refractorySeconds / hopSeconds).rounded(.up)))
        reset()
    }

    func reset() {
        previousHighScaled.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        hitTimes.withUnsafeMutableBufferPointer { $0.update(repeating: -1) }
        hitStrengths.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        elapsedSeconds = 0
        meanFlux = 0
        quietHops = 0
        peakFollowHops = 0
        activeHitPeakAmp = 0
        activeHitBaseline = 0
        lastStrengthIndex = -1
        hitTimeWrite = 0
        strengthWrite = 0
        strengthCount = 0
        features = .zero
    }

    /// Processes one hop's mid power spectrum (`fftPoints / 2` bins).
    func update(power: UnsafeBufferPointer<Float>, fullScalePower: Float) {
        guard !highBins.isEmpty, fullScalePower > 0 else { return }
        elapsedSeconds += hopSeconds

        var highPower: Float = 0
        vDSP_sve(
            power.baseAddress! + highBins.lowerBound, 1, &highPower,
            vDSP_Length(highBins.count))
        let highRatio = highPower / fullScalePower
        let highAmp = sqrt(max(highRatio, 0))

        var fluxSum: Float = 0
        previousHighScaled.withUnsafeMutableBufferPointer { prev in
            for bin in highBins {
                let scaled = LiveAnalyzer.scaled(power[bin] / fullScalePower)
                let rise = scaled - prev[bin]
                if rise > 0 { fluxSum += rise }
                prev[bin] = scaled
            }
        }
        let highFlux = fluxSum / Float(highBins.count)
        let threshold = max(Self.minimumFlux, meanFlux * Self.thresholdRatio)

        if highRatio > Self.floorPowerRatio && highFlux > threshold && quietHops == 0 {
            features.hiHatPulse = 1
            quietHops = refractoryHops
            hitTimes[hitTimeWrite] = elapsedSeconds
            hitTimeWrite = (hitTimeWrite + 1) % Self.maxHitHistory

            let hitStrength = highAmp
            activeHitPeakAmp = hitStrength
            peakFollowHops = 3
            if strengthCount >= 3 {
                activeHitBaseline = medianStrength()
                let ratio = hitStrength / max(activeHitBaseline, 1e-5)
                features.accentStrength = smoothstep(1.35, 2.20, ratio)
            } else {
                activeHitBaseline = 0
                features.accentStrength = 0
            }
            lastStrengthIndex = strengthWrite
            hitStrengths[strengthWrite] = hitStrength
            strengthWrite = (strengthWrite + 1) % Self.strengthHistoryCount
            strengthCount = min(strengthCount + 1, Self.strengthHistoryCount)
        } else {
            features.hiHatPulse *= pulseDecay
            if peakFollowHops > 0 {
                peakFollowHops -= 1
                if highAmp > activeHitPeakAmp {
                    activeHitPeakAmp = highAmp
                    if lastStrengthIndex >= 0 {
                        hitStrengths[lastStrengthIndex] = activeHitPeakAmp
                    }
                    if activeHitBaseline > 0 {
                        let ratio = activeHitPeakAmp / max(activeHitBaseline, 1e-5)
                        features.accentStrength = max(
                            features.accentStrength * accentDecay,
                            smoothstep(1.35, 2.20, ratio))
                    }
                } else {
                    features.accentStrength *= accentDecay
                }
            } else {
                features.accentStrength *= accentDecay
            }
            quietHops = max(0, quietHops - 1)
        }

        meanFlux = meanFlux * fluxFollow + highFlux * (1 - fluxFollow)

        // Count hits within the trailing rate window.
        let cutoff = elapsedSeconds - Self.rateWindowSeconds
        var recentHits = 0
        for i in 0..<Self.maxHitHistory {
            let t = hitTimes[i]
            if t >= 0 && t > cutoff { recentHits += 1 }
        }
        let windowSpan = max(0.5, min(elapsedSeconds, Self.rateWindowSeconds))
        let targetRate = recentHits > 0 ? Float(recentHits) / Float(windowSpan) : 0
        features.hiHatRate = targetRate + (features.hiHatRate - targetRate) * rateFollow
        if recentHits == 0 && features.hiHatRate < 0.05 { features.hiHatRate = 0 }
    }

    /// Median of the stored recent hit strengths using an insertion sort on `sortScratch`.
    private func medianStrength() -> Float {
        let count = strengthCount
        for i in 0..<count { sortScratch[i] = hitStrengths[i] }
        for i in 1..<count {
            let value = sortScratch[i]
            var j = i - 1
            while j >= 0 && sortScratch[j] > value {
                sortScratch[j + 1] = sortScratch[j]
                j -= 1
            }
            sortScratch[j + 1] = value
        }
        return sortScratch[count / 2]
    }
}
