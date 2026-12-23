# 0534. The passes of a hit in two kernels

- **Date:** 2026-12-23
- **Status:** accepted

## Context

At 4M particles hard music's p95 and worst frame were over the 8.33 ms a frame at 120 Hz has. Its
slowest frames are a hit's: seven passes after the steer (ADR 0526) in one kernel, 2.6 ms. Alone a
pass takes 0.35 to 0.66, most of it memory, and 0.25 to visit the particles at all. In the kernel
of seven, what each adds is: growth 0.79, cannon 0.72, edges 0.63, variety 0.48, rings 0.37, hard
forms 0.36, light 0.12. So growth and the cannon cost more merged than alone: the kernel is out of
registers, and works out for each particle what is the same for all.

## Decision

- A set with the edges, a throw (rifts, split or cannon) and one of the growth, rings and variety
  runs as two kernels, the throws' first (`AfterSteer.ahead`): 2.32 to 1.92 ms for the seven.
- The passes' functions take a particle by value and return it. By reference each call wrote it to
  memory and read it back: 2.63 to 2.45.
- `strandFrees` answers as the steer's `strandHolds` does, and reads the noise's second octave
  only where that can change the answer. Growth and the outline ask it once: 2.45 to 2.32.
- The flash's light on the particles is a pass like the others, so the hard forms no longer need a
  kernel after it. The flash's field steps before them all: it reads the density alone.

Mean / p95 / worst at 4M, 5120x2880, M5 Max, ms, by `PassTablePerfTests`: a pair of runs with the
old code first, then one with the new code first, load 0.6 to 2.2:

| look | before | after | before | after |
|---|---|---|---|---|
| hard | 6.81 / 8.99 / 9.48 | 6.13 / 7.54 / 7.94 | 6.31 / 8.17 / 8.54 | 6.28 / 7.84 / 8.21 |
| calm | 4.83 / 5.38 / 5.61 | 4.69 / 5.25 / 5.50 | 4.64 / 5.19 / 5.39 | 4.74 / 5.30 / 5.37 |
| cymatics | 6.64 / 7.32 / 7.65 | 6.41 / 7.14 / 7.33 | 6.39 / 7.11 / 7.47 | 6.51 / 7.14 / 7.72 |
| nova | 6.53 / 7.32 / 7.62 | 6.22 / 6.96 / 7.33 | 6.20 / 6.99 / 7.29 | 6.25 / 6.97 / 7.25 |
| fountain | 6.59 / 7.81 / 8.07 | 6.27 / 7.29 / 7.57 | 6.23 / 7.24 / 7.69 | 6.30 / 7.40 / 7.59 |

The first run of a pair reads high. Hard music's passes alone went from 1.70 to 1.39 ms in the
mean and 3.01 to 2.12 at p95. With a flash lit, hard music went from 7.25 / 8.34 to 6.66 / 7.75.

## Alternatives considered

- **Velocity in half precision** — rejected: built and measured in both orders, 0.01 ms off hard
  music, 0.06 worse to 0.04 better elsewhere. A half's step at a calm particle's speed is also
  about its change of speed in a frame, so it would have needed random rounding.
- **The passes inlined** — rejected: 2.12 in place of 2.45, but a pass then rounds by which others
  run, and the flock would depend on when a kernel was ready.
- **Two kernels for every set** — rejected: with the shell alone in front, or only the outline
  behind, the second visit costs what the split saves.
- **Skipping a cannon or a growth that has barely begun** — rejected: it would start later.

## Consequences

The picture changes by rounding only: over six steps from one state, places move at most 2e-6 and
speeds 1e-4. The two kernels give what the passes one by one give, to the bit, the flash's among
them (`AfterSteerTests`). A set that splits compiles two kernels, off the frame's thread.
A new pass belongs in `ahead` only if it runs before growth.
