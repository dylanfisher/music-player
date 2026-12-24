# 0543. A drop acts on the look that is there

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

Every drop started a new look on its frame, and one with no build or no sure bar did only that:
Hardcore Raver's largest, at 3:12, was a burst and a cut. The owner wants most drops to "be
applied to the current scene", with the camera in it, and a journey that is "an emergent
property", not one pattern for every song.

## Decision

At Drops Act on Look 1, a drop keeps the look half the time or more: 0.5 of those with a
move of their own (ADR 0249), 0.8 of the rest and 0.9 of a track's swells (ADR 0541). The
flock and the camera answer instead (`DropActs`). A drop with no move of its own gets an act
even when it changes the look.

**The flock** is pulled to a place off its middle, drawn out along a line, pushed from one side or
turned, for one to three beats and two more to let go. `DropActShaders` is a pass after the steer:
each eases a particle's speed toward a flow, by its own share and a noise of its place, so no
part moves as a sheet. A pull starts no burst shock, which would throw apart what it draws
together.

**The camera** plunges, backs off, swings to the far side, rises or stands. These lie over the
director's own camera (`CameraCuts`), after the floor, and go back over four bars; a swing stays
round, and a cut drops them all. The swing keeps to the turn's ceiling, so it takes three seconds
or more.

**Which** is drawn from the drop's own stream, weighed by the look's spread, the drop's size, what
the flock does and leanings each track draws for itself. No act and no view comes twice running.

**The look** changes 4, 6 or 8 bars later on a bar's first beat. A swell only holds it, for two bars.

Nothing acts while a macro-event or a field takeover holds the flock. At 0 no draw is made and
each drop is as before.

## Alternatives considered

- **More `DropMove`s** — rejected: each is a macro-event that gathers the flock in a shape, and
  comes with a new look.
- **`CameraCuts`' tweens** — rejected: their end becomes the view, and every later move would
  start from inside the plunge.
- **Moving the flock as a whole** — rejected by the owner: it reads as a lens (rule 17).
- **A table from the kind of song to a journey** — rejected by the owner.

## Consequences

- Across two displays the view turns slowly under a ceiling of its own, so a swing there takes
  far longer than the act.
- A track with one drop may still get a drop's own move and a new look.
