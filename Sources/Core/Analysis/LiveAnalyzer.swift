import Accelerate

/// Stereo image features for one live frame (ADR 0262).
package struct StereoFeatures: Sendable, Equatable {
    /// Low, mid and high band-group pan from -1 (left) to +1 (right).
    package var pan: SIMD3<Float>
    /// Overall stereo width from 0 (mono) to 1 (out-of-phase), as the side energy ratio.
    package var width: Float
    /// Which side recent onsets landed on, from -1 (left) to +1 (right); decays toward 0.
    var onsetBias: Float
    /// How the mid and the high group's pan sweeps from side to side, and how far the mix is
    /// opening wide, 0 to 1 (ADR 0506).
    package var midSweep = PanMotion.none
    package var highSweep = PanMotion.none
    package var widening: Float = 0

    static let zero = StereoFeatures(pan: .zero, width: 0, onsetBias: 0)
}

/// One frame of what the live analysis heard, for a display drawn each frame (ADR 0243). Each
/// value runs from 0 to 1.
public struct LiveFeatures: Sendable, Equatable {
    /// Energy in 16 bands spaced evenly in log frequency from 30 Hz to 16 kHz, lowest first, on
    /// a dB scale, risen to fast and fallen from slowly.
    public var bands: SIMD16<Float>
    /// The loudness of the last window, on a dB scale, smoothed as the bands are.
    public var level: Float
    /// Low (30–213 Hz), mid (213 Hz–2.25 kHz) and high (2.25–16 kHz) onsets, each 1 at an onset
    /// and decaying after it.
    public var onsets: SIMD3<Float>
    /// False while nothing that has played was tapped: an output with no tap, a DoP stream, the
    /// tap just turned on. Every value is 0 then, and the display shows nothing rather than
    /// silence.
    public var isTapped: Bool
    /// The spectrum's peaks from 200 Hz to 2 kHz folded into the 12 pitch classes, C first, in lanes 0
    /// to 11 (12 to 15 are 0), each its share of the whole, smoothed as the bands are: what a
    /// melody's note can be read from (ADR 0250).
    public var pitchClasses: SIMD16<Float>
    /// The four notes struck last, as a piano's are (ADR 0253), the newest first: each its
    /// key, as a MIDI number, then its strength, 0 to 1, falling as it decays; 0 for none.
    public var notes: SIMD8<Float>
    /// How piano-like the last few seconds were: a few struck notes a second, most of them
    /// decaying, on one tuning.
    public var piano: Float
    /// Stereo image features (pan, width, onset bias).
    package var stereo: StereoFeatures = .zero
    /// Live vocal detector features (confidence, pitch, syllable pulse, vibrato).
    package var vocal: VocalFeatures = .zero
    /// Live hi-hat and high-frequency percussive accent features.
    public var accents: AccentFeatures = .zero
    /// Live acid filter-sweep and persistent synth motif features.
    public var synth: SynthFeatures = .zero
    /// The melody by harmonic-summation salience, with its confidence (ADR 0261).
    package var melody: MelodyReading = .none
    /// The acid sweep from the bass, with its confidence (ADR 0261).
    package var sweep: SweepReading = .none
    /// The drums' hits in the hops of the last call to add samples, each the strongest of its
    /// kind with its confidence (ADR 0261).
    package var drums: DrumReading = .none
    /// A delay on the mids and highs, with a repeat struck in the hops of the last call to add
    /// samples (ADR 0506).
    package var echo: EchoReading = .none

    public init(
        bands: SIMD16<Float>, level: Float, onsets: SIMD3<Float>, isTapped: Bool,
        pitchClasses: SIMD16<Float> = .zero, notes: SIMD8<Float> = .zero, piano: Float = 0
    ) {
        self.bands = bands
        self.level = level
        self.onsets = onsets
        self.isTapped = isTapped
        self.pitchClasses = pitchClasses
        self.notes = notes
        self.piano = piano
    }

    /// The keys `notes` holds, as MIDI numbers: A1 (55 Hz) to C7 (2093 Hz).
    public static let noteKeys = 33...96

    /// Nothing tapped.
    public static let untapped = LiveFeatures(
        bands: .zero, level: 0, onsets: .zero, isTapped: false)
}

