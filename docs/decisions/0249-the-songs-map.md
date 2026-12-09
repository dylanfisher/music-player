# 0249. The song's map

- **Date:** 2026-12-08
- **Status:** accepted

## Context

The owner, on 2026-12-08: the visualizer should look far ahead and judge the whole song, so it
can plan a look for each section, the largest burst for the largest drop, no burst for a change
that goes nowhere, and a calm track slow from its start. The live director (ADR 0246, 0247)
knows only what it has heard: its intensity range, its calm and its tempo take tens of seconds
to settle. Phase 99i reads the whole file once more when a track starts and keeps a map of it.
This record covers the Core half: the map, how it is made and kept. The director half, which
plans from it, comes after 99h.

## Decision

**What the map holds** (`SongMap`, in `Analysis`, `Sendable` and `Codable`): at 10 frames a
second over the whole track, the intensity, the level, the low bands' mean and the onsets a
second, each in 8 bits (about 24 kB for ten minutes, 860 kB for six hours, the most it
accepts); a `BeatGrid` (first beat, beat length, count, confidence) or none; the
`SongSection`s; and a `SongCharacter`.

**The same scales as the live director.** The map runs the live analyzer itself
(`LiveAnalyzer`, ADR 0243) over the file, one hop at a time, after the tap's own mono mix and
decimation (`TapDecimator`, now `package`), so its bands, level and onsets are the live ones at
any rate. The level and low bands are averaged over each tenth; the onset rate counts all three
groups' onsets over 3 s. The intensity is the live mix (0.45 level, 0.35 low bands, 0.2 onset
density, `IntensityMix`) over 3 s, scaled between the track's range and capped by the absolute
mix as `Intensity.scaled` does, but the range is the whole track's: its bottom is the 5th
percentile of the heard frames, so a fade in or out isn't the range (with the true minimum,
the outro of a hard techno track left everything else at 0.98).

**The beat** is found in the low group's spectral flux, one value a hop, not in the live low
onsets: under a hard kick a bass line fires those between the beats, and their adaptive
threshold can miss the kick (a hard techno reference gave 8 low onsets a second and no
pattern). The flux's peaks (the largest within half the shortest beat, over 0.2 and twice the
mean of 4 s around it) are judged in 8 s windows at every tempo from 70 to 180 BPM in quarter
steps, each window scoring the geometric mean of the share of its beats with a peak and the
share of its peaks on a beat, so neither a slow grid that random peaks fill nor a fast one
with empty beats wins. The best tempo is then judged against its half and double: the double replaces it if it
scores 85% of it and the peaks between the best's beats are 85% as many and 0.6 times as
strong as those on them (a bass note between kicks fills the double's beats without being a
beat), and the half replaces it if it scores 60% and those peaks are not; a tempo outside
90 to 140 BPM gives way to its half or double inside it at 90%. The phase comes from a window
of at least 8 peaks. The tempo is then fitted
by least squares to the peaks on its beat, taken outward from the best window so the tempo's
error never adds up to a beat. Confidence is the share of peaks on a beat or a quarter of one
above chance (0.48); under 0.3, or under 16 peaks on the beat, there is no grid. One tempo per
track: music that drifts or changes tempo gets none.

**Sections** are found where the frames' profiles (16 bands, and onset density at half the
weight) averaged over 6 s before and after differ most, at least 0.05 and half the 95th
percentile of those changes, 8 s apart at least, snapped to the nearest beat. That threshold
is relative to the track's own noise, so a pad that only wanders gave 35 and 57 sections in
two ambient references; neighboring sections are then merged, the most alike pair first, while
their mean intensities differ by under 0.1 or their profiles are within 0.01 (RMS), and in a
calm track (0.6 or more) a part under 25 s, but not an intro or outro, joins the neighbor
it is likelier to belong to. The references come out at 4 to 11 sections. A kind comes
from the intensity: the first part quieter than the next is the **intro**, the last quieter
than the one before the **outro**; a part rising 0.2 across itself into a more intense one is
a **build**; a part well under the one before it (0.15), with something well over it later,
is a **breakdown**, which can span parts; a **drop** rises at least 0.4 from the quietest
point since the music was last nearly as intense, jumps 0.2 from the end of the part before,
is at least 0.5 intense and has a hit a second; the rest is **main**. Drops are ranked by that
rise. A section that is no drop but rises as far into a part at least 0.5 intense and 0.2
above the track's median intensity has an **arrival rank** by its rise, 1 the largest: a calm
track has no drops, and its swells are what the director marks. A drop has no arrival rank. A part whose mean profile is within 0.02 (RMS) of an earlier, non-adjacent one is a
return of it (`returnOf`), whatever its kind, since a second drop is both.

