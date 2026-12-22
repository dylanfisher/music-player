# 0285. Dense light: a dense core keeps its streaks and hue under the cap

- **Date:** 2026-12-12
- **Status:** accepted

## Context

The owner's seventeenth note, on an XDR screen: dense areas of the flock turn into flat, hard-edged
white splotches. The diagnosis (`note17-white-splotches.md`) and the stills after it showed it is not
the HDR accents: the jet's cores are the same flat white at headroom 1, where the accents are compiled
out, and at headroom 3.2 and 8 under 0.04% of the frame passes the flock's cap. It is additive
density. A pixel's light grows with the particles that overlap it, and the flock's roll-off
(`rolledOff`) reaches 95% of its cap three rooms over the knee: at headroom 1 a brightest channel of
about 1.5, at 3 or more about 6. A dense core of 10 to 50 maps to one value, a plateau whose edge is
as hard as the density's. The hard look's wash makes it white too. The light ceiling doesn't see it,
since it acts only past 10% of the frame near white.

A softer curve alone can't fix it. Any curve that stays under a fixed cap has a few rooms of usable
range, and a core spans tens of them. At headroom 1 the room is 0.31. Bringing the whole picture
down (the note's bright-area ceiling) dims everything to save a blob of 3%.

## Decision

A Dense Light tune, 0 to 1, default 1, in the panel's scene section, read through the director's
values into the `dense` uniform. In both tone passes, for a pixel whose light is over the knee:

- `denseAround` measures the light around it, the mean brightest channel of the dimmer half of the
  eight points of the accents' ring, `denseReach` (1.5% of the frame's height) away: one pixel each
  in the lines' tiles, the mean of four in the scene. The mean of all eight cut a dark halo,
  scalloped by the points, into a sparse body round a dense knot; a convex knot holds at most four
  of the eight from a pixel outside it. Each pixel turns the ring and sets its radius (0.75 to 1.25
  of the reach) by a hash of its place, the same every frame: one ring for all drew an eight-pointed
  star inside a knot. It is a measure that sets a gain, not a blur: the pixel's own light
  is scaled, never mixed with its neighbors'.
- `denser`: where that light passes the knee by more than the flock's room, `x` rooms, the pixel's
  light over the knee is brought to its share of that excess times `1 + denseRise·ln x` rooms
  (`denseRise` 0.2), to the power of the strength; a streak over its area's level rises by the
  same `denseRise·ln x` rooms instead, so streaks keep their spacing. A core's pixels then lie a
  little over the knee plus one room, each by its own share of the light around it, where the
  roll-off still has slope, so its streaks and gradients show, and an area ten times denser lands
  about half a room higher, so a gradient wider than the reach isn't flattened. Even thousands of
  rooms over, the level stays under the cap. Over about 0.23 a streak twice its core's light at
  headroom 1 comes back within 5% of the room under the cap, the plateau again. At headroom 3 or
  more a core is about 2.3 to 3, above SDR white; the brightest streaks still reach near the cap.
- Its least channel, the white in it, is scaled by the gain to the power `denseWhite` (0.25), its
  color by the gain itself, so the core keeps its hue: a blue core goes to blue-white, not white.
- Light under the knee is unchanged, and so is a pixel whose surroundings are darker than the knee
  plus a room: a spark, a line or a small hit keeps its peak. With the accents on, the hit's light
  is scaled with the flock's, each keeping its share, before each goes on its own curve.

- The ceiling's near-white count and the focus figure's cells read each counted pixel's light as
  Dense Light at 0 draws it: where Dense Light changed a counted pixel, the tone pass runs it
  again without it, one pixel in sixteen at most. So Dense Light never moves the ceiling's
  exposure or what the director reads, and everything under the knee is what it is at 0, to the
  bit; only light over the knee is reshaped.

At 0 the fragment takes no taps and the tone is the old one to the bit.

The wash and a hit's ×4 are left alone: the gain keeps whatever hue the particles bring, and a
change there would move every formation's light, not only the dense ones.

## Consequences

- The tone pass reads eight more texels for each pixel over the knee. On the lane's matrix, 2M
  particles at 3456×2234, this Mac at load 4: the tone pass's mean, p95 and worst go from 0.91,
  1.08 and 1.74 ms to 1.03, 1.30 and 1.92 on hard music, and from 0.39, 0.49 and 1.11 to 0.48, 0.70
  and 1.64 on calm; the frame's mean 2.61 to 2.59 and 2.57 to 2.64, none over 8.33 ms.
- At first the counts read the light Dense Light drew. A dense body at 0.88 to 0.95 instead of 1
  passed the ceiling's 0.9 near white less often, so the ceiling brought the picture down less:
  on hard music at 12 s the ribbons' exposure was 0.98 against 0.56 at Dense Light 0, the
  helix's 1.0 against 0.66, the sphere's 0.96 against 0.46. The whole picture came up, the two
  dark vortices in the ribbons' dense fog at headroom 1 rose over the knee, and Dense Light
  flattened them with the rest, and the sphere's and the helix's share within 5% of the cap
  rose instead of falling. Counting the light without Dense Light holds the exposure equal,
  and the vortices and the fog's gradient are back.
- At first, too, the gain set every dense area to the same level, one room over the knee, so a
  gradient wider than about twice `denseReach` flattened. `denseRise` keeps a denser area
  above a thinner one.
- Stills: `DenseLightStills`, opt-in with `VISUALIZER_DENSE_STILLS=<folder>`; its `stats.tsv`
  gives the ceiling's exposure at each frame, and `VISUALIZER_DENSE_CEILING` sets White
  Ceiling.
- **2026-12-22 (ADR 0510):** in the lines' tiles the light around is measured once a block of 4 by
  4 pixels, over four rings, and the ceiling's count is a pass of its own.
