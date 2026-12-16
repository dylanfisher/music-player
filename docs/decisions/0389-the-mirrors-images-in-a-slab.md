# 0389. The mirror's images in a slab

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Quality round 1 confirmed a laser-straight bright line, full height, through the haze under the
mirror (ADR 0248): track 08 at 3 s, and at 64 s through an 18.5 s mingle into cells, and a thin
straight cross on track 26 at 3 s. At 3 s the treatment's prominence is near its 0.05 floor,
so the mirror's planes (ADR 0351) are barely there and the old fold is what is drawn.

The fold reflected each folded particle exactly across a plane through the line of sight and
turned the forces worked out at its image back across it. Any force with a part across the
plane there, the alignment to the haze's drift above all, then points onto the plane from both
sides for a folded particle: a particle just past it is steered back. With a wind across the
plane, a test with half the flock folded counts ten times the mean of folded particles in the
0.01-wide bin on the plane.

## Decision

**Each folded particle has a plane of its own**, parallel to the fold's and up to
`foldSlab` (0.2 world units, a fifth of the flock's radius) off it either way, by a number of
its own that is most often near 0 (the sum of two even draws). It reflects across that plane.
The particles the forces steer onto the plane spread through a slab a fifth of the radius
deep on either side, densest at the middle and fading to its edges: a soft glow, not a line.
The kaleidoscope's sector edges are each particle's own the same way, by up to 0.2 rad.

It is a change to the force each particle steers by (rule 17), nothing moves where a particle
is drawn. The fold moved out of `FlockShaders.swift`, at its line limit, into
`FlockFoldShaders`, interpolated where it was.

The offset is whole 4096ths of the slab: summed from the hash's top bits, it is exact, so
every kernel rounds it alike. Drawn as `random01` sums, the mirror's pinned kernel and the
rebuilt forms' kernel drifted two units in the last place of the lights apart
(`aPinnedKernelStepsLoudMusicAsTheRebuiltOne` allows one).

## Alternatives considered

- **Bending the plane with the organic wave** (`organicWave`, as the terrains bend): the stills
  showed a softer, wavy band, but at a bend of 0.05 the flock is no longer its own image about
  the screen's middle (`theMirrorMakesTheFlockItsOwnImage` read 0.49 against a bound of 0.44,
  0.29 without), and at 0.2 it read 0.95. The slab alone keeps it at 0.37.
- **A narrower slab** (0.06, 0.12): the line goes at 3 s but at 64 s a bright narrow column
  stays.
- **Holding the fold off until the planes form is present:** at 64 s the look is cells and the
  mirror is fading out of a mingle, where the planes never form; a ramp wouldn't reach it.

## Consequences

- Stills before and after, same seed and moments, in the quality round's
  `fix-seams/before` and `fix-seams/after` folders: 08 at 3 s and 64 s, 26 at 3 s.
- `FlockLookTests.theMirrorsImagesDontPileOnItsPlane` drives a wind across the plane and
  holds the folded particles' busiest 0.01 bin under three times their mean (1.9 after, 10.8
  with the slab at 0).
- The image is a slab's, not a plane's: `theMirrorMakesTheFlockItsOwnImage` moves from 0.29
  to 0.37 against the ribbons' 0.89, inside its bound.
