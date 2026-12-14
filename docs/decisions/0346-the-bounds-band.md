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
270, one pixel there), the reproduced disc 1 to 2, the rings' ball on track 06 6 to 10, the
same frames on track 24 with the band 32 and 76. At the prevalence run's size that is too coarse: 2,580 of its
balls read a rim of one pixel, so the picture alone counts 19% of the time a disc. The run
now also reads the renderer's state, the share of the flock within 5% of the guard
(`CorpusPrevalence.guardShare`): the reproduced disc at 2 million particles has 0.75 and 0.66
of it there, the rings' ball on 06 none. The owner's disc is counted as the picture's disc
with a tenth of the flock or more at the guard.

## The share

The eight corpus tracks whose features the render lane holds at the current analysis (02 to
07, 24, 25), 6,594 samples, 131,072 particles, a frame a second; "wall" holds Edge Band at 0,
which is the bound as it was, "band" is the default. The samples record the band, so a disc
left in a showing that drew the wall is told apart.

| % of time | calm (4,519) | medium (1,557) | hard (518) | all |
|---|---|---|---|---|
| the disc with a tenth of the flock at the guard, wall | 2.9 | 1.0 | 0.0 | 2.3 |
| the same, band | 1.2 | 0.5 | 0.0 | 1.0 |
| a tenth of the flock at the guard, wall | 21.3 | 1.6 | 0.4 | 15.0 |
| the same, band | 2.2 | 1.0 | 0.0 | 1.7 |

With the wall, the time with a tenth of the flock at the guard was mostly track 04's sphere
field form (658 samples), its galaxy (169) and its free flock (94), the galaxy on 03 (35) and
the rings on 24 (15). With the band, 04's free flock (58, 9 of them in a wall showing) and
sphere (30), and the rings on 24 (15), all in a showing that drew the wall. 13 of the 63 discs
left are in wall showings.

The sphere's and the galaxy's guides don't reach the guard: their radius is 0.6 of the reach
times the form's size, at most 0.96, the sphere's surface 0.55 to 0.85 of that and the
galaxy's arms to 1. What put the flock at the guard under them was the field's own motion and
the kick throwing particles out, which the band meets as it does the free flock's.

## The stills

At 2 million particles (`round3/after/sheet.png`, the wall beside the band): track 24 at 284 s
goes from the razor disc to a glowing body filling the frame, 0.13 of the flock at the guard,
rim 32 pixels; at 295 s from the disc to a round body whose edge is feathered over 76 pixels,
none of it at the guard. The medium (02 at 100 and 120 s), hard (06 at 20 and 30 s) and calm
(03 at 100 and 110 s) shots are the same picture with the band as without. Track 04's sphere at
177 and 202 s, seen from inside, goes from 0.44 and 0.40 of the flock at the guard to 0.07.

What is left on track 24 at 295 s is a round, evenly lit, featureless orange body. Its edge is
no longer the fault; its flat light is, the rings lit on a saturated tone. Not changed here.

## Decision

The bound's band, a force in the steer kernel (rule 17), applied after every other force so
the kick's push is met too, by the uniform `body.w`, Edge Band times each showing's band:

- It acts only while the step's top speed is more than the bound's spring can stop short of
  the guard (from 0.45 to 0.8 of `sqrt(pull) * (guard - wall)`); a flock slow enough for the
  spring to hold is the old one exactly.
- Each particle has a turn-back radius of its own, by its number, from 0.55 of the reach to
  the reach, more of them low (`0.55 + 0.45 q²`), spread by the band. Past it a spring of its
  own (3 times the bound's pull) meets a steady push out, and a particle moving out has its
  outward speed bled off to stop within 0.12 of the reach past its radius. No two radii are
  alike, so no shell forms; the flock's density falls off over the outer third of the body.

A first version (round 2) stiffened the bound's own spring over a band past the wall: every
particle then stopped near the same radius, a thicker wall, and the medium shots, whose flock
never reached the guard, came out with a firmer edge.

- `FormBody` draws each showing's band: one showing in ten keeps the hard wall (band 0), the
  rest have the band (1), eased over the showing as its softness is. With the director off the
  band eases to 0 and the bound is as before.
- **Edge Band** (`edgeBand`, look, 0 to 1, default 1) is the director's: calm 0.6 to 0.9 times,
  hard 0.85 to 1 times, wandering over 150 s, with a panel row, its help and an ADR 0267 row.
  0 keeps the hard wall throughout.
- The guard and its clamp stay, for a particle a hit throws past the band.

## Consequences

- The hard-edged disc comes up in the showings that draw the wall, one in ten, not in every
  one on fast music.
- A flock slow enough for the bound's spring is unchanged; `hardTechnoStaysTightWithoutCollapsing`
  holds (the director's occupancy 0.205).
- `FlockCameraTests.theBoundsBandKeepsTheFlockOffTheGuard` reads the share at the guard with
  and without the band; `FormBodyTests.aShowingRarelyKeepsTheHardWall` bounds the wall's share.
- Stills in `/Users/dylanfisher/projects/music-player/.build/item11-edge/round3/`, the first
  version's in `round2/`.
