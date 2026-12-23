# 0519. Particles fire in the flash's chain

- **Date:** 2026-12-22
- **Status:** accepted, unjudged live. Amends [ADR 0460](0460-a-flash-that-travels.md).

## Context

The owner on Windowlicker 4:32 (round 10) likes the chain, but sees "equal-sized square patches,
rather than individual particles lit up and energized in a way that almost looks like brain
synapses firing"; it "continues on too long". On Rays 1:14 (round 11), a spinning torus: "a
checkerboard pattern of squares", and "the light doesn't travel with the particle".

A grid cell held the light: all its particles lit alike at once, multiplied up and capped into a
flat block, and lost it as they left. An arm kept 97% a cell for up to 2 s. Drawn alone on a
torus, the chain made the squares; Chain Lightning's bolt, sampled as it is, drew a smooth front
and none.

## Decision

**A particle keeps the flash that caught it** (`held`, `flashParticles`). The grid decides only
who catches: a particle beside a cell reached within three crossings may, by its own number (four
in five, fewer where the light is less). It then fires at its own moment, for 0.1 to 0.3 s, with
the light and hue it was caught at, wherever it goes. It reads the field up to 0.8 of a cell along
its velocity and a little aside. No particle moves.

**The first firing is the event.** Half of the seed's particles fire on the hit's own frame, at a
gain of 24, and the arms at 1. A cell passes on 92% of its light where it is dense, 80% where it
is thin, and 40% after 9 steps; one flash in eight keeps 95%. Nothing runs 1.2 s after a hit.

**A note's particles fire the same way**, its light being held by the cell too, but its cells
still pass on 97% and it still runs up to 2 s.

`held` is 4 bytes a particle by identity: 16 MB at 4M. A sort moves nothing in it, and
`FlashField` makes it again when the flock is. At Flash Travel 0 neither pass runs, as before.

## Alternatives considered

- **The field carried along the flock's mean velocity** rejected: no memory, but the light spreads
  as it is carried and keeps the grid's shape.
- **`held` in the particles' order** rejected: twice the memory, and part of every sort.
- **The bolt's light kept so too** tried and dropped: the picture read the same. It fades in 0.14 s,
  in which a torus's median particle goes 0.9 of a cell. It cost 0.12 ms a step at 2M.
- **Narrower arms** rejected: `FlashTravelWiringTests` asks that a kick light over 200 of 16,384
  particles 200 ms on.

## Consequences

- A step takes 0.23 ms more with a flash running than without at 2M (0.09 before), and 0.46 at 4M
  (0.19), on the primary Mac, one run each. The second Mac wasn't measured.
- What one flash adds to a frame, in thousands, at 0 / 200 / 400 / 800 ms. Runs differ in flock:

  | Camera, seed | Before | After |
  |---|---|---|
  | medium, 7 | 0.8 / 11.8 / 11.1 / 17.0 | 2.6 / 12.7 / 9.5 / 1.4 |
  | medium, 21 | 1.2 / 14.6 / 25.5 / 31.2 | 0.2 / 8.3 / 13.8 / 1.6 |
  | close, 7 | 4.0 / 11.7 / 4.2 / 1.0 | 9.6 / 19.0 / 4.6 / 0.5 |
  | close, 21 | 21.8 / 146 / 55.2 / 26.0 | 30.3 / 162 / 36.0 / 4.2 |

- From afar, through a thick body, the arms overlap and read as one glow.
- The constants are guesses, judged on stills of generated music (`ChainStrips`).
