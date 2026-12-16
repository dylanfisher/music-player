# 0402. Measures of flicker, of the frame and of single particles

- **Date:** 2026-12-15
- **Status:** accepted (amends ADR 0273's scorecard)

## Context

The owner's snapshots of round 1 (plan item 23, part 2) name too much strobe of two kinds: single
particles flickering ("too much strobing in the highlight colors", "a very fast pulsing/flicker
of particles") and the whole frame's light pumping. The scorecard's "strobe share" was the share
of the track the look asks for the hard beat's strobe (`look.strobe` over 1.05), which follows
the track's hardness: it read 0 on both of the owner's strobe tracks (38 and 33) and about 1 on
every hard track. It measures no flicker. The corpus's flashes (WCAG's measure, `FlashFinder`)
need 3% of the grid to turn at once, so scattered particles blinking never count, and the
existing "flicker share" is a share of the spectrum's power, which a strong slow swell hides.

## Decision

Two figures from rendered frames (`LightFlicker`), both with what changes slower than about
4 Hz taken out (the mean over a centred quarter second):

- **Frame flicker:** the frame-to-frame change of the frame's mean light, less its centred mean,
  summed over a second, as a share of the mean light. A frame that doubles and halves ten times
  a second reads over 10; a swell of half the light over two seconds under 0.1.
- **Cell blinks a second:** how often a cell of the 64 by 36 light grid turns on and off within a
  quarter second, a second, as a share of the cells: a cell blinks at a frame brighter than the
  one before and no darker than the one after, whose light is over its least in the eighth of
  a second before and after it by half the higher of the two and by 0.01 at least. Each cell's
  light is first divided by its frame's mean over that mean's slow part, so the whole frame's
  pumping is taken out.

The sheets render writes both for each still, over the frames drawn for it (about 2.9 s), in
`stills.tsv` and under its strip's motion chart, and their means as `sheets frame flicker` and
`sheets cell blinks a second` in `picture-sheets.txt`. The full run writes the frame flicker
over the track. Neither has a band yet: the owner's strobe moments, before and after the fixes
of ADRs 0403 and 0404, are the first readings.

Without the GPU, the causes log a pump on each low onset the renderer's pump follows while the
beat clock is not locked (they logged only the locked clock's ticks), and a `sparkle` for each
hat's sparkle the director starts, which the flicker test lets cover a small flash as a shock
does. The director's scorecard gains pumps, mid and high shocks, and hat sparkles a second.

The old "strobe share" is renamed **hard-beat share** and loses its band: it is kept, as it
says how much of the track the look's strobe is up, but it is not a measure of flicker. The
baseline's values carry over under the new name.

## Consequences

- Before and after a change to the light, the strips show both kinds at the owner's moments.
- The cell blinks count a particle's light only through its cell's mean: a lone particle's blink
  in a dense cell reads less than in a sparse one, and a fast camera move over fine detail can
  read as blinks. The figure compares a moment with itself before and after a change, not one
  track with another.
- The full run has no cell blinks yet: it keeps a few numbers a frame, and the count needs a
  quarter second of the whole grid.
