# 0353. The columns' pillars as a field form

- **Date:** 2026-12-14
- **Status:** superseded on 2026-12-23: the pillars are deleted, and the columns are the older
  ones alone

**Amendment, 2026-12-23: deleted** (the owner, 2026-12-22). They never passed the stills, and the
director never showed them. Their guide, kernels, framing, proportions and tests are gone, and
with the rings' hoops ([0354](0354-the-rings-hoops-as-a-field-form.md)) the forms awaiting stills
(`ShapeOrganic.awaitingStills`), which were these two. The older columns draw as before, to the
bit.

What stays is the slot their kind held in a `ShapeMix`, since it times a change between the
columns and a shape: a mingle scales the shape's pull by the mix's whole weight, a third shape
waits for a slot, and a shape's retie, which draws from the seed, waits until it is alone. So
`ShapeKind.columns`, and `.rings` for the rings, keep the old raw values, draw nothing, reach no
kernel and need none. Without them those changes and the director's draws would move.

The rest of this record is what was built.

## Context

The columns pulled the flock onto lines along the axis, one through each cell of the formations'
square grid (ADR 0248), and their framing looks down that axis. On hard music the survey of item
11 found them a row of even vertical stripes of one width, the same square grid the lattice
draws, so the two read alike. The brief (C2) asked for off-axis views, a depth cue and two
scales, the columns as pillars off the square grid.

## Decision

**Under the treatment, the columns are their pillars** (ADR 0276), a field form with no places,
of a kind of its own, `ShapeKind.pillars`, as the mirror's planes are (ADR 0351). Untreated, the
renderer drops the kind and the columns are the old ones, to the bit, their older treatment
(the one body, ADR 0282) included. As far as the treatment frames the pillars, the columns' pull
(`form.w`) gives way to them.

- **Off the grid.** The pillars' guide (`FlockOrganicShaders.organicPillars`) is the nearest point
  on the nearest of three pillars along the axis, stood on a golden-angle spiral out to 1.2 of
  the shape's radius, each nudged out or in a way of its own and the whole set turned by the
  spin. No two stand on a row.
- **Two scales.** Every third pillar is thick, its wells 2.4 times a curve's width, and the rest
  thinner, 1.5.
- **A depth cue.** The pillars stand across the whole depth of the form, and each reaches a
  length of its own along the axis (0.8 to 1 of 1.4 radii each way), so near and far ones part
  by size and by the field forms' light, dimmed off the focus plane and toned warm and cool by
  side (`organicLight`).
- **Streams along.** Each pillar bends gently across as it goes, rolling with the cover's travel,
  and the guide's direction runs along it, so every field form's swirl turns the flock round
  and along it. No carry: one way up a pillar of a length piled the flock at its top.
- **Off the axis, from outside.** The treatment frames the pillars whole (`organicWhole`, ADR
  0302), from outside at 1.9 radii and near the center, oblique, never along or among, where
  they are dots or a haze; 1.1 rad off their length (`CameraFraming.pillars`), standing in
  depth seen from a little above. From inside, framed as the tunnel's walls are, the stills
  were a haze filling the frame.

**What in the music drives it:** the bass breathes the pillars' girth and the intensity on music
that isn't calm opens it (the proportions' breath); every other kick sheds the flesh, as every
field form's does. The treatment's prominence rises with the intensity, so on hard music the
pillars take most of the columns' place.

**Proportions per showing** (`ShapeProportions`, the pillars' ranges): the scatter and bend 0.4
to 1.6 of its rest (0.1 of the radius) and the girth 0.7 to 1.5, under the Shape Proportions
lever. They ride in `shapeForm`'s x and y lanes: no new lane.

**In the rebuilt forms' kernel**, beside the mirror's and the tunnel's guides, so no other kernel
changes by a bit.

**The pillars await the owner's stills** (`ShapeOrganic.awaitingStills`). Holding them now holds
the field form alone, not the whole treatment: the treatment draws and frames a waiting kind as
what it was before it had a field form (`ShapeOrganic.shownKind`), none for the columns, so the
director's columns keep their older treatment and show as they did. The rebuilt forms' framings
leave a waiting kind out (`CameraFraming.active`).

## Alternatives considered

- **Columns on a jittered grid**: still a grid's row of stripes from most views, and the lattice's.
- **Seven pillars, thicker (2.4 and 0.9), out to 0.85 radii, framed from inside**: the stills
  were one soft body with folds, the pillars merged.
- **Holding the whole treatment while the pillars wait**, as the mirror and the tunnel waited:
  the director's columns would lose their older treatment, which they had before.

## Consequences

- `Formation.views` gains the columns': their old framing's, orbiting down their length, which
  `eachShapesViewsReadAndTheFramingsComeFirst` asks the first view to be, and 0.75 rad off it a
  quarter turn round. A cut's shots take none of them (`shotViews`), so the old columns' cuts
  turn as before.
- `theColumnsGiveWayToTheirPillars` (wiring) checks that the pillars' kind reaches the rebuilt
  forms' kernel and the columns' pull gives way; `columnsWithNoPillarsAreTheOldOnes` checks that
  the columns are bit for bit the same at either lever with the treatment off, and with it on
  while the pillars wait. The pillars' proportions and their finite draw join the field forms'
  tests.
- `anOlderFormationIsTheSameOnOrOff` holds the pillars back, as while they wait, so it checks
  the older treatment alone; once the pillars pass, the columns leave its list.
  `theDirectorPicksOnlyWhatsCompiled` allows the forms that are fields alone, which the rebuilt
  kernel readies with the tunnel's walls.
- Stills in `.build/item11-12/columns-rings/columns/` (`before/` the old columns and the
  lattice on hard, `after/`, and the tries that led here). On calm music at 12 s one lit pillar
  stands in front of softer ones behind it; on hard music at 30 s the pillars stand dim in
  depth in a haze, the thin ones still soft.
- **Round two.** The owner did not pass the first stills: on calm at 12 s one lit pillar and
  soft smears, on calm at 30 s and hard at 12 s dim smears, on hard at 30 s nearly black. With
  a hard track's quiet stretch holding the field forms present (ADR 0359), the pillars became
  fewer, denser and thicker: three, not five, out to 1.2 radii, not 1.1, their wells 2.4 and
  1.5, not 1.2 and 0.5, each 0.8 to 1 of the longest, not 0.6. Fewer pillars also cut the
  guide's per-particle loop from five to three. Stills in
  `.build/item11-12/columns-rings/columns/round2/` (`sheet.png`, calm then hard, 12 and 30 s;
  `round2-first/` the try at 1.6 and 1.0 out to 1.0). On hard at 30 s one thick pillar stands
  lit with a thinner one behind; elsewhere the frame is mostly dark, the flock's occupancy 0.02
  to 0.08 on hard and a quarter to a third of it within a quarter radius of a pillar. The
  pillars still await the owner's stills.
