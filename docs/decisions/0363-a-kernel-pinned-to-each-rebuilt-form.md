# 0363. A kernel pinned to each rebuilt form

- **Date:** 2026-12-14
- **Status:** accepted; amended on 2026-12-23: the kernels pinned to the pillars and the hoops are
  deleted

## Context

The mirror's planes and the tunnel's walls (ADR 0351, 0352) step on the rebuilt forms' kernel,
compiled from a second library with `STEER_REBUILT`. That kernel has every shape's code: the
audio-reactive kinds', the field forms', the places', and every field form's guide behind a
runtime switch. At 2M particles and 3456 wide on the second Mac its steer pass took 8.5 ms,
against the helix kernel's 5.0. A probe with the audio-reactive kinds' and the places' code
compiled out took the tunnel's row from 11.78/12.22/12.55 ms (mean/p95/worst) to
8.94/9.38/10.05, steer 8.52 to 5.68.

## Decision

**Each rebuilt form has a kernel of its own**, as the helix, the sphere and the torus knot have
among the field forms (ADR 0251): the rebuilt forms' kernel, from the same second library, with
the shape library's and the field forms' code, without the audio-reactive kinds' and the
places', and with the form's guide fixed by `steerFieldKind`. `SteerKernel.pinned` names the
form; `SteerKernel.pinnedForms` lists the forms that have one, so another rebuilt form takes one
by its line there.

- **When.** `SteerKernel.kernel(kinds:weights:field:mingle:)` picks the pinned kernel where the
  rebuilt forms' kernel would run and the form is the only field form in either slot, with no
  audio-reactive kind in either and no shape of places up: the cases the code left out never
  runs for. A mix of two forms, a rebuilt form beside a shape of places, or a rebuilt form not
  in the list keeps the kernel with every guide.
- **Waiting.** `SteerKernel.needed` names the pinned kernel for a lone mirror, tunnel, columns
  or rings, so the director waits for it; a change between two of them names the kernel with
  every guide too.
- **Falling back.** While a pinned kernel compiles, or if it failed, `FlockPipelines.steer(for:)`
  takes the kernel with every guide, and while that compiles, nil, so the frame steps on the
  plain kernel (ADR 0284).
- **One library.** The pinned kernels and their mingle twins come from the second library,
  compiled once for all of them (`SharedLibrary`); a failure is reported once and leaves all of
  them failed.

**Rounding.** The pinned kernels step their forms 4.9e-6 at worst from the kernel with every
guide, one step from the same particles, the mean 1e-8: the compiler orders the guides'
arithmetic otherwise with the rest compiled out, as with the sphere's kernel. That is accepted
for these forms. No other formation's kernel changes, so every other formation's frames are
those of before, to the bit.

**The columns' pillars and the rings' hoops** (ADR 0353, 0354) are in `pinnedForms` too: they
are rebuilt forms, so each takes a pinned kernel by its line. Both still await the owner's
stills (`ShapeOrganic.awaitingStills`), so the director shows them only where a test or the
survey forces the field form, but their kernels are held to the same bounds: one step apart
1.2e-7 at worst for both, the lights 0.

**Amendment, 2026-12-23: two forms, not four.** The pillars and the hoops are deleted
([0353](0353-the-columns-pillars-as-a-field-form.md),
[0354](0354-the-rings-hoops-as-a-field-form.md)), and `pinnedForms` is the mirror and the
tunnel's walls. 26 steer kernels compile at start, not 30: the plain one, then 25 alongside. On
the primary Mac, with nothing cached, those take 1.75 s, not 1.85 (three runs each), since
several compile at once; the four alone took 0.96 s.

## Alternatives considered

- **Compiling the audio-reactive kinds' and the places' code out of the kernel with every
  guide.** A rebuilt form beside an audio-reactive shape or a shape of places, in a fade, needs
  that code.
- **A third library per form.** The guide is fixed by a function constant, as the field forms'
  are; the library is compiled once.

## Consequences

- **Measured** on the second Mac (M1 Max), 2M particles, three runs each interleaved with the
  commit before, mean/p95/worst ms and frames over budget of 240:

  | Row | Before | After | Steer |
  |---|---|---|---|
  | mirror, 3456 wide | 12.05/12.43/12.77/240 | 8.09/8.64/11.43/29 | 8.38 to 4.53 |
  | mirror, 5120 wide | 13.86/14.27/14.68/240 | 9.92/10.36/10.68/240 | 8.47 to 4.58 |
  | tunnel, 3456 wide | 11.72/12.11/12.44/240 | 7.98/8.92/13.02/27 | 8.40 to 4.58 |
  | tunnel, 5120 wide | 13.01/13.41/13.63/240 | 9.19/9.64/10.78/240 | 8.44 to 4.63 |

  The hard, calm and helix rows held within 0.01 ms of mean. The worst frame at 3456 wide is
  one frame in one run: the runs' worsts were 8.67, 11.43 and 10.38 for the mirror and 13.02,
  10.03 and 9.69 for the tunnel, against 12.75 to 12.77 and 12.38 to 12.44 before. The picture
  digests of every other lane state are unchanged.
- Four more steer kernels for the mirror and the tunnel, 22 to 26, and four more for the
  pillars and the hoops, 26 to 30, all in stage two, compiled alongside after the flock draws
  from the second library already compiled for the rebuilt forms' kernel. Stage one is unchanged.
- If a pinned kernel fails and the kernel with every guide is ready, with or without the
  mingle's code as the pinned one, the renderer tells the director the pinned kernel is usable
  (`FlockSteerPipelines.usable`), since its frames step on the kernel with every guide: the lone
  form is still picked. `ready` itself leaves the failed kernel out.
- Proof: `OrganicShapeTests.aPinnedKernelStepsAsTheRebuiltOne` holds each pinned kernel to the
  kernel with every guide, to the sphere's fade step (fails with each pinned to the other's
  guide); `theKernelSwitchIsInvisibleInAFade` fades the tunnel's places into the mirror and into
  the walls and back, through the kernel with every guide to the pinned one;
  `DirectorLookTests.aLoneTunnelOrMirrorNeedsItsPinnedKernel` (fails with `kernel` pinning a mix
  to the first form); `onlyAFieldFormRunsTheKernelWithTheFields` covers every pair of kinds;
  `VisualizerWindowTests.theWallsStepOnTheRebuiltKernelUntilTheirPinnedOneIsReady` covers the
  fallback, and `aFailedPinnedKernelLeavesItsFormToTheRebuiltOne` the director's readiness with
  one pinned kernel failed (fails with the renderer telling the director `ready`).
  `aPinnedKernelStepsLoudMusicAsTheRebuiltOne` steps both forms over hard techno with the panel
  at its defaults and the breath, the snare's shear, the hat, the rise and the release on (fails
  with the breath compiled out of the pinned kernels alone, which the quiet test misses).
