# 0580. One frame on the GPU at a time

- **Date:** 2026-12-24
- **Status:** accepted

## Context

Paced at 120 Hz on an M1 Max, 2M particles, a frame every few seconds took 20 to 55 ms on the GPU
instead of 5: one in 400 on calm music, fewer on the other looks. The kernel took 10 to 47 ms to hand such a frame to the GPU, where
0.3 is usual. A Metal System Trace showed the driver wiring 340 MB and 40 MB of memory in that time,
and the GPU idle until it was done. It isn't ours: the renderer's largest buffer is 92 MB, and
the memory was still unwired and wired again with every buffer and texture of the renderer's in an
`MTLResidencySet`. No kernel, sort or count falls on those frames more than on others.

All 36 of the long frames looked at were committed in a window of 0.4 ms around the end of the frame
before, as 4% of frames are. A frame that starts there seems to need a second set of the driver's
working memory, which it lets go after a second or two unused. That reading is inferred; that nearly
all of them stop is measured.

## Decision

- **A frame's scene waits on the GPU for every buffer committed before it** (`FrameOrder`), with an
  `MTLSharedEvent`, which macOS 10.14 has. The scene, the last pass and each other display's view
  signal it in turn.
- **Where a buffer fails, the CPU signals for it,** or every later frame would wait for ever. That is
  why the event is a shared one.
- **Without the event a frame starts as soon as it can,** as before.

`TurnsPerfTests`, `blocks`: the frames the kernel held for over 10 ms, and the worst in ms:

| look | frames a way | held before | now | worst before | now |
|---|---|---|---|---|---|
| calm | 8,000 | 14 | 0 | 47.9 | 10.4 |
| hard | 4,800 | 2 | 0 | 42.0 | 11.2 |
| zoom, helix, cells | 4,800 | 3 | 1 | 37.7 | 18.2 |
| sphere, lightning | 3,200 | 0 | 0 | 12.5 | 11.7 |

The mean is level within about its error on all seven, and so is p95, but for sphere's, 0.5 ± 0.2
lower: the frames read what the last one wrote, so they hardly ran side by side before.

## Alternatives considered

- **Hold our own buffers resident** (`MTLResidencySet`, macOS 15) — rejected: as many long frames.
- **Even out the frames that cost more than their neighbors** — not built. The sort's frame costs
  0.5 to 0.6 ms more than the rest and the one that ranks for it 0.1 to 0.4. But at the display's pace a
  frame's time has nothing to do with its work: against the same frames waited for, r is -0.16, 0.01
  and 0.00 on hard, sphere and calm. With every sort and rank frame left out, p95 falls by 0.1 to 0.2 ms.
  A kernel of constant work paced alike has a mean of 5.6 ms and a p95 of 6.8: the GPU's clock, which
  changed some 150 times a second, makes the spread.

## Consequences

The spread that is left at 120 Hz is the clock's, on this Mac. A frame over its budget still delays
the next by what it is over, as before. Whether fewer refreshes are missed on a screen isn't measured:
the Mac was locked, so none of its frames were shown.
