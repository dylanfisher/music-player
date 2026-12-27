# 0643. The camera sees the flocks beside the body

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0561](0561-where-the-camera-goes.md) and
  [ADR 0629](0629-tempers-the-particles-hand-on.md)

## Context

Up to a third of the particles may be out in flocks of their own, but what the camera looks at and how it frames
were worked out from the body's counts alone. On two songs the flock that stood out most was off the frame for a
quarter to a third of the time (plan entry 28 D).

## Decision

**The GPU says where the flocks are.** With the occupancy's count, about twice a second, one small pass sums the
tempers' grid into 12 blocks a side: the tempers, the velocity, the number and the places (`FlockPlacesCount`).

**How far a place stands out is one product** (`FlockPlaces`): how much is there, how tight, how much of it is of one
temper, how clear of the body, how unlike the other flocks, and how much its way has changed lately against theirs.
Nothing names a flock or gives it a turn. The five places that stand out most go to the camera, carried on their way
until the next count.

- **The framing counts them** (`CameraFlocks`), whatever it looks at. By how much of each is off the frame, the
  view shifts its way, at most 0.4 of the body's reach, and stands back, at most a quarter. Two on opposite sides ask
  for distance alone. Those far off the frame are left there, as hints of more.
- **One near the eye** that takes over 0.6 of the frame's half height has the view stand back, and past that it is
  not brought in. So the view never goes to one that would fill the frame.
- **The subject may be a flock** (`CameraSubject.Kind.flock`), drawn with the rest by how much of the flock may be out.
  The point looked at goes 0.6 of the way to the place that stands out most, so the orbit goes round between the
  two and the body stays in the frame. The last place counts for up to four times as much, less over 14 s, so a look
  lasts one move. As the flock joins the body or thins out it stops standing out, and the look comes home.
- **Always slow.** Both follow on critically damped springs of 3.6 s. They move the point and the distance and never
  turn the view, and on the strips the point moved at most 0.10 rad/s as seen from the eye.
  A drop, its preparation and a wide canvas have none.

**What repeats.** The director's draws use only its own values. The places come from a late count, as the knot does,
and reach only the picture: what the director is told of the frame's distance leaves out the step back.

The lever is Camera Flocks, default 1. At 0 no pass runs, nothing is made and the frames are the old ones to the bit.

| Seed 3, 60 s, 1M | Turn, top and 95th, at 0 and 1 (rad/s) | Flock off the frame at 0, at 1 |
|---|---|---|
| Scarlatti, from 0:20 | 0.50, 0.32 and 0.50, 0.32 | 25%, 4% |
| Hardcore Raver, from 0:40 | 1.83, 0.70 and 1.83, 0.69 | 31%, 4% |

## Alternatives considered

- **Views chosen by where the flocks are** — rejected: the director's draws would depend on a late count.
- **The framing only where the floor keeps the eye outside** — tried: a field form's own views let the floor go, and a
  Scarlatti sonata, whose flocks are the clearest, got nothing.
- **In a far view, the eye at the distance the flocks live at** (entry 33 B) — tried and taken out: the views stood 1
  to 2 body radii off, where the flocks already are, and the few far ones had hardly a flock.

## Consequences

- More flocks come partly into the frame. On Scarlatti the share cut by its edge went from 23 to 38%.
- The view is 5 to 20% farther off where flocks are out, so the body is a little smaller.
- A look seen from inside its form gets none of it, as with the other subjects. Scarlatti played from its start with
  seed 3 stood inside for 80 s: a flock was drawn at 0:32 and the view didn't move.
- `OpenSpace.Visit` stays. Not timed on `mbp2021`: the pass reads 110,592 cells twice a second.
