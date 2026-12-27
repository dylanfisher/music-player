# 0633. Small cuts on a run of hits, and chained arcs

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

The owner: "we can also play more with multiple quick, and super quick, cuts that jump only slightly.
and we can play with more relatively quick smooth/eased panning style motions in a spherical shape
around a subject, and chaining these together in unique ways" (plan entry 26, C and D).

## Decision

**Laid over the way.** Both turn the view after the rig has made it (`CameraLaid`), as the rare moves do
(ADR 0583). In the move layer the rig's glide would smear a small jump, and the formation's framing would
pull an arc back to the shape's views. The turn is about the camera's own right and up, so it crosses no
pole and never rolls the picture, and about the point looked at (`CameraSubject`), which holds still for an
arc and lets go of empty space. It stays where it was left; a cut takes it away, any other move takes it home.

**Micro-cuts** (`MicroCuts`, Micro-cuts, default 1). Each hit heats a run, more the closer it follows the
last, and the run cools in a beat. How far it stands over the part's usual raises each hit's chance to shift
the view. Shifts made lately lower it. There is no reading of a fill: a roll that goes on becomes the usual.
A shift turns 3 to 13 degrees and sets no cut, so the trails go on. At half that a strip read as drift.

**Arcs** (`CameraArcs`, Camera Arcs, default 1). A curve that may leave at a speed as well as start at one, so
the joins keep it. The part's energy and the track's lean feed the wish for another arc, and the turning
of the last half minute drains it. The ceiling is their own, 1.5 radians a second. In a loop a bar takes the
chain of the bar it repeats (`LoopDraw`).

**The grounds for both** are the drums' hits a beat, or the usual heat where the tracker misses them, times
the part's energy. The camera's tier was not enough: a calm piano piece reads as medium for 89% of its length.

| Track, at 1 | Micro-cuts a minute | In arcs | Arcs in a chain, most |
|---|---|---|---|
| Josh Wink, "Higher State", three seeds | 2.4, 2.2, 2.4 | 13, 7, 10% | 9, 3, 4 |
| Ed Rush, "Mystery Machine", two seeds | 4.6, 3.0 | 6, 7% | 3, 4 |
| Michael Jackson, "Billie Jean", two seeds | 6.9, 4.9 | 10, 13% | 7, 6 |
| Harry Hunt, "C U Soon", two seeds | 0, 0 | 0, 0% | none |

The fastest arc was 1.44 radians a second. At 0 there are none of either, and the camera's frames are the
old ones to the bit.

**One owner.** While a chain runs only a cut may take the camera, which ends it. A micro-cut comes only where
no arc, eased move, sequence, rare move or stay has the camera.

**Amended the same day: saved for the wild parts.** The owner, on a breakdown at energy 0.55: "probably don't
want a camera that jerky, unless maybe we can refine it and save it for a really crazy section". Micro-cuts, a
break's jumps (ADR 0489) and the top speed of a sequence's eased turn, 0.7 to 2.2 rad/s, now scale by
`CameraCourse.wild`: the part's energy over 0.5 to 0.85, or drums that play alone. In six songs dense breaks
in loud parts stood at 0.7 to 0.94. Arcs and the look's changes are as they were.

## Alternatives considered

- **The whip as a chain's first move** — rejected: it is at full speed in its first frame, which breaks both
  the ceiling and the join.
- **Arcs that each come to rest** — rejected: a chain of them stops and starts.
- **Going home as soon as a chain ends** — rejected: it reads as the move played back.

## Consequences

- A chain may leave the camera off the shape's own views until the next move or cut.
- The song gets more micro-cuts than the drum and bass track, whose drums the tracker mostly misses.
