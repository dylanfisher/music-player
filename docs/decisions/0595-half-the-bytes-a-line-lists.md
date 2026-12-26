# 0595. Half the bytes a line lists, and a slower balance and sort

- **Date:** 2026-12-25
- **Status:** accepted

## Context

The kernel that moves a big flock's coasting particles and lists their lines (ADR 0568) reads and
writes some 90 bytes a particle, and waits for the memory. At 2M particles, 3456x2234 and 120 Hz on
an M1 Max, listing and adding up the lines is about 1.1 ms of hard music's 4.3 and 0.45 of calm's 2.9.

## Decision

- **A line's entry in a tile is 8 bytes, not 16** (`shortLines`): its light in nine bits a channel
  under one exponent, the first and last pixel it lights in the tile, and its accent's share. The
  tile runs straight from the one pixel to the other. A frame with any sprite, a spilled entry and
  the slow trails keep the 16 bytes; a sprite's shape needs them.
- **On a fast display the crowd's own balance acts on every other step, twice as hard**
  (`balanceShares`): 60 times a second, as on a 60 Hz display. Half the cells are read and half the
  velocities written.
- **On a fast display a big flock is sorted every 32 steps, not 16** (`sortEvery`), the same quarter
  of a second as at 60 Hz. The two frames of a sort were over one in ten, and set calm's p95.

Timed by turns at 2M, base to new, mean / p95 in ms: hard 4.56 / 6.30 to 4.44 / 6.11, calm 3.02 / 3.48
to 2.90 / 3.08, a burst each second 4.33 / 5.13 to 4.26 / 5.06, a sphere 5.08 / 6.69 to 4.82 / 6.28.
Over 18 kicks of a hard track, a kick's peak over the motion round it stays 1.31 and the mean light
moves by 0.1%.

## Alternatives considered

- **The tiles' scene at 4 bytes a pixel, RGB9E5** — rejected: no gain.
- **A strike without the code of the comets, the release and the flock's own time** — rejected:
  0.04 ms of the 0.38 a strike takes on hard music.
- **No strike where little is left to give** — not built: a kick's waves run for about a second, so
  only the frames between hits would gain, and ADR 0591 found kicks stood out less that way.
- **No balance between turns** — rejected: 0.06 ms more off calm at most, and the crowd knots along
  the grid (ADR 0558).

## Consequences

In a tile a long line's middle pixels may lie a row off the ones the hardware lights. The list has
twice the room it needs in a frame of lines.
