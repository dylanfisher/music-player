# 0517. The breath from close in

- **Date:** 2026-12-22
- **Status:** accepted

## Context

Plan entry 17: the breath doesn't read where the camera is inside a lit body (Incandescent,
Breathe). The pulse's breath swells each particle out from the flock's center by up to 5% of its
distance (ADR 0357). From outside that moves the outline; from inside the outline is out of the
frame, and near the center a particle hardly moves. It also needs a locked beat clock, which a
track like Breathe rarely gives. Only forces move particles (rule 17), the flock may not move as
one sheet, and the shaders weren't to change.

## Decision

**As far as the camera is close, calm music's particles ease apart and together again**
(`NearBreath`, Near Breath, default 1). The swell scales values the renderer already reads:

- apart, the density the flock settles at falls to 0.55 of itself, its separation and flow's
  strength rise, the banks' pull lets go and a field form's stream loosens;
- together, the reverse, the settling density by less, and the haze's banks draw the particles in
  three times faster, so the dark opens between them.

Each particle answers the crowd beside it, so there is no one center and no one way.

How close is the director's own reading, `CameraFraming.distance`, in the flock's radii or in a
field form's where the camera follows one: whole at 0.9, none at 1.4. A breath takes whole bars
of a locked clock, 8 s at least, and 10 s without one; its phase comes to the
clock's in about 6 s, longer on a clock not yet sure. It eases in over 4 s and gives way to a
heard kick, to what holds the flock, to music that isn't calm and, on the grid, to no music (ADR
0412). A wobble keeps the flow's strength (ADR 0465). The light and the camera are untouched, and
the outline's breath stays as it was. At 0 the director is as before, bit for bit.

## Alternatives considered

- **Pulse Answer's or Pulse Breath's lever** — rejected: the first answers the map's pulse
  stretches, the second is the breath at the outline, and either at 0 must be its old picture.
- **A deeper radial breath** — rejected: from inside it is a scale of the whole view.
- **The banks or the flow alone** — rejected on stills: over 5 s neither moved enough to see.
- **A breath a beat** — rejected: the crowd takes seconds to part, and faster is a flicker.
- **The focal shell's band sliding with it** — rejected: light only, near 0 on calm music.

## Consequences

- On stills at 400,000 particles, two seeds: from inside the vortex's haze and the cells, apart is
  small clumps with dark between and together is one smooth body. On the torus it is slight: a
  field form holds most of its particles to its guide.
- Together, a haze is a little smoother than at 0, toward fog, as apart it is crisper.
- `AmbienceGPUTests.theLitShareHoldsOnACalmSignal` holds the lever at 0 with the other new ones.
  Its two contrasts there are 0.9064 held and 0.8750 even; at 1 they are 0.9070 and 0.8743, so
  the gap it bounds at 0.03 widens from 0.0314 to 0.0327. With the far end at 1.55 it was 0.0298.
- Guessed, unjudged live: every factor, the distances and the periods. Unseen on a real track.
