# 0565. Slower forces at rest, and close sprites as spots

- **Date:** 2026-12-24
- **Status:** accepted

## Context

After ADR 0564 the forces were again the largest share of calm music's frame, and in close views,
where every particle is a soft sprite, adding up the sprites took 2.3 ms of 6.1.

## Decision

- **With no hit for 12 steps, a turn of the forces takes twice as long** (`HalfSteer.restTurns`):
  eight parts at 120 Hz, four at 60. ADR 0558 rejected eight parts because the last of them would
  feel a hit 58 ms late. Here the step a hit lands on goes back to four, so it is felt as soon as
  before. A hit is any drum's push, a shock, a comet, a note, a macro-event, or a pass after the
  steer other than those that hold a form (`isStruck`). Where the parts double, each takes the
  seconds since its own last turn.
- **A big flock's sprites are drawn as spots** (`tileSpots`). A sprite is the falloff of a circle
  2.2 pixels round, drawn along its streak. Its light goes to the pixels its streak passes, split
  between the two rows it lies between, and each tile's sum is then spread by one 3x3 kernel. The
  kernel is the least-squares fit of that falloff over all places in a pixel: a still sprite's
  peak is 0.158 to 0.215 of its light where the circle's is 0.170 to 0.196. From 1M particles,
  and only at the default radius; a smaller flock, another radius and the hardware's path keep
  the exact circle.

`PassTablePerfTests`, 120 frames, mean / p95 in ms:

| | before | after |
|---|---|---|
| calm, the forces slower at rest | 3.86 / 4.12 | 3.50 / 3.86 |
| zoom, sprites as spots | 6.11 / 6.53 | 5.42 / 5.89 |

## Alternatives considered

- **Eight parts between hits in hard music too** — rejected: there a shock or a kick's push is
  on for two steps in three, and a small shock's front crosses more than its width in eight
  steps, so some blocks would miss it. It would save an estimated 0.25 ms of the mean and none of
  p95.
- **Fewer sprites, each brighter** — rejected without building it: the spots save more, with no
  grain.
- **A 5x5 kernel** — rejected: worked out, its error is 8% where the 3x3's is 9, and it reads
  more than twice as much.

## Consequences

A kernel for another radius has to be fitted again (`LineTiles.spotRadius`). A new pass after the
steer counts as a hit until it is named among those that hold a form.
