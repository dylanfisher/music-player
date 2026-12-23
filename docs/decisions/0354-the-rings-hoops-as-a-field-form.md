# 0354. The rings' hoops as a field form

- **Date:** 2026-12-14
- **Status:** superseded on 2026-12-23: the hoops are deleted, and the rings are the older ones
  alone

**Amendment, 2026-12-23: deleted** (the owner, 2026-12-22), with the columns' pillars, whose
record ([0353](0353-the-columns-pillars-as-a-field-form.md)) says what went and what stays. The
cannon's hoops ([0511](0511-a-cannon-through-the-rings.md)) are its own and are unchanged.

The rest of this record is what was built.

## Context

The rings pulled the flock onto rings about the axis, stacked along it a spacing apart, and
drove it round them (ADR 0248). On hard music the survey of item 11 found them a stacked,
striped ball on black: the rings seen from just off the axis, one behind the next. The brief
(C3) asked for off-axis views, a depth cue and two scales, the rings on hard music no longer a
stacked striped ball.

## Decision

**Under the treatment, the rings are their hoops** (ADR 0276), a field form with no places, of
a kind of its own, `ShapeKind.hoops`, as the columns' pillars are (ADR 0353). Untreated, the
renderer drops the kind and the rings are the old ones, to the bit, their older treatment
included. As far as the treatment frames the hoops, the rings' pull (`form.z`) gives way to
them.

- **Hoops, not a stack.** The hoops' guide (`FlockOrganicShaders.organicHoops`) is the nearest
  point on the nearest of four hoops, each tilted from the axis its own way (0.45 to 1.35 rad,
  times the showing's draw) and turned round it on a golden angle with the spin, so no two lie
  in one plane and they pass through each other.
- **Two scales.** Two large hoops, 0.8 of the shape's radius, stand near the center (0.2 off
  it); two small ones, 0.4, stand further out (0.6).
- **A depth cue.** The hoops stand off the center in depth, each its own way, so near and far
  ones part by size and by the field forms' light, dimmed off the focus plane and toned warm
  and cool by side.
- **Organic, not drawn.** Each hoop's radius wobbles 10% round it, three lobes rolling with the
  cover's travel, and its wells are 1.6 times a curve's width, so a hoop is a thick stream.
  The guide's direction runs round the hoop, so the flock circles it.
- **Off the axis, from outside.** The treatment frames the hoops whole (`organicWhole`), from
  outside at 1.9 radii, 0.7 rad off the axis (`CameraFraming.hoops`).

**What in the music drives it:** the bass breathes the hoops' radii and the intensity on music
that isn't calm opens them (the proportions' breath); every other kick sheds the flesh, as every
field form's does.

**Proportions per showing** (`ShapeProportions`, the hoops' ranges): the tilts 0.7 to 1.3 of
their rest and the radii 0.8 to 1.3, under the Shape Proportions lever, in `shapeForm`'s x and
y lanes: no new lane.

**In the rebuilt forms' kernel**, beside the other rebuilt guides, so no other kernel changes.

**The hoops await the owner's stills** (`ShapeOrganic.awaitingStills`), as the pillars do: the
director's rings keep their older treatment and show as they did. The owner passed their stills
on calm and hard music at 12 s, but they stay on the list: shown, they fail
`AmbienceGPUTests.theLitShareHoldsOnACalmSignal` (soak), which is held to the rings.

## Alternatives considered

- **Concentric rings tilted apart**: a gyroscope, a drawn figure.
- **One ring per particle band, stacked off the axis**: still a stack seen from most views.

## Consequences

- `Formation.views` gains the rings': their old framing's, orbiting down the axis, and 0.7 rad
  off it a quarter turn round. A cut's shots take none of them (`shotViews`).
- The pillars' tests now take the rings too: `theColumnsAndRingsGiveWayToTheirFields` (wiring)
  and `columnsAndRingsWithNoFieldAreTheOldOnes` (exactness, untreated and while waiting).
  `anOlderFormationIsTheSameOnOrOff` holds the hoops back as it does the pillars.
- **The calm lit share.** On that soak test's calm signal, with the push whole (fill 1), the
  lit share's median is 0.47 with the hoops shown against its 0.75 bound, and 0.79 with them
  held back. The lit share counts particles in the frame's cells, not light, so the
  treatment's darkening of the free flock plays no part: lit back whole, the median stayed
  0.47. The flock gathers on the figure (contrast 1.83 against 0.91), which no push undoes:
  the field form's prominence is the treatment's, not the formations' pull the push gives
  way. The ball's place in the frame is the same either way. With the prominence at 0 the
  median is 0.72; only with the camera's framing let go as well, 0.78, which is the old
  rings. The other field forms fall short there too, forced into that run (the mirror 0.74,
  the helix 0.69, the tunnel 0.51, the sphere 0.50, the nova 0.48), out of sight only
  because its formation is the rings. The hoops wait until a calm frame's lit share and a
  field form framed whole are reconciled for every form.
- Stills in `.build/item11-12/columns-rings/rings/`. On hard music at 12 s two hoops of two
  sizes cross in depth, lit warm and cool; on hard at 30 s on 06, as for the mirror and the
  pillars, the frame is a dim haze.
