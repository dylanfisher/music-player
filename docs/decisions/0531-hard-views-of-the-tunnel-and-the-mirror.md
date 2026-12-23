# 0531. Hard views of the tunnel and the mirror, and the floor back where they fog

- **Date:** 2026-12-23
- **Status:** accepted

## Context

Plan entries 15 and 16. On hard music the tunnel drew a few pieces of its walls: the flock lay over
half its length, a third to a half of it on one eighth of the way round, and the camera stood
across the tube, so it read as scraps. The mirror is larger than the frame at every view. And the
camera floor, which keeps the camera out of a frame that counts as fog, gave way whole to field
forms' views and to takeovers, which is where the foggy stills were.

## Decision

**On music that isn't calm, seven in ten of the tunnel's showings are seen from its mouth**
(`HardFormView`, Hard Views, default 1): 1.25 to 1.5 of its radii from its center, 0.22 to 0.42 rad
off its axis, from either end, all drawn per showing. The framing holds there over the top of the
body too, the cuts' change of distance is 0.3 of itself, and the tube's middle is on the flock's
center. The walls take more of the flock, evenly, and its stream along them is 0.3 of itself. The
rest stay outside. A new showing's end waits until the camera has left the last mouth. ADR 0352
kept the camera off the axis because calm music's sparse walls drew rings round a hole; held and
torn as these are, they read as a tube.

**The mirror is seen whole for about half of every 42 to 60 s**, on a clock of the showing's own
that no hit moves. The visit is the rest ADR 0513 gives a hard track's quiet intro
(`CameraCuts.still`): 8 s each way, and the lens and the push in ease out with it. Its stream
narrows 0.7 as far as the torus knot's on calm music.

**A view that fogs gets the floor back** (`CameraFloor.regained`, inside Needs Form): over a count
of 0.25 on hard music and 0.55 on calm for a field form, and over 0.45 for a takeover, the floor
returns over seconds and goes again as the frame clears. The tunnel's mouth is left out.

**On a flat formation a hit's shock runs at 0.45 of its speed and 0.6 of its width**, a kick's wave
at that width, under Form Clarity. Its light fades over 0.35 s, so behind a front at the whole
speed most of a galaxy was lit at once.

At Hard Views, Form Clarity and Needs Form 0 the picture is the old one.

## Alternatives considered

- **The camera inside the tunnel, at 0.6 to 1 radii** rejected: most of the walls were behind it,
  and the frame was black or held one strand.
- **The camera down the axis with the walls as they were** rejected: the ring stood open on one
  side.
- **One bound for takeovers and forms (0.25)** rejected: the field became a bright slab on black.
  At 0.6 the haze stayed.
- **Calm music's bound lowered** rejected: the owner likes its share of light. Calm ribbons still
  count 0.5.
- **Dimmer shocks on the galaxy** rejected: the narrower, slower front was enough, and keeps the
  hit.
- **The views under Form Clarity** rejected: the drum entrance's hash holds with it on, so a lever of
  their own lets that test leave them out.

## Consequences

- No pass, buffer or shader changes, so no GPU cost of its own.
- Judged on stills over generated music, two seeds, not on the owner's tracks and not in motion.
- The mirror's visits and the tunnel's constants are guesses from those stills.
- The galaxy's change is slight where the disc is seen whole.
