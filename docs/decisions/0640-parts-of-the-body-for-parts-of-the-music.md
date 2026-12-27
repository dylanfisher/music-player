# 0640. Parts of the body for parts of the music

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0629](0629-tempers-the-particles-hand-on.md)
  and [ADR 0635](0635-parts-claim-the-lead-and-the-bass-may.md)

## Context

The owner: "explore using various different areas/part of the particle shape to simulate different things, [and]
the bass can be simulated accordingly", and of a bass that may lead: "i want to make sure it doesn't overwhelm or
take over leading where it shouldn't" (plan entry 37). Until now the whole body was one stuff and answered every
push the same way, so a part could only show by a harder push. A trial by hand, two halves of one body given one
same push, showed the difference: the loose half was out and back in a quarter of a second, the heavy one swelled
from half a second on.

## Decision

**Each particle carries how far it hears the bass, the drums, a line and the voice, and what it hears is what it is
made of** (`Listening`, `ListeningField`). Nothing maps which area is where.

- **It is handed on.** A sixteenth of the flock a step takes on what those near it hear, the part most hear there the
  more, so areas form, drift with the flock and meet at an edge.
- **A part's claim is how much of the body it asks for** (`PartClaims`), three times as much for one that leads. One
  with less than it asks for wins more of its neighbors. A part that sounds and claims nothing still asks for a
  little, and one squeezed out comes up again in uneven patches. So the bass leads by having most of the body, and
  isn't pushed harder.
- **Stiffness, mass, damping, and how fast and far a push goes, are mixed by what a particle hears.** Each push is a
  force where it lands for as long as it sounds, and the particle moves as a damped weight on a spring would.
- **A drum's push is felt across the body,** a third as far by those that hear another part. A bass, a line or a voice is
  felt in its own area and hardly past it; a bass that leads moves the rest somewhat.
- **A note spends the same force on a small area as on a large one,** so it moves the small one farther. How far and how late
  each particle goes is mostly by its place, so neighbors stay together and edges stay sharp.
- **The bass note's own heave (ADR 0542) gives way only where the bass is heard,** by up to 0.75 for a particle that
  hears nothing else, from 0.15 s to 0.45 s after the note, when its area's slower answer has come. So the bass moves the
  body about as far as at 0 at first, and farther after.

The lever is Listening Areas, default 1. At 0 nothing is stepped, runs or is made, and the bass's heave is whole.
The steer's kernels aren't touched: the push is one of the passes after the steer. Others may read each particle's mark (`.hearing`, 8 bits a part) and the grid (`ListeningField.gridIndex`).

## Alternatives considered

- **Areas by place on the body,** as `BassNotes` has its lumps — rejected: a map of what goes where reads as a diagram,
  and stands still while the flock moves.
- **In the free bits of the temper's mark** — rejected: Shoaling took them, and the body's particles, most of what
  listens, have no temper.
- **A drums area that rings** (damping 0.2) — tried: stepped by halves, its way back at 130 ms outran the kick itself,
  so the kick stood out less than at 0. At 0.55 it stands out more than at 0, whole and by halves.
- **The heave cut to a quarter over the whole body** — tried: where the bass has 15% of the body, it moved less than
  at 0.
- **Each particle its own share and wait** — tried: a bass that led opened the body into a hazy ring.
- **By claims alone** — tried: a line had 92 to 100% of the body on a track whose drums claim nothing.
- **A spring kept for each particle** — rejected: it needs its rest place, which the form, the flow and the sort all
  move. The push is worked out from its age instead, so nothing is kept but the mark.

## Consequences

- 4 bytes a particle, and a grid of 48 cells a side with its votes, about 2.7 MB, made when first used.
- The cost isn't timed on `mbp2021`. The pass reads every living push for each particle, 8 at most.
- The four stuffs are set by eye on three songs. They are the values to tune when one area shows too much or too
  little.
