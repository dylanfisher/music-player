# 0351. The mirror's planes as a field form

- **Date:** 2026-12-14
- **Status:** accepted

## Context

The mirror (ADR 0248) has no shape of its own: a share of the flock steers as its image across
up to three planes that face the screen, or into one sector of a turn about the line of sight.
The planes lie through the line of sight, so they are always seen edge-on, and the flock doubles
up along them: a bright cross of lines on a grey haze. The survey of item 11 ranked it the
plainest drawing on a haze left; the owner's survey of presets names "the mirror's planes".

## Decision

**The mirror is a field form** (ADR 0276), a shape kind of its own, `ShapeKind.mirror`, with no
places. Its guide (`FlockOrganicShaders.organicMirror`) is the nearest point on the nearer of
two planes crossing at the form's center. The flock gathers onto them by the field's wells and
streams across them, as over every field form's guide.

- **Planes in depth, never edge-on.** Each plane's normal leans 0.7 rad from the form's axis,
  the two half a turn apart about it, so they cross at about 80° on a line square to the axis.
  The treatment frames the mirror 0.7 rad off the axis (`CameraFraming.planes`): from there no
  turn about the axis brings a plane edge-on, and from down the axis both face the camera.
- **Bent and turned.** Each plane bows along its way across, a wave that rolls with the cover's
  travel; the shapes' spin turns the pair about the axis, and the field forms' warp bends both.
- **Discs, not walls.** Each is a disc 1.1 of the shape's radius across, so the funnel gathers
  the flock to the planes and not off past the ball.
- **The fold gives way.** The fold's share of folded particles (`FlockUniforms.fold.x`) falls by
  how far the treatment frames the mirror (`ShapeOrganic.Frame.follow`), so the screen-facing
  lines don't draw across the planes.

**What in the music drives it:** the bass bows the planes (the proportions' breath, up to 30%)
and the intensity on music that isn't calm opens the bow further (up to 35%); the mids turn the
pair with the shapes' spin; every other kick sheds the flesh, as every field form's does.

**Proportions per showing** (`ShapeProportions`, the mirror's ranges): the lean 0.75 to 1.15
of its rest and the bow 0.6 to 1.6 of its rest (0.12 of the radius), under the Shape Proportions
lever. They ride in `shapeForm`'s x and y lanes, as the knot's and the strip's do: no new lane.

With the treatment off (its prominence at 0) the mirror is the old fold, to the bit: the renderer
drops a shape kind with no places from the uniforms while the treatment is out
(`ShapeMix.placed`), so the steer pass and the camera see the old look.

## Alternatives considered

- **Planes through the axis**, as the old fold's: seen down the axis, or from any side that lies
  in one, they are lines again.
- **The planes in the camera's frame**, as the fold's: never edge-on, but they turn with the
  camera, so the flock chases them and no turn shows their depth.
- **A pick of one, two or three planes**, as the old geometry draws: a pick from a list, which
  the brief rules out; the lean and the bow are continuous.

**The planes await the owner's stills.** The director already picks the mirror, and its pick
stays as it is, weight and all. Until the owner passes the stills in
`.build/item11-12/mirror-forces/`, the mirror's treatment is held at 0 for every showing, so
the director shows the old fold. The one place this is set is `ShapeOrganic.awaitingStills`, and
the kind leaves it once the stills pass. The stills harness and the tests pin the planes on
(`ShapeOrganic.showsAwaiting`). A shape fading from a field form into the waiting mirror drops
the mirror's kind from the uniforms (`ShapeMix.placed`), as the untreated mirror does.

The owner passed the stills, and the mirror has left the list. The tests that pin the old fold
now do it by turning the treatment off. The list itself was deleted on 2026-12-23
([0353](0353-the-columns-pillars-as-a-field-form.md)).

## Consequences

- `Formation.views` gains the mirror's: 0.7 rad off the axis, and 0.6 rad a quarter turn round,
  a little farther out. Its cuts keep the fold's free shots (`shotViews` is empty), as the jet's
  and the terrains' do: the treatment frames the planes itself.
- **A kernel of its own.** The mirror's guide gets a kernel of its own,
  `SteerKernel.Variant.planes`: every shape's code plus the planes' guide. It is compiled from a
  second library of the same source with `STEER_PLANES` at 1
  (`FlockOrganicShaders.planesMacro`), asynchronously like the other kernels. Any mix with the
  planes up as a field uses it.
  - Compiled into the fields' kernel, the guide changed how that kernel rounds the helix: in
    `theKernelSwitchIsInvisibleInAFade` the helix drifted 1e-5 to 1e-4 from its own kernel. It
    did so wherever the guide's branch stood, inlined or not, with or without a loop, and behind
    a function constant too, since the library is optimised before it is specialised.
  - The cost is a second compile of the source in the background, and the planes alone run the
    largest kernel.
  - The audio-reactive kinds' kernels never take the mirror, though its code, 15, is past
    cymatics'.
- **Still an older formation.** The mirror is still one of the older formations
  (`Formation.isLibraryShape` is false). A track's cast, a look's wipe, the corpus timeline and
  the scorecard count the shape library's formations as before, so the director's draws and
  picks are unchanged.
- On hard music at 30 s the planes are dim, the owner noted on passing the stills. Left as it is
  for now.
- **Clump watch.** The director's clump watch counts the mirror as holding the flock only while
  the treatment shows its planes. The old fold is watched as before.
- `OrganicShapeTests.aShowingsProportionsReachTheKernel` and `aFieldFormDrawsFinite` take the
  mirror. `theMirrorsFoldGivesWayToItsPlanes` covers the wiring, and
  `aMirrorWithNoProminenceIsTheOldOne` covers exactness both untreated and while it waits.
