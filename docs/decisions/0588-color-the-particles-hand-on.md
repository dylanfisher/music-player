# 0588. Color the particles hand on

- **Date:** 2026-12-25
- **Status:** accepted, judged on strips only

## Context

A palette works each particle's color out again every frame, from its number, speed or heading, so
no color was ever carried, passed on or kept, and a body mostly read as one hue (plan entry 4ab B).
Two trials before this one worked in their numbers and could not be seen, so this one had to be seen
at once beside the old picture, or go.

## Decision

**Each particle keeps one of the scheme's four colors and takes on its neighbors'** (`Pigments`,
`PigmentField`): the dominant, the support, the color between them or the accent, by identity.

- **They compete, none is mixed.** On a step a sixteenth of the flock, by identity, votes for its color in its
  grid cell, then reads the votes at four places within 2.5 cells and may take a color, the likelier
  the more of them there are, by the third power. So small patches close, regions form with a border
  between them, and the flow bends the border. A change eases over 0.5 s, 1.8 in calm music.
- **None takes the flock.** A color under the scheme's share of it counts for up to ten times more
  at its borders, one over it for less, and each gives way a little more readily to the next in
  their order, so the borders go on moving.
- **New color comes from the music.** A hit or a piano's note gives one round the place its flash
  starts and to every particle the flash lights; where neither has for some seconds, an orb gives one
  round it. The likeliest is the one the flock lacks most, and one with under
  a third of its share comes first.
- **The director draws it for each part**, by the seed: how fast it spreads, how often color comes
  in and from what. One part in seven has none, so the palettes lie as they did: the owner wants the
  variety kept. Calm music's is slower. A burst nearly stops the spreading for 3 s, so a drop
  scatters the colors and they gather again after.
- **The scheme says which colors.** The pigments are its slots, not hues, so a new scheme or a
  leading note's hue turns them all, eased as before (rules 12 and 14). Mono, melody, every hue and the
  palettes' own stretches show none.
- **It keeps the light.** A pigment takes the light the particle had, and some of its white, and the flash
  is drawn over it.

One lever, Inherited Color, default 1. At 0 nothing runs and no buffer is made.

## Alternatives considered

- **An average of the neighbors' colors** — rejected before it was built: it turns to one mud.
- **The most common wins, with nothing to hold the shares** — tried: one color, often the accent, had
  the whole body within 25 s.
- **Color only from the flash** — tried: a part's kicks often don't flash, and two of the colors
  died out within 20 s.
- **The pigment in the steer kernel** — rejected: any change there moves the compiler's rounding, so
  0 would no longer be the old picture to the bit.

## Consequences

- 4 bytes a particle more, 8 MB at 2M, and 6 MB for the cells, made when it first runs.
- At 2M on `mbp2021` a step takes 0.28 ms more, 4.37 against 4.09, and 0.28 at the 95th percentile.
- A scheme of one hue shows its regions by light and dark alone, and barely.
- The picture's light moves with the colors a body has: on five seeds of hard music from 10% less
  to 3% more, 3% less on average, where saturated colors clip. A kick's rise in light and motion
  stays within half a percent.
- The place and velocity are the same to the bit where the passes run one by one. In one kernel the
  compiler rounds otherwise (ADR 0569), so a flock at 1 drifts from the one at 0.
