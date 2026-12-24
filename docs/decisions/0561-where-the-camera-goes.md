# 0561. Where the camera looks, where it goes, and how close it stays

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

The camera looked at the flock's middle in all 182 of the owner's snapshots. Its views were drawn
evenly, with no thought for the last few, most runs of cuts eased back to one height and distance,
and where the floor held whole a close shot landed where a full one did. The owner wants a camera
that travels, "an emergent property", never one story for every song. Against it: a jerky camera in
a drop, one that swings round while the scene changes, one inside fog, one that answers single hits.

## Decision

**Nothing says what the journey is.** One choice is made at a time, by weight and chance, from what
is there, what the music does and what was shown lately. The beat patterns, phrases and sections
still say when; staying is one of the choices.

- **What it looks at** (`CameraSubject`): the body, a dense knot the late GPU count found
  (`CameraKnot`), the swimmers, a part, a second mass, a leading line's reach, a hard edge, or the
  space beside it. It moves the point the rig looks at, so the view has parallax, on a slow spring,
  and lets go as its subject fades. `FormBody.aim` gives way by as much, or the two add up.
- **Where it goes next** (`CameraCourse`): the shape's own views, or free places, less the last five.
  Each track draws how it leans: low or high, near or far, roaming or staying. A turn too wide for
  its seconds is unlikely, and a wide eased one takes longer.
- **How close it stays**: a close shot of a hard edge raises the floor's fill, and the counted fog
  takes that back.
- **The eye's distance follows on the view's own glide**, and a build's push comes back over a
  second when a drop trades the look. Both turned in one frame, which wider moves would show more.

One lever, Camera Explore, holds all of it: at 0 the camera is as it was, to the bit.

## Alternatives considered

- **Journeys to pick from, or an arc over the song** — rejected by the owner: every song would read
  as one of a few.
- **Moving the finished frame more (`FormBody.aim`)** — rejected: a shifted frame has no parallax.
- **A new GPU pass, or waiting on the count** — rejected: the count is there, and a slow aim can use
  one that is a few frames old.
- **Lowering the floor for every close shot** — rejected: it is what keeps the eye out of fog.
- **Keeping a list of what has been shown and going round it** — rejected: a counter reads as one.

## Consequences

- The old even draws are still consumed, so what else is drawn from those streams is unchanged.
- The same seed gives the same course, but for the knot, which depends on when the count arrives.
- A track may lean to staying, and show little of this.
- On five maps the body was still what was looked at for 47 to 94% of a track, and the eye and view
  turned more smoothly on average than before, over five seeds each of the two hardest.
- Later slices, the rare moves and memory, are further things to weigh, not a new layer.
