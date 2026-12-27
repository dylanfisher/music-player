# 0639. A new form spreads from where hits land

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; takes the place of the held mingles of [ADR 0495](0495-slow-mingles-in-patches.md) and of the patches' noise at its lever's default

## Context

The owner would "much rather see the scene slowly assemble and morph shapes, rather than spin and change into a new
shape quickly". A mingle's share ran on a curve whose length and pauses were drawn as it started, and a noise said
which particles went first, so nothing in the music or the flock moved it (plan entry 39 B).

Two ways to go wrong were known: a form handed on freely can take the whole body in no time or never finish
(ADR 0588's trial), and a share counted on the GPU arrives late, so one seed might not repeat (rule 5).

## Decision

**How much of the flock has the new form is the director's, and where is the flock's.**

- **How much** (`FormSpread`): the share grows at its border, slowly while few have it and while few are left. Hits
  push it on by their size, and a part louder than the last 14 s carries it. In a quieter one it stalls or gives
  places back. The longer it has run, the less the music may hold it up. It ends within 1.8 times the length drawn
  for it, or that length where the track cuts on phrases. The spread and the light mix by this share.
- **Where** (`FormSpreadField`): a grid of 24 cells a side round the body, stepped on the GPU, holds how ready each
  place is. A place that speeds up more than the body does, or that a flock leaves, becomes ready. Each is nearly as
  ready as the readiest beside it, less an uneven cost, so the form is handed on. What a place knows moves with the
  particles in it. The places are ranked by how much of the flock lies in readier ones, and the first in that order
  that hold the director's share have the form. So the share is met whatever the field is, and it always ends.
- What has the form stays first in the order, so a hit elsewhere starts a second place without taking the first.

The steer reads the order from a texture in a group of its own (`SteerIdle.spread`), in place of the patches' noise. The
lever is Spreading Form, default 1. At 0 the grid isn't made, and the drawn curve, the holds and the noise come back.

**What others may read:** `FormSpreadField.order`, 0 for the first place to have the form to 1 for the last, while a
mingle runs; and `looks.spread` for the share, its time and its most.

## Alternatives considered

- **The side kept with each particle and handed on, as pigments are** — rejected: how much has changed would be known
  only on the GPU, and nothing would hold it to finishing.
- **The grip that can be lost** (39 A) as the start — two trials showed nothing to start from.
- **The grid fixed in space** — tried: a turning body carried its new form out of a place, so the form jumped
  between places. It is carried along now.
- **A usual speed over 1.5 s and a small gain** — tried: a hit barely moved the order, and the noise chose the start.

## Consequences

- Hits only choose among the places. In steady music with no hits it starts where a noise of the track's is least.
- For a second or two at the start less of the flock shows the form than the share says, since the order is still
  being sorted out.
- On a pair of soft or folded forms the difference from 0 is modest in the picture; it shows in a map of who has what.
- Five small passes while a mingle runs, and one texture read in the steer. Not timed on `mbp2021`.
