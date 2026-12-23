# 0525. A composition's body grows out of its own edge

- **Date:** 2026-12-23
- **Status:** accepted, amending [ADR 0523](0523-ikebana-as-a-composition.md); amended by
  [ADR 0528](0528-a-composition-on-every-scene.md)

## Context

A composition set the body off centre, but a calm free form stayed nearly a round ball with a
fringe. The owner wants "unique and asymettrical compositions" with growth "in any direction",
and on strands, "any number can extend any length", not "2 or 3 random lines". Leaning the Escape
Strands' field was tried: nothing showed, or a ball with two to four limbs.

## Decision

While a composition shows, the bound's sphere gives way, by the composition's share, to a field
through the space round the body (`BodyGrowth`, `BodyGrowthShaders`): two octaves of value noise,
sampled in a space bent by a slow wave, leaning one drawn way and falling with the distance from
the middle. The body is where the field stands over 0. So it is long on one side, bitten into on
another, sometimes broken off, with no count of extensions, and they bend as the noise does.

**Forces only.** A pass takes back the sphere's spring and the pull to the middle, pushes the
particles slowly out along a way that turns, each as far as its own number lets it, and turns
them back at the field's edge along its slope. It takes the outline pass's place, whose change it
blends out. The steer kernel is untouched. With no composition, or at Ikebana 0, the pass doesn't
run and every position is as before, bit for bit.

**The music's course** (`GrowthCourse`): with the map the length grows over a section, more over
a build, and in a breakdown falls to about half while the extensions hang down the frame. Live it
follows the intensity and the cues' breakdown. It is eased twice, over 1.5 bars each, at least
3 s, so no hit moves it. The framed size follows the root of the length: the camera frames the
body's reach, and would otherwise back away as the body grew and hide the growth.

No lever is added: Ikebana scales it.

## Alternatives considered

- **More lobes in `BoundOutline`** — rejected: a radius for each way out gives straight radial
  limbs round a middle, and a calm flock doesn't reach its bound.
- **Letting extensions run to the grid's guard** — tried: its sphere cut them off in one arc, a
  piece of fish bowl. The field falls faster past one reach instead.
- **The noise's cells along the axes** — tried: straight sides and right angles. Each octave's
  cells are turned their own way.
- **Every particle turned back at one depth** — tried: they piled up as a film. Each has its own.
- **A longer live length, to 1.6** — tried: the field fell too slowly and the body rounded off.

## Consequences

- At 2M on an M5 Max the pass adds about 0.2 ms to a step of 1.8 ms, only while one shows.
- The grid's guard bounds an extension to about 1.5 body radii; Escape Strands go farther.
- A section's start often changes the look, so a new body then grows in at the course's length.
- Every range is a guess from stills of generated music, unjudged in motion.
