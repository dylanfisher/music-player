# 0392. The gather draws each particle in its own way

- **Date:** 2026-12-15
- **Status:** accepted; amends the build's rise (ADR 0325): its climb, its turn, Build Rise and
  its lanes stand

## Context

Phase 99, item 10. The quality round that led to ADR 0391 traced the drop's zoom on about 10
of 30 tracks partly to the build's gather: `risePull` pulled every particle toward the climbing
center at `−24 · rise · (p − center)`, a pure shrink of the whole body, the small ball before
the drop. By the rigidity measure the rise's move is 0.81 affine as it starts on 06 and 0.98 on
11, staying over 0.5 for seconds.

## Decision

**Each particle is drawn in by a strength of its own, toward a point of its own** (`risePull`;
rule 17): the pull is `−gather · rise · strength · (p − center − own)`, `strength` the throws'
`spreadStrength` taken 0.3 of the way (`gatherSpread`), `own` a point in the cube 0.5 units out
on each axis at most (`gatherAside`, `throwTurn`). Both are picked by the drops' releases
before this build's (the `lift` lane's w), so a build keeps its picks while its rise lets go
after its own release starts. The turn about the line of sight is unchanged.

Measured in the steer test's flock (16k particles, 50 frames of the pull at a rise of 0.8, and
the director's build of `FlockEventsTests.buildMap`, stored flock's mean radius half a second
before the drop against Build Rise 0):

| spread, aside | affine share | mean move in | mean radius against Build Rise 0 |
|---|---|---|---|
| 0, 0 (before) | 0.84 | 0.35 | 0.66 |
| 1, 1 | 0.23 | 0.14 | 1.23 |
| 1, 0 | 0.56 | 0.21 | 1.03 |
| 0.6, 0.5 | 0.61 | 0.30 | 0.89 |
| 0.3, 0.5 (chosen) | 0.60 | 0.31 | 0.83 |
| 0, 0.5 | 0.60 | 0.31 | 0.80 |

A gather is a shrink by what it is for, and `aBuildsRiseGathersTheStoredFlock` holds it to a
tenth smaller: a heavy spread of strengths pulls most particles weakly and leaves the body no
smaller after a build, and a point of its own a unit out does too. The point of its own does
most of the work; the chosen pair takes the affine share from 0.84 to 0.60 and keeps the
gather's size (0.31 of 0.35 in, radius 0.83 against 0.9). The rise stays the most rigid of the
three; making it less so would change what the build is.

On the corpus, `VISUALIZER_RIGID_EVENT=rise` (300k particles; affine share, rms move):

| rise | 0 s | 0.15 | 0.4 | 1 | 2 | 4 |
|---|---|---|---|---|---|---|
| 06-caspa-louder from 39.2 s, before | 0.81 0.000 | 0.72 0.002 | 0.61 0.016 | 0.54 0.090 | 0.65 0.267 | 0.54 0.640 |
| after | 0.57 0.000 | 0.53 0.003 | 0.45 0.017 | 0.43 0.096 | 0.54 0.281 | 0.44 0.707 |
| 11-led-zeppelin-black-dog from 98.0 s, before | 0.98 0.000 | 0.98 0.005 | 0.77 0.075 | 0.59 0.504 | 0.37 0.763 | 0.23 0.954 |
| after | 0.26 0.000 | 0.28 0.009 | 0.25 0.126 | 0.25 0.615 | 0.16 0.851 | 0.10 0.996 |

11's rise is one that starts at its drop's burst (98.0 s), so the burst's own move is in both
runs there. These were measured with the burst's spread at 0.3, before ADR 0391 settled on
0.15.

## Consequences

- `FlockEventsTests.aBuildsGatherDrawsParticlesInEachByItsOwnStrength`: an affine map explains
  under 0.7 of the gather's moves (0.60; every particle pulled alike to the center measures
  0.84 and fails it). `aBuildsRiseGathersTheStoredFlock` unchanged, passing at 0.83.
- The gathered body's points lie in a cube; the flock's own forces blur it. Check the stills
  for a square body.
- The steer kernel changed: the soak runs on `mbp2021` before landing.

## Amendment, 2026-12-26: a point for a patch, not for each particle

A point of each particle's own is a random offset per particle, and over the seconds of a build it
blurred every fold into an even cloud of one color with a fuzzy edge, before the drops of "Wake Me"
(4 s) and "Chubrub" (1 s). By the spread of the log density of 8-pixel cells against the cells
round them, the flock's unevenness fell from 0.35 to 0.10 there, and only to 0.19 at Build Rise 0;
the drawing kept what little the flock had.

The point is now the patch's (`gatherPatch`): 0.65 units out at most, smooth over the place, so
neighbors are drawn to the same side and patches fold against each other, plus 0.06 of the
particle's own. The unevenness holds at 0.24 and the edge is hard. The body gathers as tight, and
for two seconds before the drop it fills less of the frame. Patches 1.1 units long drew the whole
body to one small ball; a pull of 16 with points 1.1 out gathered nothing.
