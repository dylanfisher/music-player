# 0471. The reverb and the crash, read and answered

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Plan entry 17 queued two new readings of the sound, each behind a lever at 0: space over time
(start by wiring the reverb to how long trails and afterglow last) and more drum kinds (the
crash and the cymbal swell first). Nothing outside `Analysis` read the deep map's
`reverbSeconds`, and nothing read a crash: the trackers hear a kick, a snare and the hats.

## Decision

**Space Answer** (default 0). `DeepMap.reverbSeconds` and its confidence become `package`.
`SpaceAnswer` reads the reverb as wetness, -1 to 1: 0 at 0.8 s, whole wet at 2.5 s, whole dry
at 0.3 s, by octaves, times the confidence's smooth step over 0.2 to 0.6. Times the lever, eased
over a bar, it scales the streaks' length, the slow trails' length and the speed trails end
at by up to 0.7 octaves each way, each clamped to its range. The map holds the reverb once per
track, so the answer is per track: a dry verse opening into a wet chorus doesn't show yet.

## Alternatives considered

- **A reverb per section stored in the map** — rejected for now: stored maps have one shape,
  and a new field remakes every map.
- **A live reverb from the bands' fall after a hit** — not tried: the analyzer's 0.3 s release
  hides any tail under about 0.7 s, so it would only tell wet from very wet.
- **The hits' own afterglow** (the sparkle's and the wave's fades) — left: they are the
  renderer's constants, and this slice stays in `Choreography`.

## Consequences

- On a hard track the streaks often sit at their longest already, so a wet one lengthens
  them little there; the slow trails and the dry side show more.
- The constants are set on generated maps only; unchecked on real maps.
