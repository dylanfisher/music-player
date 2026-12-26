# 0538. One wide canvas across displays, filled by forces

- **Date:** 2026-12-23
- **Status:** accepted, unseen on two displays; amends [ADR 0533](0533-a-window-on-every-display.md)

## Context

Across two displays the frame is about 3.4 wide to 1 high, and the flock was a ball one display
high on the seam. The owner: "we have a huge canvas that the particles can move across, and we
utilize both displays as if it were one", "stretch particles horizontally in interesting ways,
and one display isn't often blank". Four things held the ball: the bound's sphere, the grid's
guard at 1.6 radii, the density grid's cube, past which a particle reads the edge's cells, and the
pulls to the middle.

## Decision

**The flock's space is stretched along the screen's horizontal** (`WideCanvas`,
`WideCanvasShaders`). A place is mapped to that space by dividing its part along the horizontal by
the stretch, about 2.7 across two 16:9 displays. The bound, its band and outline, the guard and
every read of the grid go through the map, so the sphere and the cube reach over the canvas at no
more memory. The places, speeds and the picture stay the world's: only forces take a particle out
there. The grid's cells are longer along the width by the stretch.

- **Not a stretched ball.** In that space a composition's field ([ADR
  0525](0525-a-compositions-body-grows.md)) holds the body at all times: two slow waves along the
  width make one to three unequal masses that travel from side to side over 14 to 40 bars, the
  noise breaks them up, and streams in layers run along the width. Each look draws its own. A
  terrain, a landscape and the small flocks are stretched too; other shapes keep their form.
- **No empty display.** The count of lit cells on each half leans the field, and a push, toward a
  half under 0.35 lit. Since 2026-12-24 the lean goes on building, to 2.5 times
  as hard, toward a half that stays empty. Since 2026-12-26 the opening's throw is held for up to
  8 s while a half is under that, takes more of the body toward it, and raises the top speed
  as a burst's scatter does: the ball a play starts as is dense, dense particles crawl, and no
  push took them across. A field that opened with a gap in the middle was tried and dropped: it
  gave the empty side a point or two more and dimmed two of four runs.
- **Hits cross.** Two kicks in three enter at one end of the body. A drop throws each particle
  along the width by its own number.
- **The view** turns at 0.16 rad/s at most and takes no cut, since the body must turn with it. The
  beat's punch and the mirror's fold go.
- **In by aspect:** nothing to 16:9, all from 3 to 1, in over about 3 s with a throw along the
  width held meanwhile, out over about 8 s, times Wide Canvas.
- **Kernels of its own.** The wide code is compiled in by a macro into a second set, made when the
  window opens with two displays or a wide frame first asks, and swapped in while the share is 0.
  So a frame up to 16:9 runs the same kernels as before, to the instruction.

## Alternatives considered

- **A wider grid** — rejected: 2.7 times the cells for every field, and an atlas of another shape.
- **A flat body in the old grid, seen from nearer** — rejected: the shapes and hits, one radius in
  size, would no longer fit the height.
- **A stretch where particles are drawn, or a wider lens** — rejected by rule 17.
- **A branch in the kernels** — rejected: one that never runs still moved the rounding (ADR 0378).

## Consequences

- The first wide frames show the old ball until the kernels compile.
- Detail along the width is as much coarser as the stretch.
- Every range is a guess from stills of generated music.
