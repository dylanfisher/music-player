# 0526. A look pays for its own code

- **Date:** 2026-12-23
- **Status:** accepted

## Context

At 4M particles a frame at 120 Hz has 8.33 ms. Cymatics, the nova and the sub-flocks took 8.9 to
9.6 on the owner's Mac, 5.6 to 5.9 of it the steer, against 2.1 in hard music. They are drawn as
fields (`organicGuide`), but the choice of kernel read them as audio-reactive kinds, so they
stepped with the code of every such kind, of the shapes of places and of all eight guides, none of
which runs for them.

Code that never runs still costs. By the compiler's statistics that kernel spilled 1,040 bytes of
each particle's values to memory, hard music's none. Steer kernel alone, 4M, M5 Max, ms:

| kernel | nova | sub-flocks |
|---|---|---|
| as it was | 5.37 | 5.49 |
| without the audio-reactive kinds' code | 3.56 | 3.57 |
| and without the shapes of places' | 2.73 | 2.68 |
| and with the look's guide alone | 2.52 | 2.41 |
| with no shape at all | 1.48 | 1.48 |

Cymatics, timed first in the run, which reads high, fell from 6.62 to 3.89. Threads per group, 32 to 1,024, changed nothing.

## Decision

A form drawn as a field doesn't count as an audio-reactive kind, and each of the three has a
kernel with its own guide alone (`SteerKernel.pinnedForms`), as the mirror and the tunnel have
(ADR 0363). A mix of two field forms steps on the kernel of the field forms alone.

This is what Apple asks for: "use function constants to disable unused features and eliminate
branching", and the specialized kernel "gives immediate relief on the ALU and spill"
(https://developer.apple.com/videos/play/wwdc2023/10127).

## Alternatives considered

- **Fewer neighbor reads, textures or branches** — rejected: with a feature's code in but switched
  off, each but the look's own shape saves under 0.3 ms.
- **A limit on threads per group** — rejected: no difference measured, and it is per device.
- **A kernel for every form** — rejected: the galaxy, the torus and the Mobius strip would save an
  estimated 0.2 to 0.3 ms, and each pin is two more kernels compiled at every start.

## Consequences

The picture changes by rounding only: the compiler fuses arithmetic otherwise with code left out.
From one state, a step in loud music puts speeds at most 1.2e-4 apart, within the bound the
other pinned kernels have (`aPinnedKernelStepsLoudMusicAsTheRebuiltOne`).

Six more kernels compile at the start, alongside. A form added to `ShapeKind.organicField` costs
the field forms' kernel until it is pinned: measure it alone before adding it.
