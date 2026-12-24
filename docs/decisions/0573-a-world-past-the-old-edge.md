# 0573. A world past the old edge

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

Plan entry 4ad B. The grid reaches 1.6 body radii, a particle was braked from 1.2 and stopped at
1.57, so nothing could be far away. The owner wants one dense shape on an infinite canvas with
sparse hints of more on the empty side, and small dense shapes that shoot particles off the screen.

## Decision

**A share of the particles, at most 6%, may leave the body, and out there they step in a kernel of
their own over a second, coarser grid** (`LargerWorld`, `LargerWorldGrid`). It has 48 cells a side
to the first's 64, over 4 times its reach.

- **Who leaves.** The 6% are picked by their own numbers, so the body can never lose more. One is
  let go while a hit lights it and it moves out fast. Past 1.2 radii it is out there until it comes
  back in. Nothing is sent out for this: calm music throws nothing, so nothing leaves.
- **What moves it out there.** It turns with the others near it, gathers and parts by the coarse
  grid, on a large slow flow, eased into the fine grid's motion between 1.2 and 1.6. Shocks and the
  kick's waves reach it. Each comes home by turns, by its own number.
- **The director leans it**: how many, how far, to which side and how tightly they gather, by the
  track's seed, each look and the part's energy. Some tracks are nearly bare.
- **The camera doesn't see it.** The reach it frames is counted on the first grid.
- **The coarse grid is summed a part at a time.** Each step adds the part of the flock it steps
  (ADR 0558), and older sums fade over 0.2 s. A particle counts in one of the cells round it, drawn
  by its nearness: counted in its own, the flocks took straight edges.
- **The other passes leave these particles out.** A step with the world open always runs over the
  list of the flock, which doesn't hold them, and the passes after the steer skip them by a function
  constant. An `if` on a uniform, though never taken, changed the last bits at lever 0 in both.

At 2M, 3456x2234, on the M1 Max at 120 Hz the two kernels take 0.06 ms on hard music and none on
calm. Two runs each, the frame's mean went from 3.67 and 3.60 to 3.70 and 3.72 ms on hard music and
from 3.25 and 3.26 to 3.29 and 3.34 on calm; the p95 stayed near 4.4 on hard and went from 3.6 and
3.7 to 3.9 and 4.1 on calm, which no pass of this explains. Over three minutes of hits
the body kept at least 1.89M of 2M, but where a look itself reached past 1.2 radii.

## Alternatives considered

- **One wider grid** — rejected with ADR 0538: too many cells.
- **The steer reading both grids** — rejected: it is full (ADR 0505), every particle would pay, and
  the body's kernels would change at lever 0.
- **Letting anything past the brake leave** — rejected: a long loud part would empty the body.
- **New particles for the outside** — rejected: more memory, and nothing would tie them to a hit.

## Consequences

A look whose own body reaches past 1.2 radii gives up to 6% of what is out there to the world. The
flash's light and the impacts' own passes don't act on a particle out there. The bigger canvas (4w)
and the camera going out (4x) build on this.
