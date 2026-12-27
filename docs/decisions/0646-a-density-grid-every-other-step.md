# 0646. Fill the density grid in every other step on a fast display

- **Date:** 2026-12-26
- **Status:** accepted; amends [ADR 0252](0252-light-that-holds.md) and
  [ADR 0277](0277-moving-the-density-grid.md)

## Context

The density grid, its slope and the species' grid were made anew in every step: about 0.4 ms of a frame of
4 million particles on an M1 Max. ADR 0252 found that filling the grid every second or fourth step made the
whole frame's light pulse, so it has been filled every step since. That was when every particle steered in
every step. Since ADR 0536 a flock of a million or more steps in parts, so at 120 Hz a particle reads the
grid once in 6 to 8 steps, or once in 2 in a hit.

## Decision

On a display of more than 90 Hz a flock that steps in parts has its grids filled in every other step
(`GridTurns`). What else runs at times takes the steps between: the pigments, the tempers and what the
particles hear are all handed on in those (`HandingTurns`), and the picture's white is counted in one of
them (`WhiteCount`). So neither kind of step does the work of both.

- The grid's shift is the one it was filled with. The shifts still go on by one each step, so each part
  still finds the grid moved by the same between two of its turns, as ADR 0277 needs.
- A step that sorts the particles as it fills, or that changes how many are drawn, the sample or whether
  there are species, fills it whatever its turn.
- A frame that steps no time, a flock that steps whole and a slower display fill it every time.

## Alternatives considered

- **Every fourth step** — a hit's parts step every second one and would read a grid 25 ms old.
- **The pigments in one kind of step and the tempers in the other**, as before: the fill then shares its
  step with the pigments, and the slow frames gain less.

## Consequences

- At 4 million, 3456x2234 on an M1 Max, three runs of 20 s of three songs, by turns with the old way: the
  mean fell by 0.17 to 0.28 ms in "One More Time", 0.13 to 0.15 in Beethoven's op. 74 and 0.20 to 0.28 in
  "Louder", of 4.7 to 5.9 ms. The 95th percentile fell in eight of the nine, by up to 0.39, and rose by
  0.11 in one.
- The picture is as it was: over 20 s of each song, twice each way, its light, its share near white, and the
  flock's speed and density differ no more than two runs of the same way do. At the 40 biggest hits of "Louder" and
  "One More Time" the light rises as far and as soon, four runs each way.
- The whole frame's light does move with the turns, by 0.1 to 0.5% from each frame to the next in the
  near-still scenes of `StrobeTests`, where it was 0.02 to 0.06%. The likely cause is the crowd's
  balance, which acts in every step and pushes twice by one grid. That is a flicker at 60 Hz, or 45 at the
  least, where an eye needs a change many times larger to see one. Averaged over every two frames, 0.01
  to 0.03% is left. The test now holds that under 0.1%, so a slower pulse still fails, and the change from
  frame to frame under 1%.
