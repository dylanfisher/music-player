# 0540. Dense pockets of the flock go off in a chain

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

Item 4u of the plan asks for six impacts beside the comet, each with a place, a way and an
aftermath of its own, where the burst, the kick's wave and the compression act on the whole flock
from its middle. The first is for fills, rolls and breakbeats: a pocket a hit, each blast
squeezing the next, the last the largest. Rule 17 holds: only forces move a particle, each by a
strength of its own. The steer pass is full ([ADR 0505](0505-steer-kernels-without-the-idle-features-code.md)).

## Decision

**The flock's density says where** (`DensePockets`). In the step a pocket is asked for, a kernel
scores each cell of the density grid by how dense it is, and how much denser than what is round
it, times a draw for its block of cells. The first is off the middle, each next a hop of 0.25 to
1.1 body radii from the last and off all before it, and the eye's side of the body is likelier.
The best cell is kept in a small buffer that the next pass reads in the same step, so the CPU
reads nothing back.

**A pass of its own after the steer pushes** (`DetonationShaders`), and runs only during a chain:

- **Gather:** for 0.2 s the pocket's surroundings are drawn in, some faster than others.
- **Blast:** on the hit each particle is thrown out by its own strength, bent by noise and as far
  as a noise of its side lets it, so the front is lobed. About one in eight flies twice as fast.
  Each has its own limit of 0.75 to 1.35 body radii from the middle, or the thrown pile up on the
  flock's bound and show it as an arc.
- **Hollow:** a weaker push keeps the hole open, and lets it close over a second, over 2.3 s for
  the last. The flock's own forces close it.
- The push eases a speed toward a target, as the cannon's does, since the steer cuts any speed
  over the flock's pace each step. For a flock steered by halves it is the mean of two steps'.

**The director** (`DetonationCue`) starts a chain on three mapped fills in four, a roll's last bar,
or, mapped or not, five drums in two beats, four in a breakbeat. A known end is the last blast;
else 4 to 6 pockets go. The budget of answers sizes each, and the other drums' answers give way by
up to 0.75. None starts in calm music, in a build, before a drop, within two bars of a burst or a
comet, or while a takeover, a macro-event, a cannon or a split has the flock, and 6 to 14 bars pass
between two not mapped. The flock settles for 4 s after the last. A burst ends a chain.

**A phrase's comet is dropped during a chain.** Rule 3 has it on every phrase, but rule 8 allows no
impact on top of another. A snare barrage keeps its comets, and no chain starts in one.

The lever is Chain Detonation, default 1, and E fires a chain by hand.

## Alternatives considered

- **Drawn places** — rejected: a blast in thin space moves nothing, and drawn places look placed.
- **Reading the density back to choose on the CPU** — rejected: the place would be a frame or more
  late, and the flock has moved.
- **One radial impulse a blast** — rejected: the steer cuts it within a step, and its front is a
  smooth sphere.

## Consequences

- The first pocket starts to gather on the hit that starts the chain, so it blows on the next one.
- Buffers 26 to 28 are taken in the find's kernel, 26 and 27 in the kernel after the steer.
- Every range is a guess from stills of generated music, unjudged in motion.
