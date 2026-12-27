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
  `motifFrequency`; `motifResonance`, which nothing read, is gone since plan entry 38 E). When a confirmed motif shifts by at least ~1.5 semitones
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

## Amended 2026-12-10: the trackers rebuilt (99v-b)

Read from the code, Part 1's trackers weren't what Part 2 assumes: `Melody` was the strongest
of 12 folded pitch classes, so a drone held it; the motif tracker found no cycle; its acid
sweep was any prominent partial; `AccentTracker` found no pattern. Each is rebuilt in its own
file in `Analysis`, as a value type that takes one hop's spectrum and holds its own state, so
the same code runs live in `LiveAnalyzer` and offline over a whole file through `TrackerRun`,
which 99v0c's deep map calls. Each reading carries a confidence. Only the melody is wired
to the director, through `Melody`; the others wait for 99v-c.

### The melody (`MelodyTracker`, `HarmonicSalience`)

- **Salience by harmonic summation** (Salamon and Gómez 2011) from the struck notes'
  4096-point spectrum, which `StruckNotes` now hands on after each hop: the 30 strongest peaks
  within 40 dB of the loudest, each placed by a parabola, each standing 10 dB over the bins 3
  to 6 away (noise's peaks don't, a held partial does), summed with 8 harmonics weighted 0.8
  each into 10-cent bins from 55 Hz to 1.76 kHz, with the A-weighting (the standard inverse of
  the 40-phon contour: −30 dB at 55 Hz, −11 dB at 220 Hz) as the equal-loudness weighting.
- **The bass's own partials aren't summed.** The weighting alone doesn't keep the bass out:
  a bass from A2 up lifts the tune's register with its partials, and the melody followed it
  (a louder bass line at A2 under a lead: 285 of 1,159 confident readings on the lead). A
  bass at A1 kept out only because the prominence check drops partials five bins apart. Now
  the lowest peak under 200 Hz within 20 dB of the loudest is the bass, and a peak within 30
  cents of one of its harmonics, no louder than a sawtooth's harmonic there by 3 dB, is its
  own partial and is left out of the sum (1,109 of 1,284 on the lead). A lead note on one of
  the bass's harmonics stands louder than the partial would, so it stays.
- **What holds still sinks.** Each bin's mean, over the time so far up to 20 s and never under
  2 s, is taken off, and a contour held within 60 cents for more than 2 s (four beats at 120;
  the tracker has no beat) fades out over 2 s more.
- **Contours** join the residual's peaks within 80 cents from hop to hop and end after a
  100 ms gap; the melody is the strongest contour times its motion, kept unless another beats
  it by a fifth.
- **The confidence** is the contour's share of the hop's residual salience (0.06 to 0.18,
  a clean lead reads about 0.2 since its own sub-octaves take the rest), times its motion,
  times its continuity (how much of the last 0.3 s a contour at least 70 ms old led).
- **`Melody` reads it**: its note is the tracker's pitch class and its confidence the
  tracker's, so the melody palette follows a tune and never a drone. `Melody.standing`, the old
  pitch-class reading, stays for `ElementLayers` until 99v-c moves it.
- **What it doesn't yet tell apart:** a held equal-tempered chord whose partials nearly
  coincide (A3's third harmonic and E4's second, 0.7 Hz apart) swells and fades at one pitch
  slowly enough to read as a fresh note for half a second at a time. A contour reborn where one
  ended was tried as carrying its stillness on; it also silenced a riff that returns to its
  notes, which is what the riff tracker reads, so it was dropped. A contour's salience must
  also be fresh: at least a fifth of its bin's salience over that bin's mean.

### The riff (`RiffTracker`)

- A ring of sixteenth-note steps, each the hop-summed chroma (`LiveFeatures.pitchClasses`)
  and the most confident melody note in it, over 64 beats and 16 more for the longest lag. Two
  steps match by the chroma's cosine, and with both melodies confident mostly by whether they
  are one note (a quarter chroma, three quarters note), since the chroma, smoothed over 0.3 s,
  hears a figure's notes together.
