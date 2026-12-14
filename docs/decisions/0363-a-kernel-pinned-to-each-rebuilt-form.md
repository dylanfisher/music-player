# 0363. A kernel pinned to each rebuilt form

- **Date:** 2026-12-14
- **Status:** accepted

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
- **Waiting.** `SteerKernel.needed` names the pinned kernel for a lone mirror or tunnel, so the
  director waits for it; a change between the two names the kernel with every guide too.
- **Falling back.** While a pinned kernel compiles, or if it failed, `FlockPipelines.steer(for:)`
  takes the kernel with every guide, and while that compiles, nil, so the frame steps on the
  plain kernel (ADR 0284).
- **One library.** The pinned kernels and their mingle twins come from the second library,
  compiled once for all of them (`SharedLibrary`); a failure is reported once and leaves all of
  them failed.

**Rounding.** The pinned kernels step their forms 4.9e-6 at worst from the kernel with every
guide, one step from the same particles, the mean 1e-8: the compiler orders the guides'
arithmetic otherwise with the rest compiled out, as with the sphere's kernel. That is accepted
for these two forms. No other formation's kernel changes, so every other formation's frames
are those of before, to the bit.

## Alternatives considered

- **Compiling the audio-reactive kinds' and the places' code out of the kernel with every
  guide.** A rebuilt form beside an audio-reactive shape or a shape of places, in a fade, needs
  that code.
- **A third library per form.** The guide is fixed by a function constant, as the field forms'
  are; the library is compiled once.

## Consequences

- Four more steer kernels: 22 to 26, all in stage two, compiled alongside after the flock draws
  from the second library already compiled for the rebuilt forms' kernel. Stage one is unchanged.
- If a pinned kernel fails and the kernel with every guide is ready, the director still never
  picks the lone form, whose `needed` names the pinned kernel; a look the panel fixes draws it on
  the kernel with every guide.
- Proof: `OrganicShapeTests.aPinnedKernelStepsAsTheRebuiltOne` holds each pinned kernel to the
  kernel with every guide, to the sphere's fade step (fails with each pinned to the other's
  guide); `theKernelSwitchIsInvisibleInAFade` fades the tunnel's places into the mirror and into
  the walls and back, through the kernel with every guide to the pinned one;
  `DirectorLookTests.aLoneTunnelOrMirrorNeedsItsPinnedKernel` (fails with `kernel` pinning a mix
  to the first form); `onlyAFieldFormRunsTheKernelWithTheFields` covers every pair of kinds;
  `VisualizerWindowTests.theWallsStepOnTheRebuiltKernelUntilTheirPinnedOneIsReady` covers the
  fallback.