/// Turns mono samples into `LiveFeatures`: a 1024-point FFT every 256 samples, about every
/// 5.5 ms at the 44.1 or 48 kHz the tap delivers, and the struck notes' 4096-point one every
/// 512. Time constants are in seconds, so the result
/// doesn't depend on the rate. Value in, value out: it holds no device, and after its buffers
/// are made it allocates nothing.
package final class LiveAnalyzer {
    static let points = 1024
    static let hopSamples = 256
    static let bandCount = 16
    static let lowestHz = 30.0
    static let highestHz = 16_000.0
    /// The band groups the onsets come from: low, mid and high.
    static let groups = [0..<5, 5..<11, 11..<16]
    /// Where the bands' and level's dB scale starts; 0 dB, a full-scale sine, is 1.
    static let floorDB: Float = -70
    static let attackSeconds = 0.01
    static let releaseSeconds = 0.3
    /// How fast an onset's pulse decays.
    static let pulseSeconds = 0.15
    /// How fast the onset threshold follows the flux.
    static let thresholdSeconds = 0.5
    /// The flux an onset needs: this much over the recent mean, and at least `minimumFlux`, a
    /// rise of a fifth of the scale in one band, so silence and steady tones give none.
    static let thresholdRatio: Float = 1.5
    static let minimumFlux: Float = 0.2
    /// After an onset its group waits this long, so one hit that rises over two hops counts once.
    static let refractorySeconds = 0.06
    /// The range folded into the pitch classes: a melody's fundamentals and first harmonics,
    /// over the bass and under the cymbals.
    static let pitchRangeHz = 200.0...2000.0
    /// The widest bin the pitch classes are folded from: past it, at 88.2 kHz and up with no
    /// decimation, a bin spans more than a semitone at 700 Hz and the classes mean nothing.
    static let widestPitchBinHz = 50.0
    /// C4, from which the pitch classes count.
    static let middleCHz = 261.6256
    /// Smoothing time constants for stereo pan and width.
    static let panSeconds = 0.06
    static let widthAttackSeconds = 0.05
    /// Power ratio matching the -70 dB floor, below which pan and width relax to zero.
    static let silencePowerRatio: Float = 1e-7

    private let fft = PowerSpectrum(points: points)
    let struckNotes: StruckNotes
    let vocalDetector = VocalDetector()
    private let centreMask = CentreMask(bins: points / 2)
    let accentTracker = AccentTracker()
    let synthMotifTracker = SynthMotifTracker()
    private var melodyTracker = MelodyTracker(rateHz: 44_100)
    private var sweepTracker = SweepTracker(rateHz: 44_100)
    private var drumTracker = DrumTracker(rateHz: 44_100)
    private var tomClapTracker = TomClapTracker(rateHz: 44_100)
    private var echoTracker = EchoTracker(hopSeconds: Double(hopSamples) / 44_100)
    private var midSweep = PanSweep(hopSeconds: Double(hopSamples) / 44_100)
    private var highSweep = PanSweep(hopSeconds: Double(hopSamples) / 44_100)
    private var widening = Widening(hopSeconds: Double(hopSamples) / 44_100)
    /// The last hop's samples and their power spectrum, which the map's pass reads too.
    private(set) var window = [Float](repeating: 0, count: points)
    private var leftWindow = [Float](repeating: 0, count: points)
    private var rightWindow = [Float](repeating: 0, count: points)
    private var diffWindow = [Float](repeating: 0, count: points)
    private var isStereoInput = false
    private var sinceHop = 0
    private(set) var power = [Float](repeating: 0, count: points / 2)
    private var leftPower = [Float](repeating: 0, count: points / 2)
    private var rightPower = [Float](repeating: 0, count: points / 2)
    private var sidePower = [Float](repeating: 0, count: points / 2)
    private var leftReal = [Float](repeating: 0, count: points / 2)
    private var leftImag = [Float](repeating: 0, count: points / 2)
    private var rightReal = [Float](repeating: 0, count: points / 2)
    private var rightImag = [Float](repeating: 0, count: points / 2)
    private var midReal = [Float](repeating: 0, count: points / 2)
    private var midImag = [Float](repeating: 0, count: points / 2)
    private var sideReal = [Float](repeating: 0, count: points / 2)
    private var sideImag = [Float](repeating: 0, count: points / 2)
    /// The bins each band sums at `rateHz`; empty for a band under two bins wide, which the
    /// bins can't tell from its neighbors, so it reads the DFT at its middle instead: the window
    /// times a cosine and a sine there, `points` of each in `middleCosines` and `middleSines`.
    private var bandBins = [Range<Int>](repeating: 0..<0, count: bandCount)
    private var middleCosines = [Float](repeating: 0, count: bandCount * points)
    private var middleSines = [Float](repeating: 0, count: bandCount * points)
    private var rateHz = 0.0
    /// The bins in the pitch range, and a bin's width in Hz.
    private var pitchBins = 1..<1
    private var binHz = 0.0
    private var pitch = SIMD16<Float>.zero
    private var attack: Float = 0
    private var release: Float = 0
    private var panFollow: Float = 0
    private var widthAttack: Float = 0
    private var pulseDecay: Float = 0
    private var thresholdFollow: Float = 0
    private var refractoryHops = 0
    /// The bands of the last hop, unsmoothed, on the bands' scale.
    private(set) var raw = SIMD16<Float>.zero
    private var previousRaw = SIMD16<Float>.zero
    private var leftRaw = SIMD16<Float>.zero
    private var previousLeftRaw = SIMD16<Float>.zero
    private var rightRaw = SIMD16<Float>.zero
    private var previousRightRaw = SIMD16<Float>.zero
    private var meanFlux = SIMD3<Float>.zero
    private var quietHops = SIMD3<Int32>.zero
    package private(set) var features = LiveFeatures.untapped
    /// Each group's spectral flux in the last hop, which says how hard an onset hit.
    private(set) var flux = SIMD3<Float>.zero

    /// Whether the melody, sweep and drum trackers run (ADR 0261): the live path and the
    /// song's map read them.
    private let runsTrackers: Bool
    /// Whether what only the live path reads is read: the echoes, the struck notes, the pitch
    /// classes and the voice, none of which the map's pass keeps.
    private let isLive: Bool
    /// How many times the melody and the sweep have been read, so the map's pass takes each
    /// reading once.
    private(set) var noteReadings = 0
    /// Whether the hats and the drums read the percussive part of the spectrum (ADR 0463),
    /// `SpectrumSplit.delayFrames` hops late, as the map's pass may ask; live, never.
    private let splitsDrums: Bool
    private var drumSplit: SpectrumSplit?
    private var magnitudes = [Float](repeating: 0, count: points / 2)
    private var percussivePower = [Float](repeating: 0, count: points / 2)
    /// Whether the voice's cues read the harmonic part of each hop's mid spectrum, split with
    /// no delay (ADR 0481).
    private let splitsVoice: Bool
    private var voiceSplit: SpectrumSplit?
    private var voiceMagnitudes = [Float](repeating: 0, count: points / 2)
    private var harmonicShare = [Float](repeating: 0, count: points / 2)
    private var harmonicMid = [Float](repeating: 0, count: points / 2)
    private var harmonicSide = [Float](repeating: 0, count: points / 2)

    /// Without `live`, as the map's pass asks, what only the live path reads is skipped, and
    /// the melody and the sweep are read at every second spectrum (ADR 0507).
    package init(
        trackers: Bool = true, live: Bool = true, splitsDrums: Bool = false,
        splitsVoice: Bool = VoiceHold.onTheMix
    ) {
        runsTrackers = trackers
        isLive = live
        struckNotes = StruckNotes(findsNotes: live)
        self.splitsDrums = splitsDrums
        self.splitsVoice = splitsVoice
        guard trackers else { return }
        struckNotes.afterHop = { [unowned self] power, fullScalePower in
            features.melody = melodyTracker.advance(
                spectrum: power, fullScalePower: fullScalePower)
            features.sweep = sweepTracker.advance(spectrum: power, fullScalePower: fullScalePower)
            noteReadings += 1
        }
    }

    /// Adds mono `samples` at `sampleRateHz`. A new rate starts over.
    package func add(_ samples: UnsafeBufferPointer<Float>, sampleRateHz: Double) {
        if sampleRateHz != rateHz {
            configure(sampleRateHz)
        } else if isStereoInput {
            sidePower.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
            features.stereo = .zero
        }
        isStereoInput = false
        features.drums = .none
        features.echo.heard = nil
        push(samples.count) { target, offset, count in
            target.update(from: samples.baseAddress! + offset, count: count)
        }
        guard isLive || runsTrackers else { return }
        struckNotes.add(samples.baseAddress!, count: samples.count)
        features.notes = struckNotes.lanes
        features.piano = struckNotes.confidence
    }

    /// Adds stereo `left` and `right` frames at `sampleRateHz`. A new rate starts over.
    package func addStereo(
        left: UnsafeBufferPointer<Float>, right: UnsafeBufferPointer<Float>, sampleRateHz: Double
    ) {
        precondition(left.count == right.count, "stereo buffers must have equal length")
        if sampleRateHz != rateHz { configure(sampleRateHz) }
        isStereoInput = true
        features.drums = .none
        features.echo.heard = nil
        var offset = 0
        let total = left.count
        var half: Float = 0.5
        while offset < total {
            let count = min(total - offset, Self.hopSamples - sinceHop)
            let tail = Self.points - count
            leftWindow.withUnsafeMutableBufferPointer { leftWin in
                let base = leftWin.baseAddress!
                base.update(from: base + count, count: tail)
                (base + tail).update(from: left.baseAddress! + offset, count: count)
            }
            rightWindow.withUnsafeMutableBufferPointer { rightWin in
                let base = rightWin.baseAddress!
                base.update(from: base + count, count: tail)
                (base + tail).update(from: right.baseAddress! + offset, count: count)
            }
            window.withUnsafeMutableBufferPointer { midWin in
                let base = midWin.baseAddress!
                base.update(from: base + count, count: tail)
                let dest = base + tail
                vDSP_vadd(
                    left.baseAddress! + offset, 1, right.baseAddress! + offset, 1, dest, 1,
                    vDSP_Length(count))
                vDSP_vsmul(dest, 1, &half, dest, 1, vDSP_Length(count))
                struckNotes.add(dest, count: count)
            }
            offset += count
            sinceHop += count
            if sinceHop == Self.hopSamples {
                sinceHop = 0
                hop()
            }
        }
        features.notes = struckNotes.lanes
        features.piano = struckNotes.confidence
    }

    /// Adds `seconds` of silence at the last rate, for time in which nothing played.
    func addSilence(seconds: Double) {
        guard rateHz > 0 else { return }
        let total = Int(seconds * rateHz)
        if isStereoInput {
            var offset = 0
            while offset < total {
                let count = min(total - offset, Self.hopSamples - sinceHop)
                let tail = Self.points - count
                leftWindow.withUnsafeMutableBufferPointer { ptr in
                    let base = ptr.baseAddress!
                    base.update(from: base + count, count: tail)
                    (base + tail).update(repeating: 0, count: count)
                }
                rightWindow.withUnsafeMutableBufferPointer { ptr in
                    let base = ptr.baseAddress!
                    base.update(from: base + count, count: tail)
                    (base + tail).update(repeating: 0, count: count)
                }
                window.withUnsafeMutableBufferPointer { ptr in
                    let base = ptr.baseAddress!
                    base.update(from: base + count, count: tail)
                    (base + tail).update(repeating: 0, count: count)
                }
                offset += count
                sinceHop += count
                if sinceHop == Self.hopSamples {
                    sinceHop = 0
                    hop()
                }
            }
        } else {
            push(total) { target, _, count in
                target.update(repeating: 0, count: count)
            }
        }
        struckNotes.add(nil, count: total)
        features.notes = struckNotes.lanes
        features.piano = struckNotes.confidence
    }

    /// Moves `total` samples into the end of the window, `fill` writing each run of them, and
    /// analyzes the window every `hopSamples`.
    private func push(
        _ total: Int,
        _ fill: (_ target: UnsafeMutablePointer<Float>, _ offset: Int, _ count: Int) -> Void
    ) {
        var offset = 0
        while offset < total {
            let count = min(total - offset, Self.hopSamples - sinceHop)
            window.withUnsafeMutableBufferPointer { window in
                let base = window.baseAddress!
                base.update(from: base + count, count: Self.points - count)
                fill(base + Self.points - count, offset, count)
            }
            offset += count
            sinceHop += count
            if sinceHop == Self.hopSamples {
                sinceHop = 0
                hop()
            }
        }
    }

    /// Forgets everything: nothing is tapped.
    func reset() {
        rateHz = 0
        vocalDetector.reset()
        accentTracker.reset()
        synthMotifTracker.reset()
        features = .untapped
    }

    private func configure(_ rate: Double) {
        rateHz = rate
        let binHz = rate / Double(Self.points)
        let ratio = pow(Self.highestHz / Self.lowestHz, 1 / Double(Self.bandCount))
        let lastBin = Self.points / 2 - 1
        for band in 0..<Self.bandCount {
            let low = Self.lowestHz * pow(ratio, Double(band))
            let high = low * ratio
            let first = min(lastBin, Int((low / binHz).rounded(.up)))
            let end = min(lastBin + 1, Int((high / binHz).rounded(.up)))
            bandBins[band] = end - first >= 2 ? first..<end : 0..<0
            let cycles = 2 * Double.pi * sqrt(low * high) / rate
            for index in 0..<Self.points {
                let hann = 0.5 * (1 - cos(2 * .pi * Double(index) / Double(Self.points)))
                middleCosines[band * Self.points + index] = Float(
                    hann * cos(cycles * Double(index)))
                middleSines[band * Self.points + index] = Float(hann * sin(cycles * Double(index)))
            }
        }
        self.binHz = binHz
        struckNotes.configure(rate)
        let noteHop = struckNotes.spectrumHopSamples
        melodyTracker = MelodyTracker(rateHz: rate, hopSamples: noteHop)
        sweepTracker = SweepTracker(rateHz: rate, hopSamples: noteHop)
        drumTracker = DrumTracker(rateHz: rate)
        tomClapTracker = TomClapTracker(rateHz: rate)
        echoTracker = EchoTracker(hopSeconds: Double(Self.hopSamples) / rate)
        midSweep = PanSweep(hopSeconds: Double(Self.hopSamples) / rate)
        highSweep = PanSweep(hopSeconds: Double(Self.hopSamples) / rate)
        widening = Widening(hopSeconds: Double(Self.hopSamples) / rate)
        drumSplit =
            splitsDrums
            ? SpectrumSplit(
                bins: Self.points / 2, binHz: binHz,
                hopSeconds: Double(Self.hopSamples) / rate) : nil
        voiceSplit =
            splitsVoice
            ? SpectrumSplit(
                bins: Self.points / 2, binHz: binHz,
                hopSeconds: Double(Self.hopSamples) / rate, seconds: VoiceHold.splitSeconds,
                newest: true) : nil
        vocalDetector.configure(
            sampleRateHz: rate, fftPoints: Self.points, hopSamples: Self.hopSamples)
        accentTracker.configure(
            sampleRateHz: rate, fftPoints: Self.points, hopSamples: Self.hopSamples)
        synthMotifTracker.configure(
            sampleRateHz: rate, fftPoints: Self.points, hopSamples: Self.hopSamples)
        // A peak needs its neighbors on both sides.
        let firstPitchBin = max(Int((Self.pitchRangeHz.lowerBound / binHz).rounded(.up)), 1)
        pitchBins =
            firstPitchBin..<max(
                min(Int(Self.pitchRangeHz.upperBound / binHz) + 1, lastBin), firstPitchBin)
        pitch = .zero
        let hopSeconds = Double(Self.hopSamples) / rate
        func follow(_ seconds: Double) -> Float { Float(exp(-hopSeconds / seconds)) }
        attack = follow(Self.attackSeconds)
        release = follow(Self.releaseSeconds)
        panFollow = follow(Self.panSeconds)
        widthAttack = follow(Self.widthAttackSeconds)
        pulseDecay = follow(Self.pulseSeconds)
        thresholdFollow = follow(Self.thresholdSeconds)
        refractoryHops = Int((Self.refractorySeconds / hopSeconds).rounded(.up))
        window.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        leftWindow.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        rightWindow.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        sidePower.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        sinceHop = 0
        (raw, previousRaw, meanFlux, quietHops) = (.zero, .zero, .zero, .zero)
        (leftRaw, previousLeftRaw, rightRaw, previousRightRaw) = (.zero, .zero, .zero, .zero)
        features = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
    }

    private func hop() {
        if isStereoInput {
            computeStereoSpectra()
        } else {
            window.withUnsafeBufferPointer { window in
                power.withUnsafeMutableBufferPointer { power in
                    fft.power(of: window.baseAddress!, into: power.baseAddress!)
                }
            }
        }
        previousRaw = raw
        var upper = SIMD16<Float>.zero
        for band in 0..<Self.bandCount {
            let share = bandPower(band, in: power, window: window) / fft.fullScalePower
            raw[band] = Self.scaled(share)
            if band >= Self.groups[1].lowerBound { upper[band] = share }
        }
        if runsTrackers && isLive {
            // A repeat is held until the caller reads, as the drums' hits are.
            let held = features.echo.heard
            features.echo = echoTracker.advance(power: upper)
            if features.echo.heard == nil { features.echo.heard = held }
        }
        var meanSquare: Float = 0
        vDSP_measqv(window, 1, &meanSquare, vDSP_Length(Self.points))
        // A full-scale sine's mean square is a half, which the scale puts at 0 dB.
        let level = Self.scaled(meanSquare * 2)
        features.bands = smoothed(features.bands, toward: raw)
        if isLive {
            foldPitches()
            features.pitchClasses = smoothed(features.pitchClasses, toward: pitch)
        }
        features.level =
            level + (features.level - level) * (level > features.level ? attack : release)
        let rise = (raw - previousRaw).replacing(with: 0, where: raw .< previousRaw)
        for (group, bands) in Self.groups.enumerated() {
            var flux: Float = 0
            for band in bands { flux += rise[band] }
            self.flux[group] = flux
            let threshold = max(Self.minimumFlux, meanFlux[group] * Self.thresholdRatio)
            if flux > threshold && quietHops[group] == 0 {
                features.onsets[group] = 1
                quietHops[group] = Int32(refractoryHops)
            } else {
                features.onsets[group] *= pulseDecay
                quietHops[group] = max(0, quietHops[group] - 1)
            }
            meanFlux[group] = meanFlux[group] * thresholdFollow + flux * (1 - thresholdFollow)
        }
        if isStereoInput {
            updateStereoFeatures(midMeanSquare: meanSquare)
        } else {
            features.stereo = .zero
        }
        if isLive { updateVocal() }
        if let drumSplit { splitForTheDrums(drumSplit) }
        let drumPower = drumSplit == nil ? power : percussivePower
        drumPower.withUnsafeBufferPointer { drums in
            power.withUnsafeBufferPointer { mid in
                accentTracker.update(power: drums, fullScalePower: fft.fullScalePower)
                synthMotifTracker.update(power: mid, fullScalePower: fft.fullScalePower)
            }
            if runsTrackers {
                // Each hit is held until the caller reads: one call's hops are read once.
                var reading = drumTracker.advance(
                    spectrum: drums, fullScalePower: fft.fullScalePower,
                    hat: accentTracker.features.hiHatPulse == 1)
                window.withUnsafeBufferPointer { window in
                    tomClapTracker.advance(
                        samples: UnsafeBufferPointer(
                            rebasing: window[(Self.points - Self.hopSamples)...]),
                        spectrum: drums, fullScalePower: fft.fullScalePower, into: &reading)
                }
                features.drums = features.drums.merged(with: reading)
            }
        }
        features.vocal = vocalDetector.features
        features.accents = accentTracker.features
        features.synth = synthMotifTracker.features
    }

    /// The percussive part of this hop's split, as power, into `percussivePower`.
    private func splitForTheDrums(_ split: SpectrumSplit) {
        var count = Int32(power.count)
        vvsqrtf(&magnitudes, power, &count)
        magnitudes.withUnsafeBufferPointer { split.add($0) }
        vDSP_vsq(split.percussive, 1, &percussivePower, 1, vDSP_Length(power.count))
    }

    /// The voice's cues read the centre of a stereo input, bin by bin (99w3, ADR 0320); a mono
    /// input is all centre. With `voiceSplit`, they read its harmonic part (ADR 0481).
    private func updateVocal() {
        let stereo = isStereoInput
        if stereo {
            centreMask.apply(
                midPower: power, sidePower: sidePower, leftPower: leftPower,
                rightPower: rightPower)
        }
        let mid = stereo ? centreMask.mid : power
        let side = stereo ? centreMask.side : sidePower
        if let voiceSplit {
            keepTheHarmonicPart(voiceSplit, mid: mid, side: side)
            feedTheVoice(mid: harmonicMid, side: harmonicSide)
        } else {
            feedTheVoice(mid: mid, side: side)
        }
    }

    private func feedTheVoice(mid: [Float], side: [Float]) {
        mid.withUnsafeBufferPointer { mid in
            side.withUnsafeBufferPointer { side in
                vocalDetector.update(
                    midPower: mid, sidePower: side, fullScalePower: fft.fullScalePower)
            }
        }
    }

    /// Weighs `mid` and `side` by each bin's harmonic share of this hop's mid spectrum, squared
    /// as a power, into `harmonicMid` and `harmonicSide`: a drum's hit spreads across the bins
    /// and stands out of the frames before it, so its share is small.
    private func keepTheHarmonicPart(_ split: SpectrumSplit, mid: [Float], side: [Float]) {
        let count = vDSP_Length(power.count)
        var length = Int32(power.count)
        vvsqrtf(&voiceMagnitudes, power, &length)
        voiceMagnitudes.withUnsafeBufferPointer { split.add($0) }
        // Never 0, for a silent bin; its harmonic part is 0 or half of nothing.
        var tiny: Float = 1e-30
        vDSP_vsadd(voiceMagnitudes, 1, &tiny, &voiceMagnitudes, 1, count)
        vDSP_vdiv(voiceMagnitudes, 1, split.harmonic, 1, &harmonicShare, 1, count)
        vDSP_vsq(harmonicShare, 1, &harmonicShare, 1, count)
        vDSP_vmul(mid, 1, harmonicShare, 1, &harmonicMid, 1, count)
        vDSP_vmul(side, 1, harmonicShare, 1, &harmonicSide, 1, count)
    }

    /// Computes left, right, mid (`power`), and side power spectra from two forward FFTs.
    private func computeStereoSpectra() {
        let bins = vDSP_Length(Self.points / 2)
        var half: Float = 0.5
        leftWindow.withUnsafeBufferPointer { leftWin in
            leftReal.withUnsafeMutableBufferPointer { real in
                leftImag.withUnsafeMutableBufferPointer { imag in
                    fft.transform(
                        leftWin.baseAddress!, real: real.baseAddress!, imaginary: imag.baseAddress!)
                }
            }
        }
        rightWindow.withUnsafeBufferPointer { rightWin in
            rightReal.withUnsafeMutableBufferPointer { real in
                rightImag.withUnsafeMutableBufferPointer { imag in
                    fft.transform(
                        rightWin.baseAddress!, real: real.baseAddress!, imaginary: imag.baseAddress!
                    )
                }
            }
        }
        leftReal.withUnsafeMutableBufferPointer { lRe in
            leftImag.withUnsafeMutableBufferPointer { lIm in
                rightReal.withUnsafeMutableBufferPointer { rRe in
                    rightImag.withUnsafeMutableBufferPointer { rIm in
                        var lSplit = DSPSplitComplex(
                            realp: lRe.baseAddress!, imagp: lIm.baseAddress!)
                        var rSplit = DSPSplitComplex(
                            realp: rRe.baseAddress!, imagp: rIm.baseAddress!)
                        vDSP_zvmags(&lSplit, 1, &leftPower, 1, bins)
                        vDSP_zvmags(&rSplit, 1, &rightPower, 1, bins)

                        midReal.withUnsafeMutableBufferPointer { mRe in
                            midImag.withUnsafeMutableBufferPointer { mIm in
                                let mr = mRe.baseAddress!
                                let mi = mIm.baseAddress!
                                vDSP_vadd(lRe.baseAddress!, 1, rRe.baseAddress!, 1, mr, 1, bins)
                                vDSP_vadd(lIm.baseAddress!, 1, rIm.baseAddress!, 1, mi, 1, bins)
                                vDSP_vsmul(mr, 1, &half, mr, 1, bins)
                                vDSP_vsmul(mi, 1, &half, mi, 1, bins)
                                var mSplit = DSPSplitComplex(realp: mr, imagp: mi)
                                vDSP_zvmags(&mSplit, 1, &power, 1, bins)
                            }
                        }
                        sideReal.withUnsafeMutableBufferPointer { sRe in
                            sideImag.withUnsafeMutableBufferPointer { sIm in
                                let sr = sRe.baseAddress!
                                let si = sIm.baseAddress!
                                vDSP_vsub(rRe.baseAddress!, 1, lRe.baseAddress!, 1, sr, 1, bins)
                                vDSP_vsub(rIm.baseAddress!, 1, lIm.baseAddress!, 1, si, 1, bins)
                                vDSP_vsmul(sr, 1, &half, sr, 1, bins)
                                vDSP_vsmul(si, 1, &half, si, 1, bins)
                                var sSplit = DSPSplitComplex(realp: sr, imagp: si)
                                vDSP_zvmags(&sSplit, 1, &sidePower, 1, bins)
                            }
                        }
                    }
                }
            }
        }
    }

    private func updateStereoFeatures(midMeanSquare: Float) {
        // Width: side energy share in time domain (0 = mono, 0.5 = uncorrelated/panned, 1 = out-of-phase).
        vDSP_vsub(rightWindow, 1, leftWindow, 1, &diffWindow, 1, vDSP_Length(Self.points))
        var diffMeanSquare: Float = 0
        vDSP_measqv(diffWindow, 1, &diffMeanSquare, vDSP_Length(Self.points))
        let sideMeanSquare = 0.25 * diffMeanSquare
        let totalMeanSquare = midMeanSquare + sideMeanSquare
        let targetWidth: Float =
            totalMeanSquare * 2 > Self.silencePowerRatio
            ? min(1, max(0, sideMeanSquare / totalMeanSquare)) : 0
        let widthCoeff = targetWidth > features.stereo.width ? widthAttack : release
        features.stereo.width =
            targetWidth + (features.stereo.width - targetWidth) * widthCoeff

        // Per-group pan and L/R spectral flux for onset bias.
        previousLeftRaw = leftRaw
        previousRightRaw = rightRaw
        var leftBandLinear = SIMD16<Float>.zero
        var rightBandLinear = SIMD16<Float>.zero
        for band in 0..<Self.bandCount {
            let leftVal = bandPower(band, in: leftPower, window: leftWindow) / fft.fullScalePower
            let rightVal = bandPower(band, in: rightPower, window: rightWindow) / fft.fullScalePower
            leftBandLinear[band] = leftVal
            rightBandLinear[band] = rightVal
            leftRaw[band] = Self.scaled(leftVal)
            rightRaw[band] = Self.scaled(rightVal)
        }
        let leftRise = (leftRaw - previousLeftRaw).replacing(
            with: 0, where: leftRaw .< previousLeftRaw)
        let rightRise = (rightRaw - previousRightRaw).replacing(
            with: 0, where: rightRaw .< previousRightRaw)
        var firingLeftFlux: Float = 0
        var firingRightFlux: Float = 0
        for (group, bands) in Self.groups.enumerated() {
            var leftEnergy: Float = 0
            var rightEnergy: Float = 0
            for band in bands {
                leftEnergy += leftBandLinear[band]
                rightEnergy += rightBandLinear[band]
            }
            let total = leftEnergy + rightEnergy
            if total > Self.silencePowerRatio {
                let targetPan = min(1, max(-1, (rightEnergy - leftEnergy) / total))
                features.stereo.pan[group] =
                    targetPan + (features.stereo.pan[group] - targetPan) * panFollow
            } else {
                features.stereo.pan[group] *= release
            }
            if features.onsets[group] == 1 {
                for band in bands {
                    firingLeftFlux += leftRise[band]
                    firingRightFlux += rightRise[band]
                }
            }
        }
        let sideFlux = firingLeftFlux + firingRightFlux
        if sideFlux > 1e-4 {
            features.stereo.onsetBias = min(
                1, max(-1, (firingRightFlux - firingLeftFlux) / sideFlux))
        } else {
            features.stereo.onsetBias *= pulseDecay
        }
        let heard = features.level >= IntensityMix.silentLevel
        features.stereo.midSweep = midSweep.advance(pan: features.stereo.pan.y, heard: heard)
        features.stereo.highSweep = highSweep.advance(pan: features.stereo.pan.z, heard: heard)
        features.stereo.widening = widening.advance(width: features.stereo.width, heard: heard)
    }

    /// Folds the spectrum's peaks over the pitch range into `pitch`, each class its share of
    /// them; all 0 for silence. Each peak's frequency is placed between bins by a parabola
    /// through its log power and its neighbors', which a bin's 43 Hz can't tell apart below
    /// about 700 Hz, and its power goes to the two classes it falls between.
    private func foldPitches() {
        pitch = .zero
        guard binHz <= Self.widestPitchBinHz else { return }
        var total: Float = 0
        power.withUnsafeBufferPointer { power in
            for bin in pitchBins where power[bin] > power[bin - 1] && power[bin] >= power[bin + 1] {
                let (a, b, c) = (
                    log(max(power[bin - 1], 1e-20)), log(max(power[bin], 1e-20)),
                    log(max(power[bin + 1], 1e-20))
                )
                let offset = parabolicOffset(a, b, c)
                let semitones = 12 * log2((Double(bin) + Double(offset)) * binHz / Self.middleCHz)
                let folded = semitones - 12 * (semitones / 12).rounded(.down)
                let lower = Int(folded.rounded(.down))
                let upper = Float(folded) - Float(lower)
                let value = power[bin]
                pitch[lower % 12] += value * (1 - upper)
                pitch[(lower + 1) % 12] += value * upper
                total += value
            }
        }
        // Under the dB scale's floor is silence, which has no note.
        pitch = total / fft.fullScalePower > 1e-7 ? pitch / total : .zero
    }

    /// The power in `band`, scaled as `vDSP_fft_zrip`'s bins are.
    private func bandPower(_ band: Int, in spectrum: [Float], window samples: [Float]) -> Float {
        var sum: Float = 0
        let bins = bandBins[band]
        guard bins.isEmpty else {
            spectrum.withUnsafeBufferPointer { spectrum in
                vDSP_sve(spectrum.baseAddress! + bins.lowerBound, 1, &sum, vDSP_Length(bins.count))
            }
            return sum
        }
        var real: Float = 0
        var imaginary: Float = 0
        let offset = band * Self.points
        let count = vDSP_Length(Self.points)
        middleCosines.withUnsafeBufferPointer { cosines in
            vDSP_dotpr(samples, 1, cosines.baseAddress! + offset, 1, &real, count)
        }
        middleSines.withUnsafeBufferPointer { sines in
            vDSP_dotpr(samples, 1, sines.baseAddress! + offset, 1, &imaginary, count)
        }
        // The FFT's bins hold twice the DFT, so four times its power.
        return 4 * (real * real + imaginary * imaginary)
    }

    private func smoothed(_ current: SIMD16<Float>, toward target: SIMD16<Float>) -> SIMD16<Float> {
        let coefficient = SIMD16<Float>(repeating: release).replacing(
            with: attack, where: target .> current)
        return target + (current - target) * coefficient
    }

    /// A power on the 0-to-1 dB scale.
    static func scaled(_ power: Float) -> Float {
        let decibels = 10 * log10(max(power, 1e-12))
        return min(1, max(0, (decibels - floorDB) / -floorDB))
    }
}

/// Hermite interpolation from 0 at `edge0` to 1 at `edge1`.
func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
    let t = min(1, max(0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)
}
