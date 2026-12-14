# 0350. The nova as a thrown body

- **Date:** 2026-12-14
- **Status:** accepted

## Context

The nova held each particle at a place on a shell whose radius its timer sets
(`ShapeMusic.shell`): 0.12 of the shape's radius at rest, out to 1 in 0.35 s on a kick, back over
the bar. Between bursts it was one bright flat disc dead centre on a haze, the owner's "drawing
on top of a field of static". An earlier attempt as a field form (nested shells the timer moves,
`.build/item11-12/nova/nova-unlanded.patch`) collapsed the flock on hard techno, under 5%
occupancy in over a tenth of the samples, and its stills drew a small glassy shell, framed whole
at the centre. Cymatics (ADR 0332) and the sub-flocks (ADR 0333) became field forms that read as
bodies in depth; the nova was the last of the second wave's shapes still drawn.

## Decision

**The nova is a field form** (ADR 0276): no particle has a place. Its guide
(`FlockOrganicShaders.organicNova`) is the nearest point on its core's surface, thrown out in
lobes as the shell's timer bursts and falling back with it. Its wells are twice a curve's width,
so the core is a body round a hollow, as a sub-flock's ball is; the core's radius, 0.32 to 0.5 of
the shape's at rest, is a body, not the old 0.12's point, so the flock never packs onto too few
cells between bursts.

- **The burst throws the body.** On a burst every particle within the lobes' reach takes an
  acceleration out from the core, 1 at the burst's start falling to 0 as the shell reaches full
  (`ShapeMusic.novaThrow`), each at its own strength (0.4 to 1.6) and most toward the lobes, with
  room past the top speed while it lasts. The flock leaves as streamers, the lobes' wells catch
  what reaches them, and as the shell falls back the wells and the funnel draw it home: a body
  thrown out and falling back, not a drawing that jumps.
- **Lobes, not a shell.** How far the burst throws toward a way from the core is a slow wave over
  the ways (`organicNovaLobe`), turned with the shapes' spin about the axis, so each burst throws
  other lobes; the lobing sets how many and how sharp.
- **A spin.** The core is carried one way all round its axis at the showing's flow, so it turns
  as one body, where the other field forms' carry runs each way on its own stretches.
- **Lit and framed as the sphere is**: the field forms' light, warm toward the light and cool
  away, and the sphere's cover for its light (`ShapeKind.light(field:)`); the object's views,
  close and off the centre, inside it on calm music. Not framed whole: whole, the earlier
  attempt read as a small figure in the middle.

**What in the music drives it:** the kick starts the burst, as it did (a bar apart, not on a busy
event, not in quiet music); the bass swells the core (up to 30%, eased over 0.4 s); the
intensity on music that isn't calm throws the lobes further (up to 20%); the mids spin the lobes
with the shapes' spin; every other kick sheds the flesh as every field form's does.

**Proportions per showing** (`NovaForm`, its own stream from the track's seed): the core 0.32 to
0.5, the lobes' reach 0.7 to 1 and the lobing 0 to 1, the lobing wandering ±0.2 over 30 s, all
easing over 2.5 s, under the Shape Proportions lever, whose 0 is the rest (0.4, 0.85, 0.5).

**Nova Burst** (Look, 0 to 1, default 0.8) scales the throw; the director moves it, 1 to 1.25 of
it on hard music and 0.5 to 0.8 on calm. At 0 the core and its lobes still swell with no throw.

Both ride in a new lane, `FlockUniforms.nova` (x the core and y the reach over their rest less 1,
z the lobing less its rest's, w the throw), at the struct's end.

With the treatment off (its prominence at 0) the nova keeps its shell of places, to the bit.

## Alternatives considered

- **Nested shells the timer moves** (the unlanded patch): the flock followed the wells as a
  drawing of a ball, and collapsed between bursts.
- **The guide's burst alone, with no throw:** the flesh's spring barely reaches a guide half a
  radius out, so the flock stays near the core and the burst barely shows.
- **Framed whole:** a small body in the middle of the frame, the complaint itself.

## Consequences

- The director picks the nova again, once its stills in `.build/item11-12/nova-forces/` passed;
  the 80-seed surveys, `ChoreographyTests` and `VisualizerTests` hold with it among the picks.
- `ShapeOrganicTests.aShapeOfPlacesIsLeftAlone` takes the tunnel and the attractor, no longer the
  nova. `OrganicShapeTests.theNovasValuesReachTheKernel` (wiring) and
  `aNovaWithNoProminenceIsTheOldOne` (exactness) cover it, and the field kernels' step at no
  prominence is checked on the nova too.
- `FlockRendererTests.hardTechnoStaysTightWithoutCollapsing` no longer holds the nova's
  tightness as a known issue: as a thrown body it measured occupancy 0.157 framed, against 0.30
  to 0.32 as a shell of places and the bound of 0.3, with no collapse.
- `MusicLegibilityTests.eachShapeHasNoFogAndNoWhiteCore` measured the nova on hard music at a
  fog of 0.213 with the first throw (every particle within 1.2 of the reach, 4 radii a second
  past the top), over the bound of 0.2; the throw now reaches within the reach, mostly on the
  lobes, at most 1.5 radii a second past the top, and measures 0.197. The sphere, framed alike
  and not held to the bound, measures 0.201: a close-framed body sits near it.
- To give that figure margin without shrinking the lobes, the nova's light falls away from its
  body: whole within 0.15 of the shape's radius from its guide, down to a fifth of it at 0.6
  (`organicNovaLit`, `organicNovaFar`), so the stragglers a burst leaves and the flock round the
  core are a dark depth. A field's own light now multiplies the shapes' in `shapeHold`, each by
  its share; every other field form's is 1. The nova's fog measures 0.071 on hard music and 0 on
  calm; with no throw at all it measured 0.190, so the haze was the lit flock round the body, not
  the streamers.
- On the hard corpus track (06) the nova never bursts before the drop at 55 s: the director's
  drive stays under 0.2 there. Its 12 s and 30 s stills show the core and the kick's shedding;
  the half second from 63.2 s shows a burst.
- `Note17Stills` gains a survey of every formation on the calm and the hard track at 12 and 30 s
  (`sheet-survey.png`), for what still reads as a flat figure on a haze, and an untreated switch
  for a shape's old picture.
