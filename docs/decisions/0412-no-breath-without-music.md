# 0412. No breath where there is no music

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 3. The owner's snapshot on "Love Hurts" (33) at 60.2 s: "the beat has
stopped but the shape is still doing the pulsing/swelling motion, which doesn't make sense".
The breath (ADR 0327, ADR 0357) runs while the beat clock is locked and no kick is heard. With
the map's grid the clock follows the grid (`BeatClock.follow`), which keeps it locked through
a breakdown, so in 33's breakdown from 51 s, at intensity 0 (the map's range), the body swelled
about 5% on every beat with nothing to swell to. Off the grid this doesn't happen: the live
clock needs low onsets to stay locked and unlocks after 32 beats without one.

Two other gates were rejected: low onsets, since bass notes fire inside this breakdown, and
`SongCues.isBreakdown`, which is false there.

## Decision

On the map's grid the breath's target is scaled by how much music there is: a smoothstep of
the intensity (`Intensity.value`, the 3 s follower, on the map's range) from 0 at 0 to whole at
0.15 (`Director.breathMusic`), eased over the breath's 2 beats as before. The calm tracks the
breath is for sit at 0.5 to 0.7 and keep it whole.

Off the grid it isn't scaled. With no map there is no range to measure against, and a steady
quiet signal reads an intensity near 0 (the absolute mix under `IntensityMix.quietMix`), so the
same ramp there would take the breath from quiet music that has a beat:
`FlockEventsTests.thePulsesBreathSwellsTheStoredFlock`, a steady quiet pulse, failed with it.

## Measured

The corpus timeline, Pulse Breath's size (the director's `breath.x`):

| track | before: 53–61 s | after: 53–61 s | whole track, mean |
|---|---|---|---|
| 33-andres-love-hurts (grid at 119.9) | 1.00 throughout | 0.44 at 53.0 s, eased to 0.00 by 60 s, mean 0.07 | 0.52 → 0.47 |
| 02-vapourspace-breathe (no grid) | 0 | 0 | 0.38 → 0.38, unchanged |

On 33 the intensity falls from 0.40 at 50 s to 0 at 53 s, and the breath, whole until 51.5 s,
eases out over the next beats. 02's map has no grid, so its breath is as before frame for
frame.

## Consequences

- `SongPlanTests.theBreathStandsDownWhereThereIsNoMusic` holds it: calm music on a planned grid,
  a near silent breakdown with no onsets from 40 to 70 s; whole before and after, under 0.01
  from 50 to 70 s. Without the scale it is whole through the breakdown.
- `FlockEventsTests`' three breath tests, `AmbienceGPUTests.theLitShareHoldsOnACalmSignal` and
  `FlockRendererTests.hardTechnoStaysTightWithoutCollapsing` pass as written.
- A quiet passage of a calm track whose intensity on its map's range falls under 0.15 loses
  some of its breath too, eased.
