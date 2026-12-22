# 0470. Breaking the cell-wall foam with a busy main part's noise

- **Date:** 2026-12-20
- **Status:** accepted; changes the default picture in busy main parts with distinct bands

## Context

Round 5's four notes on the cell-wall foam (plan entry 7): a web of bright walls round dark
cells, "you can read the strands that form as distinct shapes too easily ... should be more
fluid", each in a main part, three of four with `SwarmPhysics`' species share near 1. The
plan guessed that the species' chase draws the walls.

Reproduced on generated busy music with distinct bands (`CellFoamTests.busy`), 2,000,000
particles, the ribbons, the director off so the swarm's values are the panel's times a main
part's frame. The measure: the share of lit pixels, on a quarter-size luminance, that are
over 2.5 times as bright as both pixels 3 away along one of four directions (a thin ridge
between darker sides), the mean of a frame a second from 12 s to 30 s. The web reads at about
0.09; a field without it under 0.03. One lever moved at a time from the panel's defaults:

| Moved | Foam | | Moved | Foam |
|---|---|---|---|---|
| none | 0.089 | | Slime trails 0 / 0.8 | 0.083 / 0.099 |
| Species life 0 / 1 | 0.075 / 0.097 | | Flow strength 0 / 3 | 0.003 / 0.185 |
| Escaping cells 0 / 0.8 | 0.089 / 0.089 | | Order and disorder 0 / 1 | 0.338 / 0.002 |
| Separation 0.8 / 2.4 | 0.089 / 0.089 | | Order and disorder 0.65 / 0.75 | 0.027 / 0.010 |
| Cell explode 0, waves 0 | 0.089 / 0.089 | | Swarm all 0 | 0.330 |

The flow draws the walls: with none there is no web, at twice the default twice the web. The
species sharpen it by about a quarter but don't make it. The swarm's noise dissolves it; at 1
(twice the default) the flock is a fog ball, at 1.3 times the walls break into a faint
cellular hint.

## Decision

`SwarmPhysics` multiplies a main part's noise by 1 + 0.3 times the species share it aims for,
so only where the species come in (busy, distinct bands) does the noise rise, to 1.3 times at
full. On the reproducing setting, the swarm frame stepped live, the foam falls from 0.101 to
0.056 (`CellFoamTests.aBusyMainPartBreaksTheCellFoam`, bound 0.08).

## Alternatives considered

- **Cap the species in main parts** — rejected: at Species life 0 the web is still 0.075.
- **Weaken the flow there** — rejected: the flow is most of the flock's motion, and at 0 it
  goes still.
- **A new force that bends walls on the kick** — rejected for this pass: more code in the
  steer kernel, where a new branch changes rounding, for a picture the noise already gives.

## Consequences

Busy main parts look grainier and less structured; a drop and the other moods keep their
noise. The noise rises in the swarm's frame, so Flock order's transition noise follows it.
Left: the director-on frame at the owner's moments wasn't reproduced on generated music (the
director's looks gave no web there), so whether this cut is enough on the four moments is the
owner's try; if the busy parts read foggy, lower `SwarmPhysics.foamNoise`.

2026-12-20: at the new defaults (every lever 1, ADR 0483) the foam came back, 0.37 against the
bound: Flock Order alone 0.36 (its noise, the transition's, is lower than the part's raised
noise, and its alignment of 8 holds particles on the walls) and Density Drag alone 0.16 (it
slows particles in the dense walls). Both now give way by the species share the foam cut
already uses (`SwarmPhysics.foamShare`): Flock Order's lever, and Density Drag's, are scaled
by one less that share, so at full species life neither acts, and the foam reads under 0.08
again. At either lever 0 the steer's uniforms are unchanged.

2026-12-22: the order against the flow (ADR 0480) still took Flock Order's whole lever, and the
foam read 0.080. It now gives way by the same share, and the foam reads 0.056.
