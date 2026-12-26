# 0615. A half of the flock moves when it is drawn

- **Date:** 2026-12-26
- **Status:** accepted; changes what the lines' kernel of
  [ADR 0568](0568-one-visit-to-a-particle-that-coasts.md) moves in a frame that draws half of the lines
  ([ADR 0606](0606-half-the-lines-drawn-anew-a-frame.md))

## Context

The kernel that lists the lines also moves on the parts of the flock that take no forces. At 4M
particles in hard music, 3456x2234 on an M1 Max, it took 0.79 ms of a frame of 5.1. Without the lines
it still took 0.58, and without the code of sprites and of streaks nothing in the frame has, 0.78. It
waits for the memory: every particle's place and velocity is read and its place written, though half of
the flock isn't drawn in that frame.

## Decision

- **A frame that draws half of the lines moves that half alone.** The kernel runs over its blocks and
  first moves each particle on by the step it is behind, then by the frame's own. The other half waits
  for the next frame, which draws it (`CarriedFlock.Behind`).
- **Nothing acts on a half while it waits**: its parts take no forces, and the crowd's balance falls in
  the steps that draw it (ADR 0595). A strike does, and finds a particle where it would be.
- **The part that takes its forces next catches up in the steer**, which reads and writes its place
  anyway.
- **The density's sample keeps the waiting half's places from the step before**, and the splat moves
  them on by the velocity beside them.
- **The whole flock moves where the halves don't fit**: with an odd number of parts, a step of 1/90 s or
  more, a held region or streaks for a change of speed, after a cut or a late frame. A step that can't
  take the waiting half on, a whole sort and a pause first move it in a pass of its own.

By turns with moving all of it, mean / p95 in ms, the same day and build:

| | all | the half drawn |
|---|---|---|
| 2M, hard | 3.30 / 3.97 | 3.16 / 3.77 |
| 2M, calm | 2.72 / 2.95 | 2.58 / 2.85 |
| 4M, hard | 5.09 / 6.30 | 4.84 / 5.94 |
| 4M, calm | 3.74 / 4.01 | 3.47 / 3.71 |

Over 48 frames with a kick, the pictures of a flock each way differ by 1.4% of their light, and the
fast particles' speed peaks at 1.0151 and 1.0156. After a burst it peaks at 1.445 and 1.452.

## Alternatives considered

- **The lines' kernel without the idle code** — not built: 0.01 ms, by cutting it out by hand.
- **The list's pass catches the part up** — built first: 0.06 ms at 4M for writing the places twice.

## Consequences

Between two frames, half of `positions` is a step old. What reads it asks `secondsBehind` or calls
`settleCarried` first. A 60 Hz display draws every line and gains nothing.
