# 0332. Cymatics as a standing wave in depth

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Cymatics held each particle at a place on a square plate's nodal lines, `cos(nπx)cos(mπy) −
cos(mπx)cos(nπy)`, the mode (n, m) picked from a fixed table of twelve by the lead voice's note,
and framed face-on down the plate's axis. The owner, on it and on the terrain's contour rings:
it must not be "a drawing on top of a field of static"; it should be three dimensional,
"individual columns or forces pulling it", "the frequency and vibration of the song as a whole
is what allows these emergent patterns to come about", physics based, occupying 3D space. The
survey of 2026-12-12 (force parameters, not presets) lists the twelve-mode table among the
shapes' presets.

## Decision

**Cymatics is a field form** (ADR 0276, as the torus knot became in ADR 0302): no particle has
a place. Its guide (`FlockOrganicShaders.organicCymatics`) is the nearest point on a nodal
surface of a standing wave in three dimensions: three modes of a box, the wavenumbers along the
axes turned a third each time, the last subtracted, so the surfaces of the three curve through
one another, as a Chladni figure's lines do on a plate. Three Newton steps along the wave's
slope, each at most a fifth of a radius, find the surface. Past `ShapeProportions.reach` the
wave is held off zero, so no surface lies outside the figure. The field's wells draw the flock
onto the surfaces, its drag slows motion across them, it carries the flock along them round
the axis and a kick throws it off them: particles gather where the wave is still, as sand on a
plate does, in depth.

**What in the music drives it:**

- **The note** picks the mode, as it did (`shapeModes`, a crossfade a beat long between two
  notes' fields, particle by particle), now as wavenumbers `0.6 + 0.4·(n, m, (n+m)/2)` that
  a showing scales.
- **The showing** draws its wavenumbers' scale (0.7 to 1.2, fewer and larger surfaces or more
  and smaller) and the third wavenumber's (0.7 to 1.5, at half), through `ShapeProportions`
  and the Shape Proportions lever, as the knot's core and tube.
- **The bass and hard music** breathe the third wavenumber, as they breathe the knot's tube, so
  the surfaces shift with the low end.
- **The bands** weight the three modes: the low four bands the first, the middle six the
  second, the high six the third, each `0.4 + 1.2·level`, by **Cymatics Bands** (Look, 0 to 1,
  default 0.8, moved by the orchestrator: 1 to 1.25 of it on hard music, 0.6 to 0.9 on calm).
  At 0 the three weigh alike, to the bit. As the mix moves, the surfaces bend and part. It rides
  in `dense.y`, a spare lane.

**Framed whole** (`ShapeKind.organicWhole`, ADR 0302's fix round): one outside view at 1.9 of
the form's radii, cover carried onto 0.92 to 1, thickness halved. Its framing turns off the
axis, as the sphere's, since face-on the surfaces lie on one another.

With the treatment off (its prominence at 0) cymatics keeps its plate of places, the old
picture.

## Alternatives considered

- **The plate's figure lifted into depth by height:** still a drawing of lines, seen from above.
- **Spherical modes** (shells cut by cones): concentric shells read as a ball of fur.
- **A single mode of the box:** its nodal surfaces are planes, a lattice; two or three modes
  weighted unevenly curve them.

## Consequences

- `ShapeOrganicTests.aShapeOfPlacesIsLeftAlone` no longer takes cymatics: it is treated now.
- The tests that read cymatics' places (`FlockMusicShapeTests.eachShapeTakesTheFlockToItsFigure`
  and `aCymaticsNoteChangeMovesTheFlockSmoothly`, the legibility measures) run untreated and
  read the plate as before.
- The camera frames a form read whole in its eased size (`ShapeOrganic.Frame.formSize`), not
  the size it is drawn at. The form shrinks within a beat when a drop's morph takes it away,
  and the camera used to close in with it before easing back out to the look's distance, a dip
  under 0.6 of the whole form's distance, which a morph's camera must not make.
