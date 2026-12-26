# 0623. A steer for the two shapes that are up, and sorts between the kicks

- **Date:** 2026-12-26
- **Status:** accepted; extends [ADR 0363](0363-a-kernel-pinned-to-each-rebuilt-form.md),
  [ADR 0505](0505-steer-kernels-without-the-idle-features-code.md),
  [ADR 0495](0495-slow-mingles-in-patches.md) and the sort by slices of ADR 0611

## Context

Of the slowest twentieth of Daft Punk's frames after ADR 0622, 96% were in one mingle, of the wave
terrain and the mirror. Such a pair steps on the `rebuilt` kernel, which holds every shape's code, 2.9 ms
a turn at 4M on an M1 Max. The kernels pinned to one form (ADR 0363, 0526, 0530) serve a form shown
alone, and only seven forms: Caspa shows the torus for 78 seconds, and it has none.

In a mingle a particle also worked out its side up to three times: for its shape, for the free side, and
for its look's forces. With patches a side takes a noise of two octaves.

Every eighth frame sorts a quarter of the flock, 0.6 to 0.8 ms more than the frames round it. Where
that met a hit's strikes it made 27 to 32% of the slowest twentieth of the frames, out of 4 to 5% of all.

Caspa's longest frame, 16 ms among frames of 6, was the first with slow trails: it made their buffer, 59 MB.

## Decision

- **A lean kernel knows the two kinds in the shape slots** (`ShapePair`), as function constants, and holds
  their code alone. The pair has no order, since the slots swap halfway through a change. The pinned
  kernels stay, for the director counts on them before a shape comes in.
- Where the shaders read a slot's kind they go through `steerSlot`, or for a shape that is up through
  `steerKind`, which hand the compiler one of the two constants. An empty slot's kind stays 0.
- **A particle's side in a mingle is worked out once** and handed to all that ask. Where the canvas is
  wide its shape now goes by the same side as its forces, and the fountain's return to its nozzle goes by
  the density where the particle is, where it took the settling density.
- **A slice's sort waits for the strikes to end** (`SliceTurns`), and those put off follow two steps apart
  or more. Once three are owed one is sorted whatever strikes, so where hits never stop the slices keep
  their rate, two turns late.
- **The slow trails' buffer is made half a second after the scene takes its size** (`makeTrailRoom`), before
  a song asks for it.
- The variety's rounded box takes its seventh powers and eighth root as products and square roots, the
  same to 2e-16 in doubles.

Songs from 60 to 150 s at 4M and 3456x2234, each frame alone on the GPU, mean / p95 / p99 in ms and the
frames over 8.33 of about 10,600, those the test waited for a kernel to compile in left out but for
Beethoven's:

| | before | after |
|---|---|---|
| Beethoven, op. 74 | 6.56 / 8.00 / 8.52, 191 | 5.78 / 6.81 / 7.34, 44 |
| Daft Punk, One More Time | 5.53 / 7.28 / 8.03, 71 | 5.29 / 6.33 / 7.15, 4 |
| Caspa, Louder | 5.93 / 7.18 / 7.71, 8 | 5.76 / 7.04 / 7.55, 4 |

The tables of ADR 0618, 0620 and 0622 queued up to four frames at once, so a frame's time there took in
its neighbors': Beethoven's 7.82 ms, 36% of them over 8.33, is 6.56 and 2% alone.

## Consequences

A song asks for one more set of lean kernels for each pair of shapes it shows. Until one is built, a frame
takes the closest kernel with the same pair or with every shape, as before.

A window that never shows slow trails now holds their buffer too, 8 bytes a pixel.

A shader that reads `u.shapeKinds` in the steer goes through `steerSlot` or `steerKind`, or its code stays
in every kernel.
