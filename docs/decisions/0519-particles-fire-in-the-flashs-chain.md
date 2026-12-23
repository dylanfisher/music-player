# 0519. Particles fire in the flash's chain

- **Date:** 2026-12-22
- **Status:** accepted, unjudged live. Amends [ADR 0460](0460-a-flash-that-travels.md).

## Context

The owner on Windowlicker 4:32 (round 10) likes the chain, but sees "equal-sized square patches,
rather than individual particles lit up and energized in a way that almost looks like brain
synapses firing". It also "continues on too long", so what set it off is lost.

- **The patches are the grid's cells.** The light is held a cell at a time, and every particle in
  a lit cell took the same light at the same moment.
- **The chain outshone its hit.** An arm kept 97% of its light a cell, at any density, for up to
  2 s, so its whole light went on rising after the hit (the table below).

## Decision

**Each particle fires on its own** (`flashFired`, `flashParticles`). Its own number decides
whether it fires (three in four along an arm, four in five at the seed, fewer where the light is
low), when, within about two crossings of a cell, and for how long, 0.1 to 0.3 s. It reads the
field off its place, up to 1.5 cells along its velocity and a little aside, so the light runs in
threads along the particles' ways and no cell's faces show. No particle moves.

**The first firing is the event.** Half of the seed's particles fire on the hit's own frame, at a
gain of 24, and the arms at 1.

**A hit's arms lose more.** A cell passes on 92% of its light where it is dense and 80% where it
is thin, and half in either after 9 steps. One flash in eight keeps 95% where it is dense at any
step. Nothing runs 1.2 s after a hit.

**A note's chain keeps its reach.** The fault was the same, so a note's particles fire on their
own too, but its cells still pass on 97% and it still runs up to 2 s.

At Flash Travel 0 neither pass runs, as before.

## Alternatives considered

- **Each particle reading its nearest cell's state** rejected: the light stayed inside the cell's
  faces, and a small flock lit 6 particles a kick.
- **Fewer, brighter arms** rejected: `FlashTravelWiringTests` asks that a kick light over 200 of
  16,384 particles 200 ms on. Many dim ones meet it with less light.

## Consequences

- What the flash adds at 2M, one hit each, against its first frame. Runs differ in their flock:

  | Camera, seed | Before: 200 / 400 / 800 ms | After: 200 / 400 / 800 ms |
  |---|---|---|
  | medium, 7 | 14.5 / 13.6 / 20.8 | 7.6 / 9.2 / 1.1 |
  | medium, 21 | 12.0 / 21.0 / 25.7 | 16.4 / 32.3 / 4.0 |
  | close, 7 | 2.9 / 1.1 / 0.2 | 1.9 / 1.0 / 0.2 |
  | close, 21 | 6.7 / 2.5 / 1.2 | 3.3 / 0.9 / 0.1 |

- At the medium camera the arms together still add more than the first frame, which is a small knot
  already near white. On seed 21's bright body they read as an area growing for 200 ms.
- In an even body the chain's light a second on is 55, against 7,597 with the old carry
  (`FlashFiringTests`).
- `flashParticles` also reads the velocities. The constants are guesses, judged on stills of
  generated hard music, two seeds (`ChainStrips`).
