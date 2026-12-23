# 0535. Rings as loops of their own, and a lattice of other cells

- **Date:** 2026-12-23
- **Status:** accepted

## Context

Form Variety (ADRs 0467, 0478) drew each showing's rings and lattice uneven, but every ring lay
round one axis and every cell was a box. Seen down that axis the rings read as a tube, and two
showings looked alike. A composition's uneven draw (ADR 0528) changed neither. On calm music the
field, ribbons, vortex and shells also looked alike under a composition.

## Decision

**Loops** (`FormVariety.Loops`). A showing's rings are three to eight loops, each with its own
middle, size, tilt, oval and maybe a gap. They lie nested, linked, strung along a line or
scattered. A particle's number gives it one loop and one of its three to six strands, and leaves
some particles free. Each loop bends and sways slowly. A kick opens one, a snare turns one over
2.5 s, and the showing's answering loop turns the other way later.

**Cells** (`FormVariety.Cells`). A showing's lattice leans, is hexagonal, stretched, curved or
thinning toward one side: one of these in full, others in part. Its bars sway off straight.

Both are forces in Form Variety's pass, under its lever. While a showing has them the steer keeps
0.04 of its own ring and lattice pull, so the two don't fight. The loops also take most of the
flock's pull toward its own density away, which thickened them into tubes, and hold on calm music
as firmly as the lattice does. A composition's strengths, breaks and missing bars apply to them.
A formation held from the panel has number 0 and keeps the stack and the boxes.

**Free forms** (`BodyGrowth.shaped`). A composition's body grows long for the ribbons, flat for
the vortex and hollow for the shells, and as before for the rest.

## Alternatives considered

- **Tilting the stack's rings in the steer** — rejected: a particle's ring is read from its
  distance out, which has no meaning once the rings cross. A number does.
- **One strand a loop** — tried: at 2M a loop was a thick tube, and on calm music no ring showed.
- **More than four linked loops** — tried: they filled the body and read as a net.
- **A lever of its own** — not needed: no test pins a picture at Form Variety 1, and at 0 the pass
  doesn't run.
- **Changing the free forms' own forces on calm music** — left: it touches the steer, with no
  composition up as well.

## Consequences

- At Form Variety 0 `FormVarietyHash` gives the base's hashes, as it does at 1 with no showing.
- A particle changes loop when a showing begins, so the change of look crosses the body.
- At 2M on an M5 Max the median step costs no more than before: 2.04 ms against 2.22 on the rings
  and 2.23 against 2.22 to 2.29 on the lattice (hard music, no composition).
- Left: some showings still read as a clot (one of six seeds), and on calm music some rings show
  only as short arcs. With no composition the calm free forms are as alike as before. Judged on
  stills of generated music only.
