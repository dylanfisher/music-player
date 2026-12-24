# 0569. Cheaper passes on hard music

- **Date:** 2026-12-24
- **Status:** accepted

## Context

On hard music the steer and the passes after it took 2.1 ms of 4.5 at 2M particles and 120 Hz, and
2.9 of 6.1 at 60. Emptying one function at a time showed where it went.

## Decision

- **The passes after the steer are inlined** into their one kernel. ADR 0526 kept each out of line so
  that a pass rounded the same whichever others ran. That cost 0.27 ms. The compiler now shares
  arithmetic between them, so a pass's last bit hangs on the set. `AfterSteerTests` allows
  1e-6 in place, 1e-4 in speed and 2 units in the light's last place, over one step.
- **Edge Patches are in the steer** (ADR 0491). As a pass after it, they worked every shock and kick
  out a second time to take part of it back, 0.28 ms. The steer scales each push by the same mask as
  it adds it, then slows a lit particle that keeps less than the whole to the top speed it keeps
  (`edgeSlowed`), one that a shape's hold and a build's rise don't raise. That cut looks like a
  detail and is not: left out, calm music's body moved at 3.5 times its speed and a sphere at 1.8.
- **Fewer hashes.** The snare's throw, the hat's jolt and a random direction draw their numbers from
  one hash's bits, and a torn filament's corner takes one round. A swimmer's shape takes two hashes a
  corner where it took seven, and a swimmer samples each field once: 0.79 ms to 0.57 for the
  swimmers at 60 Hz, 0.05 to 0.09 for the steer.
- **A pipeline set for tests waits for a kernel another thread compiles** (`KernelsOnAsk.waits`). The
  app's never waits.

`PassTablePerfTests`, 120 frames, with ADR 0568, mean / p95 in ms:

| | before | after |
|---|---|---|
| hard | 4.48 / 5.33 | 3.67 / 4.47 |
| hard, 60 Hz | 6.09 / 6.86 | 5.27 / 6.00 |
| calm | 3.49 / 3.87 | 3.27 / 3.64 |
| sphere | 4.61 / 5.94 | 3.99 / 4.77 |
| helix | 4.60 / 5.45 | 4.12 / 4.74 |
| zoom | 5.45 / 5.87 | 4.81 / 5.24 |

## Alternatives considered

- **One kernel where a cannon meets the rings**, in place of `AfterSteer.ahead`'s two — rejected:
  0.15 ms slower at 120 Hz.
- **A parabola for the organic wave's sines** — rejected: no gain measured.
- **The palettes' hues worked out once a step, and the whites counted from one pixel in 64** —
  rejected: at most 0.05 ms each, inside the noise.
- **One round of hash for the noise the snare's parts, the strands and a mingle share** — rejected: no
  gain measured, and it redrew every one of them.

## Consequences

Two runs of the same seed are the same to the bit only while they step with the same kernels. In the
app a kernel that arrives a frame later changes last bits, and a loose flock's particles then part
slowly. The look's own choices don't hang on it. The draws are others than before, so one seed's
flock is another one.
