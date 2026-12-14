# 0358. A build under a field takeover

- **Date:** 2026-12-14
- **Status:** accepted

## Context

Phase 99, item 10, round 3. The build's rise and the drop's release (ADR 0325) give way to what
holds the flock, a field takeover (ADR 0257) among them. A field takeover holds the whole frame
for one to three phrases at full weight, so a build under one showed nothing and its drop threw
nothing: on 23-edrush-mystery-machine the rise stays 0 from 313 s to the drop at 317.2 s, and
the haze looks the same with Build Rise at 0. The hold of ADR 0355 can't help, as there is no
peak to hold.

## Decision

All by forces the flock already has, with no new displacement and the camera untouched:

- **The rise shows through the field** (`Director.stepRise`): a field takeover holds only
  `1 - underField` of it, `underField` 0.3, so the rise's gather and turn act at about a third
  under a whole field. A takeover, a macro-event or a drop's move still hold all of it.
- **The haze winds up** (`Ambience.step`, `windUp`): the same rise given way to all but the
  field, `Director.wound`, times the field's weight, quickens the haze's wind and its layers',
  banks' and cloud's slide by up to `fieldWindUp` (1, twice as fast) at a whole rise. The
  banks' strength is untouched, so the lit share is not moved; with no field it does nothing.
- **The drop throws the haze outward**: the release gives way only to a shape takeover, not
  to a field, and starts from `wound`, which `BuildRelease`'s hold follows, so a field-held
  build leaves the drop its whole rise to throw over its 2 beats.

Both values ride on Build Rise, which drives them: `underField` is a share of its rise, and the
wind-up follows its rise. Build Release drives the throw as before. Without a field takeover,
`wound` is the rise, and every value is as before.

## Measured

Corpus strips at 60 fps, 5 s across each drop, against Build Rise 0
(`.build/item10-rest/round3/field-before/` and `field-after/`):

| drop | rise over the build, before | after | what shows |
|---|---|---|---|
| 23 at 317.2 s | 0 | 0.10 rising to 0.23 | the haze gathers, brightens and winds; at the drop it is thrown out in streaks |
| 06 at 192.4 s | 0.63 to 0.73 | the same | the 60 fps render has no field over this build |

06's field build is in the director's 120 fps timeline (ADR 0355's table); the strip's render
takes another path and draws an ordinary build there, which already reads, gathered into a
ball and let go at the drop.

Wiring tests: `BuildReleaseTests.aBuildUnderAFieldShowsAndItsDropThrowsTheHaze` (mutation: the
release given way to the field again; no throw, it fails) and
`AmbienceTests.aBuildWindsAFieldsHazeUp` (mutation: the wind not wound up; it fails).
`AmbienceGPUTests` passes.

## Consequences

- Under a field, a build's gather and turn now act a little on the haze, and its drop throws it.
- `heldShare` takes the share of the field it counts. Every other caller counts it whole.
