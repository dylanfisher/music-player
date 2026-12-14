# 0359. A hard track's quiet stretch holds a field form present

- **Date:** 2026-12-14
- **Status:** accepted

## Context

On the hard corpus track (06) every rebuilt field form was a dim haze in its 30 s stills: the
mirror's planes, the tunnel's walls, the rings' hoops and the columns' pillars, and the tunnel
at 12 s too. The same forms passed on the calm track (02).

Measured on 06 over its first 30 s (`VISUALIZER_NOTE17_TRACE`, `.build/item11-12/hard-dim/`):

- No drop's move is involved. The track's drop is at 55 s; up to 30 s the director hears its
  intro as quiet, an intensity of 0.00 to 0.04, with no build, scatter, takeover, field takeover
  or macro-event. It does hear the track as hard: a hardness of 0.45 to 0.50 against 02's 0.23
  to 0.26, a calm of 0.02 against 02's 0.17.
- The prominence, `base × (0.55 + 0.7 × intensity)` plus its wander, sat at little over half its
  draw: 0.47 for the mirror, the tunnel and the nova at 30 s, 0.39 for the hoops, after 0.8 to
  0.97 at 16 to 22 s. At that prominence the field gives the flock back half its own steering
  (`hold.give`), and the share of the flock within a quarter radius of the guide was 0.44 for
  the tunnel (0.87 on 02 at 30 s) and 0.61 for the hoops (0.75 at 12 s).
- The light was a lesser part. The particles' light fell from 0.53 at 12 s to 0.11 to 0.21 at
  20 to 30 s for the hoops, since the occupancy light followed the gathered flock's occupancy
  from 0.48 to 0.15 down to 1; the directed light stayed at 0.72 to 0.75, the exposure at 1.
  Holding the occupancy light at 4 brightened the 30 s stills, still a haze. Pinning the depth
  dimming and the focus at 0 changed nothing to see; pinning the tendrils, looseness and
  thickness at 0 neither.
- Pinning the prominence at 0.9 alone turned all three into gathered forms: the tunnel a lit
  tube, the hoops crossing, the planes seen.

On 02 the forms read at the same prominence, about 0.5 at 30 s, since a calm track's own
steering is gentle; on a hard track it is fast and turbulent and the form under it dissolves.

## Decision

**A hard track's quiet stretch holds a field form present** (`ShapeOrganic.hardHold`): how
far, 0 to 1, is the track's hardness carried smoothly from 0 at 0.3 to 1 at 0.45, times one less
the intensity carried smoothly from 0 at 0.2 to 1 at 0.6, times the field forms' weight in the
mix shown. Intense hard music lifts the prominence itself: held there too, the hard-techno
check (`FlockRendererTests.hardTechnoStaysTightWithoutCollapsing`) packed the tunnel to an
occupancy of 0.112 and the sphere to 0.107, under their 0.12 floor; gated by the intensity they
measure 0.121 and 0.124, as before. Only the forms the treatment draws as fields (`organicField`) take it, all at
once; the older formations, the jet and the terrains keep theirs. Below a hardness of 0.3, calm
and soft tracks, nothing changes, to the bit.

- **Its prominence stays at 0.8 or over** (`hardProminence`) as far as the hold is in, the
  value shown held there, not eased to. The draw, the intensity and the wander still move it
  above that.
- **And its light is a spread flock's.** Gathered, the flock fills few cells and its free flock
  is dark, so the occupancy light fell to 1, a fifth of a calm track's. As far as the hold is
  in, the occupancy counts as at least 0.5 (`FlockRenderer.heldOccupancy`), whose light is
  about four times the ribbons', as a burst's scatter counts as filling the sphere. Held present
  without it, the 12 s stills of the mirror and the tunnel went nearly black (a lit share of
  0.09 and 0.05).

It rides in the treatment's frame as `Frame.hardHold`, which the renderer reads.

## Alternatives considered

- **Light alone** (the occupancy light held up under a field form): brighter, still a haze.
- **Keyed on the calm** (`1 − calm`): 02, the calm track whose forms pass, reads a calm of only
  0.17, so it would have moved too.
- **A higher floor for every music**: changes the calm stills the owner passed.

## Consequences

- `ShapeOrganicTests.hardMusicHoldsAFieldFormPresent` checks the hold on the rebuilt forms and
  that a calm track's hardness, intense hard music and an older formation are left as they
  were.
- `OrganicShapeTests.hardMusicHoldsAFieldFormPresentAndLit` (wiring) checks, on hard techno
  whose level and kick drop after 8 s, that the hold reaches the kernel's prominence and the
  particles' light through the director, and that the lattice gets none. No per-particle work
  is added: the hold is two uniforms' values.
- Stills in `.build/item11-12/hard-dim/`: `before/` and `after/`, each with `sheet.png`, a row a
  form (mirror, tunnel, hoops, nova) of calm at 12 s, hard at 12 s and hard at 30 s. The calm
  stills' figures are the same before and after. On hard at 30 s the share of the flock within
  a quarter radius of the guide rose from 0.63 to 0.75 for the mirror, 0.44 to 0.58 for the
  tunnel and 0.61 to 0.75 for the hoops, the particles' light from 0.21 to 0.43 for the hoops
  and 0.61 to 0.79 for the tunnel, the fog stays at 0.03 or under. On hard at 12 s the tunnel's
  walls gather, lit, but stand at the frame's edge in that view, the rest of the frame dark.
- `Note17Stills` gains `VISUALIZER_NOTE17_TRACE`, which prints the treatment's values, the light
  and the share of the flock near a rebuilt form's guide as a shot runs.
