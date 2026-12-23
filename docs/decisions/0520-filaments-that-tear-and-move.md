# 0520. Filaments that tear and move

- **Date:** 2026-12-22
- **Status:** accepted; amends [ADR 0425](0425-filaments-in-the-free-looks.md) and finishes
  [ADR 0470](0470-breaking-the-cell-wall-foam.md)

## Context

Plan entry 4r, Around The World 0:14: "too much presence as a static drawing". A web of smooth
bright walls round dark cells, on ribbons with no shape weighted. ADR 0470 blamed the flow and
the species. Its table left out the filaments (ADR 0425), which were already in.

The filaments' field is a gradient noise and the pull gathers the flock where it is zero. A
noise's zeros are closed sheets, which cut the body into cells, and the field only slid as a
whole, 0.012 of a radius a second. So the web was a fixed drawing. On ribbons at 2,000,000
particles, director on, generated music with distinct bands, seed 21, the walls' relief on a 64
cell grid, and how much of it stands 2 s on:

| Off | Strength | Stands | | Off | Strength | Stands |
|---|---|---|---|---|---|---|
| none | 1.27 | 0.53 | | waves | 1.27 | 0.55 |
| **filaments** | **0.86** | **0.22** | | separation | 1.33 | 0.52 |
| species | 1.26 | 0.55 | | cohesion | 1.24 | 0.54 |
| slime | 1.26 | 0.54 | | density drag | 1.27 | 0.66* |

(* and at Flow Strength 0, 1.03 and 0.71: with the slide searched out, as below, where none off
is 1.28 and 0.68.) Without the flow the walls stand more firmly, not less.

## Decision

- **The field turns.** Each corner's gradient turns at a rate of its own, so every part of the
  field changes its own way and its zeros move, part and join. `SwarmPhysics` steps the turn: 0.02
  turns a second on calm or quiet music, up to 0.09 as the music drives, none with nothing playing.
- **The flow tears it.** A sheet lying across the current loses its pull, from a cosine of 0.45 to
  0.85, and one lying along it keeps it, so cells open at their ends into strands.
- **A hit lets go.** While a particle is lit by a hit or a wave's front, its sheet doesn't hold it.

**Filaments tear** (look group, 0 to 1, default 1) multiplies the turning; at 0 the old field
stands, bit for bit: positions and lights matched the build before it over 1,500 frames, director
on and off. The steer keeps the old line and takes a second branch for the turned field; one
shared function, or two in one expression, moved the old one's rounding.

## Alternatives considered

- **Weaker filaments**: the soft looks they sharpened (ADR 0425) go back to felt.
- **A tear from a cosine of 0.3 to 0.7**: no cells at all, but calm music lost most strands.
- **More noise, as ADR 0470 did**: grainier walls in the same place.
- **No lever, under Filaments' own 0**: Evolving Style moves a lever at 0, and no setting would
  give the old picture back.

## Consequences

- The walls' share standing after 5 s, the slide searched out: calm 0.61 and 0.54 to 0.31 and
  0.48, medium 0.44 and 0.58 to 0.29 and 0.34 (seeds 7 and 21); with no filaments 0.26 to 0.48.
  `FreeFilamentsTests.theWallsDoNotStand`: 0.74 to 0.19.
- Calm music's strands are fainter, and the round dark hole of the flow's own eddy stays.
- About 0.1 ms a step at 2,000,000 particles. The rates and the cosines are guesses by eye.
