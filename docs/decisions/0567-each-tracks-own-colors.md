# 0567. Each track's own colors

- **Date:** 2026-12-24
- **Status:** accepted, judged on stills and one strip, unseen live

## Context

The owner asked for gaps in the use of color, "so that we always see new and exciting things". On
184 of their snapshots rose through orange was 57% of the colored light and yellow through cyan 11%,
though the base hue was spread evenly. Six layers held one axis, from blue or violet to orange, each
with constants of its own, and the Formation Light laid it over whole bodies. Every palette turned one
hue at one saturation, and opposing hues side by side add up to gray where it is dense (ADR 0298).

## Decision

**A track has a scheme** (`ColorScheme`): a dominant, a support and a rare accent, with a deep tone, a
lit tone and the color halfway from the dominant to the support. It is drawn from the seed and kept in
the cast, in use whether or not the looks keep to the cast. Six kinds: one hue, neighbors, neighbors
with a spark of their opposite, two opposed, three spread, and pale. Hard music leans to one hue, calm
music to the pale. The home lies anywhere on the wheel.

- **The colors are OKLab's.** Steps of hue look alike there. What the eye asks for is in one place
  (`pigment`): neon green is passed by quickly, a dominant avoids the greenish yellow whose faint parts
  read as olive, and a yellow's deep tone is a red one.
- **A palette says how colors lie, the scheme which.** No palette was added: each reads the scheme
  by the crowding, speed, heading or number it always read. Those that go by number give the support
  to fewer where it is crowded, and a run between two far hues passes the color between them, not
  gray. Mono keeps its grays and takes the accent.
- **The layers with an axis take their ends from it**: Depth Hue Shift, the forms' and the Formation
  Light's tone, the density ramp, the trails' cooling, the timbre's warmth and the layers' accents. The
  shaded side of a body is darker too, since two of a scheme's tones may be close. The heat and loud
  parts wash to the lit tone's pale, and calm music's haze still to white.
- **The hue turns it as a whole** (rule 12). Left alone, the hue stays within 0.045 of the wheel of
  the home. A note keeps its hue (rule 14) but turns the scheme a third as far, so a tune doesn't take
  a track through every color.
- **It eases**: a new scheme comes in over 4 s, its place on the wheel over some 1.5. A turn of the
  hue moves the dominant at once and the other colors over some 0.8, since a drum's few degrees would
  swing a color near green a sixth of the wheel.
- **Two numbers hold a scheme**, Scheme Held and its hue, both genes: the audition's major roll draws
  them, a bred look takes its parents' and a kept look brings them back. The evolving style and the
  kept looks' lean leave them alone.

Lever Color Schemes, default 1; at 0 the old colors, but for the compiler's rounding: in 24 frames of
16k particles one channel of one light was a half-float step off.

## Alternatives considered

- **New palettes beside the old** — rejected: with one look in four in a new palette the axis would
  still be in most pictures, and the shading's would be in all.
- **Remapping each pixel's hue in the last pass** — rejected: the grays are mixed by then.
- **The home from the key, the mode and the tempo**, as `TrackCast.homeHue` has it — rejected for the
  scheme: it never gave a hue from yellow to cyan. The key still moves the home a little.
- **The full turn for a note** — rejected: a tune would take each track through the whole wheel.

## Consequences

- The particles' color is worked out in the steer pass, as before. `paletteColor` moved out of
  `FlockShaders` into `PaletteShaders` unchanged, to stay under the file's length.
- The flash takes its lead hue from the scheme and still keeps from green where it has a choice.
- The lightning, the piano's glints and the tracers' own hue don't read the scheme. With the
  director off there is none.
