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

Cymatics, timed first in the run, which reads high, fell from 6.62 to 3.89.
After the steer up to ten passes each read and write the whole flock, 0.2 to 0.7 ms each.

## Decision

A form drawn as a field doesn't count as an audio-reactive kind, and each of the three has a
kernel with its own guide alone (`SteerKernel.pinnedForms`), as the mirror and the tunnel have
(ADR 0363). A mix of two field forms steps on the kernel of the field forms alone.

The passes after the steer run as one kernel (`AfterSteer`), specialized for the set that runs, in
their old order, compiled off the frame's thread on first ask. A pass alone is the same kernel
specialized for it, so there is one source; they run one by one until the set's is ready or if it
fails. The flash stays apart, and the hard forms after it, until ADR 0534.

Apple asks for it: "use function constants to disable unused features and eliminate branching"
(https://developer.apple.com/videos/play/wwdc2023/10127).

## Alternatives considered

- **Fewer neighbor reads or branches** — rejected: switched off, no feature but the look's own
  shape saves 0.3 ms.
- **A plain kernel for each pass alone** — rejected: Metal rounds it otherwise than the
  specialized one, so two flocks parted by the frame at which the merged kernel was ready.
- **A kernel for every form** — rejected: the galaxy, the torus and the Mobius strip would save an
  estimated 0.2 to 0.3 ms, and each pin is two more kernels compiled at every start.

## Consequences

The picture changes by rounding only: the compiler fuses arithmetic otherwise with code left out.
From one state, a step in loud music puts speeds at most 1.2e-4 apart, within the bound the
other pinned kernels have (`aPinnedKernelStepsLoudMusicAsTheRebuiltOne`).
The merged kernel gives what the passes one by one give, to the bit, in all 25 sets tried of three
or more and every pair. Each pass is a function kept out of line for that: inlined, passes shared
arithmetic, up to 4e-6 in speed a step. Edge patches and the split round 6e-8 from their old ones.
A new pass goes in `AfterSteer.passes`, the kernel and `passesAfterSteer`.

Six more kernels compile at the start. A form added to `ShapeKind.organicField` needs its pin.
