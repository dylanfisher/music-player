# 0613. A strike without the code of the hits idle in it

- **Date:** 2026-12-26
- **Status:** accepted

## Context

A strike gives a part of the flock a hit's pushes between its turns (ADR 0586), and since ADR 0612 for
0.14 s after each kick. The frames that have one are the longest: at 4M particles in hard music it took
0.91 ms of them, on an M1 Max at 3456x2234. One kernel held the code of every hit. With the snare's,
the hat's, the shocks', the comets' and the release's taken out it took 0.52 ms, and reading and
writing the particles alone 0.28. Code a frame never runs still takes a kernel's registers (ADR 0505).

## Decision

- **A strike runs in a kernel without the code of the hits idle in it** (`StrikeIdle`): the snare, the
  hat, the shocks, the comets, a release and the flock's own time, each idle only where neither the
  strike nor the part's last turn has any of it.
- **Each kernel is compiled when a strike first asks for it**, as the steer's lean ones are
  (`KernelsOnAsk`), after the steer's. Until then, or if it fails, the whole kernel runs.

| | before | after |
|---|---|---|
| a strike, hard music at 4M | 0.91 ms | 0.67 |
| 95th percentile of the frame, 4M hard, helix | 6.52, 6.58 | 6.30, 6.39 |
| the same at 2M | 4.04, 4.19 | 3.91, 4.05 |

From the same particles, nine tenths of the flock come out within 5e-8 of the whole kernel's speeds and
to the bit in place and light. The rest differ by the two flocks' own density grids.

## Alternatives considered

- **Strikes for as long as a slam runs**: rejected. Over six seeds its peak came out the same.
- **The larger world's and the swimmers' code left out too**: rejected. Both are on by default.

## Consequences

A new hit in the strike needs a group of its own in `StrikeIdle`, with every lane its code reads, or a
place in the code every kernel has. `LeanStrikeTests` holds the groups to the lanes.
