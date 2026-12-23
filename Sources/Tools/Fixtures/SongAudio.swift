import Foundation

/// Generated mono music for the analysis's tests, the song's map's and the trackers', at the
/// rate the tap delivers: kicks, hats, snares, a bass, a pad and noise, placed by the second or
/// by the bar.
struct SongAudio: Sendable {
    static let rateHz = 44_100.0

    private(set) var samples: [Float]
    private var random = SplitMix64(seed: 7)

    init(seconds: Double) {
        samples = [Float](repeating: 0, count: Int(seconds * Self.rateHz))
    }

    var seconds: Double { Double(samples.count) / Self.rateHz }

    mutating func add(at seconds: Double, length: Double, _ value: (Double) -> Double) {
        let first = max(0, Int(seconds * Self.rateHz))
        let end = min(samples.count, Int((seconds + length) * Self.rateHz))
        guard first < end else { return }
        for index in first..<end {
            samples[index] += Float(value(Double(index) / Self.rateHz - seconds))
        }
    }

    /// A kick drum: a sine falling from 110 to 50 Hz under a fast decay, long enough that its
    /// end makes no click.
    mutating func kick(at seconds: Double, gain: Double) {
        add(at: seconds, length: 0.8) { t in
            let phase = 2 * .pi * (50 * t + 60 * 0.03 * (1 - exp(-t / 0.03)))
            return gain * exp(-t / 0.08) * sin(phase)
        }
    }

    /// A hi-hat: a short burst of noise, differenced so it has no lows.
    mutating func hat(at seconds: Double, gain: Double) {
        var last = 0.0
        var random = random
        add(at: seconds, length: 0.04) { t in
            let noise = Double.random(in: -1...1, using: &random)
            defer { last = noise }
            return gain * exp(-t / 0.012) * (noise - last) / 2
        }
        self.random = random
    }

    /// A snare: a tone at 190 Hz and a burst of noise.
    mutating func snare(at seconds: Double, gain: Double) {
        var random = random
        add(at: seconds, length: 0.15) { t in
            let noise = Double.random(in: -1...1, using: &random)
            return gain * exp(-t / 0.05) * (0.6 * noise + 0.4 * sin(2 * .pi * 190 * t))
        }
        self.random = random
    }

    /// A tom: a sine at `hz`, sagging a little in pitch as it rings, under a slow decay and a
    /// 2 ms attack.
    mutating func tom(at seconds: Double, hz: Double, gain: Double) {
        add(at: seconds, length: 1.2) { t in
            let phase = 2 * .pi * hz * (t - 0.05 * 0.1 * (1 - exp(-t / 0.1)))
            return gain * min(t / 0.002, 1) * exp(-t / 0.3) * sin(phase)
        }
    }

    /// A clap: three bursts of noise 10 ms apart, differenced so it has little low body, the
    /// last ringing on.
    mutating func clap(at seconds: Double, gain: Double) {
        var last = 0.0
        var random = random
        add(at: seconds, length: 0.25) { t in
            let noise = Double.random(in: -1...1, using: &random)
            defer { last = noise }
            let flam = min(Int(t / 0.01), 2)
            let since = t - Double(flam) * 0.01
            return gain * exp(-since / (flam == 2 ? 0.05 : 0.002)) * (noise - last) / 2
        }
        self.random = random
    }

    /// A held tone, faded in and out over 10 ms so it gives no onset.
    mutating func tone(_ hz: Double, from start: Double, to end: Double, gain: Double) {
        add(at: start, length: end - start) { t in
            let fade = min(1, t / 0.01, (end - start - t) / 0.01)
            return gain * fade * sin(2 * .pi * hz * t)
        }
    }

    /// A chord of three held tones in the mids.
    mutating func pad(from start: Double, to end: Double, gain: Double) {
        for hz in [220.0, 277.2, 329.6] { tone(hz, from: start, to: end, gain: gain / 3) }
    }

