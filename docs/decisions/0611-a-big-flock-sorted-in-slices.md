# 0611. A big flock sorted in slices

- **Date:** 2026-12-26
- **Status:** accepted; changes how often a big flock's sort of
  [ADR 0251](0251-the-visualizers-frame-budget.md) runs, last set by
  [ADR 0595](0595-half-the-bytes-a-line-lists.md), and builds on
  [ADR 0606](0606-half-the-lines-drawn-anew-a-frame.md)

## Context

The particles are laid out in memory by cell every 32 steps on a fast display. One step ranked them all
and the next moved them all, which since ADR 0606 also had to draw both halves of the lines, as a sort
moved particles between them. So one frame in 32 took up to twice the rest: at 4M particles 10.3 to 11.3 ms
against a mean of 6.4, over the 8.33 a 120 Hz display gives. No pass table showed it. They count every
other frame, and the sort's 32 steps put every ranking on a counted one and every move on another.

## Decision

- **A flock of a million or more is sorted a quarter at a time** (`ParticleSort.slices`), one every eighth
  step on a fast display and every fourth on a 60 Hz one. A step ranks a slice, and the next lays it out in
  the spare buffers and copies it back. All of it is still sorted every 32 steps, or 16.
- **A slice is every fourth block of the steer's** (`HalfSteer.block`), so a sort never moves a particle to
  another turn, at up to four parts, or to the other half of the lines. Neither half needs drawing again.
- **The first sort, and one after the count drawn changes, are whole**, as are a smaller flock's.
- **A slice's move also finds a particle whose place is not a number**, as the whole sort's did.

By turns with the whole sort, hard music unless said, 3456x2234, M1 Max, mean / p95 / worst ms:

| | whole | slices |
|---|---|---|
| 2M | 3.85 / 4.60 / 6.29 | 3.87 / 4.54 / 4.84 |
| 2M, calm | 2.61 / 2.91 / 4.70 | 2.66 / 2.93 / 2.96 |
| 4M | 6.42 / 7.74 / 11.27 | 6.43 / 7.71 / 8.20 |

Paced at 120 frames a second, 4M, hard music, 4,800 frames a way (`blocks`): 60 frames over 8.33 ms to
19, the worst 13.5 to 10.3, p95 7.30 to 7.25. The mean rose there, 5.76 to 6.09, though by turns the
work is the same: probably the GPU's clock, which follows the load, no longer raised by the long frames.
Not traced.

A flock stepped and drawn whole is the same to the bit as one never sorted (`ParticleSortTests`).

## Alternatives considered

- **Eight slices** — built first: the same worst frame, for 0.06 ms more in every splat. A SIMD group's
  sample lies in about 20 cells then, not 5, and each takes its own atomics. Adding up all of a group's
  particles in one cell, side by side or not, saved none of it.
- **The whole sort put off while a hit runs** — not built: its frame stays over the budget at 4M.
- **A whole sort that keeps the halves** — not built: it saves the double drawing, not the move.

## Consequences

Eight frames in 32 take a little more, where two took much more. A block of 32 particles covers more
cells than before; in calm music the steer and the lines' passes measured within 0.01 ms of what they
did.
