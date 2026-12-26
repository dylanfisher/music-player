# 0600. A step kernel that keeps more particles going

- **Date:** 2026-12-25
- **Status:** accepted

## Context

The kernel that steps the flock is the frame's largest pass at 2M particles: at 1920x1080 on an M1
Max 1.0 ms of hard music, 0.5 of calm, 1.4 of a sphere, of which reading and writing the particles
takes about 0.1. Taking its terms out one at a time found two large ones: the particles' light, a
fifth to a quarter, and a sphere's hold on its shape, 0.27 ms in one run. The others that timed
cleanly were under 0.1 ms each, near the runs' own spread.

The compiler's own statistics show how a core is filled instead. It gives a particle so many registers
that only 384 fit in a core at once with a sphere or a snare's part, and 448 or 512 otherwise.

## Decision

The steer kernels ask for 512 threads a threadgroup (`FlockPipelines.steerThreads`) on Apple GPUs of
the M1's family and later. The compiler then fits each particle in fewer registers, so more of them
are in flight. A frame still dispatches 256 a group, and no line of the shader changes.

Timed by turns at 2M particles and 3456x2234, base to new, two runs, mean ms: hard 4.08 to 4.01 and
3.97 to 3.81, a sphere 4.37 to 4.22 and 4.38 to 4.17, calm the same. p95 fell in both runs for a
sphere, 0.06 and 0.17; hard's rose 0.40 in one and fell 0.26 in the other. Over 18 kicks of a hard
track, a kick's peak over the motion round it and the mean light stay within 0.5%.

## Alternatives considered

- **448, 576 or 640** — rejected: the first is as fast, the others a little slower on a sphere, where
  registers spill to memory.
- **The light in half precision** — rejected: no gain, for 140 changed lines.
- **A scheme's own color left out where the scheme is whole** — rejected: no gain.
- **Terms that change slowly over space moved to a texture a cell** — not built: the strands, the
  patches, the breath and the haze taken out together, with nothing in their place, save 0.15 ms at most.

## Consequences

On a GPU newer than the M1's, which hands out registers as it runs, the gain is not timed. A term
added to the kernel may spill at 512 where it did not before.
