# 0406. A snapshot's moment rendered as the owner saw it

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 1. The owner's snapshot notes (ADR 0377) call many frames "too soft
and fuzzy", and ADR 0400's sharpness figure tells their soft frames from the sharp ones. A
fix for the softness is judged on corpus renders, but the sheets render does not draw what
the owner sees: it draws 500,000 particles (`CorpusSheets.particles`) at 60 frames a second,
with the track's fixed seed and the map from the first frame, where the app on the owner's
Mac draws its tier's count (4,000,000 on an M5 Max, `ParticleTier.most`) at the screen's
120 Hz, seeded per play from the clock, with the map arriving later on a first play. The
research for this item found the count alone halves the sharpness of the same look, second
and seed (cells 0.144 to 0.051, sheets 0.153 to 0.073, vortex 0.196 to 0.090), which lands
on the owner's soft values. So no softness fix can be judged on the 500k renders.

## Decision

**`./scripts/visualizer-corpus snapshot <folder…>` renders each snapshot's moment as the
owner saw it** (`SnapshotMoment`, `SnapshotRender`, the `snapshot` mode of
`CorpusRenderTests`):

- the track from the corpus, found by the manifest: the snapshot's track path is compared,
  as text, with `sourceRoot` and each track's `source`; the file at that path is never read.
  A snapshot whose track the corpus doesn't hold is skipped with a line saying so.
- the cast's seed, `frame.reading["cast.seed"]`, in place of the track's fixed one.
- the map from the first frame when the cast was drawn from it (`cast.source` `map` or
  `deepMap`), and never when it was drawn from the sound or the guess: the snapshot doesn't
  say when the map came, only whether it had.
- the look on screen pinned through the panel's look choices (`formation`, `palette`,
  `brightnessLaw`, `cameraMove`, `orbArrangement`) from `frame.look`, so a before and an
  after draw the same look, and the owner's moved settings. A look still easing in is drawn
  whole. The orbs' count and the rest of the director's state are the render's own.
- the PNG's width and height, 120 frames a second, and the count `VISUALIZER_CORPUS_PARTICLES`
  gives, else the snapshot's own, else this Mac's tier (`ParticleTier.count`).
- the splat thinning and the headroom the snapshot recorded; with a headroom over 1 the
  frame is drawn at it and the still is its second tone at 1, as the app keeps a snapshot's
  frame.

It writes, in `snapshots/<folder>/` under the results: `still.png`, written as the app writes
a snapshot's frame (8-bit Display P3, `FrameCapture.png`); `strip.png`; `pair.png`, the
owner's frame and the still side by side with their figures; and `figures.tsv`. Every
snapshot's line goes in `snapshots/snapshots.tsv`.

**The figures of both pictures are read from their PNGs the same way**: decoded into
extended linear Display P3 and read by `FrameGrid` on the GPU as a render's frame is, then
the lit edge p99 (ADR 0400), the lit share and the fog. Reading the render's figures from
its target while the owner's come from an 8-bit PNG would compare two different paths.

**A snapshot now records how its frame was drawn** (`VisualizerSnapshot.Drawn`, the JSON's
`frame.drawn`): the particles drawn, the drawable's width and height, the screen's headroom
and the splat thinning. The 38 snapshots of 2026-12-15 lack it, so it is optional, and a
render of one of them takes this Mac's tier and headroom 1.

## Consequences

The owner's frame and the render differ in the camera's path and the director's history
before the moment, so a render reads as the owner's frame only in its look and its count;
its figures are compared to the frame's, not matched. A render steps the whole track to the
moment at the app's count: 0.4 to 1 s of render to a second of track at 4,000,000 on an M5
Max.
