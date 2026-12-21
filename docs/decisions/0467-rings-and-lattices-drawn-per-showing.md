# 0467. Rings and lattices drawn per showing

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

Round 5 asked for more kinds of rings and lattices: rings whose "number of rings, size,
strength" are "not uniform" (Bring The Voodoo Down 1:01), "each separate ring could be affected
in different ways" (News Selection 0:35), and a lattice whose rows and columns are "quite big
or quite small", varying "within the same scene" and "in length" (Gravitational Arch 6:12).
The owner's rule of 2026-12-12 says a shape's defining quantities are drawn per showing and
moved by the music. Under the Form and Field lever the rings sat a spacing apart, every ring
alike, and the lattice's lines at that spacing on three axes, every line alike and endless.

## Decision

Form Variety, 0 to 1, default 0, takes the rings and the lattice from even to a showing's draw
(`FormVariety`). From the showing's number (`FormationMeasures.seed`) it draws the rings'
spacing out from the axis (0.7 to 1.6 times), a count of 3 to 8 rings (those past it keep a
tenth of their pull), and for each ring an offset off its even radius, a strength and a
thickness inside which it doesn't pull; and the lattice's cell, quite small (0.55 to 0.8) or
quite big (1.4 to 2), and the ranges each bar draws its width and length from, by a hash of
the bar. A bar's width breathes with the music's level. A kick pushes one or two rings out
from the axis and a snare one to three along it, chosen per hit from the showing's own
stream, falling off over 0.3 s. The director moves the lever (a little less on calm music,
more in a build and a drop).

It is a force in a pass of its own after the steer, as Ring Spread's is: the formations'
spring toward the drawn places less its pull toward the even ones, plus the hits' pushes. At
0 the pass doesn't run, and a GPU position hash of the rings and the lattice over 400 frames
(`FormVarietyHash`) matches the phase tip bit for bit. The pinned and rebuilt steer kernels
are untouched, so both get the same terms. Ring Spread's frame code moved into a shared
function (`oneBodyFrameOf`) the two passes use; its hash also matches.

## Alternatives considered

- **The terms inside `oneBodyFormation`** — rejected: a branch that never runs in the steer
  kernel moves the formations' rounding (ADR 0378).
- **Per-ring values hashed in the shader** — rejected for the rings: drawn in Swift they are
  one draw a test can read; the lattice's bars are unbounded, so they are hashed.
- **Squares, rectangles and lines in place of rings** (Bring The Voodoo Down) — left for a
  later pass: they change what a ring is, not its quantities.

## Consequences

The ring and bar sets add up with Ring Spread's widened places: both are differences from the
even rings, so with both up a ring sits at its widened place moved by its drawn offset. The
lattice's change uses the formations' stiffness and not the far-side loss or the bend, so a
bar's width and length are approximate where those are strong. Left: rings of other shapes,
rings that answer each other, and the owner's look at the lever on real music.
