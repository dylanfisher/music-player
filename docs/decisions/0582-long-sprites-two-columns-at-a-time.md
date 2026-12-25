# 0582. Long sprites two columns at a time, in half the memory

- **Date:** 2026-12-24
- **Status:** accepted

## Context

In close views every particle is a sprite, drawn as a spot along its streak (ADR 0565). At 2M
particles on an M1 Max at 3456x2234, listing them took 0.72 ms of a 4.9 ms frame and adding them up
1.64. All have one radius, so there were no sizes to sort them by. What they differ in is
length: half the streaks on screen are over 16 pixels, a tenth at the cap of 43. 880,000 sprites
took 4.7M places in the tiles' lists. An eighth of those lit nothing, their streak passing the
tile's corner. The atomic adds were a fifth of the time. The rest went with the places and the
steps along the streaks, and with a tile's 18 KB of threadgroup memory, which holds back how many
tiles a core works on at once.

## Decision

- **A streak of 8 pixels or more takes two columns a step** (`LineTiles.longStreak`). The kernel
  that spreads a tile's sums is within a hundredth of 1/4, 1/2, 1/4 each way, so light
  laid on every other column at twice the strength comes out even. A steep streak would show beads,
  so past a slope of 1/2 it lights every column, on the nearest row alone.
- **A streak is listed only where it reaches the tile's rows.** With both, 2.6M places.
- **A tile of sprites alone packs two channels to a count** (`tilePackedSpots`), in units its
  sprites' lights together can't overflow. Each entry rounds up from a place of its own:
  rounded alike, sprites alike lost light together.
- **A tile past 4,096 entries, or with entries in the spill, is drawn as before** (`tileSpots`),
  by a dispatch of no groups where there is none.

`TurnsPerfTests`, `about`, 240 frames each way at the same clock, mean / p95 in ms:

| | zoom | hard | calm | sphere | helix | cells | lightning |
|---|---|---|---|---|---|---|---|
| before | 4.98 / 6.33 | 3.80 / 4.85 | 3.17 / 3.60 | 4.36 / 5.85 | 4.32 / 4.89 | 3.72 / 4.33 | 3.93 / 4.69 |
| after | 4.44 / 5.65 | 3.79 / 5.00 | 3.16 / 3.58 | 4.35 / 5.73 | 4.32 / 4.93 | 3.68 / 4.33 | 3.86 / 4.63 |

Paced at 120 Hz the GPU's clock takes back part of it: over two runs of 4,800 frames a way, zoom's mean
falls by 0.2 ± 0.09 ms, p95 is level, and 60 frames are over budget before and 76 after, where the
same shaders on both sides gave 51 and 46.

On the same flock, frame by frame through 12 kicks, the light is within 0.01%, and each kick
is as high and peaks on the same frame, but for one whose light ties in two frames. A pixel differs
by 2.5% on average, and from the exact circles by 3.8% where it was 2.6. Hard music and lightning
draw no sprites and are the same to the bit.

## Alternatives considered

- **A layer a size, each spread by one kernel** — not built: there is one size.
- **Merging sprites alike in a tile** — not built: in the close view no two share a quarter pixel
  and a direction.
- **Longer chunks, more threads a tile** — rejected: each was slower.
- **Skipping the accents' plane in tiles with none** — not built: packing takes its cost away.

## Consequences

Another spread kernel has to be near 1/4, 1/2, 1/4 each way, or long streaks bead. A frame while
sprites and lines hand over is still added up unpacked. Runs of the same music differ by more than
this change does, so compare pictures on one flock.
