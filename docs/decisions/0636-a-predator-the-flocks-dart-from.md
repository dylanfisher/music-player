# 0636. A predator the flocks dart from

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0629](0629-tempers-the-particles-hand-on.md)

## Context

The owner: "faster and harder songs can emerge with faster and more extreme shoaling and darting of shapes.
i imagine at a drop or a series of heavy kicks it's like the shoal darting from predators" (plan entry 27).
A first trial, in the one dense body, was a push outward: the whole body stood open at once as spiky balls,
and nothing closed behind the front. Since ADR 0629 there are flocks apart from each other and from the
body, with no form to pull them back.

## Decision

**An unseen predator lives among the flocks that have parted from the body, and they turn from it**
(`Shoaling`, `ShoalField`). The body isn't touched.

- **It is no cue.** Heavy kicks and snares give it energy by their weight and by how hard the music is, and
  it tires in 2 s. Its energy is how fast it goes, how strong the fright is and how far that runs. A hit also makes
  it lunge for 0.16 s: faster, and frightening farther. Calm or soft music gives it nothing.
- **It goes for the densest cell near it** that hasn't just fled, and turns by 3 radians a second at the most, so it runs
  on through a flock and comes round.
- **The fright is on the tempers' grid,** a cell each a heading, a strength and the seconds since. A cell takes
  it from those beside it after a wait by the distance, sooner and with less loss where a flock is dense,
  and takes none again for 1.15 s. So it crosses a flock once, at about 1.7 body radii a second.
- **A particle turns, it isn't pushed.** Its way turns to its cell's by a bounded rate and it speeds up for
  0.2 s, then it turns back in to those like it for 0.45 s, less the denser they are. 12% take no fright.
- **It carries the time since itself,** in seven of the nine free bits over its temper: at its pace it outruns
  the fright, and read by its place alone it stopped as soon as it did.

The lever is Shoaling, default 1. At 0, and with Many Flocks at 0, nothing is fed, runs or is made. The turn is a pass
of its own after `temperParticles`, so that kernel keeps its rounding.

**What others may read:** the fright, `ShoalField.beforeIndex`, while it runs, and each particle's time since,
bits 23 to 29 of its temper's mark, 0 for none and else 1 more than sixtieths of a second. The last two bits hold how shaken it left them
([ADR 0638](0638-the-shaken-hold-to-what-is-near.md)).

## Alternatives considered

- **A push off the predator's path** — rejected in the first trial: it reads as a blast.
- **Each particle its own stray and pace** — tried by hand: a flock turned to haze. They now differ by little, and
  the fronts of the cells are uneven instead.
- **The body too** — not done: its forms pull back faster than a front crosses it.
- **Energy on the panel's marker** — left out, as for Light Drain: it steps with each hit.

## Consequences

- With few flocks out there is little to see, and how many there are is Many Flocks' leaning, not this one's.
- Two grids of 48 cells a side, 1.8 MB, made when it is first fed.
- Not timed on `mbp2021`. While it lives it runs one pass over the grid, whose empty cells return at once, and one over
  the flocks' own list.
