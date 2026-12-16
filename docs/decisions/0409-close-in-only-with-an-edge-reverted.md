# 0409. Close in on loud music only where an edge shows: tried, reverted

- **Date:** 2026-12-16
- **Status:** rejected

## Context

Phase 99, item 23, part 1. The owner's soft frames on music that isn't calm are mostly a camera
inside or close to a body that fills the frame as haze. On "Love Hurts" at 38.7 s, the cells
look with the cast's `inside` camera: "too close in, too abstract and pixelated for this type of
song. if we get in that close, there needs to be a hard edge on some aspect of the image". That
frame is 99% lit with a fog of 0.84. The liked close frames keep an edge and count almost no
fog: the torus seen from very near on the same track (19-45-33, "a really cool perspective",
fog 0.05), the cymatics and the torus knot (fog 0).

What lets the camera that close on music that isn't calm: the camera floor (`CameraFloor`) holds
the eye where the flock's reach fits the frame, by how much the look keeps the camera outside
(`CameraFloor.outside`). The look lets the camera in by a formation seen from inside
(`LookShape.within`: the tunnel whole, the cells half, ADR 0275, and a drop's compression as it
closes in), a takeover's zoom into its field, and a field form's views standing in its radii
(`ShapeOrganic.Frame.follow`, ADR 0276). Let in, the inside move (`CameraFraming.lookDistance`,
0.4 of the distance) and the push take the eye as near as they ask. The owner's cells frame
stood half let in (`outside` 0.5), the eye 1.24 from the center where the look asked 0.40; the
two galaxy frames (19-41-49, 19-39-55) stood in the galaxy's radii (`outside` 0). The floor's
counted fog already takes back the nearer fill on such frames (`heldBack`, `nearFog`), but not
the let-in.

## What was tried

On music that isn't calm, the fog the GPU counts gave the let-in back to the floor: a floor
state, `hazeOut`, rose by 1 a second for each unit the count's fog was over the nearer framing's
bound (`nearFog`, 0.25, rising to `fogAllowed` with the calm) and fell as fast under it, eased
out of its ends as the floor's `engaged` is; the share the look kept the camera outside became
`letIn + (1 - letIn) · hazeOut · (1 - calm) · (1 - compression)`, times one less the takeover.
Calm music, a drop's compression and a takeover kept their own; no list of shape looks, since a
close view that keeps an edge counts little fog. `theRigMakesTheOldPicture` stayed exact. A
patch of it is in the round's scratch folder (`snapshots-round-1/close-in-only-with-an-edge.patch`,
not checked in).

## Why it was reverted

It was judged on the snapshots render with the camera left to the director (ADR 0408's
`VISUALIZER_CORPUS_POSE=free`), seed and look pinned, 4,000,000 particles, on the twelve
snapshots of the brief and 19-25-07 (the liked soft field before a drop), before and after:

| snapshot | look | sharp | lit | fog | eye | outside |
|---|---|---|---|---|---|---|
| 19-39-05 | cells | 0.116, 0.119 | 0.541, 0.545 | 0.026, 0.033 | 1.04, 1.04 | 0.50, 0.50 |
| 19-39-55 | galaxy | 0.171, 0.144 | 0.380, 0.452 | 0.003, 0.000 | 1.25, 1.51 | 0.00, 0.30 |
| the other eleven | | within 0.003 | within 0.021 | within 0.002 | within 0.02 | unchanged |

The director's camera in these renders doesn't stand in haze: the render's flock is gathered
where the owner's was spread, so the count's fog stays low and the change has nothing to act
on. At the cells moment the free render's eye stands where the owner's did (1.04 against 1.24,
half let in) and draws a gathered body with dark around it, fog 0.03, where the owner's frame is
an even haze. The softness of the owner's frames there is the flock's spread more than the
camera's place. The one moment the change moved, the second galaxy, backed the eye out from
1.25 to 1.51 and the frame got softer and more lit (sharp 0.171 to 0.144, lit 0.38 to 0.45),
not a body with dark round it. Under ADR 0408's pinned pose the camera is the owner's, so those
renders can't show a change to where the camera goes. The stills are not better, so by the
quality round's rule the change is not kept or tuned in place.

## What would be needed

- A render that reproduces the owner's spread flock at these moments (the owner's frames came
  on a first play with the map arriving late, and a history the render doesn't replay), so that
  a change to the camera's distance can be judged where the haze is.
- The count's fog in the render's table beside the frame's: at the galaxy the count must have
  read over its bound in the seconds before a still whose fog figure is 0.00.

Stills, before and after: `snapshots-round-1/as-seen/free-before/` and `free-after/` in the
round's scratch folder.
