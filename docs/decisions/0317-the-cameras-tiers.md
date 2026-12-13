# 0317. The camera's tiers

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 15, 99v2d. ADR 0316 landed the hard music's jumps on a shape's views,
but the camera knew only "hard" and "not hard", checked on every frame (`CameraCuts.cuts`). Music
that isn't hard got one eased view change at a section's start, 0.35 to 0.75 s long, stretched up
to ten times on calm music: 3.5 to 7.5 s, where the owner asked for moves of 5, 10 and 30 s
(2026-12-09). A track that sat at the hard threshold could start and end sequences as its eased
hardness crossed it.

## Decision

**Three tiers, decided per section.** `CameraTier` is the one definition: calm when the music's
calm is at or above `LookDirector.calmLooks`, hard where `CameraCuts.cuts` says it cuts, medium
otherwise. For a track's first 8 s the tier follows the music as shown (it eases from the last
track's over 2 s); after that it changes only at a section's start of the map, or, on a track
with no map, at a phrase's downbeat until a section has started. To leave its tier the music must
go 0.05 past the threshold it crossed (`CameraTier.band`), so a brief dip across it changes
nothing.

**Medium music** jumps only at a section's start, to a view of the shape showing (rule 16), with
the section's chance (`Tune.cameraCuts`). On another phrase's downbeat it starts a rotation
(`ShotMove`'s row, 8 beats) to a view, eased on the minimum-jerk curve with the speed carried; it
arrives on the beat the clock expects 8 beats on and stays under the turn ceiling (ADR 0316).
Formations with no views keep the eased view change at a section's start and get a rotation of
that size on the downbeats, without a jump: their framing is unchanged.

**Calm music** never jumps. Its camera is one path (`CalmPath`) through waypoints of the move's
angle, elevation, distance and roll. A leg lasts about 8 s at the calm tier's edge and 24 s at
full calm, drawn ±30% and kept within 5 to 30 s; its angle's mean speed falls from 0.08 to 0.03
rad/s as calm rises. The angle turns one way for the whole track, the way drawn from its seed.
The legs join on a monotone cubic Hermite with the Fritsch–Butland tangents, so the speed carries
through each waypoint: the angle's speed there is at least the slower of the two legs' mean
speeds, and no value overshoots its waypoints. A leg with those tangents goes at most three times
its mean speed, so each leg's mean turn is held to a third of the turn ceiling and its roll to a
third of the roll ceiling. Each waypoint is drawn from a stream of its own by its index, so the
same seed gives the same path. The path starts from the frame shown at the speed the camera moves
at; when the tier leaves calm, an eased move starting at the path's speed brings it to rest over
2 s, and the roll eases back to level. The path replaces the slow 90 s swing in and out, eased
over 10 s as the tier changes. A figure read whole (the torus knot, the Möbius strip, ADR 0302)
keeps its one distance; the path still turns about it. The path doesn't wait out a burst: a
waypoint is not an event, and the path never stops.

**The roll's ceiling** is a directed value, `Tune.cameraRollCeiling`, 0.06 rad/s by default (0 to
0.5, 0 keeps the picture level), the orchestrator taking it to 0.6 to 1 of the panel's on the
calmest music (ADR 0267's row). The waypoints roll up to 0.15 rad either way. The move's roll
reaches the rig as `CameraCuts.Frame.roll`, added to its own.

## Not done

- The dip to dark at a calm section's boundary (a change of view in the dark): it waits on the
  owner, who keeps it or drops it.
- A look-at point that drifts so the shape crosses the frame: the rig's target is ready (ADR
  0315); the calm path doesn't set it.
- The leg's length is set from the calm alone, not from a directed value of its own.
- On a tier change into calm, the path starts at the speed the camera had, which can turn the
  first leg's angle back once before it goes the track's way.
