# 0590. One visit in a catch, and lines packed two channels to a count

- **Date:** 2026-12-25
- **Status:** accepted

## Context

While a catch, a quiet rest or a freeze holds some of the flock back (ADR 0547, ADR 0589), or a change
of speed leaves streaks, the parts that take no forces moved in passes of their own: 0.3 ms to move
them, 0.3 to hold them back, 0.25 to 0.35 for the streaks. A hit in a catch also halved the turns, as
before ADR 0586. At 2M particles, 3456x2234 and 120 Hz on an M1 Max, that added 0.9 to 1.4 ms to
the mean and 2.2 to 2.7 to p95.

In every frame, listing the lines took 0.57 ms, scanning the tiles' counts 0.08 in one threadgroup
with the rest of the GPU idle, and adding the lines up in the tiles 0.46.

## Decision

- **The lines' kernel does a catch's work as it moves the coasting parts** (`tileLinesTimed`): a
  particle's share of the step, its streak, and where it was, which goes to `previous` for the passes
  after. A frame with no tiles runs the separate passes (`settleCarried`).
- **`HitStrike` gives a held particle its share of a push**, so a catch no longer shortens the turns.
- **A tile of lines alone adds them up with two channels to a 32-bit count** (`tilePackedLines`), as
  sprites do (ADR 0565): two additions a pixel for four. The scale is the largest that the tile's light
  can't overflow, summed in whole numbers, so the order of the list changes nothing. A line's place says
  whether its count rounds up. A tile of over 16,384 lines is drawn as before.
- **A thread there takes a pixel at a time**, not a line: most lines light one pixel, and the threads of
  a SIMD group waited for the longest line among them.
- **Packed tiles are drawn beside the scan.** It changes what they read only where the spill
  overflowed, and then they are drawn once more.

Two runs of 460 frames each way, by turns, mean / p95 in ms, with half of `lookAround` left out a
frame, which is dropped below:

| | hard | sphere | helix | lightning | calm | catches | freezes |
|---|---|---|---|---|---|---|---|
| before | 4.12 / 4.82 | 4.37 / 5.11 | 4.27 / 4.95 | 4.27 / 4.96 | 3.19 / 3.61 | 5.01 / 6.78 | 5.42 / 7.37 |
| after | 4.05 / 4.89 | 4.29 / 5.05 | 4.13 / 4.73 | 4.16 / 4.84 | 3.03 / 3.46 | 4.31 / 4.99 | 4.58 / 5.37 |

## Alternatives considered

- **The dim lines left out, or sent to the splat's grid** — rejected: with every line under a light of
  0.03 a pixel left out, 3,000 of 1.8M were left. Those lines are the picture.
- **The pixel at a time without packing** — rejected: 0.05 to 0.1 ms slower on hard music.
- **The gradient, the waves, the species and the cells' forces in one concurrent encoder** — rejected:
  no gain, or 0.03 ms lost.
- **`lookAround` working out every other block a frame, as a checkerboard** — built, then dropped before
  it landed: a kick's light changes within a frame, so its turns could show round a bright core.
- **Holding half the list for a frame** — not built: ADR 0571's trial raised p95 on forms.

## Consequences

A pass that writes `previous`, or that changes how the flock's own time holds a particle, has to be
added to `tileLinesTimed` as well as to its own kernel; `CarriedFlockTests` holds the two together.
A list of lines keeps 16,384 entries past its end, for tiles drawn beside a scan that moves them.
