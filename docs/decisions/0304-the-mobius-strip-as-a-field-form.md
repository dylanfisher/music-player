# 0304. The Möbius strip as a field form

- **Date:** 2026-12-13
- **Status:** accepted

## Context

The survey of 2026-12-12 (force parameters, not presets) put the Möbius strip fourth: a ring of
0.55 and a half width of 0.2 of the shape's radius, one half-twist, its spin a quarter of the
music's, and no organic treatment. Each held particle had a place on the strip, a flat
cream-coloured band in the middle of the frame in the stills of `.build/item4/before/`. ADR
0260's legibility measures mark it flat: a strip too narrow to shade near and far.

## Decision

**The Möbius strip is a field form**, as the torus knot became (ADR 0302): `organicField`,
`organicFramed`, the `.object` character. Its guide is the strip's nearest point
(`FlockOrganicShaders.organicMobius`): the center circle's point at the particle's angle about
the axis, then the particle's offset across the strip, clamped to the half width, along the way
across, which turns half a turn about the circle in one turn about the axis. The guide's
direction is round the axis, so the field carries the flock round the strip and swirls it about
its surface; the wells, the warp, the cover and the kick's throw are the field forms'.

**Proportions per showing** (`ShapeProportions`, ADR 0302's): the ring 0.8 to 1.2 of the old,
the half width 0.7 to 1.8, wider than the knot's tube may go, so a showing can draw a strip broad
enough to shade near and far. The width breathes with the bass and opens with the intensity on
hard music, as the knot's tube does; the half width stays under 0.9 of the ring.

**Framed whole and held whole** (ADR 0302's fix round): the strip is a figure read whole, as
the knot is. Its first stills drew the inside view on both tracks, so a fold of it filled the
frame, and its cover and thickness wandered until the strip was a seam and a haze. The camera
now stands outside at 1.9 of the form's radii on any music, the strip near the center at size
1.5, its edge within 0.85 of the shape's radius from the axis (the widest draw with the music's
opening reached 1.25, out of the frame and the flock's ball), its cover carried onto 0.92 to 1
and its thickness halved.

**The half-twist stays one.** A whole count of half-twists is what makes the strip; an odd count
above one is another surface, and between counts there is none.

## Alternatives considered

- **A guide that is only the center circle:** that is the torus's field; the strip's surface
  and its twist would not show.
- **Widening the strip's places with the treatment off,** to pass ADR 0260's depth measure: a
  change to a measured picture made for a test, not for the shape.

## Consequences

- With the treatment off the strip keeps its places, so `ShapeLegibilityTests`'s flat mark
  stays: that test runs untreated and reads the places.
- The tests that used the strip as a shape of places beside a field form now use the tunnel,
  the last of wave 1's shapes of places.