- **The figure** is the shortest of 1, 2, 3, 4, 6, 8 and 16 beats at which the steps' mean
  match is at least 0.6, stands at least 0.1 over the match half a beat off (lags of 0.5,
  1.5 and 2.5 beats, where a figure on the beat doesn't line up and a held sound does) and
  over each shorter lag it is a multiple of (as REPET takes the beat spectrum's peak), trusted only
  once three of its cycles are heard; its confidence also needs neighboring steps to differ.
  The search matches the chroma centered on its mean: plain chroma cosines are 0.7 to 0.9
  for any two steps in one key, so the shortest lag always passed, and the figure read 1
  beat on nearly every track; a four-beat figure over a held pad now reads 4. A change is
  still heard on the plain chroma.
- **Not good enough to lead yet:** on the corpus it now finds a figure on almost no hops
  (under 1% of any track's), where before it read 1 beat everywhere: it no longer says
  something false, and says nearly nothing. Its two numbers are for 99v-c to read only once
  it finds figures on the techno tracks a listener hears them on.
- **The change**: where a step stops matching the step one figure back, the figure changed.
  The longest period of 1 to 16 beats, a multiple of the figure, that holds 70% of those
  changes (within a step, at its best phase) is how often, trusted after three of its cycles
  and three changes. So on a one-beat figure moved every 4 beats it reports 1 and 4, apart.
- With no beat it counts in half seconds and marks each new melody note, for a clock to seed
  from. Live, 99v-c gives it the beat clock's beat; offline `TrackerRun` the grid's.

### The acid sweep (`SweepTracker`)

- The bass's pitch is the strongest salience from 30 to 250 Hz with no loudness weighting
  and no prominence check (at 55 Hz the partials, five bins apart, are each other's
  neighbors, so the check dropped them and read an octave or a divisor).
  The levels at its harmonics up to 5 kHz (at least six within 60 dB of the loudest, and the
  first or second within 30 dB, so an arpeggio's shared divisor isn't a bass) are fitted
  with a straight line over log2 of the harmonic's number; the resonance is the harmonic
  standing furthest over it (at least 3 dB), placed by a parabola.
- The resonance is followed in Hz across note changes: a filter's resonance stays where the
  filter is whatever note plays under it, which a fixed filter under a gliding pitch shows.
  Counting only hops whose pitch held, as first built, dropped nearly every hop of an acid
  line that changes note each sixteenth (Higher State read 2%). The confidence is the eased prominence (3 to
  8 dB) times how far the median-of-five resonance moved in the last 2 s (0.3 to 0.8 octave).
  It also needs the resonance read on most of those hops (40 to 70%) and moving smoothly:
  its extent over the path it took (0.15 to 0.35), which a resonance hopping between
  harmonics as the notes change keeps low. Without these two, every track with a bass read
  as a sweep. The cycle is timed from the resonance's crossings of its 8-second mean; a
  reader counts it in beats with `cycleBeats(beatSeconds:)`.
- **Not good enough to lead, so it reports as a hint:** on the corpus it finds Higher
  State's sweeps in places (2% of its hops), but also 23% of TMA3's and 35% of Harry Hunt's,
  where nothing sweeps, after reading the bass without the prominence check and following
  acid lines across notes. Its confidence is scaled to at most 0.4 (`SweepReading.trust`),
  under the 0.5 that leads (`TrackerRun.leading`), so the sweep cannot lead until it tells a
  sweep from steady chords.

### Drums and patterns (`DrumTracker`, `DrumPattern`)

- On the live analysis's 1024-point spectrum every 256 samples. **The kick**: the 30–150 Hz
  bins' power over the sum of their medians of the last 0.4 s (FitzGerald's harmonic part),
  on the 0-to-1 dB scale, rising over two hops past 1.6 times its recent mean and at least
  0.04, with a −30 dB floor under it, so a held bass, however loud, and a tone's splatter as
  its note changes strike none. A rise is a kick only if what it gained from 300 Hz to 1 kHz, bin by bin, is under a
  tenth of what it gained in the lows, or a snare's noise gained twice that: a struck bass
  lifts its harmonics with its lows. **The kick is not usable yet:** a bass note falling to
  A1 gains too little over 300 Hz to tell from a kick (a sawtooth's partials there are
  −12 dB under its lows), so a sequenced bass with no drums still strikes kicks; on 08
  Göttsching, which has none, it reads 5 kicks a bar (9.6 before the check) and four on the
  floor on 92% of its hops. So the kick is a hint, as the sweep is: its confidence is at
  most 0.4 (`DrumTracker.kickTrust`), under `TrackerRun.leading`, and four on the floor
  carries the mean confidence of its kicks (`fourOnTheFloorConfidence`). **The hats** are `AccentTracker`'s, held 9 hops (52 ms) so a
  snare can claim the one at its onset. **The snare or clap**: a 150–600 Hz body and a
  2–8 kHz burst, each against its own 0.4 s median, rising within two hops of each other, and
  the burst still 2 dB over its median four hops (23 ms) on, where a kick's click and a hat
  have faded; reported then, at most 0.5 confident. A snare may land with a kick.
- **Live, each hit is held until read**: a display frame hands the analyzer about three
  hops at once, so `features.drums` holds the strongest of each hit in the hops of the last
  call, as the offline run, hop by hop, finds them all.
- **The pattern** folds each hit in the sixteenth it struck in: a snare and a hat are
  reported up to 52 ms late, which at 128 BPM and up is the next sixteenth, so each reading
  carries how late they are and a sixteenth is folded two sixteenths on.
- **The pattern**: hits' strengths folded by sixteenth into 4, 8 and 16 beats, each fold
  easing 40% toward each new cycle; 8 counts when its halves differ by a quarter of its mean,
  16 likewise, else 4 when its sixteenths spread; each trusted after three cycles. **Four on
  the floor**: a kick within an eighth of a beat on 6 of the last 8 beats; its entrance is a
  pulse, and in `TrackerRun` a surge when a riff led (`TrackerRun.leading`, 0.5) within the
  last second.

### What the trackers cost

- The trackers about double the live analyzer's work. The song's map reads none of them, so
  `SongMapBuilder` runs its analyzer with `LiveAnalyzer(trackers: false)`, and a test holds
  that the map is the same either way; the live path and `TrackerRun` run them all. The live
  analyzer's own older tests, which read no tracker, run without them too.
- **Their tests have a target of their own, `AnalysisTrackerTests`.** Each synthesizes and
  analyzes up to 40 s of audio without awaiting, holding one of the threads Swift Testing's
  tests share until it ends. In `AnalysisTests` side by side they held them all, and the
  async tests there (`LibraryAnalysisTests`, `StagedOriginTests`), which wait for a thread
  after each `await`, missed their deadlines even on a quiet Mac. One at a time under a
  serialized suite they still held a thread from the start for the whole run, and a staged
  file's test missed its 10 s wait in one run of three; with the suites moved out,
  `AnalysisTests` passed three runs of three. The deadlines stay as they are. `SongAudio`,
  which both targets' tests generate drums with, moved to `Fixtures`.
