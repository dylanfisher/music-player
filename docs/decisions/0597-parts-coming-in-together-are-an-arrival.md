# 0597. Parts coming in together are an arrival

- **Date:** 2026-12-25
- **Status:** accepted

## Context

The owner missed a small drop on "Windowlicker", where the hook comes in: a voice and a bass
enter as the drums thin and the level holds, so the map calls it a breakdown. Neither rises the
0.3 a layer return needs (`LayerReturns.steps`).

## Decision

The voice and the bass coming in within 2 s of each other, each under 0.08 for 6 s before and at
0.1 or more for 8 s after, is an arrival (`LayerReturns.together`), found from the stored layers
when the plan is laid. It is answered as a bass return, sized by the two rises and, unlike a
layer's return, by `DropStature`. A breakdown starting there is read as a main part, after the
events and their build-ups are laid from the map as analyzed. The bass layer and the pitched
bass are one part; the pitched bass stands in only where there is no bass layer.

## Alternatives considered

- **Lower `LayerReturns.leastRise`** — rejected because one layer wobbling that much is common.
- **A new moment in the analysis** — rejected because every stored map would be made again.

## Consequences

Bass Return at 0 takes the answer away but not the main-part reading.
