# 0352. The tunnel's walls as a field form

- **Date:** 2026-12-14
- **Status:** accepted

## Context

The tunnel held each particle to a ring about its axis, the rings a spacing apart, scrolling
toward a camera inside it looking down the axis (ADR 0260). Face-on, the rings drew as concentric
circles on a haze, and on calm music, where the flock is sparse, the frame was nearly empty. The
survey of item 11 ranked it third among what still reads as drawn. The brief asked for a body
that the camera is inside or looks down at an angle: walls the flock streams along by forces,
with the axis curving per showing, and never framed dead along the axis for long.

## Decision

**Under the treatment, the tunnel is its walls** (ADR 0276), a field form with no places, with a
kind of its own, `ShapeKind.walls`. The renderer shows the walls in the tunnel's place whenever
the treatment shows fields (`ShapeKind.asField`, `ShapeMix.shown`). Untreated, the tunnel keeps
its kind and its rings of places, to the bit. A kind of its own leaves the tunnel what it was
for the kernel tests: the one shape of places beside the field forms on the fields' kernel
(`theKernelSwitchIsInvisibleInAFade` fades the helix and the sphere against it).

- **A curving tube.** The walls' guide (`FlockOrganicShaders.organicTunnel`) is the nearest point
  on a tube round a curving axis, at the particle's angle about the axis, within 1.3 radii along
  it each way. Its radius is the old rings' 0.45 of the shape's radius. Two slow waves, 1.3 and
  0.9 per radius along the axis, bend the axis both ways across it. Its wells are a body's,
  twice a curve's width, so the wall is thick.
- **Streams along.** The guide's direction runs along the axis, and the walls carry the flock
  one way down their length, as the old rings came toward the camera; every field form's swirl
  turns it round the walls.
- **Never down the axis for long.** The walls' views are oblique, crossing and inside, never
  along or among. The treatment frames them 0.9 rad off the axis (`CameraFraming.walls`),
  looking down the tube at an angle. (2026-12-23: on music that isn't calm most showings stand
  in its mouth, 0.22 to 0.42 rad off the axis, ADR 0531.)

**What in the music drives it:** the bass breathes the tube's radius and the intensity on music
that isn't calm opens it (the proportions' breath, up to 30% and 35%); every other kick sheds the
flesh, as every field form's does.

**Proportions per showing** (`ShapeProportions`, the walls' ranges): the axis's bend 0.4 to 1.6
of its rest (0.3 of the radius) and the radius 0.8 to 1.4 of the old, under the Shape Proportions
lever. They ride in `shapeForm`'s x and y lanes: no new lane.

**In the rebuilt forms' kernel.** The walls' guide, like the mirror's planes' (ADR 0351), sits
only in the kernel compiled from the second library. That kernel is renamed from the planes' to
the rebuilt forms' (`SteerKernel.Variant.rebuilt`, the `STEER_REBUILT` macro). Compiled into the
fields' kernel, the guide moved the helix 1.4e-5 from its own kernel in
`theKernelSwitchIsInvisibleInAFade`.

**The walls await the owner's stills** (`ShapeOrganic.awaitingStills`): the director's tunnel
keeps its pick and shows its rings until the owner passes them. The owner passed them, and the
walls have left the list; noted on passing, on hard music at 12 s, before 06's drop, the walls
are still unformed, left as it is for now.

## Alternatives considered

- **The tunnel's own kind made a field**, as the nova's was: it left no shape of places beside
  the field forms for the kernel tests, which fade from the tunnel's places into the helix's
  field.
- **A straight tube**: from inside, a cylinder seen down its length is the rings again.

## Consequences

- `OrganicShapeTests.aShapeOfPlacesIsTheSameOnOrOff`, whose one shape was the tunnel, becomes
  `aTunnelWithNoProminenceIsTheOldOne`. It checks that the tunnel is bit for bit its rings with
  the treatment off at either lever.
  `theTunnelIsItsWallsUnderTheTreatment` (wiring) checks that the walls' kind reaches the kernel
  on the rebuilt forms' kernel. The walls' proportions and their finite draw join the field
  forms' tests. Once the walls passed their stills, `ShapeOrganicTests.aShapeOfPlacesIsLeftAlone`
  keeps the attractor alone: the tunnel takes the treatment.
- Stills in `.build/item11-12/tunnel-forces/`. On hard music at 12 s, before the drop on 06, the
  walls haven't gathered in any view (`views-hard-12s/`).
- While a form waits, a look fading into it from a field form keeps the treatment for the field
  form's fade, so the form's size and place still ease (`theFormsSizeAndPlaceEaseThroughAChangeOfLook`).
- **Readiness.** The director waits for the kernels of what a look shows, not of its raw kind:
  `ShapeKind.shown` is the one place `ShapeMix.shown` and `SteerKernel.needed` take a kind's
  shown form from, so a tunnel look waits for the rebuilt forms' kernel as the mirror's does,
  and while that kernel compiles, or if it failed, no tunnel or mirror look is picked.
  `theDirectorPicksOnlyWhatsCompiled` readies that kernel with the shapes', since the tunnel,
  its one shape of places, needs it under the treatment, and that readies the mirror too.
- **One library.** The rebuilt forms' kernel and its mingle twin share the second library,
  compiled once on first use; a failure is reported once and leaves both failed.
