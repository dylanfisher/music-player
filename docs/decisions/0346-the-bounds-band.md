# 0346. The bound's band

- **Date:** 2026-12-14
- **Status:** accepted
- **Amends:** [0276](0276-the-shapes-organic-treatment.md) (the body amendment's bound),
  [0345](0345-where-the-hard-edged-ball-comes-from.md)

## Context

ADR 0345 measured the hard-edged ball with the ball figure's edge width and found the bound's
softness was not its cause. Its stills did not show the owner's picture, so that measure was
counting something else. The owner's screenshot (2026-12-13, 8.06 PM) shows one pale, nearly
uniform disc about three quarters of the frame's height, cut off top and bottom, with a rim a
few pixels wide against pure black, nothing outside it, fine streaks running along the rim near
it, no bright center and no darkening toward the rim, and one bright streak inside.

## The picture, reproduced

The disc is the flock piled on the grid's guard. On fast music the flock's outward push carries
particles past the bound's spring (`u.bounds.y`, a pull of 8 a unit past the reach) at the top
speed (1.1 to 1.5 a second on hard music), and the spring stops them about `top / sqrt(8)`
past the wall, half a unit out, at the guard. There `gridEdgeBrake` slows their outward speed
to stop them at the guard (0.98 of the grid's half width, 1.568), and the steer kernel's last
lines put any particle past it back on it with no outward speed:

```
float reach = gridEdge * u.grid.z;
if (far > reach) { p = outward * reach; v -= max(dot(v, outward), 0.0) * outward; }
```

A probe of the radial density on the generated hard signal (250,000 particles, the director
on, Soft speed limits off as by default) put 21 to 23% of the flock between 1.5 and the guard
at 6 and 12 s, under the ribbons, its outward speed there near 0 and its speed along the guard
whole: a sphere of particles sliding along a wall, which from outside draws a flat disc with a
cut rim and streaks along it. Track 24 (`24-daft-punk-one-more-time`) at 284 and 295 s, the
rings with the director's pick, draws it at 2 million particles
(`round2/before/disc-24-295s.png`): a flat pale disc cut off top and bottom, its rim 2 pixels
wide, streaks along the rim, black outside.

## The measure

`Ball.isDisc` counts this picture: a ball, whole or cut, whose rim is 5 pixels wide or less in
a frame 1080 high and whose inside doesn't thin out from a bright center. The rim is read along
each edge ray a pixel at a time, each pixel the mean of a few along the rim against the grain,
as the fall from 80% to 20% of the rim's own light (the light 4 to 16 pixels inside where it
reaches a tenth of the inside's), so a flock lit less toward its rim still counts by its cut;
the inside is the light 0.6 to 0.85 of the way out over the center's, 0.45 to 2. Medians over
the rays. On the owner's screenshot the rim measures 2 pixels (4 at the prevalence run's 480 by
270, one pixel there), the reproduced disc 1 to 2, the rings' ball on track 06 6 to 8, a
ball the band holds 9 to 52. At the prevalence run's size that is too coarse: 2,580 of its
balls read a rim of one pixel, so the picture alone counts 19% of the time a disc. The run
now also reads the renderer's state, the share of the flock within 5% of the guard
(`CorpusPrevalence.guardShare`): the reproduced disc at 2 million particles has 0.75 and 0.66
of it there, the rings' ball on 06 none. The owner's disc is counted as the picture's disc
with a tenth of the flock or more at the guard.

## The share

Eleven corpus tracks from the render lane's cached features (01 to 07, 24 to 27), 8,167
samples, 131,072 particles, a frame a second; "wall" holds Edge Band at 0, "band" is the
default.

| % of time | calm (4,519) | medium (2,493) | hard (1,155) | all |
|---|---|---|---|---|
| the disc with a tenth of the flock at the guard, wall | 2.9 | 0.6 | 0.0 | 1.8 |
| the same, band | 1.6 | 0.3 | 0.0 | 1.0 |
| a tenth of the flock at the guard, wall | 22.6 | 1.8 | 1.5 | 13.3 |
| the same, band | 13.1 | 0.8 | 0.7 | 7.6 |

The flock at the guard summed over each track's samples fell from 4.1 to 0.02 on 06, 1.3 to 0
on 25, 4.3 to 1.6 on 27, 4.6 to 2.3 on 26 and 1.0 to 0.07 on 01. What is left is mostly field
forms that place the flock at the guard by their own pull: the sphere field form (688 samples
to 317, nearly all on 04) and the galaxy (235 to 215), and track 24's rings at 283 to 312 s,
unchanged, likely a showing that drew the wall (the samples don't record the band). Track 24
at 2 million particles with the band (`round2/after/disc-24-*.png`) keeps none of the flock at
the guard: a ball with a feathered edge, 9 and 52 pixels, where the wall drew the razor disc.

## Decision

The bound's band: past the bound's wall its spring stiffens over a depth of its own (0.3 of
the reach, up to 9 times its pull at the far side) and a particle's outward speed is bled off
there at the rate that stops one at the top speed by the band's far side, so the flock thins
over the band and doesn't reach the guard. It is a force in the steer kernel (rule 17): the
uniform `body.w`, Edge Band times each showing's band.

- `FormBody` draws each showing's band: one showing in ten keeps the hard wall (band 0), the
  rest have the band (1), eased over the showing as its softness is. With the director off the
  band eases to 0 and the bound is as before.
- **Edge Band** (`edgeBand`, look, 0 to 1, default 1) is the director's: calm 0.6 to 0.9 times,
  hard 0.85 to 1 times, wandering over 150 s, with a panel row, its help and an ADR 0267 row.
  0 keeps the hard wall throughout.
- The guard and its clamp stay, for a particle a hit throws past the band.

## Consequences

- The hard-edged disc comes up in about one showing in ten that fills the bound, not in every
  one on fast music.
- `FlockCameraTests.theBoundsBandKeepsTheFlockOffTheGuard` reads the share at the guard with
  and without the band; `FormBodyTests.aShowingRarelyKeepsTheHardWall` bounds the wall's share.
- Stills in `/Users/dylanfisher/projects/music-player/.build/item11-edge/round2/`.
