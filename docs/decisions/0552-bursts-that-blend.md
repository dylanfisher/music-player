# 0552. A burst blends its new look in, and gentle tracks keep their shape

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner, live, on Untitled60 at 2:05: "what i don't like is how much the scene changes when the
camera/shape does a big movement/change ... in gernal, across all looks in most tracks, i want to
prefer an organic and emergent change between scenes, and represent big shifts in the track in other
ways, rather than just quickly changing scenes. for a track like this, which is slower and more
repetitive, i'd much rather see the scene slowly assemble and morph shapes, rather than spin and
change into a new shape quickly." And at 3:34, liked: a change of intensity shown by the light.

At 2:05 the snapshot has the flock pressed into a ball by a squeeze (ADR 0546): the map reads as
a track of swells (ADR 0541), and each swell drew from the same verbs as Untitled59's explosions.
A burst's change of look also kept its own length, 1 to 3 s, where every other change has a floor.

## Decision

**A burst's new look mingles in** (`SlowChange`), over the mingle's drawn length up to 4 to 12 bars,
on 55% of bursts on a hard, fast track and 95% on a gentle one. The burst's push, light and hue
still answer at once. A drop's own moves, which take the frame, are as they were. The switch is
Long Blend: whole from its middle, its default, and none at 0.

**How gentle a track is** is a degree, half its calm and half its slowness: 0.91 for Untitled60, 0.05
for Untitled59. By it what takes a shape apart (shatter, squeeze, cut, chain, strobe) is up to 90%
less likely, a swell's burst throws up to 45% less, and a drop's change of color takes up to 6 s.

## Alternatives considered

- **Hardness in the degree** — rejected: the map gives Untitled60 0.8 and Untitled59 0.6.
- **How fast a swell rises** — rejected: a median of 2.9 s against 2.1 s, too close to tell by.
- **Every burst blended** — rejected: the owner said most, and called one quick change on a drop, at
  3:05, "a better shift".

## Consequences

- The scale comes from two tracks of one artist.
- A mingle's first part shows the old look, so a drop's new scene arrives after it, not on it.
