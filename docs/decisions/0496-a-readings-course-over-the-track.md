# 0496. A reading's course over the track, the acid line's first

- **Date:** 2026-12-21
- **Status:** accepted; what is heard as the line is amended by
  [0631](0631-an-acid-line-by-how-far-it-travels.md)

## Context

The owner asked whether the director reads how the acid line changes across the whole song.
It didn't: Acid Rise read three live values eased over 0.25 s, so a half-open filter in the
intro and at the track's peak gave the same answer, and Alphawave's 303 "picking up intensity"
over minutes did nothing (plan 4f to 4h). Plan 4f's survey ranked the readings worth storing
over a track: the acid line first, since the map's pass already computes it every hop
(`synthMotifTracker` runs outside `LiveAnalyzer`'s tracker gate) and drops it.

## Decision

**One shape, `Course`** (Analysis), for every reading stored over a track: a byte a second of
the value, 0 to 1, as `SoundLayers.Layer` keeps a strength, and the stretches it is present
(`SoundLayers.Stretch`, in order, apart). Only those two are encoded; on decode, as when made,
it finds the track's own low, middle and high (the 10th, 50th and 90th percentiles of the
present seconds) and the peak (the middle of the present second whose 9 s around it are
highest). Readers: `value(at:)`, `mean(from:to:)`, `isPresent(at:)`. A course is built from
values a second and a heard flag a second: runs apart by under a hold are joined, a run under
it dropped, a value outside every stretch 0, and none at all is nil.

**The acid line's** is `DeepMap.acid`. Each second is the mean of `SynthFeatures.acidLine`
(the resonance's heard share times the filter's opening, pushed by its sweep), the very value
Acid Rise answers live, so both share one scale: `acidHeard`, `acidSweepShare` and the
opening moved from `AcidRise` to `SynthFeatures` in Analysis. A second is heard where the
heard share averages 0.5; the hold is 4 s. Cost: it rides on the pass's existing synth
tracker, a few sums a hop, about 2 bytes a second of map stored.

**The stored map has one shape.** `SongMapStore.analysisRevision` went to 8, so every stored
map is made again once. An older revision's map, handed on stale while the new one is made
(ADR 0436), has no course, and the director reads the line live until the new map arrives.

**Acid Rise reads it** (plan 4h), under Acid Rise, no new lever. The live openness is taken
against the course's low and high, as far as that range is wide (none under 0.05, whole from
0.3, smooth between), so a line that barely moves keeps the fixed 200 Hz to 4.5 kHz scale and
its noise isn't swung. A long term, the course's mean over the 12 bars ending a bar ahead,
against the same range, adds up to 0.4 while the resonance is heard; the two are one rise,
capped at the lever. Both ease in and out over a bar, on a track change and when a map
arrives mid-track; with no course the rise is the live one exactly. The line's first stretch
is an instrument entrance (`InstrumentEntrances`, family `acid`, ADR 0479), a whole one.

## Alternatives considered

- **A value a bar** — rejected: the course is made before the grid is sure, and a second
  suits the layers' and dissonance's neighbours; the reader averages over bars.
- **Storing the percentiles and peak** — rejected: derived values stored beside their source
  can disagree; finding them on decode costs a sort of a few hundred bytes.
- **The peak as a moment** (ADR 0473) — not now: `MomentAnswer`'s answers are per kind (a
  hit's throw, the quietest's stillness), none fits a line held at its top, and the scaled
  rise already makes the peak the whole answer.
- **A version field** — rejected: pre-release, the revision in the store's key discards it.

## Consequences

- The next readings (drum patterns by section, each band's loudness range, the hats' density)
  are `Course`s beside `acid`, each in its own branch, each bumping the revision.
- A sine pad between 200 Hz and 4.5 kHz reads as resonant to the tracker, live and in the
  course alike; unjudged on real tracks, as are the 0.4 reach and 12 bars.
