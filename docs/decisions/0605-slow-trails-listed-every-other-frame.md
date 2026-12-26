# 0605. Slow trails held in halves and listed every other frame

- **Date:** 2026-12-25
- **Status:** accepted

## Context

In calm music the slow trails took 0.62 ms of a frame of 2.97 at 2M particles, 3456x2234 and 120 Hz
on an M1 Max: 0.28 to list their segments, 0.05 to scan the tiles' counts, 0.29 to fade the tiles and add
the segments. They were held in four planes of 32-bit counts, 16 bytes a pixel, a tile's rows far
apart in each. Every other tile rested each frame (ADR 0564), but the segments were worked out in
both frames, and half of them thrown away.

## Decision

- **The trails' picture is four halves a pixel, a tile's pixels side by side** (`trailPlace`): half
  the bytes, and a tile in 8 KB of its own. A half has 11 bits, so a count over 2,047 is rounded up
  or down by chance, by the pixel and the time, as the fade already rounds a fraction of a count. The
  light is scaled so that one count is in the half's full precision, so a faint trail still goes to 0.
- **The segments of both turns are listed in the first one's frame** (`LineTiles.encode`). The second
  turn's frame only fades its tiles and adds up what was listed. Its segments are a frame old, 8 ms.
- **A tile's count is set back to 0 by the kernel that adds it up**, so the counts need no clearing.
- A second display takes the list for its own lines, so the second turn lists again there.

One run, by turns in one process at 2M particles, 240 frames each way, base to new, mean / p95 / worst in ms, none over 8.33:

| | calm, 3456x2234 | calm, 5120x2880 |
|---|---|---|
| before | 2.95 / 3.14 / 4.58 | 3.68 / 3.97 / 5.24 |
| after | 2.60 / 2.91 / 3.05 | 3.17 / 3.56 / 3.69 |

By pass at 3456x2234, a frame: listing 0.28 to 0.12, the scan 0.05 to 0.02, adding up 0.29 to 0.09.
The picture's mean light stays within 3% over 7 s of calm music and as the trails then fade.

## Alternatives considered

- **Nine bits a channel under one exponent, 4 bytes a pixel** — not built: rounding each fade by
  chance would leave a grain worked out at 3 to 5% on a long trail, against under 1% in halves.
- **Four turns in place of two where nothing strikes** — not built: a tile would add segments four
  frames long, worked out from the speed now, and be wrong after a hit. What it could save is under
  half of the 0.09 left.
- **Fading in the last pass alone, a tile's age beside it** — not built, for the same 0.09.

## Consequences

Whatever reads the trails' buffer goes through `trailPlace`. The list has to stay as it is from the
first turn's frame to the second's: what remakes it or takes it clears `holdsTurn`. The frames of calm
music are uneven by 0.3 ms, every other one listing. At 60 Hz, and under a million particles, each
frame lists and adds up every tile as before.
