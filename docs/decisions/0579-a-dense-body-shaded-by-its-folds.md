# 0579. A dense body shaded by its folds

- **Date:** 2026-12-24
- **Status:** accepted; amends [0285](0285-dense-light.md)

## Context

The owner on "Glob" at 1:52: "it looks liek the light is painted on teh particles, and it looks a bit
flat ... i don't necessarily want to completely eliminate it". At 2M and headroom 1, 44 to 69% of the
pixels in the dense part of five looks lay within 5% of the top, half of them over 0.94.

Dense Light (ADR 0285) brought each pixel of a core to between the knee and the cap, about 0.85 to
0.97 at headroom 1, whatever its share of the light around it. The light in one dense body differs
some eight times from pixel to pixel and up to twenty times from its edge to its core. The folds were in the
scene and lost in the last pass.

The same day the hits had been found too soft and the picture 21 to 40% too dark (ADR 0567), so
neither could pay for this.

## Decision

Dense Light at 1 lights a pixel by how it stands against the light around it (`denser`):

- **Its contrast is kept, compressed**: the ratio to the power 0.6, about a level a little under the
  cap that rises with the density. It goes under the knee, so gaps and a fold's far side are dark. It
  never makes a pixel brighter than it was.
- **The shading is in the color too.** Light is scaled by the brightest channel, so hue stays. The dark
  side loses its white and is the richer; a crest keeps more and is the paler. Darkening alone
  looked muddy.
- **A hit takes two fifths of it off** (`denseHit`), by the low onset, or half that for a burst, which
  lasts longer. It comes back as the hit decays. A body at the top of the screen's range can't
  flare; one with shade to fill can.

It starts where the light around passes the knee, so a spark, a line and a sparse look are as they were.
At 0 the tone is the one with no Dense Light, to the bit. What White Ceiling and the director's focus
count is still read without it.

## Alternatives considered

- **A softer curve or less light for the whole picture**: dims everything for a part of it (ADR 0285).
- **Shading from the slope of the density**, as a lit surface: an effect laid on, where the folds'
  own light was there to show.
- **The density ramp's color by how dense it is**, not at its end over a whole body: 2 to 4% less light
  and in one look fewer hues.
- **Less of the Formation Light's tone in a crowd**, for the particles' own hues: 2 to 5% less light on
  two looks and no more hues.
- **The full ratio** (power 1): most of a body dark.

## Consequences

- A standard display gains most. At headroom 3.2 there was more range, and less changes.
- Where the lines are drawn by the hardware, not in tiles, the ring's eight texels are now read for
  each pixel over a quarter of the knee, not the knee: a gap has to be shaded as its rim is.
- A very hard, even disc shows up to 4.4% of difference round the ring's eight points, from under 3%.
- `PaintedLightStrips` draws the looks and prints the figures.
