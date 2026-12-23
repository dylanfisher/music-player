# 0530. The fountain and the wave terrain pay for their own code

- **Date:** 2026-12-23
- **Status:** accepted

## Context

After ADR 0526 two audio-reactive forms still stepped with the code of all of them: the fountain
and the wave terrain, which have no field to be drawn as. At 4M particles the fountain took 8.9 ms
a frame, 5.8 of it the steer, over the 8.33 ms a frame at 120 Hz has. In calm music the slow trails
faded, wrote and read four planes of the whole screen each frame, most of it empty.

## Decision

The fountain and the wave terrain each have a kernel with their own code alone
(`SteerKernel.pinnedForms`), picked where no other kind is in either slot. The fountain's jets are
compiled once in it: a second call site cost every particle its registers. Alone on its kernel the
fountain also takes the lean kernels (`SteerIdle`); beside another shape it still doesn't.

The slow trails' raster keeps a bit a plane for each tile that holds nothing (`LineTiles.bare`).
It and the tone pass leave those planes out.

Mean / p95 / worst frame at 4M, 5120x2880, M5 Max, ms, by `PassTablePerfTests`: a run after, one
before and one after, back to back at a load of 6 to 30, hard music unchanged as the control:

| look | before | after | after |
|---|---|---|---|
| fountain | 8.90 / 9.80 / 10.23 | 5.98 / 6.83 / 7.37 | 6.37 / 7.47 / 7.71 |
| wave terrain | 6.62 / 7.71 / 9.25 | 5.51 / 6.72 / 7.31 | 6.21 / 7.11 / 7.45 |
| calm | 5.41 / 5.99 / 6.02 | 4.60 / 5.14 / 5.21 | 4.72 / 5.27 / 5.71 |
| hard | 6.64 / 8.67 / 9.04 | 6.56 / 8.55 / 8.95 | 6.61 / 8.58 / 9.19 |

## Alternatives considered

- **`tileLines` in the last pass after the steer** — rejected: built and measured. `tileLines`
  is all memory reads, 0.45 ms at 4M, but the merged kernel grew by as much: 1.75 and 0.45 to 2.25
  in hard music, 1.21 and 0.44 to 1.64 on the sphere. It also changed the picture at 2M.
- **`TileLine` in 16 bytes** — rejected: a 4-byte tile index beside the lines, so the list needn't
  read them at all, saved 0.04 ms in the list and cost 0.03 in the bin. 16 bytes would save less
  and round the ends and the light.
- **The sort's gather spread over frames** — rejected: it adds 0.55 ms to one frame in 16. The
  slowest frames are a hit's, whose passes add over 1 ms; spreading needs both orders of the flock
  held and read for several frames.
- **A kernel each for the galaxy, the torus and the Mobius strip** — rejected again (ADR 0526):
  measured, 0.06, 0.17 and 0.17 ms off the steer, for six more kernels at every start.

## Consequences

Four more kernels compile at the start, and the fountain's lean ones on ask. The two forms step
within rounding of the kernel they left (`aPinnedKernelStepsLoudMusicAsTheRebuiltOne`), the bound
the other pinned kernels have. The trails' picture is the same to the bit
(`skippingBareTilesChangesNoBit`).
Whatever writes the slow trails' planes besides the raster must leave them all 0 or clear `bare`.
A new audio-reactive form with no field needs its pin, or it steps with the code of all of them.