    /// A pad with a low tone under it whose gain goes from `startGain` to `endGain`, with no
    /// onset: an ambient swell, which gives the analysis a level and low bands but no hits.
    mutating func swell(from start: Double, to end: Double, startGain: Double, endGain: Double) {
        for hz in [55.0, 220.0, 277.2, 329.6] {
            add(at: start, length: end - start) { t in
                let fade = min(1, t / 0.01, (end - start - t) / 0.01)
                let gain = startGain + (endGain - startGain) * t / (end - start)
                return gain / 4 * fade * sin(2 * .pi * hz * t)
            }
        }
    }

    /// White noise whose gain goes from `startGain` to `endGain`.
    mutating func noise(from start: Double, to end: Double, startGain: Double, endGain: Double) {
        var random = random
        add(at: start, length: end - start) { t in
            let gain = startGain + (endGain - startGain) * t / (end - start)
            return gain * Double.random(in: -1...1, using: &random)
        }
        self.random = random
    }

    /// Drums at `bpm` over bars `bars` of four beats: a kick on every beat and a hat on every
    /// off-beat, at the gains given, 0 for none.
    mutating func groove(bars: Range<Int>, bpm: Double, kick kickGain: Double, hat hatGain: Double)
    {
        let beat = 60 / bpm
        for index in (bars.lowerBound * 4)..<(bars.upperBound * 4) {
            let seconds = Double(index) * beat
            if kickGain > 0 { kick(at: seconds, gain: kickGain) }
            if hatGain > 0 { hat(at: seconds + beat / 2, gain: hatGain) }
        }
    }

    /// Drums on the 16ths of `bars` bars of four beats at `bpm` from `start`: a kick, snare
    /// and hat on the steps given, the hats' offbeat 16ths pushed `swing` of the way to a
    /// triplet.
    mutating func drums(
        bars: Range<Int>, bpm: Double, start: Double = 0, kick: [Int], snare: [Int],
        hat: [Int] = [], swing: Double = 0, kickGain: Double = 0.5, snareGain: Double = 0.3
    ) {
        let sixteenth = 60 / bpm / 4
        for bar in bars {
            for step in 0..<16 {
                let seconds = start + Double(bar * 16 + step) * sixteenth
                if kick.contains(step) { self.kick(at: seconds, gain: kickGain) }
                if snare.contains(step) { self.snare(at: seconds, gain: snareGain) }
                if hat.contains(step) {
                    let pushed = step % 2 == 1 ? swing * sixteenth / 3 : 0
                    self.hat(at: seconds + pushed, gain: 0.08)
                }
            }
        }
    }

    /// A short chord in the mids, struck and dying away, as a reggae skank or a keyboard stab:
    /// C major from C5, its 5 ms attack soft enough that it clicks in no low band.
    mutating func stab(at seconds: Double, gain: Double) {
        add(at: seconds, length: 0.25) { t in
            let fade = min(1, t / 0.005)
            return gain / 3 * fade * exp(-t / 0.06)
                * (sin(2 * .pi * 523.3 * t) + sin(2 * .pi * 659.3 * t) + sin(2 * .pi * 784 * t))
        }
    }

    /// The seconds bar `bar` starts at, at `bpm`.
    static func seconds(ofBar bar: Int, bpm: Double) -> Double { Double(bar * 4) * 60 / bpm }

    /// 16-bit stereo WAV of the samples at `rateHz`, each `factor` times, with both channels
    /// the same, so the tap's mono mix is the samples.
    func writeWAV(to url: URL, factor: Int = 1) throws {
        try Fixtures.writeWAV(
            at: url, sampleRateHz: Int(Self.rateHz) * factor, bitsPerSample: 16,
            frames: samples.count * factor
        ) { frame, _ in
            Int32(max(-32768, min(32767, (samples[frame / factor] * 32767).rounded())))
        }
    }
}
