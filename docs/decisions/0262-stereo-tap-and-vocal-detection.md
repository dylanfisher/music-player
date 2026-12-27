# 0262. Stereo live tap and live vocal detection

- **Date:** 2026-12-09
- **Status:** accepted (Part 1 complete; Part 2 visuals follow)

## Context

Phase 99w extends the live visualizer with stereo spatial reaction (width, per-band pan, and
left/right onset bias) and a live voice detector. Until now, `PlayedAudio` and `LiveTap`
(ADR 0243) downmixed to mono on the producer side, so `LiveAnalysis` could not distinguish
left/right placement or center-channel mid/side energy.

Part 1 adds the stereo live tap, stereo image features, and the live vocal detector, and measures
detector separation on generated stand-ins before Part 2 wires visuals in `Visualizer`.

## Decision

### Optional stereo live tap

- **Producer-side only.** `HALRender` and the CoreAudio IO proc do not change. `PlayedAudio` adds
  `tapStereo(_:)` and `readPlayedStereo(intoLeft:right:)` with default implementations that fall
  back to `tap(_:)` and `readPlayed(into:)`, duplicating mono into both channels. Existing mono
  conformers and callers keep compiling unchanged, and mono outputs yield pan 0 and width 0.
- **Zero extra cost when off or mono.** `LiveTap` tracks `off`, `mono`, and `stereo` modes. While
  off, a write still costs one uncontended `NSLock`. In mono mode, `TapRing` and `TapDecimator`
  allocate and run the same mono path as ADR 0243.
- **Planar L/R blocks.** In stereo mode, `TapDecimator` decimates channel 0 (left) and channel 1
  (right) independently through the same Blackman-windowed sinc filter across Float32, Int16,
  Int24, and Int32 layouts. Mono sources (`channels == 1`) run one filter and emit identical left
  and right buffers. `TapRing` stores each block as header + contiguous left floats + contiguous
  right floats in one atomic ring write, avoiding interleaving and deinterleaving copies. Discards
  and device latency compensation remain frame-based and apply identically to both channels.

### Stereo live features

- **Two forward FFTs per hop.** `PowerSpectrum.transform(_:real:imaginary:)` exposes split-complex
  FFT output. On stereo input, `LiveAnalyzer` transforms left and right windows once per 256-sample
  hop and derives left, right, mid (`0.5 * (L + R)`), and side (`0.5 * (L - R)`) power spectra by
  linearity. Mono bands, level, pitch classes, onsets, and `StruckNotes` stay on the mid signal so
  mono behavior is unchanged.
- **Features (`StereoFeatures`).** Per-group pan (`low`, `mid`, `high` in `-1...1`) is the smoothed
  `(R - L) / (R + L)` linear power balance per group, relaxing toward 0 below the -70 dB floor.
  Overall `width` (`0...1`) is the time-domain side energy ratio `mean(S^2) / (mean(M^2) +
  mean(S^2))`: 0 for mono, 0.5 for hard-panned or uncorrelated stereo, 1 for out-of-phase.
  `onsetBias` (`-1...1`) compares positive left and right spectral flux on whichever band groups
  fire an onset and decays with the 150 ms onset pulse constant. Nothing came to read it, and it
  is gone (plan entry 38 E): a hit's side is its group's pan.

### Live vocal detector

- **Four cues gated by harmonicity (`VocalDetector`).** Runs on each hop's mid and side spectra
  with pre-allocated buffers and precomputed Hann-windowed modulation DFT tables:
  1. **Vocal-band concentration (300 Hz–4 kHz):** share of mid power in the vocal band, mapped with
     `smoothstep(0.18, 0.55)`.
  2. **Center-channel dominance:** mid share `mid / (mid + side)` in 300 Hz–4 kHz, mapped with
     `smoothstep(0.74, 0.92)` so hard-panned (`0.50`) and strongly panned (`~0.73`) sources score 0
     while centered vocals with stereo ambience score high.
  3. **Harmonicity and 5–7 Hz pitch vibrato:** parabolic peak interpolation and harmonic comb
     matching in 110–950 Hz refine instantaneous fundamental `pitchHz` and harmonic power share.
     A 0.60 s pitch ring (shifting across melody jumps > 1.5 semitones) probes 5.0–7.25 Hz against
     out-of-band frequencies (1.75–2.75 Hz, 10.5–17.5 Hz) to score `vibrato`.
  4. **4–8 Hz syllable envelope modulation:** a 0.60 s normalized vocal-band amplitude ring probes
     4–8 Hz against out-of-band frequencies (1.5–2.25 Hz, 11.5–18.5 Hz). A fast-over-slow envelope
     difference gated by `confidence` produces the `syllable` (`0...1`) soft pulse.
- **Multiplicative gating.** `confidence` multiplies the spectral base (`vocalBand * center *
  tonality`) by combined modulation (`vibrato` and `syllable`), so steady unmodulated centered
  instruments, noise, percussion, wide pads, and panned synths stay near 0.
- **Measured separation (48 kHz, 2.5 s fixtures, threshold 0.5 after 0.8 s warmup):**
  - Vocal stand-in (330 Hz, 6 Hz vibrato, 5.5 Hz syllables): mean 0.997, max 1.000, vibrato 1.000,
    syllable pulse 0.176–0.593, pitch 329.9 Hz.
  - Vocal stand-in mixed over wide stereo pad: mean 0.849, max 0.946, pitch 327.1 Hz.
  - Sustained vibrato-only vocal: mean 0.648, max 0.650.
  - Syllable-only vocal: mean 0.548, max 0.550.
  - Panned left synth (same vocal modulation): mean 0.000, max 0.000, 0% false positives.
  - Panned 60% right synth (same vocal modulation): mean 0.000, max 0.000, 0% false positives.
  - Wide stereo pad: mean 0.000, max 0.001, 0% false positives.
  - Centered kick/snare/hi-hat 120 BPM loop: mean 0.000, max 0.001, 0% false positives.
  - Centered white noise: mean 0.000, max 0.000, 0% false positives.
  - Centered pink noise: mean 0.000, max 0.000, 0% false positives.
  - Steady unmodulated centered instrument: mean 0.000, max 0.000, 0% false positives.

## Consequences

- `StereoFeatures` and `VocalFeatures` remain `internal` on `LiveFeatures` in Part 1 so
  `scripts/surface.swift` stays clean until Part 2 exposes them to `Visualizer`.
- On mono tracks or mono-only outputs, center dominance is 1.0 and `VocalDetector` still separates
  vocals from drums, noise, and steady instruments via vocal-band concentration, harmonicity,
  vibrato, and syllable modulation.
- Rejected for now: adding Apple's `SoundAnalysis` framework. Deferred unless live listening on
  real tracks shows unacceptable false positives from centered modulated instruments (such as solo
  violin or saxophone with 6 Hz vibrato) and the owner approves a new framework dependency.
- Part 2 will make `StereoFeatures` and `VocalFeatures` public on `LiveFeatures` and wire flock
  spread, L/R onset placement, pan-following orbs, and the vocal figure in `Visualizer`.
