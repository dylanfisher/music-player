# 0277. Moving the density grid a fraction of a cell each step

- **Date:** 2026-12-10
- **Status:** accepted

## Context

A dense, slow free flock packed itself into a lattice of knots, one a grid cell. A particle's
count moves to the next cell of the density grid only when it crosses a face, so separation
sees nothing finer than a cell and every position inside one is held the same; the trilinear
read of the gradient then holds the crowd at fixed places in each cell. A look that keeps the
free flock dense and slow, such as the cells look (ADR 0275), would make the lattice common.

## Decision

The density grid moves by a new fraction of a cell each step, `FlockUniforms.gridShift`, the
three-dimensional golden ratio's steps, whose fractions cover a cell evenly in any run of
steps. Over a few steps every place in a cell is seen alike, so knots form where the flock
puts them. A step of zero keeps the shift, so a redraw changes nothing.

The moved grid is the splat's, and so the density, its gradient, the curl and the species'
forces made from it, which the steer pass reads at a point's moved cell. The slime and wave
grids, which carry state from step to step, keep their places. Where the two kinds meet, each
reads the other at its own place:

- the slime and the waves read a cell's density from the moved grid's cell nearest it, the
  index plus the shift, rounded, and the lightning's search for the densest cell with them;
- the occupancy count takes a moved cell's center from its index less the shift.

Read at the same index, a moved cell's density would sit about half a cell up the diagonal
from where its particles are, and the slime, which the flock follows, would draw it that way.

## Consequences

- On a dense slow flock of 32,768 particles after 5 s, the positions' amplitude at a period of
  one cell, over the mean at nearby periods, went from 4.4 to 1.1.
- At 1M particles the steer and splat passes' times were unchanged within the run-to-run
  noise. The particles are still sorted by their unmoved cell, so a sorted run can span up to
  eight moved cells.
