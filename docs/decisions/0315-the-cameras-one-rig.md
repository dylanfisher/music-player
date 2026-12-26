# 0315. The camera's one rig

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 15, 99v2a (this is the ADR the plan reserved as 0268 for 99v2). The
renderer summed the camera's view inline in `FlockRenderer.makeUniforms` from about a dozen
parts: the orbit and its bob, the look's `above`, `inside`, `push` and takeover, the director's
cuts, tweens and pushes (`CameraCuts.Frame`, added to the orbit's angles), the look's and a
field form's distance (ADR 0276, 0287), the formation's framing (ADR 0256), the floor (ADR
0256's quality round), the body's and a compression's aim, and the beat's punch on the field of
view. A shot could not be a named view, and nothing stopped one part from fighting another.

## Decision

**One rig makes the pose.** `CameraRig` (`Choreography/CameraRig.swift`) owns the orbit's angle
and elevation, the overhead way and the flow's turn, and makes the pose from them and its
inputs in the order above; the renderer makes one call and reads the pose: the camera, the
field of view, the aim, `outside`, the framed and floored distances, the depth and whether the
frame cut. `CameraRig.Inputs(dt:_:orbits:look:organic:ambience:direction:move:)` makes the inputs
the director's values give, for the renderer and the tests alike; the floor (fed with the GPU's
reach and fog), the body, the punch and the aspect are the renderer's. The rig is pure: the
tests drive it without a GPU.

**The old picture holds.** A test keeps a copy of the old inline sum and holds the rig to it bit
for bit over a run through every input. The framing's and the field forms' shots are unchanged.

**The pose's new values,** each 0 by default, where the matrix is the old one bit for bit: a
point to look at off the flock's center (`FlockCamera.target`), a roll about the line of sight
(`FlockCamera.roll`, counterclockwise as seen from the eye), and a lens hold that moves the
field of view with the eye's distance so a subject at the target keeps its size (`2 atan(tan(fov
/ 2) · from / distance)`, the vertical field of view, mixed in by the hold). The depth cue's
range (`view.zw`) and the floor's light read the floored eye's distance from the center, which
a target changes. Nothing sets them yet: shots and moves do (99v2b).

**The view turns at most 12 rad/s between two frames that don't cut.** Driven by the director
over 90 s of hard music, a return tween's elevation crossed the formation framing's taper band
(`CameraFraming.singularityBand`), where the axis bias turns the camera fastest, and the view
turned 0.63 rad in one frame without a cut. The rig turns from the last frame's way toward the
framed one, the shorter way, by at most `turnCeiling` a second; a cut takes its view whole, and
a test setting the orbit's elevation (`FlockRenderer.cameraElevation`) puts the view there at
once. 12 rad/s is above the fastest eased tween's peak (a turn of 0.85π over 0.35 s, smoothstep,
about 11), so it holds back only a fight between parts. It is a limit of the rig, not a look,
so it is a constant, not a panel value; the comfort ceilings over a bar are 99v2b's, and are
directed values.

**Outside the rig:** the body's aim (`FormBody.aim`) and a compression's aim are shifts of the
projected frame after the pose, which the rig returns but does not pose. The whole-frame sway
was removed under rule 17.

## Not done

- An eye inside the flock with the near plane's bound, and the look's `inside`, `push` and
  `above` weights as shots: 99v2b and 99v2d.
- A hand-held noise on the rotation and an impulse on a hit: with the moves (99v2b), seeded and
  a function of time.
- 99x's cursor plane should pass through the rig's target once something sets it.

## Amendment, 2026-12-21 (plan entry 4p)

The owner, round 9, Lover's Acid 5:01: "the looking around from inside that was happening a
few seconds before this was nice ... encourage that a bit more". The look round from inside
(`CameraExplore`) turned the eye about the center, so it always looked at the center. Now,
while it is in, the rig also turns the aim about the eye (`InsideLook`): up to 0.45 rad across
and 0.2 up on two slow waves each way (periods 31 to 67 s, under 0.08 rad a second), scaled
by the shot's share, so it eases in and out with the glide; the eye stays where the turn puts
it, and the rig's target moves by the aim's turn. On a calm part of a fast track (the shown
pace 0.5 to 0.8, calm 0.25 to 0.5, `CameraExplore.lean`) the wait before a shot counts up to
2.5 times as fast and the shot lasts up to 1.5 times as long. Both sit under Camera Explore:
at 0 neither runs, and at a lean of 0 the shot's timing is as before, bit for bit, so the
director's pinned hash holds. Nothing answers a hit; the cuts' split-second move is unchanged.

## Amendment, 2026-12-26: a look round from inside that sees nothing

A form gathered into thin lines, as the rings in loud music, is a hollow from inside: 10 to 30% of the
flock was in view and the picture had a sixth of its light for 25 s. The shot now glides out, over its
usual 7 s, once the picture has held under 0.35 of the light it had before for 4 s
(`CameraExplore.darkShare`). The light is the last counted frame's mean (`WhiteCount`). The share of
the flock in view was rejected as the sign: a view from inside a calm haze, which the owner likes, may
show as little of it.
