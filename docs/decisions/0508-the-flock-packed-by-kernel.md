# 0508. The flock packed by kernel

- **Date:** 2026-12-22
- **Status:** accepted

## Context

A tenth to two fifths of the flock may swim (ADR 0433), picked by each particle's number. The
steer returned early for a swimmer, and the swimmers' pass for the rest. A GPU runs 32 particles
together and waits for the longest, so with swimmers spread through every group, each frame paid
for both kernels over the whole flock: the lean steer of ADR 0505 and a swimmers' kernel longer
than it.

## Decision

**A pass before the steer lists the particles by the kernel that steps them, and each kernel runs
over its own** (`PackedFlock`). The swimmers' numbers fill the list from the front, the body's
from the back.

- **Exact.** A particle's step reads the grids and itself, so the order of the list changes
  nothing (`aPackedFlockStepsAsTheWholeOne`).
- **How many threads.** The counts are known only on the GPU, so the pass runs over a bound the
  CPU works out, the share's mean and eight standard deviations, and stops at the count.
- **While its kernel compiles** the body steps over the whole flock, as before.
- The list is 8 MB at 2M particles, and its pass runs only when any swim.

At 2M on the second Mac the steer took 1.6 ms less on the sphere, 1.4 less in the cells and 2.2
less on the sphere with a snare, notes and a kick. The frame's 95th percentile fell by 1.7, 1.9
and 2.4. Calm music, with no swimmers, is unchanged.

## Alternatives considered

- **Indirect dispatch** rejected: exact counts, for an argument buffer and a barrier, where the
  bound wastes under 1% of the threads.
- **Sorting the particles by kernel** rejected: they're sorted by cell, for the grid reads.

## Consequences

- A pass that steps a hashed share of the flock belongs in the list, not behind an early return.
- The list is written before the steer and read after it, in one encoder.

**Amended 2026-12-26**: the list has a third part, past its end: the particles out in the larger world
(ADR 0573), at most one in seven. Their kernel ran over the whole flock and turned six in seven away.
