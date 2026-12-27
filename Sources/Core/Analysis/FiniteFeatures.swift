import simd

extension LiveFeatures {
    /// Puts `last`'s value, a frame that was finite, in place of each value here that has no
    /// number, NaN or infinite, and returns the names of what it replaced: none for an ordinary
    /// frame, which stays the same to the bit. A drum's hit and an echo's repeat are of one frame
    /// alone, so a bad one is no hit rather than the last one struck again.
    package mutating func mend(from last: LiveFeatures) -> [String] {
        guard !isFinite else { return [] }
        var names: [String] = []
        func keep(_ name: String, _ zero: Float, _ replace: () -> Void) {
            guard zero != 0 else { return }
            replace()
            names.append(name)
        }
        keep("the bands", (bands * 0).sum()) { bands = last.bands }
        keep("the level", level * 0) { level = last.level }
        keep("the onsets", (onsets * 0).sum()) { onsets = last.onsets }
        keep("the pitch classes", (pitchClasses * 0).sum()) { pitchClasses = last.pitchClasses }
        keep("the notes", (notes * 0).sum()) { notes = last.notes }
        keep("the piano score", piano * 0) { piano = last.piano }
        keep("the stereo image", stereo.zeroed) { stereo = last.stereo }
        keep("the vocal reading", vocal.zeroed) { vocal = last.vocal }
        keep("the accents reading", accents.zeroed) { accents = last.accents }
        keep("the synth reading", synth.zeroed) { synth = last.synth }
        keep("the melody reading", melody.zeroed) { melody = last.melody }
        keep("the sweep reading", sweep.zeroed) { sweep = last.sweep }
        keep("the drums", drums.zeroed) { drums = .none }
        keep("the echo", echo.zeroed) {
            echo = last.echo
            echo.heard = nil
        }
        return names
    }

    /// Whether every value is a finite number: 0 times each is then 0, and their sum too, so
    /// an ordinary frame costs one comparison.
    var isFinite: Bool {
        let vectors = (bands * 0 + pitchClasses * 0).sum() + (notes * 0).sum()
        let single = (onsets * 0).sum() + level * 0 + piano * 0 + stereo.zeroed + vocal.zeroed
        let trackers = accents.zeroed + synth.zeroed + melody.zeroed + sweep.zeroed
        return vectors + single + trackers + drums.zeroed + echo.zeroed == 0
    }
}

// Each reading's values times 0, added up: 0 where every one is finite, else NaN.

extension StereoFeatures {
    fileprivate var zeroed: Float {
        (pan * 0).sum() + width * 0 + onsetBias * 0 + midSweep.zeroed + highSweep.zeroed
            + widening * 0
    }
}

extension PanMotion {
    fileprivate var zeroed: Float { (SIMD4(rateHz, depth, confidence, offset) * 0).sum() }
}

extension VocalFeatures {
    fileprivate var zeroed: Float {
        (SIMD4(confidence, pitchHz, syllable, vibrato) * 0).sum()
            + (SIMD4(open.band, open.syllable, open.vibrato, open.pitchHz) * 0).sum()
            + open.openness * 0 + open.noise * 0
    }
}

extension AccentFeatures {
    fileprivate var zeroed: Float { (SIMD3(hiHatPulse, hiHatRate, accentStrength) * 0).sum() }
}

extension SynthFeatures {
    fileprivate var zeroed: Float {
        (SIMD4(acidFrequency, acidResonance, acidSweepVelocity, motifConfidence) * 0).sum()
            + (SIMD4(motifFrequency, motifResonance, motifChanged, acidTravel) * 0).sum()
    }
}

extension MelodyReading {
    fileprivate var zeroed: Float { key * 0 + confidence * 0 + share * 0 }
}

extension SweepReading {
    fileprivate var zeroed: Float {
        (SIMD4(resonanceHz, bassHz, prominenceDB, extentOctaves) * 0).sum() + cycleSeconds * 0
            + confidence * 0
    }
}

extension DrumReading {
    fileprivate var zeroed: Float {
        (SIMD4(kick, snare, hat, kickConfidence) * 0).sum()
            + (SIMD4(snareConfidence, hatConfidence, snareLateSeconds, hatLateSeconds) * 0).sum()
            + (SIMD4(tom, tomPitchHz, tomStep, clap) * 0).sum() + tomLateSeconds * 0
            + clapLateSeconds * 0
    }
}

extension EchoReading {
    fileprivate var zeroed: Float {
        (SIMD3(gapSeconds, feedback, confidence) * 0).sum()
            + (heard.map { $0.share * 0 + $0.seconds * 0 } ?? 0)
    }
}
