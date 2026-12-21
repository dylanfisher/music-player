# 0477. Density Drag: a dense body slow, lone particles fast

- **Date:** 2026-12-20
- **Status:** accepted, built off by default (Density drag 0) for the owner to try
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

Round 5 (plan entry 6's maybe, and "speeds far apart"): the owner liked "some pixels barely
moving, others moving very fast", and asked for "slowing down some max values while allowing
individual pixels and smaller sections to move quickly, but the overall dense shapes move
slowly ... especially if we use scatters and explosions in faster music". Speed Spread
(ADR 0464) spreads speeds by each particle's own number, so a slow particle and a fast one
sit side by side anywhere in the body; nothing tied a particle's speed to where it is.

## Decision

**Density drag** (Flock, 0 to 1, 0): the steer kernel scales a particle's top and lowest
speed by the density it already reads from the grid for its cohesion and separation
(`DensityDrag`). The grid's density is 1 where the flock spread evenly through the sphere
would be, at any count. Over the lever's share: in a cell under 0.5 the factor is 1.5, so a
lone particle or a thrown piece flies past the panel's top speed; it falls smoothly to 0.3 in
a cell over 2.5, so a dense body moves at under a third. A piece thrown out of the body
speeds up as its cell empties and slows as it rejoins. The factor scales the same
`speedFactor` the macro events' traits already scale, so a hit's, a kick's and a snare's
added speed still adds on top. Under the soft limits a lower top also lowers how much a push
along the velocity speeds a particle (`turnAndSpeed`), so a dense body is heavier, not only
capped. No new grid read, no new pass (rule 9); only the step's speeds change (rule 17).

**The director** (rule 7) moves it as a spec row of `ParameterOrchestrator`: hard music
wanders from about the panel's value up to the range's top and a drop lifts it, calm music
keeps it at 0.3 to 0.6 of the panel's, so a calm body is less dragged. At the panel's 0 the
row stays 0.

## Alternatives considered

- **A pass after the steer that scales each velocity by its cell's density**: the step that
  already moved the particle would integrate the old speed, and a rise past the top would be
  clipped again by the next step's clamp, so lone particles couldn't fly faster.
- **A drag (a force against the velocity) rising with density, the top left alone**: a
  kick's or a hit's speed would also be dragged out of a dense body at once, where the owner
  wants the explosions; scaling the top leaves the hit's added speed whole.
- **The density over the settling density (Crowd Density, 6)**, as the cohesion reads it: on
  generated hard music at 16k particles nine tenths of the flock read under 2.3, so every
  cell counted as sparse and the lever only sped the flock up.
- **A second, wider density sample (a mip)** to read a body's size rather than its cell:
  another texture read per particle, for a difference not yet seen.

## Consequences

- At Density drag 0 the kernel's factor is exactly 1: `BoundOutlineHash` (16k particles,
  600 directed frames, calm and hard) matched the phase tip bit for bit.
- On generated hard music at 16k particles, the director off, the sparsest quarter's mean
  speed over the densest quarter's is 1.09 at 0 and 2.28 at 1 (`DensityDragTests`); the
  densest tenth's density rises from 2.3 to 4.7, so slowed cells gather into clumps.
- A new uniform, `FlockUniforms.densityDrag`; the factor's numbers are `DensityDrag`'s.
- The factor follows the cell's density, not a body's: a thin strand inside a dense body
  reads as sparse. The frame time at 2M particles is unmeasured; the change is one
  smoothstep per particle.

2026-12-20: at the new default `pausesAcrossSeedsDoNotCollapseIntoClumps` counted 7 of 20 seeds
clumped against the bound of 6, and 6 with Density Drag at 0: it slows the particles in the
dense cells, and in a rest that gathers the clumps the rest's spread keeps open. It now gives
way by the rest's depth (`IdleSleep.apply`), so a whole rest takes it to 0; awake it is as
before. Bound Outline gives way the same way (ADR 0462).
