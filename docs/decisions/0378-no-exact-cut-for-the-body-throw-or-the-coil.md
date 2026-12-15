# 0378. No exact cut for the body throw or the coil family

- **Date:** 2026-12-15
- **Status:** accepted

## Context

A bisect of the steer pass over 362cd37e..2f5cd85c on the second Mac (M1 Max, 3456 by 2234,
2M particles; GPU mean and steer pass in ms) found two rises the lane hadn't named.

- **Steer, the shape (torus knot) and helix rows**, between 5ed4985f and ee6044c2:

  | Commit | Shape steer | Helix steer | Sphere steer | Hard steer |
  |---|---|---|---|---|
  | 5ed4985f (before) | 5.64 | 4.36 | 4.02 | 3.47 |
  | 1da21782 body throw (ADR 0334) | 5.66 | 4.66 | 4.18 | 3.40 |
  | a02a5a0a coil family (ADR 0335) | 5.98 | 5.03 | 3.98 | 3.52 |
  | 7472ff92 | 5.96 | 4.99 | 4.11 | 3.46 |
  | ee6044c2 | 6.10 | 4.84 | 4.36 | 3.43 |

- **The helix and sphere rows' particles pass**, between ecf3d941 and 30bb1491: d7878939
  (the camera's tiers, ADR 0317) took the helix's GPU mean from 7.80 to 9.04 and the sphere's
  from 7.84 to 8.54, the particles pass 1.95 to 2.55 and 1.74 to 2.56, the steer pass
  unchanged; the hard row's particles pass fell, 3.42 to 2.90. The tiers frame these forms
  closer, so more of the frame is lit: what the change is for.

The task was to make whatever buys nothing at the levers' defaults free there, exactly: the
stored flock and the drawn frame the same to the bit at every lever value.

## Decision

**Nothing is built.** Two probes at 7577540b, each with code taken out of the steer kernels,
timed on the lane's rows and drawn as the lane's picture digests (`FlockPerfPicture`):

- **The body throw's code out** (`u.thrown` and `u.thrownPull` unread). Body Throw defaults
  to 0, so the code does nothing there, but the steer pass didn't get faster: shape 5.84 to
  5.79, helix 5.24 to 5.42, sphere 4.55 to 4.33, hard 3.79 to 3.89, inside the runs' noise.
  And every row's digests changed, calm's too: with the subtraction of a zero centre and the
  add of a zero pull gone, the compiler orders the rest's arithmetic otherwise. A function
  constant that compiled it out at 0 would double the steer kernels and still not be exact.
- **The coil family's code out** (the coiled strands and the beads). Shape Proportions
  defaults to 1 and the showings draw a coil, so the coil runs at the defaults in the helix
  row: its 0.34 ms there (5.24 to 4.90) is the feature. In the kernels without the helix's
  guide it is compiled out already: the shape, hard and calm digests are those of before to
  the bit, and their steer times held (shape 5.84 to 5.76). The rise in the shape row at
  a02a5a0a is not this code's; nothing in that commit reaches the knot's kernel.

The soft speed limits (ADR 0294), on by default, cost 0.11 to 0.20 ms of steer with all their
uniforms switched off (`VISUALIZER_PERF_STEER_OFF=limits`); their per-particle `exp` and
`tanh` take the step's `dt`, and computing them once on the CPU rounds otherwise, so no part
of them comes out exactly.

## Consequences

- The steer-off probe's single-feature deltas read ±0.2 ms on these rows run to run (the coil
  read 0.197 ms in the hard row, whose kernel has no coil code): a feature's cost is read from
  a probe with its code out, not from its uniforms switched off.
- The picture digests at one tree matched across runs, so they settle whether a change is
  exact on these rows.
