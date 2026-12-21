# 0472. Turns inside a section

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

Round 5 heard returns and mini drops inside a section go unanswered: Gravitational Arch's
drums fall to a third at 287 s and come back at 302 while the intensity dips only 0.99 to
0.89, all inside one main section. A section is at least 8 s and a breakdown needs the
intensity under 0.15, and lowering those bounds would move every map's sections. The map
already holds what hears it: each layer's strength a second (`SoundLayers`) and each bar's
surprise (`DeepMap.surprise`, internal until now). `LayerReturns` (ADR 0458) reads only a
part coming back after 6 s held low, by 0.3; nothing reads a part going out.

## Decision

`SectionTurns`, a plan-time reading, finds turns: a layer (drums, bass or voice) whose mean
strength over the 2 bars after a bar's start is 0.2 or more under or over the 2 bars before,
every bar after past every bar before; or a bar whose surprise stands 0.3 over its section's
mean, a thin-out where the map's level over it falls, a fill-in where it doesn't. Each is on
the bar nearest where the strength first passes halfway, sized by its step (whole at 0.5) or
its surprise (whole at 0.6 over), with the part that moved. None within 2 bars of a section's
start; of two the same way within 2 bars, the larger. A thin-out lasts to the next fill-in or
its section's end, at most 16 bars (a surprise's, 2). The plan keeps those away from a planned
event or a fake drop by a bar (`SongPlan.turns`).

`LayerReturns` is fed, not extended: a fill-in within a bar of a layer or bass return is the
return's, answered as before, so only the thin-out before it and the smaller fill-ins it
misses are new. The deep map's `units` and `surprise` became `package`; the strength was
already reachable through `Layer.strength(at:)`. No stored field changed.

`TurnAnswer`, behind **Turn Answer** (default 0): over a thin-out the spread rises up to
0.15, the orbs' pull lets go up to 30% and the light dims up to 20%, eased over half a bar in
and out; a fill-in raises the arrival's swell by 0.6 times its size, on its bar. Forces and
light only, no camera move, nothing moves the flock as one (rule 17).

## Alternatives considered

- **Lower the section bounds** so a 13 s drop-out is a breakdown — rejected: it moves every
  map's sections, looks and events, and a turn is smaller than a part.
- **Extend `LayerReturns` to read falls** — rejected: its 6 s hold and 0.3 rise suit a return
  answered with a burst; a turn is read on bars and answered more gently.
- **A burst for a fill-in** — rejected: rule 8 and the returns already burst where it's sure.

## Consequences

At 0 the director is as before (`atPartShareZeroTheDirectorIsAsBefore` unchanged). Built on
generated maps only: the named tracks' maps are in the corpus, so 287 to 302 s is unchecked.
An arrival after a breakdown answered with more than a swell (plan item 32's Arrivals) did not
fall out of this and is left. A surprise's direction reads the mixed level, which saturates
like the intensity; a surprise in a full mix mostly fills in.
