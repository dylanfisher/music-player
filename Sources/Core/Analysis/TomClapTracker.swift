import Foundation

/// Toms and claps, from the live analysis's spectrum and samples every hop (ADR 0475), beside
/// `DrumTracker`'s kick, snare and hat, which it leaves as they are.
///
/// A tom is a rise of the 70 to 330 Hz band, above most of the kick's, that holds a clear
/// tone: judged `judgeSeconds` after its peak, or at the next tom's onset, its envelope falls
/// slower than `fastestFall` (a snare's body dies within a tenth of a second) and faster than
/// `slowestFall` (a held bass note doesn't fall), its pitch holds `heldPitch` of itself (a
/// kick's sweep falls out of the band), and the noise band rose by less than `noiseRise` with
/// it (a snare's does). Its pitch is the band's peak bin, interpolated, and it steps from the
/// last tom's within `runSeconds`. Toms closer than `leastJudgeSeconds` are read as one.
///
/// A clap is a burst of noise with a ragged attack: the samples' first difference, which
/// keeps the highs, read in blocks of about 1.5 ms, falls back and rises again `leastFlams`
/// times within `flamSeconds`, and the body under it (`DrumTracker.bodyHz`) holds less than
/// `bodyShare` of the noise band's power. A snare's noise strikes once and its tone body is
/// strong, so a snare is never a clap. Values in, values out; its buffers are made once.
package struct TomClapTracker {
    static let tomHz = 70.0...330.0
    /// A tom's pitch lies here: a kick's sweep starts higher but falls under the floor.
    static let tomPitchHz: ClosedRange<Float> = 75...320
    /// A tom's onset: the power each of the band's bins gains over its most from
    /// `windowHops` to `recentHops` hops back, before the new hit entered the window, summed,
    /// at least `freshShare` of those mosts' sum, and the band's level `leastOver` over its
    /// resting level (10.5 dB on the 0-to-1 dB scale). Toms ringing together beat in the
    /// band's few wide bins; a bin's most over a few hops, its envelope, rides over the
    /// beating, where a new tone's bins rise over theirs.
    static let freshShare: Float = 0.5
    static let windowHops = LiveAnalyzer.points / LiveAnalyzer.hopSamples
    static let recentHops = 2 * windowHops + 2
    static let leastOver: Float = 0.15
    /// The resting level rises over `restSeconds` and falls over `restFall`, so it sits under
    /// the hits.
    static let restSeconds: Float = 1
    static let restFall: Float = 0.05
    /// A tom is judged this long after its peak, or at the next onset if it is this old.
    static let judgeSeconds: Float = 0.1
    static let leastJudgeSeconds: Float = 0.06
    /// A tom's fall a second on the 0-to-1 dB scale: about 5 to 60 dB a second.
    static let slowestFall: Float = 0.07
    static let fastestFall: Float = 0.85
    /// The least share of its pitch a tom holds when judged.
    static let heldPitch: Float = 0.8
    /// How far the noise band may rise over its resting level with a tom.
    static let noiseRise: Float = 0.25
    /// A tom's level over its resting level at which its strength is whole.
    static let fullTom: Float = 0.4
    /// A tom within this of the last is the next of a run, its pitch stepping from the last.
    package static let runSeconds: Float = 1
    /// A tom or a clap within this of the last is the same one read again.
    package static let againSeconds: Float = 0.05

    /// The samples a clap's envelope block takes.
    static let blockSamples = 64
    /// A burst starts when a block's high energy stands `burstOver` over the resting level and
    /// at least at `quietBlock`, both on the 0-to-1 dB scale.
    static let burstOver: Float = 0.15
    static let quietBlock: Float = 0.2
    /// A flam ends when the energy falls under `dipShare` of its peak, and the next starts
    /// when it climbs `climb` times over the low since, to `nextShare` of the last peak.
    static let dipShare: Float = 0.3
    static let climb: Float = 4
    static let nextShare: Float = 0.25
    static let leastFlams = 3
    static let flamSeconds: Float = 0.035
    /// After a burst, the next waits this long.
    static let burstQuietSeconds: Float = 0.1
    /// The most of the noise band's power the body may hold under a clap.
    static let bodyShare: Float = 0.5
    /// A clap's peak over its resting level at which its strength is whole.
    static let fullClap: Float = 0.4

    /// A tom heard, not yet judged.
    struct Heard {
        var age: Float = 0
        var sincePeak: Float = 0
        var peak: Float
        var rest: Float
        var pitchHz: Float
        /// The pitch the hop before the judging, 0 where the band's peak is a lower sound's
        /// edge: a kick's sweep falls out of the band, a tom's pitch holds.
        var heldHz: Float = 0
        var noise: Float
    }

    /// A clap's burst being read.
    struct Burst {
        var age: Float = 0
        var flams = 1
        var peak: Float
        var low: Float
        var most: Float
        var dipped = false
        var rest: Float
    }

    private let tomBins: Range<Int>
    private let bodyBins: Range<Int>
    private let noiseBins: Range<Int>
    private let binHz: Float
    private let hopSeconds: Float
    private let blockSeconds: Float
    /// Each tom bin's power the last `recentHops + 1` hops, a row a hop, with `levels`.
    private var tomPowers: [Float]
    private var level: Float = 0
    /// The band's level the last `recentHops + 1` hops, a ring, and the slot of the newest.
    private var levels = [Float](repeating: 0, count: recentHops + 1)
    private var levelNewest = 0
    private var rest: Float?
    private var noiseRest: Float?
    private var noiseLevel: Float = 0
    private var heard: Heard?
    private var sinceTom = Float.infinity
    private var lastPitchHz: Float = 0
    private var blockRest: Float?
    private var burst: Burst?
    private var burstQuiet: Float = 0
    private var lastSample: Float = 0

    init(
        rateHz: Double, points: Int = LiveAnalyzer.points, hopSamples: Int = LiveAnalyzer.hopSamples
    ) {
        let binHz = rateHz / Double(points)
        func bins(_ range: ClosedRange<Double>) -> Range<Int> {
            let first = max(1, Int((range.lowerBound / binHz).rounded()))
            return
                first..<max(
                    first + 1, min(points / 2, Int((range.upperBound / binHz).rounded()) + 1))
        }
        tomBins = bins(Self.tomHz)
        bodyBins = bins(DrumTracker.bodyHz)
        noiseBins = bins(DrumTracker.burstHz)
        self.binHz = Float(binHz)
        hopSeconds = Float(Double(hopSamples) / rateHz)
        blockSeconds = Float(Double(Self.blockSamples) / rateHz)
        tomPowers = [Float](repeating: 0, count: tomBins.count * (Self.recentHops + 1))
    }

    /// Hears one hop: `samples`, the hop's newest, and `spectrum`, the power spectrum of the
    /// window ending with them as `PowerSpectrum` gives it. Writes a tom or a clap judged now
    /// into `reading`.
    mutating func advance(
        samples: UnsafeBufferPointer<Float>, spectrum: UnsafeBufferPointer<Float>,
        fullScalePower: Float, into reading: inout DrumReading
    ) {
        stepTom(spectrum, fullScalePower, &reading)
        stepClap(samples, spectrum, &reading)
    }

    // MARK: - Toms

    private mutating func stepTom(
        _ spectrum: UnsafeBufferPointer<Float>, _ full: Float, _ reading: inout DrumReading
    ) {
        sinceTom += hopSeconds
        let width = tomBins.count
        levelNewest = (levelNewest + 1) % levels.count
        var sum: Float = 0
        var held: Float = 0
        var fresh: Float = 0
        for (row, bin) in tomBins.enumerated() {
            let power = spectrum[bin]
            var most: Float = 0
            for back in Self.windowHops...Self.recentHops {
                let slot = (levelNewest - back + levels.count) % levels.count
                most = max(most, tomPowers[slot * width + row])
            }
            sum += power
            held += most
            fresh += max(power - most, 0)
            tomPowers[levelNewest * width + row] = power
        }
        var noise: Float = 0
        for bin in noiseBins { noise += spectrum[bin] }
        level = LiveAnalyzer.scaled(sum / full)
        levels[levelNewest] = level
        noiseLevel = LiveAnalyzer.scaled(noise / full)
        let rested = rest ?? level
        let noiseRested = noiseRest ?? noiseLevel
        let onset =
            fresh > 0 && fresh >= held * Self.freshShare && level - rested >= Self.leastOver
        if var tom = heard {
            tom.age += hopSeconds
            if level > tom.peak {
                (tom.peak, tom.sincePeak, tom.pitchHz) = (level, 0, pitch(spectrum))
            } else {
                tom.sincePeak += hopSeconds
            }
            let heldHz = tom.heldHz
            tom.heldHz = pitch(spectrum)
            tom.noise = max(tom.noise, noiseLevel - noiseRested)
            let window = Float(Self.windowHops) * hopSeconds
            if onset && tom.age >= Self.leastJudgeSeconds {
                // Judged on the envelope before the new hit entered the window.
                let before = envelope(Self.windowHops...(2 * Self.windowHops - 1))
                tom.heldHz = heldHz
                judge(tom, at: before, after: tom.sincePeak - 1.5 * window, &reading)
                heard = nil
            } else if tom.sincePeak >= Self.judgeSeconds {
                let now = envelope(0...(Self.windowHops - 1))
                judge(tom, at: now, after: tom.sincePeak - 0.5 * window, &reading)
                heard = nil
            } else {
                heard = tom
            }
        }
        if onset && heard == nil {
            heard = Heard(
                peak: level, rest: rested, pitchHz: pitch(spectrum),
                noise: noiseLevel - noiseRested)
        }
        rest = Self.follow(rested, level, hopSeconds)
        noiseRest = Self.follow(noiseRested, noiseLevel, hopSeconds)
    }

    /// `rest` moved toward `now` over `dt`: up over `restSeconds`, down over `restFall`.
    static func follow(_ rest: Float, _ now: Float, _ dt: Float) -> Float {
        rest + (now - rest) * (1 - exp(-dt / (now < rest ? restFall : restSeconds)))
    }

    /// The band's most from `backs.lowerBound` to `backs.upperBound` hops back.
    private func envelope(_ backs: ClosedRange<Int>) -> Float {
        backs.reduce(0) { most, back in
            max(most, levels[(levelNewest - back + levels.count) % levels.count])
        }
    }

    /// Writes `tom` as a tom into `reading` if its envelope `now`, `seconds` after its peak,
    /// fell from the peak at a tom's rate, its noise stayed low and its pitch is a tom's.
    private mutating func judge(
        _ tom: Heard, at now: Float, after seconds: Float, _ reading: inout DrumReading
    ) {
        let fall = (tom.peak - now) / max(seconds, hopSeconds)
        guard (Self.slowestFall...Self.fastestFall).contains(fall), tom.noise < Self.noiseRise,
            Self.tomPitchHz.contains(tom.pitchHz), tom.heldHz >= Self.heldPitch * tom.pitchHz
        else { return }
        reading.tom = min(max((tom.peak - tom.rest) / Self.fullTom, 0), 1)
        reading.tomPitchHz = tom.pitchHz
        reading.tomLateSeconds = tom.age
        reading.tomStep =
            sinceTom - tom.age <= Self.runSeconds && lastPitchHz > 0
            ? 12 * log2(tom.pitchHz / lastPitchHz) : 0
        lastPitchHz = tom.pitchHz
        sinceTom = tom.age
    }

    /// The band's peak, in Hz, its bin interpolated on a parabola through its neighbors; 0
    /// where the band's lowest bin is its peak and the bin under it holds more, the edge of a
    /// lower sound.
    private func pitch(_ spectrum: UnsafeBufferPointer<Float>) -> Float {
        var top = tomBins.lowerBound
        for bin in tomBins where spectrum[bin] > spectrum[top] { top = bin }
        if top == tomBins.lowerBound, spectrum[top - 1] > spectrum[top] { return 0 }
        let (a, b, c) = (
            log(max(spectrum[top - 1], 1e-20)), log(max(spectrum[top], 1e-20)),
            log(max(spectrum[top + 1], 1e-20))
        )
        let curve = a - 2 * b + c
        let shift = curve < 0 ? min(max(0.5 * (a - c) / curve, -0.5), 0.5) : 0
        return (Float(top) + shift) * binHz
    }

    // MARK: - Claps

    private mutating func stepClap(
        _ samples: UnsafeBufferPointer<Float>, _ spectrum: UnsafeBufferPointer<Float>,
        _ reading: inout DrumReading
    ) {
        var start = 0
        while start + Self.blockSamples <= samples.count {
            var energy: Float = 0
            for index in start..<(start + Self.blockSamples) {
                let step = samples[index] - lastSample
                energy += step * step
                lastSample = samples[index]
            }
            stepBlock(2 * energy / Float(Self.blockSamples), spectrum, &reading)
            start += Self.blockSamples
        }
    }

    /// Steps one block of `power`, the mean square of the samples' difference doubled, which
    /// puts a full-scale square wave's at the top of the bands' 0-to-1 dB scale.
    private mutating func stepBlock(
        _ power: Float, _ spectrum: UnsafeBufferPointer<Float>, _ reading: inout DrumReading
    ) {
        let block = LiveAnalyzer.scaled(power)
        let rested = blockRest ?? block
        burstQuiet = max(burstQuiet - blockSeconds, 0)
        if var now = burst {
            now.age += blockSeconds
            if !now.dipped {
                now.peak = max(now.peak, power)
                if power <= now.peak * Self.dipShare { (now.dipped, now.low) = (true, power) }
            } else {
                now.low = min(now.low, power)
                if power >= now.low * Self.climb, power >= now.peak * Self.nextShare {
                    (now.flams, now.peak, now.dipped) = (now.flams + 1, power, false)
                }
            }
            now.most = max(now.most, block)
            if now.flams >= Self.leastFlams {
                if lowBody(spectrum) {
                    reading.clapLateSeconds = now.age
                    reading.clap = max(
                        reading.clap, min(max((now.most - now.rest) / Self.fullClap, 0), 1))
                }
                (burst, burstQuiet) = (nil, Self.burstQuietSeconds)
            } else if now.age > Self.flamSeconds {
                (burst, burstQuiet) = (nil, Self.burstQuietSeconds)
            } else {
                burst = now
            }
        } else if burstQuiet == 0, block >= Self.quietBlock, block - rested >= Self.burstOver {
            burst = Burst(peak: power, low: power, most: block, rest: rested)
        }
        if burst == nil { blockRest = Self.follow(rested, block, blockSeconds) }
    }

    /// Whether the body band holds under `bodyShare` of the noise band's power.
    private func lowBody(_ spectrum: UnsafeBufferPointer<Float>) -> Bool {
        var body: Float = 0
        var noise: Float = 0
        for bin in bodyBins { body += spectrum[bin] }
        for bin in noiseBins { noise += spectrum[bin] }
        return body < noise * Self.bodyShare
    }
}