**Hits, not onsets, for the character.** A loud ambient track fires 10 live onsets a second on
its texture's flicker, and a drone's beating fires hard low ones. A hit is a mid or high onset
with a flux of 0.5 or more: hard techno has about 4 a second, the ambient references under 1.
The character, 0 to 1 each: **calm** (0.4 sparse hits, 0.35 no beat, 0.1 a low level, 0.15
little bass, on `Calm`'s level and bass scales), **hardness** (0.3 low bands and 0.5 hits in
the intense parts, 0.2 the beat), **drops** (the largest drop's rise, 0.15 to 0.5) and
**pace** (the tempo, weighted by the beat's confidence, and the hits a second). A track with
calm 0.6 or more has no drops: its rises are swells.

**How it is made and kept.** `SongMapper.map(of:progress:)` reads the store first, else decodes
the file on `FileAnalyzer`'s path (`FileDecoder`, float client format) on a detached task at
utility priority, cancelled with the task that awaits it, and stores the result. DSD, a
non-finite sample or a file with no audio throws; nothing is stored then. `SongMapStore` keeps
maps in a `CacheFolder` named by a hash of the path and the file's stamp, as
`SpectrogramStore` does (ADR 0115): a changed file is mapped again, bytes that don't decode
(strict keys at every level, frame counts that match the length, sections that cover the track
in order, drop ranks 1 to n) are discarded and logged, and it trims itself past 20 MB.

**Cost** (M1 Max, release): a 10-minute 16/44.1 FLAC 1.1 s, a 10-minute 24/96 one 3.2 s, the
same on the slow simulated NAS 7.8 s, each adding under 10 MB at its peak; the owner's
references, from the page cache, 0.8 to 2.6 s for 7 to 22 minutes and 4.6 s for a 48-minute
48 kHz FLAC, 7.6 MB at the peak. Most of the 24/96 time is AudioToolbox decoding full-band
noise; the map's own work is under a second, so nothing was decimated before the decode.

**Time.** Every time in the map is the time of the audio it describes. A frame holds the
windows centered in it (the window's end less half its length); a beat is stamped a quarter of
a window before the end of the window whose flux peaks, where a click is when the Hann window
rises fastest, which lands a kick within a millisecond. A map of a file that decodes to under
98% of the length its decoder states isn't kept (`AnalysisError.shortRead`); a value that
isn't a number can't be packed (a precondition failure), and `frame(at:)` answers the first
frame for a time that isn't a number, since the draw path reads it.

## What the director half needs

- The App tier makes one `SongMapStore` in the Caches folder (a `songMapDirectory` beside
  `spectrogramDirectory`) and one `SongMapper`, calls `map(of:)` in a task when a track starts,
  cancels it when the track changes, and hands the value to the visualizer with the track; the
  visualizer reads no file.
- It makes public what it reads, as it reads it: `frame(at:)` (intensity, level, low,
  onsetRate), `section(at:)`, `sections` with `kind`, `rise`, `dropRank` and `returnOf`, `beats`
  with `seconds(ofBeat:)` and `nearestBeat(to:)`, `character`, `durationSeconds`.
- `Intensity` moves its mix and scaling onto `IntensityMix`, so the two can't drift; until it
  does, the constants are copied there. `Calm`'s level and bass scales are copied in
  `SongCharacter` the same way, and 99h's `TrackCharacter` should take the map's character as
  its prior over the tags'.
- Constants copied from the Visualizer, which the director half removes by having the
  Visualizer import them from Core: `IntensityMix` (from `Intensity.swift`),
  `SongCharacter.quietLevel` and `quietLow` (from `Calm.swift`), and `BeatGrid`'s BPM limits and
  match shares (from `BeatClock.swift`). Phase 99i does not move them.
- It compares the map with what it hears (the beat's phase against the playing position, the
  intensity against the live one) and falls back to the live director when they disagree.

## Alternatives considered

- **A second, coarser analysis at a hop sized for ten frames a second** — rejected: the map's
  values would not be the live ones, and the live analyzer costs well under a second for ten
  minutes.
- **The live low onsets for the beat** — rejected after the hard techno reference: no grid.
- **The track's true minimum and maximum for the range** — rejected after the same reference.
- **Onsets for calm and hardness** — rejected: the ambient references read as busy.

## Consequences

- Every threshold above was tuned on four of the owner's tracks and on generated audio; the
  tests use only generated audio. `SONG_MAP_FILE=<path> swift test --filter
  aReferenceTrackIsMappedAndDrawn` prints a file's map and draws it under `.build/song-maps`.
- A track whose tempo changes, a DJ mix or a live drummer, gets no grid.
- An ambient track can still get a dozen `main` sections; the director should weigh a
  section by its change of intensity, not its boundary alone.
- The system decoder clamps a truncated WAV's stated length to the bytes left, so the short
  read has no test from a generated file.
