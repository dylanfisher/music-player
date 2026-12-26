# 0626. Each play starts its own shape

- **Date:** 2026-12-26
- **Status:** accepted

## Context

The flock started as six clumps in the same places whatever the song, so the visualizer always opened
on the same ball. The owner asks for "unique and asymettrical compositions", organic and not drawn, and
for a track not to give the same picture twice.

## Decision

**A play's seed draws the start** (`FlockStart`): 2 to 12 clumps, one of them the largest with 0.3 to
0.8 of the particles, each with its own share, size, stretch, bend, looseness, swirl and place. Half of
the smaller ones grow off an end of an earlier one, so clumps trail into each other. Every particle
starts within 0.95 of the flock's space, as before.

`FlockFrames` starts the flock over when the first track is known, and never once a frame has drawn it:
a later track keeps the flock it has. With no seed, as in the tests, the start is the old one to the bit.

`seedParticles` moves out of `FlockShaders` into `FlockStart`.

## Alternatives considered

- **A set of layouts to pick from** rejected: a menu shows itself after a few plays.
- **Starting over with each track** rejected: the flock carries over from song to song.

## Consequences

- A visualizer opened with nothing playing still starts as the old ball, since it draws before any
  track is known.
- The forces take over within seconds, so this is the opening's look alone.
