# 0629. Tempers the particles hand on

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0588](0588-color-the-particles-hand-on.md),
  [ADR 0622](0622-marks-that-move-with-the-particles.md) and [ADR 0603](0603-flocks-of-their-own.md)

## Context

The owner asked for "more interesting and emergent and varied sub-flocks [...] (no limit, just emergent)
flocks that behave similar to the main flock. but rather than just a single focused flock there are many"
(plan entry 28). Two moods in one flock by place had hardly shown (entry 4aa A), since the forms held the
picture, and Populations (ADR 0457) made three round balls.

## Decision

**A particle carries a temper, 4 bytes in `ParticleMarks`: the body's, or a way of its own** (`Tempers`,
`TemperField`). A way is a point on a sphere: tight over loose, fast over slow, and which way it turns.

- **They hand it on.** On a step a sixteenth of the flock, by its turn, adds itself to a grid of 48 cells
  a side, 2.9 radii out, and leaves its temper there by lot; then it looks at a cell beside it and may take
  on what it finds, the likelier the more there are like that.
- **Likeness is one product.** A cell holds the sum of the tempers in it, so how like a place is to a
  particle is that sum against its own temper. There may be any number of tempers, and nothing holds a
  list, a count or a center.
- **The form lets go.** One with a temper of its own leaves the steer's list (`PackedFlock`) and steps in
  `temperParticles`: toward the like, off the body and the unlike, in line with those round it, at its
  temper's pace and turn. Nothing of the form, the bound or the orbs reaches it. One place in the shaders
  says so, `formLetsGo`, by the particle's mark alone, all or nothing.
- **How much may be out is a leaning** of the track, the look and the part, from none to 70%. The body gives way
  less the nearer the flock is to it, and past it takes back what comes near. One with none like it round it
  drifts home, and only near the body can it be the body's again.
- **Soft music keeps its body.** How soft it is goes by how quiet the part is, less on hard music, or by calm if
  that is more: a Scarlatti sonata reads 0.19 calm, and at 60% out its few soft forms went to threads. There at
  most 19% may leave, by fewer and wider gifts, and a flock is thin and wide with hardly a strand.
- **The music feeds it.** Time and the kicks and snares build up to a new temper for one uneven place, most
  of them small, round one of the body's particles picked by lot, and no more of the body than may still go.

The lever is Many Flocks, default 1. At 0 nothing runs, nothing is made, and `packFlock` lists as before.

**What others may read:** the tempers (`ParticleMarks`, `.temper`), and on the steer's encoder the textures
`TemperField.likeIndex` (the tempers' sum, and the body's density in w) and `goingIndex` (the flocks' summed
velocity, and their density in w), in the density an even body would have. **What it reads:** the
music's pushes and light as the body does, by the same functions, a build's rise and a drop's release too.

## Alternatives considered

- **Four kinds, as the pigments have** — rejected: a count, and flocks far apart would be alike by accident.
- **A mean of the neighbors' tempers** — rejected as for the colors: all of them turn to one.
- **The steer with a weight on its form** — rejected: it moves the rounding at 0, and the steer is full (ADR 0505).
- **The pigments' own pass** — not shared: their grid ends at the old edge, where the flocks go past it. The
  turns are shared (`pigmentTurns`).

## Consequences

- 8 bytes a particle, the mark and the list, and about 6 MB for the grid, made when it first runs.
- Free for others: 9 bits of the mark, kept by the hand-on, and four numbers of the lanes. A pass that sets
  them for the whole flock can go with the sixteenth that votes, but at Many Flocks 0 none of it runs.
- Swimmers and those called into the larger world take on no temper, so a look whose body swims has few flocks.
- The count of the body's cells (ADR 0246) is divided by the share that stayed, from the lengths of the two
  lists, before the clump line is held against it. Without that a body its flocks had left read as a clump,
  and on hard techno at one seed the director threw 11 comets in 150 s to loosen it.
- The camera doesn't see them past the first grid, as with ADR 0603, whose 24 may go if these are enough.
- A flock's bass, line and drums are the body's: a temper doesn't lean to one yet (entry 28 C).
