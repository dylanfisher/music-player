# 0316. The cuts land on shots

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 15, 99v2b.4. ADR 0315 made one rig for the pose and added shots
(`CameraShot`) and moves (`ShotMove`), but nothing drew them: `CameraCuts`' jumps added a random
turn and elevation to the orbit, so a jump could land anywhere about a shape, including on the
views that don't read it (rule 16); its tweens ran a smoothstep from rest, so a tween cut in on
another jolted; its jumps fired on the beat heard, up to a frame late; and nothing held a turn
under a comfort ceiling.

## Decision

**While a shape shows, a jump lands on one of its views.** The director passes the shown
formation (`looks.look.formation`) and its axis into `CameraCuts.Moment`. A sequence's jump draws
`CameraShot.next` after the shot the camera shows (the frame's angles turned back into a shot
about the axis), and the shot's way back, `CameraShot.back(axis:)`, becomes the move frame's angle
and elevation; its size and the view's distance become the distance. The patterns keep their
beats: on a nudge-and-flip the bar's first beat lands on a view, the two nudges after it are
jump cuts from there (the pattern asks for them, so they turn under 30°), and the fourth beat
draws a shot that turns at least 1 rad where a view allows it, the flip to the other side;
every-four-beats lands each jump on a view. The 30-degree rule holds otherwise. The shot is
relative to the orbit, as a view's `side` is relative to where the camera is: the orbit's slow
turn and the framing's bias (ADR 0256) still act on it, and the framing pulls toward the views
it already stands near.

**Which formations.** The shape's own views (`Formation.shotViews`), except the jet and the
terrains: their field form's camera stands where the shape reads (ADR 0287) and its shots stay
as on the tip, so their cuts turn as before; the formations with no views (the flock's own
looks, the lattice, the columns, the takeover) keep the old turns, which the existing tests pin.
A figure read whole, the torus knot and the Möbius strip (ADR 0302), keeps one size and its one
distance, so the camera stays outside at 1.9 of its radii; no cut picks the inside size, which
`CameraShot.cutSizes` leaves out for every shape.

**A sequence's jump fires on the beat the clock expects.** While the clock is locked, the
director gives the seconds to its next beat; a jump fires in the frame that contains it
(`ShotMove.fires`), up to a frame early and never late, and the beat heard a frame later doesn't
fire it again. A beat that comes before the clock expected it still fires, heard. A sequence that
waits for a bar line starts on the one expected; one drawn on a heard downbeat that is also a bar
line starts on it, a frame late at worst, since a phrase from the map is known only when heard.

**Tweens run a minimum-jerk curve with the speed carried.** A view change cut in on another
starts at the speed the other had (rule 4), and arrives on a beat when the clock expects one
(`ShotMove.arriving`). A minimum-jerk curve peaks at 15/8 of its mean speed against smoothstep's
3/2, so a tween is lengthened as far as needed to keep its fastest point under 0.9 of the rig's
12 rad/s (ADR 0315), which then never holds a move back. The fastest tween today, 0.85π and
0.9 rad of elevation over 0.35 s, is lengthened to about 0.49 s.

**A comfort ceiling on the turn over a bar.** `Tune.cameraTurnCeiling`, 2.5 rad/s by default
(0.2 to 6), the mean turn over the bar a move turns most in: an eased move that would turn
faster is lengthened. Cuts are not turns and don't count. It is directed (ADR 0267's row): the
orchestrator takes it down to 0.5 to 0.8 of the panel's value on calm music and up to 1 to 1.2
on hard music, with 0.1 more at a drop. At the default it seldom binds on a move the cuts make
today (the fastest turns 2.8 rad, in under a bar of 1.3 s or more); the owner lowers it if a
turn sickens. The roll's ceiling comes with the first move that rolls (99v2d).

## Not done

- Moves other than the jump and the eased tween (whip, stutter, push as a move, pass through,
  roll) are rows only; the patterns that use them are 99v2c's.
- A sequence's first jump on a heard downbeat can be a frame late (above).
- The return to the front view after a sequence stays; it goes with 99v2c's patterns.
- The look's `inside`, `push` and `above` weights stay as they are: 99v2d.
