# 0505. Steer kernels without the idle features' code

- **Date:** 2026-12-22
- **Status:** accepted

## Context

At 2M particles on the second Mac the steer pass took 8.9 to 11.4 ms, most of it with no lever
to blame: a feature whose uniforms are 0 returns early, and still cost up to 3 ms. Setting
uniforms to 0 saved almost nothing; compiling the same code out took calm music's steer from
8.9 to 1.1 ms. Metal's compiler statistics on an M1 Max say why. Every full steer kernel uses all
128 registers and spills 464 bytes a particle to memory (528 for the sphere's); with the optional
code out it spills none. The steer's time follows the bytes spilled.

## Decision

**A frame steps with a kernel compiled without the features that are idle in it.** Four function
constants, one for each group of `SteerIdle`: the melody's, the drums', the rarer looks' and the
older formations'. A group is idle only while its uniforms switch off every feature in it.

- **Bound.** A rare feature on means the whole kernel, so each `SteerKernel` has eight lean
  ones at most, nine over the packed flock (ADR 0508), each compiled when a frame first asks.
- **Waiting.** In the app they compile through Metal's asynchronous calls, after every kernel of
  ADR 0284. The frame steps with the whole kernel until the lean one is ready, or for good if it
  fails, which is logged once. The director isn't told: a lean kernel draws what the whole one does.
- **Exact.** A switch must not show, so a lean kernel steps to the same bits as the whole one
  (`LeanSteerTests`). Metal's fast math rounds by the code around an expression, which decides
  what can be left out: the hat and a macro-event stay in every kernel, and the sheets, the
  lattice and the fountain keep the whole kernel, or they moved by a unit in the last place.
- **The whole kernel** spills less too: the notes', travelling kick's, shock's, order's and
  comets' loops are not unrolled, and the snare's throw is read beside its light. Nor are the
  kick's wave loops, which does change the rounding: at 32,768 particles one step moves the worst
  particle by 6e-8, and after 60 the median is under 1e-7 and a few in dense cells are 0.13 away.

## Alternatives considered

- **One kernel per feature set** rejected: 2 to the number of features, none compiled in time.
- **A second pass for the hits' forces** rejected: its own pass costs about 2 ms at 2M and
  192 MB, and it isn't exact.
- **`noinline` functions, or optimizing for size** rejected: the first was slower, the second
  saved 0.4 ms.
- **Fewer uniforms** rejected: they are read by reference, and zeroing or indexing them cost
  nothing measurable.

## Consequences

- Frames in which notes, snares or rare looks run step with a fuller kernel, so they cost more
  than the frames around them. The perf lane's rows have none of these playing.
- A new feature in the steer pass belongs to a group, with its uniforms in `SteerIdle.init` and
  a line in `aFeatureThatIsOnKeepsItsCode`; left out of both it is compiled into every kernel.
  One in the shader's group but not in `SteerIdle.init` would vanish while the rest is idle.
- Tests and tools compile a lean kernel where they first ask for it, so their worst CPU frame
  includes the compile. The app's doesn't.
- The rebuilt forms' library is compiled a second time, in the background, at the first lean
  kernel from it.

**Amended 2026-12-22**: the columns and the rings keep the rarer looks' code. Without it their
particles parted from the whole kernel's by up to 0.98 after 240 frames. Without the other two
groups' they are exact. It costs 0.25 ms a frame at 2M; the whole kernel would cost 2.6. A
`SteerKernel` has fifteen lean ones now, and sixteen packed (ADR 0516).

**Amended 2026-12-26**: the swimmers' step and the flocks' leave out the idle groups whose code they
share with the steer too (`LeanSteps`), so what such a feature reads there has to be in
`SteerIdle.init` as well.
