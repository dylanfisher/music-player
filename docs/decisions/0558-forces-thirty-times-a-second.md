# 0558. Forces thirty times a second, a part of the flock at a time

- **Date:** 2026-12-24
- **Status:** accepted; amended the same day, below

## Context

At 2M particles on an M1 Max at 3456x2234, forces by halves (ADR 0536) still took three fifths of a
hard frame: the steer 2.1 ms, the passes after it 2.0, swimmers and the list 0.4. Drawing took 2.2,
the density's splat 0.4, the rest 0.3. Forces cost what their instructions cost. Each new
pass on a hit adds 0.3 to 1.2 ms, and at 60 Hz nothing was saved.

## Decision

- **The flock steps in as many parts as fit in 1/30 s** (`HalfSteer.parts`): four at 120 Hz, two at
  60, whole at 30. Each step steers one part with the seconds of a whole turn; `packFlock` moves the
  others on at their velocity. A push given as a step's acceleration is the mean over the turn.
- The density grid's shift (ADR 0277) is spread so that each part sees shifts as even as a whole
  flock's: taken every fourth, the old ones left rows.
- **The crowd's balance, cohesion and separation, still acts on every particle every step.** It is
  stiff over a few cells: over a whole turn at once it overshot into knots in rows along the grid.
  `packFlock` gives it to the parts that move on (`balanced`), 0.05 ms. Where a shape, a
  macro-event, the mirror, a mingle or a held region has a say in it, a part takes it at its turn,
  from the density halfway through.
- Still only at 1M particles or more.

`PassTablePerfTests`, 120 frames, mean / p95 / worst in ms, the middle of three runs in turn at
120 Hz, one run at 60:

| look | 120 Hz, halves | 120 Hz, now | 60 Hz, whole | 60 Hz, now |
|---|---|---|---|---|
| hard | 7.3 / 8.7 / 8.9 | 5.4 / 6.6 / 8.8 | 10.5 / 12.0 / 12.3 | 7.0 / 7.7 / 8.1 |
| calm | 5.6 / 5.9 / 5.9 | 4.8 / 5.1 / 5.2 | 7.1 / 7.5 / 7.5 | 5.6 / 6.0 / 6.0 |
| busy sphere | 7.8 / 8.7 / 13.8 | 5.8 / 6.9 / 11.0 | 11.5 / 13.3 / 18.6 | 7.7 / 8.6 / 13.4 |
| helix | 7.2 / 8.0 / 8.3 | 5.4 / 6.0 / 6.2 | 10.6 / 12.1 / 12.4 | 7.1 / 7.9 / 8.3 |
| cells | 6.4 / 7.2 / 12.8 | 5.0 / 5.5 / 11.2 | 9.1 / 10.0 / 14.8 | 6.4 / 7.0 / 11.9 |

## Alternatives considered

- **Eight parts at 120 Hz** — rejected: hard 4.6 / 5.3 / 6.3, but the last part would feel a hit
  58 ms late, where the fourth part of four feels it after 25 (16.7 at 60 Hz).
- **A quarter of each half steered, the others following** — rejected: hard 6.6 / 7.8 / 8.2 with
  every fourth a guide, and strands went soft: at 1 s the flock filled 43% more cells.
- **Skipping blocks whose forces change little** — rejected: hard 6.1 / 8.5 at an error of three
  pixels. The steps after a sort and a hit can't skip, so p95 stayed.
- **Reading the density at a random place in the cell** — rejected: the rows grew stronger.
- **Only the hold field's levels that are read** — rejected: no difference in the mean.

## Consequences

Against a flock stepped whole each step, over 5 s of hard music, the radius is within 1%, the median
speed within 9% and mostly 2, the light within 5% but at 2 s, dim, where it is 13% up. Knots still
stand in rows along the grid now and then, as they do by halves. Over a song the runs part: a
minute in, at an arrival, the flock went 37% faster and 5% narrower for a second. A pass whose lane keeps only the
last step's push gives a part up to two steps' too much or too little at a jump; an eased push hides
it. A push that gives each step its own share belongs in `joined`. Below 1M particles nothing
changes.

## Amendment, 2026-12-24

The owner, the day after: the drums and impacts "aren't hitting as hard as they were earlier". The
director asked for the same kicks. At 120 Hz and 2M the fast particles' speed after a kick peaked 17 ms
later and fell slower: over its trough 1.10 to 1.29 times by halves, 1.06 to 1.22 by four parts. For
0.08 s after a kick, a snare, a comet or a burst starts, a turn is now 1/60 s (`HalfSteer.hitTurn`),
which gives 1.09 to 1.28.
Since ADR 0586 most kicks and snares leave the turns as they are and push each part between them.
