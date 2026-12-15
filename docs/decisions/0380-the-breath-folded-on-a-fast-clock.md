# 0380. The breath folded on a fast clock

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Phase 99, item 10. ADR 0357's breath swells and settles once on every beat of the clock. It
keeps the swell's speed under a 0.6 s beat's by making a shorter beat swell less, but nothing
keeps down how often it swells: on 05-harry-hunt-c-u-soon's clock, locked at 180 BPM, the whole
flock swelled and settled three times a second, which read as a flicker, not a breath (ADR
0357's Consequences). A clock that fast is often counting 8ths, as ADR 0342 found for the
camera's patterns.

## Decision

**On a clock that counts fast the breath is folded as the camera's patterns are.**
`Director.breath` takes one breath over `CameraPattern.Count.stride` beats: 1 for a beat of
`CameraPattern.shortestBeat` (0.4 s, 150 BPM) or longer, 2 under it down to 0.2 s, and so on.
Its phase runs over those beats, counted from the clock's beats, so a breath starts on a beat
the clock counts even. The fold is the camera's, reused: the 0.4 s is the same fact about the
clock's misreads, so it is defined once.

**The swell's depth stays the clock's own beat's.** `Direction.breath`'s z is still the
clock's beat, which `PulseBreath.swelled` scales the depth by, so a folded breath is as deep
as the beat's was and rises over twice the time: slower and no larger. Giving the folded
breath the depth of its longer period would nearly double it at 180 BPM (2.8% to 5% of each
particle's distance), a larger whole-flock swell, which the owner rules out.

## Measured

The swell over 8 s of a clock following a grid, at Pulse Breath 1 (`FlockEventsTests.breathSwell`):
turns between swelling and settling a second, and the deepest swell.

| BPM | before: turns/s | after: turns/s | deepest, before and after |
|---|---|---|---|
| 90 | 2.875 | 2.875 | 0.050 |
| 120 | 3.875 | 3.875 | 0.0417 |
| 140 | 4.625 | 4.625 | 0.0357 |
| 150 | 4.875 | 4.875 | 0.0333 |
| 160 | 5.25 | 2.625 | 0.0312 |
| 180 | 5.875 | 2.875 | 0.0278 |

At 150 BPM the beat is 0.4 s and isn't folded. The deepest swell doesn't change, so the
breath's strength doesn't, and its rigidity (`HitStills/measureAnAnswersRigidity`) wasn't
measured again; its peak speed at 180 BPM halves.

- **Tests:** `theBreathDoesntFlickerOnAFastClock` expects no more turns a second at 180 BPM
  than at 120 and a swell no deeper than the clock's beat allows; with the fold removed it
  fails at 5.875 turns against 3.875, and with z the folded beat it fails at 0.05 against
  0.0278. `theBreathAtAnOrdinaryTempoIsOneABeat` expects the breath at 90, 120 and 140 BPM to
  be exactly the clock's phase and beat each frame; with the fold reaching a beat under 0.43 s
  it fails at 140. `thePulsesBreathSwellsTheStoredFlock` (0.5 s beat) passes unchanged.

## Consequences

- At 150 BPM and slower every breath is as before, frame for frame.
- A live clock whose beat crosses 0.4 s changes the fold and moves the breath's phase in one
  frame, which jolts the swell once. The camera's patterns have the same edge; neither is
  given a hysteresis until a track shows it.
- A clock's `align` to a phrase can move its count by an odd number of beats, which moves a
  folded breath's phase by half a breath once.
