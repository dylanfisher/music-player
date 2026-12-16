# 0408. A snapshot's pose pinned in its render

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 1. ADR 0406's render of a snapshot draws the owner's look, seed and
count, but leaves the camera to the render's own director, whose path before the moment is not
the owner's. The owner's soft frames are mostly a camera inside or close to a body that fills
the frame: the cells frame on "Love Hurts" at 38.7 s is 99% lit with a fog of 0.84, the cast's
camera `inside`, where the render drew the same look from outside, 53% lit with a fog of 0.02.
A fix for frames seen that close can't be judged on renders that never stand there.

## Decision

**`./scripts/visualizer-corpus snapshot` holds the camera at the snapshot's pose**
(`SnapshotMoment.Pose`, `SnapshotRender.pinned`, `FlockRenderer.pinnedPose`). The pose is read
from the snapshot's `frame.camera`, as `CameraRig.Pose` recorded it: the orientation, the eye's
distance, the target and roll, the field of view, the aim, how far outside the flock the look
kept the camera, and the framed, floored and depth distances, which the light and the depth cue
read. A snapshot without them fails. The render holds the camera there from the frames drawn
before the still (2 s), so the trails and the scene's average are built from the owner's
framing; before them the render's own director places the camera and hears its counts.

`FlockRenderer.pinnedPose` replaces the rig's pose after the rig steps, the matrix made again
at the frame's aspect; a frame whose held camera differs from the last frame's cuts, so trails
start over. Nil, as in the app, it changes nothing. It is a hook for the corpus render, as
`eyeDistance` is for tests, not a change to the app's camera.

`VISUALIZER_CORPUS_POSE=free` leaves the camera to the director, as ADR 0406's render did, for
judging a change to where the director puts the camera. The table gains each picture's eye
distance and `outside`.

## Consequences

The twelve snapshots of item 23's brief, at 4,000,000 particles, against the owner's frame and
ADR 0406's render with the camera free (stills in the round's scratch folder, not checked in,
`snapshots-round-1/as-seen/before/` and `posed/`):

| snapshot | look | lit: owner, free, posed | fog: owner, free, posed | sharp: owner, posed |
|---|---|---|---|---|
| 19-39-05 | cells/triad | 0.992, 0.533, 0.708 | 0.840, 0.015, 0.238 | 0.072, 0.115 |
| 19-41-49 | galaxy/shadows | 0.754, 0.160, 0.343 | 0.477, 0.000, 0.000 | 0.075, 0.130 |
| 19-46-08 | sheets/triad | 0.659, 0.552, 0.683 | 0.243, 0.025, 0.200 | 0.041, 0.069 |
| 19-35-16 | sheets/ember | 0.458, 0.427, 0.543 | 0.004, 0.000, 0.045 | 0.082, 0.142 |
| 19-35-55 | vortex/duotone | 0.386, 0.402, 0.502 | 0.000, 0.000, 0.000 | 0.036, 0.052 |
| 19-28-36 | vortex/complement | 0.246, 0.336, 0.312 | 0.000, 0.000, 0.000 | 0.070, 0.126 |
| 19-39-55 | galaxy/triad | 0.738, 0.388, 0.435 | 0.445, 0.029, 0.088 | 0.148, 0.192 |
| 20-14-41 | field/ember | 0.723, 0.797, 0.806 | 0.393, 0.435, 0.470 | 0.106, 0.123 |
| 20-12-28 | torusKnot/triad | 0.123, 0.210, 0.204 | 0.000, 0.000, 0.000 | 0.283, 0.244 |
| 20-04-22 | cymatics/hues | 0.164, 0.357, 0.181 | 0.000, 0.000, 0.000 | 0.213, 0.243 |
| 19-45-33 | torus/triad | 0.450, 0.255, 0.404 | 0.046, 0.000, 0.105 | 0.166, 0.059 |
| 19-37-17 | sphere/duotone | 0.405, 0.295, 0.810 | 0.062, 0.000, 0.469 | 0.120, 0.166 |

The posed lit share comes nearer the owner's on eight of twelve, the cymatics' from twice the
owner's to within 0.02 and the torus's from 0.26 to 0.40 of 0.45. The fog comes nearer on the
cells (0.02 to 0.24 of 0.84) and the sheets (0.03 to 0.20 of 0.24), and stays far short on the
galaxies.

The pose is the owner's, the flock is not: the render's flock comes from its own history, so
where the owner's camera stood inside a spread flock the render's may stand in a gathered one,
or beside it. The cells frame shows a gathered body half across the frame where the owner's is
an even haze to the edges; the galaxies' arms and the sphere's and the torus's place in the
frame differ, since a form's axis, its body's drift and its radius come from the run; the
sphere's frame stands inside the render's form (lit 0.81) where the owner's was framed on it.
Palettes easing through hues differ too (19-35-16, 19-37-17). So a posed render shows how near
the owner's camera stood; it does not show the owner's flock.
