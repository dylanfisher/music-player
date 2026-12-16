# 0390. Cymatics' standing wave bent

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Quality round 1 confirmed a dead-straight cross, one vertical and one horizontal seam, through
the picture while the look is cymatics: track 12 at 4 s, a bright cross through the box, and
track 18 at 236.2 s, three colour regions meeting along a cross, held through the whole
second of the strip. The owner's rule is organic, not drawn.

Found with renders of those two moments (`VISUALIZER_CORPUS_MOMENTS` holding only them),
each candidate turned off in turn:

- The snare's throw and twist, the kick's wave and thump, the hat's sparkle and the build's
  rise, each at 0: the cross stayed, the picture nearly the same.
- The formation pull at 0: the cross went, with the whole form.
- Cymatics' field strength at 0 in `organicField`: the box went on 12, but faint straight edges
  stayed in its place, and on 18 the colour cross stayed. So it is not the field's pull alone.
- The tone by side in `organicLight` at 0: 18's colour quadrants mostly went; 12's bright lines
  stayed. The seam is both the light and the flock.
- An offset added to the standing wave's coordinate (0.31, 0.23, 0.17): the seams moved on
  both tracks and stayed straight.

The cause is `organicStanding` (`FlockOrganicShaders.swift`). Each of its three modes is a
product of cosines of the form's frame coordinates, so the wave is even about planes of that
frame: the middle planes, and others where all three modes turn together. Across such a
plane the nearest node that `organicCymatics` finds by Newton's steps jumps from one side's
surface to its mirror image. The guide jumps, so the field's push and the normal that
`organicLight` tones a particle by (warm toward the light, cool away) flip along a flat plane.
The framing looks down an axis of the frame, so two of the planes are seen edge-on, as a
cross. An offset moves the planes but keeps every mode even about them, which is why an
earlier attempt with phases moved pixels and left the seams.

## Decision

**Each axis of the wave's coordinate is bent by a wave along the other two** before the modes
are taken: `s + organicBend · sin(organicBendRate · (s.yzx + s.zxy) + phase)`, with
`organicBend` 0.25 shape radii and `organicBendRate` 2.5 radians a radius. The wave is no
longer even about any plane, so the place where the nearest node jumps is a curved surface
that changes with depth, and a view down an axis sees it spread and bent, not as a line. The
slope that Newton's steps follow is taken through the bend (the chain rule: each axis's bend
moves with the other two), so the guide still lands on a nodal surface.

It is a change to the field's guide, a force (rule 17); nothing moves where a particle is
drawn. The tone by side stays: it is the form's light, and it now follows bent surfaces.

## Alternatives considered

- **A bend of 0.15:** the cross on 12 went, but on 18 a near-straight vertical seam stayed;
  0.25 left only short curved edges.
- **A per-particle spread of the start of the Newton steps:** it softens the seam into a band
  but keeps the band straight and in the same place.
- **Phases on the modes:** they move the planes, not remove them (above).

## Consequences

- Stills and strips before and after, same seed and moments, in the quality round's
  `fix-cross/before` and `fix-cross/after` folders, with their `picture-sheets.txt`: 18 at
  236.2 s, 12 at 4 s, and 08 at 304 s and 06 at 3 s. Those two have other causes: their looks
  are the vortex after the mirror and the rings, not cymatics. The crosshair on 08 is gone in
  the before still already, after the mirror's slab (ADR 0389); 06's dark tilted band is the
  same before and after.
- The nodal surfaces themselves wave a little, a quarter radius at most: the Chladni figure
  reads as curved sheets rather than a box.
- `OrganicShapeTests.cymaticsPushesWithNoStraightSeam` steps an even flock once under the
  field and holds the straightest seam of its push, seen down each axis of the frame, under
  0.2 (0.13 after, 0.36 with `organicBend` at 0).
