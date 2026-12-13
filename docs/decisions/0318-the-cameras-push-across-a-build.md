# 0318. The camera's push across a build

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 15, the first of 99v2b's moves after the jump and the eased tween
(ADR 0316): the push. Where drops matter the director's build (`Director.build`, the preparation
for the next planned event with a map, the breakdown's length without one) gathers, dims and
slows the flock toward its drop (99v-a), and lets go over a beat after it. The camera did
nothing with it: between cuts hard music's camera closes in by a quarter over 30 s, whatever
the music does, and no cut lands while the build is past 0.05 (rule 8).

## Decision

**The camera's distance closes in with the build.** `CameraCuts.built` multiplies the move's
distance by `1 - 0.2 × preparation` (`CameraCuts.buildPush`), so at the build's top the eye
stands a fifth nearer the gathering flock, and it lets go as the build does, over a beat after
the drop. The build is already eased (it rises over a beat with a map and with the breakdown
without one), so the push has no corner of its own (rule 4). It acts in every tier: a build is
a build on medium and calm music too, and it is 0 where drops don't matter. It is a distance,
not a turn, so the turn and roll ceilings don't bind it; the floor (ADR 0256) still keeps the
eye out of a fog of flock, after it.

**A figure read whole keeps its one distance.** The torus knot and the Möbius strip stand at
1.9 of their radii so the whole figure is in the frame (ADR 0302); a fifth nearer would cut
its loops at the frame's edge or put the near plane in them, so the push leaves them alone.

## Not done

- The build pattern of 99v2c (the push quickening with the riser, jumps halving their gaps, a
  hold on the rest, one far jump at the drop): ADR 0319 says what it waits on.
- The pull, the push's opposite, has no moment of its own yet (99v2e's fade's pull to far).
