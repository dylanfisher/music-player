# 0612. The forces at 20 a second, a kick's strikes for longer

- **Date:** 2026-12-26
- **Status:** accepted

## Context

A big flock takes its forces a part at a time, each part 30 times a second (ADR 0558), and feels a
hit between its turns by a strike (ADR 0586, ADR 0591). The steer and the passes after it were
still 2.6 of the 6.0 ms a frame took at 4M particles in hard music, on an M1 Max at 3456x2234.
ADR 0591 turned 20 a second down because a kick stood out less, and an earlier trial because a
free look's strands went soft.

Measured since, over four seeds of about 40 kicks each, 131,072 particles: the fast particles'
speed at a kick's peak, over their speed 8 and 16 steps later.

| | 8 steps | 16 steps |
|---|---|---|
| stepped whole | 1.131 | 1.114 |
| 30 a second, strikes for 0.08 s | 1.079 | 1.046 |
| 20 a second, strikes for 0.08 s | 1.085 | 1.056 |
| 20 a second, strikes for 0.14 s | 1.085 | 1.097 |

So a kick lost its shape at either rate where the strikes stopped, not where the turns were long.

## Decision

- **A turn of the forces is 1/20 s** (`HalfSteer.turn`), six parts at 120 Hz. At rest it stays 1/15 s,
  and while a burst, a comet or a flash runs, 1/30 s.
- **The strikes go on for 0.14 s** (`HalfSteer.strikeSeconds`). A hit that no strike gives still
  shortens the turns for 0.08 s: longer would cost whole frames.
- **The sheets' spring is taken at the end of its turn** (`filamentPull`). It is stiff enough that a
  long turn, worked out from its start, can swing a particle through its sheet instead of settling it
  there. The fastest twentieth of a ribbons flock ran 2.6% faster than stepped whole, and now 1.4%.

A frame at 4M went from a mean of 5.95 ms and a 95th percentile of 7.20 to 5.19 and 6.52 in hard
music, and from 6.47 and 7.50 to 5.52 and 6.58 on the helix. At 2M hard music takes 3.31, and took
3.61 a few commits before.

At 4M the picture's light, its sharpest edges and how full the flock is are within 2% of 30 a second
on the free looks, the helix, the sphere and the cells, one or two seeds each, and the strands look as
thin.

## Alternatives considered

- **15 a second**: rejected. It took 0.3 to 0.5 ms more off, but a burst raised the fast particles
  2.03 times over where 30 a second gave 2.25, and the flock ran 7% faster than stepped whole.
- **A strike in every step for the 0.14 s**: rejected. A kick stood out as in a flock stepped whole
  (1.101 and 1.112), but the strikes took 2.3 ms in a frame that had them, and the 95th percentile rose
  past what it was.
- **Short turns while a kick runs, no longer strikes**: rejected, no better than 30 a second.
- **The density and the flow read further ahead in the turn**: rejected, no change.

## Consequences

`HalfSteerTests` measures a kick over 16 steps, not 8, where the longer strikes show. In its flock of
65,536 a burst's rise reads 4% lower than at 30 a second, because the flock is faster before the first
one: the peaks are as high.
