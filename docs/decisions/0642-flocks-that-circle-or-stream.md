# 0642. Flocks that circle or stream, by how much is round them

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0629](0629-tempers-the-particles-hand-on.md)

## Context

Calm music has no cuts and no predator, so its flocks only drift (plan entry 30). In fish, groups of 300 circle
much of the time and groups of 30 mostly stream. Two things had gone wrong before: 4ad's trial ended as one
steady wheel that never stopped, and three trials that turned the dense body made it soft. The flocks beside the
body keep their edges.

## Decision

**In soft music a flock that has parted from the body turns on itself the more of its own kind its particles have
round them, and else streams** (`Circling`, `CirclingField`). Nothing says which flock does what.

- **How much is round a place** is the tempers' sum, spread from cell to cell over 0.42 body radii and fading in
  1.2 s. Its slope gives the way out from the middle of the flock. How dense the flock is right there counts
  against it, or a small tight knot reads as large.
- **Each cell holds an axis,** as long as the turning is strong, shared with cells of the same temper. Held sound
  feeds it, by how much is round the cell. It leans to the way the flock already curls and to an axis that wanders,
  each temper's own.
- **It runs down.** Without held sound it dies in 2.5 s. While it lasts the cells tire, over 20 s, and rest over 15.
- **Held sound** is a level that lasts: one that comes up in 0.8 s and is lost in 0.3, on the track's own range.
- **A particle goes round the axis at a pace of its own,** the farther in the slower but the sooner round, so a
  flock shears and never turns as one piece. Each settles at a distance of its own, farther where it is crowded.
- **With little round it, it goes the way of those beside it.** Those ahead go on and those behind trail, so a small
  flock has a head and a tail. A large one that tears loses a school, which streams off by the same rule.
- **How soft the music is** (`Tempers.Frame.soft`) scales all of it, so on hard, loud music it is gone and the
  predator has the flocks to itself.

The lever is Circling Flocks, default 1. At 0, and with Many Flocks at 0, nothing runs and nothing is made. The
particles' pass comes after `temperParticles`, which keeps its rounding, and before the predator's.

**What others may read:** on the steer's encoder the textures `CirclingField.roundIndex` (the tempers' sum round a
cell) and `axisIndex` (its axis, and in w how tired it is).

## Alternatives considered

- **The turning round the measured middle of a flock** — rejected: it needs a list of flocks.
- **The flock's own velocity against its middle as the seed** — tried: a flock that drifts reads as turning one way on
  one side and the other way on the other. The curl of its velocity doesn't see the drift.
- **One distance for all to settle at** — tried: a hollow ring, and small neat ones beside it, which looked drawn.

## Consequences

- With few flocks out there is little to see, as with ADR 0636: "Homeless Wanderer" had at most 5% of its
  particles out with two seeds, all in small flocks, and showed nothing.
- Four grids of 48 cells a side, 3.5 MB, made at the first soft music with flocks out.
- One pass over the grid and one over the flocks' own list. Not timed on `mbp2021`.
