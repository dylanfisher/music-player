# 0480. Order against the flow

- **Date:** 2026-12-20
- **Status:** accepted, under Flock order only (0 by default)

## Context

With the flow on, every cell of the flock moves with the current, so its own agreement reads
as ordered everywhere, and Flock order (ADR 0469) sets one noise for the whole flock: the
picture is one state everywhere again (plan entry 6, step 4). The plan asked for a measure
against a wider neighbourhood, a mip of the density grid, so that streams lock where the flow
is coherent and boil where it isn't.

## Decision

Under Flock order, with the flow on, the density gradient's pass reads the analytic flow
(`flowAt`) at the four corners of a tetrahedron a flow's scale (1 / Flow scale) around each cell,
and the steer reads the result with the gradient, whose fourth channel was free. Their coherence,
the length of their sum over the sum of their lengths, sets the noise: `exp2(lever × (0.72 -
coherence) / 0.15)`, so the median coherence over the ball keeps the table's noise, and the
10th and 90th centiles (about 0.5 and 0.85) about double and halve it. Local order then reads
a cell's agreement against the four points' mean flow, times the lever, so a stream inside the
current still counts. That mean is the flow at the particle, the one its pull reads, times the
cosine of the waves' turn over the way to a point; only the flow's small ripples, a seventh of
it, differ. The lever goes to the kernel as `localOrder.y`; at 0 the branch is not taken. No
pass and no texture, and the compiler reads the flow at the particle once for both
(`FlockOrderShaders`).

## Alternatives considered

- **The four reads for each particle**: built first. 48 sines each, 0.3 to 0.5 ms of the steer
  at 2M on the second Mac, for a value that hardly changes from cell to cell.
- **The density grid's mip, the flock's own mean motion over eight cells a side** (as
  planned): built first, with a copy and mip chain a step. The lock fed itself: where the flock
  ordered, its current grew coherent and its noise fell, and the whole Flock and Noise scene
  locked (cells 0.96 where coherent, 0.88 where not). The flow does not answer the flock, so it
  can't run away.
- **The flow's speed alone**: a slow current is not an eddy; the four points' agreement says
  where the flow turns.

## Consequences

- Flock and Noise scene with the flow at its default and Flock order 1, 32,768 particles, 600
  frames (`FlockOrderFlowTests`): cells whose neighbourhood is the more ordered half score 0.65
  and the rest 0.29, against 0.63 and 0.48 with the lock off.
- At Flock order 0 `BoundOutlineHash` matched the phase tip bit for bit.
- The median and spread are measured at the default Flow scale at two times; another Flow
  scale moves the reach with it but not the median.
- With the flow off the lock does nothing; Local order reads as before.
