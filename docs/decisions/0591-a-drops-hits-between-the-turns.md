# 0591. A drop's hits between the turns of the forces

- **Date:** 2026-12-25
- **Status:** accepted; the turn's length and the kick's strikes are ADR 0612's

## Context

At 120 Hz a big flock took its forces a quarter at a time, and a kick's pushes between the turns
(ADR 0586). A burst, a comet, a crash's shell, a flash and a slam still halved the turns for 0.08 s:
frames of 5.3 to 5.9 ms on average where the rest took 4.0, at 2M particles and 3456x2234 on an M1
Max. Over 150 s of hard music from four seeds, between 21% and 90% of the frames just after a hit
had one of them. The steer and the passes after it were still the longest part of any frame.

## Decision

- **A strike gives nearly every hit** (`HitStrike`): the burst's shocks, the comets (`CometPush`,
  which the steer shares) and the crash's shell in its own kernel, and a slam, a chain of
  detonations, a collision and a snap by running their passes over the struck part
  (`AfterSteer.sudden`). At its turn a part takes the rest of each. A hit that travels, a rift, and a
  slam or a chain while the flock's own time is held still shorten the turns.
- **A turn of the forces stays 1/30 s** (`HalfSteer.turn`), 1/15 s at rest (ADR 0565). A part feels a
  hit every 1/60 s, at its turn or by a strike, while the hit runs.
- **Each part has its own record of its last turn and strike**, so it gets each step's push once,
  whatever the numbers of parts and of steps between strikes.

Measured with turns of 1/20 s but, as landed, 1/30 s while a burst or a comet runs: at 2M particles,
3456x2234 and 120 Hz a burst each second went from a mean of 4.26 ms and a 95th percentile of 6.47 to
4.04 and 5.01, and one with a comet and a slam from 4.42 and 6.52 to 4.37 and 5.49, in one run on a busier
Mac. The build as landed has not been timed.

## Alternatives considered

- **Turns of 1/20 s, six parts at 120 Hz**: rejected. It took 0.2 ms more off hard music, the sphere and
  lightning (3.97 to 3.77 on average) and nothing off calm. But in a test's flock of 65,536 a kick stood
  out 0.79 as much as in one stepped whole, against 0.88, and the owner wants more snap, not less.
- **1/15 s in hard music too**: rejected. It took 0.2 ms more off again, but the flock was 5% faster on
  average, 10% with a burst, and the picture 1 to 4% brighter.
- **Strikes for as long as a hit runs**: rejected with turns of 1/30 s. The speed check read hard music,
  the sphere and the helix 0.3 to 0.6 ms slower; turns of 1/20 s had needed them.
- **The free look's sheets with a spring matched to the longer turn**: rejected, no closer.
- **One encoder for the grids and the steer**: rejected, 0.02 ms of the 0.35 between encoders. The
  largest gap, 0.08 before the last render, is the lines' texture handed on.

## Consequences

A new sudden push belongs in the strike, or in `AfterSteer.sudden` if it is a pass after the steer.
The numbers in ADR 0586 for hits that shorten the turns no longer hold. The 7 to 19 ms frame where the
swimmers first join is the tests' own: see [testing](../testing.md).
