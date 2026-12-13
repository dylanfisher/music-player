# 0333. The sub-flocks as forces

- **Date:** 2026-12-13
- **Status:** accepted

## Context

The sub-flocks held each particle at a place in one of six balls of 0.22 of the shape's
radius, the ball picked by the particle's number, the balls' centers chasing round a seeded,
wobbling loop of 0.52 (`SubFlocks`), as many active as the arrangement is busy, a slot going
inactive gliding onto a partner over 2 s. The balls were six drawn dots; the survey of
2026-12-12 lists their radii and the loop's as presets.

## Decision

**The sub-flocks are a field form** (ADR 0276, as cymatics became in ADR 0332). Its guide
(`FlockOrganicShaders.organicSubFlocks`) is the nearest point on the surface of the nearest
ball, from outside or inside, its wells twice a curve's width, so each ball is a body of the
flock round a hollow. The balls chase as they did, so the field's wells
move round the loop and carry their flocks with them; where two balls meet on a merge, their
flocks run together, and the free flock streams between them through the field's wide funnel.
The guide's direction runs round the axis, so each flock swirls as it goes.

**What in the music drives it:** how busy the arrangement is sets the count, as it did, a merge
or a split at a bar; the drive speeds the chase. The bass breathes each ball's radius.

**Proportions per showing** (`ShapeProportions`, the Shape Proportions lever): the loop 0.8 to
1.2 of the old and the balls 0.8 to 1.6, each ball held within `ShapeProportions.reach`. At the
lever's 0 the loop and the balls are the old ones.

**Framed whole** (`ShapeKind.organicWhole`): one outside view at 1.9 of the form's radii, cover
carried onto 0.92 to 1, thickness halved.

With the treatment off (its prominence at 0) the sub-flocks keep their balls of places.

## Alternatives considered

- **A well at each center by the particle's number,** as the places picked the ball: a field
  form's guide takes no identity, and the nearest ball lets the flocks merge and part by where
  the particles are.
- **The inside of a ball left to flock,** the guide the particle's own place there: where the
  field holds a particle its separation gives way, and the nova built so (unlanded) collapsed
  the flock on hard techno (`hardTechnoStaysTightWithoutCollapsing`, under 5% occupancy in over
  a tenth of its samples).

## Consequences

- `ShapeOrganicTests.aShapeOfPlacesIsLeftAlone` no longer takes the sub-flocks; it takes the
  tunnel and the nova.
