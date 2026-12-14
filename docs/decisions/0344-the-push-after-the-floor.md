# 0344. The build's push after the floor

- **Date:** 2026-12-13
- **Status:** accepted

## Context

ADR 0318 closed the camera in by up to a fifth across a build by scaling the move's distance
(`CameraCuts.Frame.distance`). The owner's read of its stills: the push does not read. The rig
scales the move's distance first and floors it after (`CameraFloor.framed`): on music that isn't
calm the floor is all in and holds the eye far enough out that the flock's reach fits the frame.
Where the floor binds, the push's nearer distance was raised back to the floor, so the eye stayed
where it was; the wiring test (`CameraRigTests.aBuildPushesTheCameraIn`) ran with no reach
measured, where nothing floors.

## Decision

**The push scales the floored distance.** `CameraCuts.Frame.push` carries the build's factor
(`1 - 0.2 × preparation`, `CameraCuts.built`), and the rig multiplies the eye's floored distance by
it, after the floor and a drop's compression. At the build's top the flock's reach fills a
quarter more of the frame than the floor allows, cut by the frame's edges, which ADR 0276's
fourth body round allows hard music (`CameraFloor.notCalmFill`, 1.3). It lets go with the build,
over a beat after the drop. A figure read whole still keeps its distance. The wiring test now
runs with a reach the floor holds the eye out for.

## Not done

- The push's own panel value: 0.2 is ADR 0318's constant.
