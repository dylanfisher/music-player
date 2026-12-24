# 0568. One visit to a particle that coasts

- **Date:** 2026-12-24
- **Status:** accepted

## Context

With the forces stepped a part of the flock at a time (ADR 0558), three quarters of a big flock at
120 Hz only move on at the velocity they have. `packFlock` read and wrote each of them, 0.31 ms at
2M particles, and the pass that lists the lines then read them all again. The next step's density
splat read every eighth particle a third time, each from a cache line of its own.

## Decision

- **The lines' kernel moves the coasting parts as it lists them** (`tileLinesCarried`,
  `CarriedFlock`): it has their place and velocity in hand, so it adds the step and writes the
  place back. It doesn't write `previous` for them. Where such a particle was is its place less
  its velocity over the step, which the lines and the slow trails' kernel work out.
- **The same visit writes the splat's sample out in a row**, 20 bytes a particle, and the next
  step's splat reads that.
- **The slow trails are drawn after the lines**, since they read the places. Nothing the lines read
  comes from the trails.
- **`packFlock` runs only over the blocks whose turn it is.**
- **Where no tiles are drawn, a pass of its own moves the parts** (`carryFlock`): with the hardware's
  lines, a step without a picture, or a region holding its own time (ADR 0547), whose passes read
  the places before the picture.

`PassTablePerfTests`, 2M at 120 Hz, the passes in ms:

| | before | after |
|---|---|---|
| list of the turn, the others moved | 0.31 | 0.04 |
| lines listed | 0.50 | 0.58 |
| splat | 0.23 | 0.18 |

## Alternatives considered

- **Moving them in a pass of their own in the same encoder** — rejected: 0.28 ms, and the frame
  took 0.4 to 0.5 more.
- **That pass laid between the steer's groups, both at once** — rejected: measured, no faster than
  the carried move.

## Consequences

Between the steer and the tiles, `positions` holds the last step's places for the coasting parts, and
after the tiles `previous` is stale for them. A pass that needs either calls `settleCarried` first, or
works the place out as the tiles do. `CarriedFlockTests` holds both ways of moving them to the same
places, velocities and picture, exactly.
