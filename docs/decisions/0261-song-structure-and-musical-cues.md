# 0261. Deep song structure and musical cues

- **Date:** 2026-12-09
- **Status:** accepted (Part 1 Analysis complete; Part 2 Visualizer directing follows)

## Context

Phase 99v deepens the visualizer's musical directing so it responds to whole-song structure
(repeating verse/chorus sections, pre-drop rests, and sustained peak-intensity climaxes) and
real-time instrumental cues (hi-hat patterns and periodic accents, TB-303-style resonant acid
filter sweeps, and persistent repeating synth motifs).

Part 1 adds these capabilities inside `Analysis` (`SectionFinder`, `SongSection`, `SongMap`,
`AccentTracker`, and `SynthMotifTracker`) with generated fixture tests before Part 2 exposes
them to `Visualizer`.

## Decision

### Song structure in `SongMap` and `SectionFinder`

- **Canonical repeat recognition (`SongSection.returnOf`).** `SectionFinder` previously matched
  sections only by raw Euclidean RMS profile distance under `0.02` and could chain returns
  transitively (`B3 -> B2 -> B1`). It now combines raw profile distance (`< 0.045`), mean-centered
  16-band shape distance (`< 0.032`, or `< 0.022` for loudness-shifted repeats), onset-density
  compatibility (`<= 0.12`), and mean intensity compatibility (`<= 0.22`), always linking back to
  the canonical first occurrence (`sections[earlier].returnOf ?? earlier`) and never to the
  immediately preceding section's root. This recognizes A/B/A/B/C/B verse/chorus/bridge structures
  including a louder final chorus without matching unrelated sections.
- **Pre-drop rests (`SongSection.preDropRestSeconds`).** Short quiet dips or silences (0.5–4.0 s)
  immediately preceding a drop are detected from unsmoothed per-frame `level` (0.1 s frames) so
  the 3 s `intensity` smoothing window cannot hide them. When a section boundary lands at the start
  of a leading silence before a sharp level jump, `advancePastLeadingRests` advances the boundary
  to the actual drop onset (snapped to the beat grid within 0.25 s). A rest must be at least 0.18
  below the drop's opening level and at least 0.12 below the 2 s preceding the rest, separating
  short pre-drop rests from long quiet breakdowns.
- **Peak-intensity stretches (`SongMap.peakStretches`).** `SectionFinder.peakStretches` finds
  sustained windows (`>= 4.0` s, bridging dips up to `1.5` s) where `intensity` stays within
  `0.15` of the track maximum and at least `0.72`. Calm tracks whose intensity stays below `0.72`
  emit no stretches. `PeakStretch` and `preDropRestSeconds` serialize under `StrictKeys` with
  range and ordering validation.

### Live hi-hat and percussive accent tracker (`AccentTracker`)

- **5–14 kHz spectral flux.** Runs per 256-sample hop inside `LiveAnalyzer` with pre-allocated
  buffers (zero per-hop heap allocations). Computes positive dB-scale bin flux across 5–14 kHz
  against an adaptive mean flux (`1.65x`, floor `0.035`) with a `45 ms` refractory window
  (supporting 16th notes past 174 BPM) and a `-65 dB` power floor so bare low kicks and silence
  produce zero triggers.
- **Rate and accent prominence (`AccentFeatures`).** Exposes `hiHatPulse` (`0...1`, 75 ms decay),
  `hiHatRate` (trailing 1.5 s hit count per second, lightly smoothed), and `accentStrength`
  (`0...1`, comparing each hit's peak high-band amplitude across the 3-hop attack window against
  the median of the last 12 hits via `smoothstep(1.35, 2.20)`). Using the median keeps steady
  equal-level hats near `0` while periodic every-4th or every-8th accents spike cleanly above
  `0.70`.

### Live acid filter-sweep and synth motif tracker (`SynthMotifTracker`)

- **Resonant acid filter sweeps (200 Hz–4.5 kHz).** Computes per-bin dB power once per hop into a
  pre-allocated scratch array. Each local peak within 18 dB of the acid-band maximum is scored by
  prominence above its surrounding local floor (excluding ±4 bins for filter skirts, averaging out
  to ±16 bins) mapped via `smoothstep(12.5, 22.5)` into `acidResonance`. Parabolic interpolation
  yields log-normalized `acidFrequency` (`0...1`), and differentiating the smoothed frequency
  (gated by `acidResonance`) produces signed `acidSweepVelocity` (`-1...1`).
- **Persistent narrowband synth motifs (150 Hz–5 kHz).** Selects the strongest local peak with
  tight-window prominence (`smoothstep(12.0, 26.0) > 0.30`). Once a candidate holds within ~1
  semitone (`0.018` normalized) for `0.16 s`, it confirms a persistent motif (`motifConfidence`,
  `motifFrequency`, `motifResonance`). When a confirmed motif shifts by at least ~1.5 semitones
  (`0.025` normalized) within a `4.5 s` memory window, `motifChanged` fires a `1.0` pulse.
  Broadband noise and bare low kicks stay near `0` across all fields.

## Consequences

- `SongSection.returnOf`, `SongSection.preDropRestSeconds`, `SongMap.peakStretches`,
  `AccentFeatures` (`LiveFeatures.accents`), and `SynthFeatures` (`LiveFeatures.synth`) stay
  `internal` in Part 1 so `scripts/surface.swift` passes cleanly until Part 2 exposes them to
  `Visualizer`.
- Stored `SongMap` files change shape (adding `peakStretches` and optional `preDropRestSeconds`);
  under the pre-release rule, older cached maps fail `StrictKeys` decoding and are rebuilt
  automatically by `SongMapStore`.
- Part 2 will widen the needed fields to `package`/`public` and wire chorus recall, pre-drop rest
  condensation, peak-stretch showcase fireworks, hi-hat/accent reactions, acid sweep morphing, and
  persistent synth motif orbs in `Visualizer`.
