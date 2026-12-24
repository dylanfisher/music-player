# 0550. The sound of a swell, read as it plays

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner on Untitled59: each swell is a mass of noise, and then "the wobble of the slower parts of
soudn is so characteristic and distinct, it would be great if we could pick up on that and visualize
it". `DeepMap.pulses` finds one tremolo in the track, since its windows are 16 s and a wobble there
lasts a bar and changes rate. The map has 10 readings a second of the level and the lows, and one a
second of anything about pitch.

## Decision

**`SwellSound`** reads the live bands. No map is read or made again.

- **The wobble.** The lows, the mids and highs, and the brightness are each followed at 16 rates from
  0.6 to 4.8 a second, over 1.3 cycles of each. A rate is a wobble where it stands over the rest
  or over its neighbors: an attack moves neighboring rates alike and rings for less than two cycles. The
  angle follows the sound's own, so the rocking stays with it. It fades as the sound does.
- **The noise.** How fast the bands' center moves, in octaves a second, is how fine and quick the eddies
  are. How hard they stir is how far the level stands over the quietest of the last seconds, times
  how evenly the bands are filled.

**`SwellSoundShaders`** turns both into pushes, in the pass of a drop's act. The wobble rocks torn
parts of the body, each its own way, amount and lateness, and they fall further out of step as it goes
on. The noise's eddies are of three fixed sizes, faded over to the smaller, so none grows or shrinks.

A wobble at a simple share of a sure beat is left to Pulse Answer, which has it (rule 12). The levers are
Swell Stirring and Wobble Rocking, 1 by default.

The pushes take no notice of a particle's speed: held to a pace, they braked the body's own travel and
so moved it as one. A few steps in, the flock's middle moves an eighth as far as its particles do.

Fed the map's 10 readings a second of Untitled59 as if live, it rocks through much of the track
at 0.6 to 0.8 a second, and on Spectrums less, in short stretches. The bands themselves say more; there was no
audio to try.

## Alternatives considered

- **The map's readings** — rejected: they stop at 5 a second, are averaged, and have no pitch.
- **A tenth-second pulse track in the map** — rejected: every stored map would be made again.
- **The flow's strength and scale, as other answers use** — rejected: they have owners, and a
  scale that changes makes the whole field grow or shrink about the middle.
- **The share of the sound's whole movement at one rate** — rejected: a bar's attack hides the
  wobble under it for its first two seconds.

## Consequences

- It takes one to two cycles to be sure, so a wobble shorter than that rocks nothing.
- After half a second the middle has moved 0.5 to 0.7 of a mean particle's way from where it would
  have been, though the pushes hardly move it; why isn't known.
- Landed, it took plain drums for swells: over a kick and hats the stirring ran at 0.6 and, with no
  beat locked, the rocking at 0.7. Both now give way to the onsets of the last seconds and to the
  map's drums (`drummed`); under whole drums a swell still stirs an eighth.
