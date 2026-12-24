# 0545. A cycle found where there is no beat

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner, live, on Untitled59: it repeats about every four bars, "the director should understand
that", and "often theres a threshold of loudness or intensity that does a pull apart or other
behavior, when it would make more sense to do that ... on the 4th bar". The map has no beat grid for
it, so the director counted phrases on its own clock: none of 53 phrase events fell on a bar.

## Decision

**`SongCycle`** reads the map as the plan is laid, with no analysis pass and no change to its shape.
Its events are the swells' attacks (`FoundDrops`) and the parts' edges. In windows of 200 s it finds
the bar, 2.4 to 4.8 s, they keep to best, scored by their count times the square of how far they
agree; under 14 there is no cycle. It then follows the bars from event to event both ways, moving
with them as they drift, and stops where two of three are off. Four bars are a cycle, and the turn
is the one the swells land on most.

Untitled59 scores 21.5: a cycle of 13.6 s from 2:29 to 14:28, 0.96 sure. Its first two and a half
minutes keep to no such bar, so nothing is said of them. Glob, Hardcore Raver, Spectrums, Stealing
Fat, Wake Me, both Voodoo Curse mixes and one ESP mix have none, at 8.3 or less; random swells reach
12. The other ESP map is of an older shape and wasn't read. Only a track with no beat is given one.

**`TurnHold`** leans on it, at Wait for the Turn (1); a lean, never a ban.

- The phrase's downbeat is the turn, so its quiet events come there.
- A swell off the turn is held, by a draw, in up to 75% of bars where a swell comes on the next
  turn, and 20% where none does: that one is the cycle's own, and holding it would look like a
  missed drop. A held one gets 0.45 of its size and most of the rest goes to the turn's.
- While one waits the flock tightens, slows and dims a little.
- What takes the shape apart (ADR 0546) is likelier on the turn and less so off it.
- A comet, a live burst or a chain set off by a level waits by the same draw.
- A turn with no swell gets something else, so it looks meant: the phrase's shift of hue, spin,
  flow or spread, a breath where something waited, and half the time a slow turn of the camera.

## Alternatives considered

- **The intensity's autocorrelation** — rejected: 0.2 at best on Untitled59, whose swells skip
  cycles and differ in length, and higher on tracks with no cycle.
- **Holding every swell off the turn** — rejected: 25 of Untitled59's 46 are off it, most the only
  one of their cycle, and the owner wants each swell shown.
- **Tracks with a beat** — left alone: on the maps at hand no bar is sure enough to say where a
  figure of four starts, and those that are sure have phrases already.

## Consequences

- The limits come from one track with a cycle and eight without.
- A partial map can turn out another turn than the whole one.
