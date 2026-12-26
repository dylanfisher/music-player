# 0628. The last pass leaves out, by tile, what doesn't reach it

- **Date:** 2026-12-26
- **Status:** accepted; adds to the lit tiles of [ADR 0564](0564-each-line-listed-once.md)
  and the shading of [ADR 0579](0579-a-dense-body-shaded-by-its-folds.md)

## Context

The last pass took 0.7 ms of a 5 to 5.5 ms frame at 4M on an M1 Max. Dense Light shades a pixel only where
the light around it passes the knee, but every pixel over a quarter of the knee, a lone spark too, read that
light from two textures to find out: 0.15 to 0.20 ms, where some 2% of the tiles had anything to shade.

## Decision

**`lookAround` notes the most light around in each tile**, in the upper half of the tile's word in
`LineTiles.bare`. The last pass's vertices read it for the tile and the eight beside it, whose blocks a pixel at
its edge reads too, in both halves of the flock, and turn Dense Light on for the tiles where it may act.

**The tiles that neither an orb nor Dense Light reaches are drawn by `tonePlainFragment`**, which has neither's
code, and the others by `toneFragment`.

The picture is the same to the bit. The last pass at 4M on an M1 Max, at 3456 by 2234, drawn over and over
from one frame:

| Song | Before | Dense Light by tile | And the plain shader |
|---|---|---|---|
| Beethoven's op. 74, 100 s | 0.78 ms | 0.66 | 0.61 |
| One More Time, 140 s | 0.76 | 0.60 | 0.53 |
| Caspa's Louder, 75 s | 0.74 | 0.63 | 0.57 |

In frames as they come, it went from 0.68 to 0.49 ms in the first and from 0.70 to 0.49 in the second.
`lookAround` still takes 0.10.

## Alternatives considered

- **The picture written and read only in its lit blocks of 4 by 4 pixels** — rejected: 0.02 to 0.03 ms, though
  a third to a half of the blocks were dark. A dark block then holds an older frame's light.
- **The picture's halves losslessly compressed, or at 4 bytes a pixel (RG11B10)** — rejected: the reading
  alone gets 0.10 to 0.17 ms shorter, and the pass 0.03 to 0.06, since most of the reads run beside its
  arithmetic. The second has no room for the accents.
- **Dense Light's powers worked out in logarithms** — rejected: no gain.

## Consequences

What the last pass adds that acts in some tiles only belongs in `toneFragment` alone, with a test in
`litTileVertex` that puts those tiles there. `lookAround` has a second barrier, so no thread may leave before
it but with its whole group.
