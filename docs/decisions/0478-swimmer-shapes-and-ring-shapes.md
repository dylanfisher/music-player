# 0478. Each swimmer's shape, and rings of squares, rectangles and lines

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Round 5's leftovers of two landed levers. Swimmers Join (ADR 0464) left "the per-swimmer
shape": the owner at Between Kate And Naomi 2:54 asked for "another shape of emergent
boid-like cell ... (infinite?) variety of emergent mini-cells", and the plan named length,
curl, a ring of a few and a pair. Form Variety (ADR 0467) left rings that "consist of squares,
rectangles, lines ... interplay with each other" (Bring The Voodoo Down 1:01).

## Decision

**Swimmer shapes** (`SwimmerShape`), inside Swimmers Join and scaled by it, so none at 0. A
lattice of places 0.3 wide draws, at each corner, from the play's seed (`Swimmers.Frame
.shapeSeed`, in `swimJoin.y`): a length from a short dart to a long eel, and one of straight
(a quarter), curled either way (three tenths), a pair (a fifth) or a ring of a few (the
rest), with an axis. A swimmer blends its place's eight corners, so crossing places changes
its shape smoothly. Each is a force on the cell's particles from the density's slope and the
particle's heading (rule 17): an eel is squeezed across its heading and stretched along it, a
dart the other way; a curl turns the heading round the axis; a pair pushes the halves (by the
particle's number) to either side until the slope lies to one side; a ring spins the cell
round its dense middle and holds it in.

The place, not the particle, carries the shape: a cell emerges from whichever particles meet,
so no particle knows its cell, and a particle's own draw would average away inside one.

**Ring shapes** (`FormVariety.Shape`), inside Form Variety's pass. Each showing draws, from a
stream of its own so the earlier draws keep their values: circles (two in five), or squares,
rectangles (short side 0.4 to 0.7 of the long) or squares broken into 8 to 16 short lines,
turned about the axis. A square's distance out is a norm of the eighth power, so corners stay
soft where the particles settle; the rings' spring pulls along its slope, eased from the
circle's by the lever, and the music's pushes move them as before. A ring of lines keeps a
tenth of its pull in the gaps. In three showings of five the **rings answer each other**: a
push on a ring is answered by its mirror across the kept rings, the other way, 0.15 to 0.5 s
later.

## Alternatives considered

- **A shape per particle's number** — rejected: a cell of mixed draws averages to no shape.
- **Squares drawn per ring** — rejected: the ring a particle belongs to is read from its
  distance out, which a shape of its own would change; one shape per showing keeps it single.
- **A lever of its own** — not needed: the owner asked for the shapes with the joining, and a
  second lever is one more the director would have to move.

## Consequences

- No uniform added (`swimJoin.y`, unused before). At 0 the swimmers' branch is skipped:
  `SwimmersJoinHash` gives the phase tip's hashes.
- `SwimmerShapeTests`: at 1, swimmers in places curled one way turn that way round the axis
  0.020 rad a step against -0.002 for those curled the other way (65,536 particles).
- At Form Variety 0 the pass doesn't run: `FormVarietyHash` gives the tip's hashes.
  `FormVarietyTests`: at 1, rings held as squares swing four times round the axis 0.061 of
  their mean distance against 0.037 as circles (16,384 particles).
- Left: the strengths are first guesses; a still at 65,536 shows curled and hooked cells
  among straight streaks, not judged on the owner's moments; the rings' shapes barely read in a
  still at 16,384, the rings' turn doesn't answer, and the lattice's cells keep their bars.
