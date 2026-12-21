# 0462. A bound that is not always a sphere

- **Date:** 2026-12-20
- **Status:** accepted, built off by default (Bound outline 0) for the owner to try live
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

Wormhole 4:17 (2026-12-17): "mostly trapped inside hte sphere, like a fish bowl ... it would
also be nice if this scene was in a more organic shape, not just the obvious sphere all the
time. sometimes is ok". The glass is the bound's spring: its band (ADR 0346) softens the wall
only for a flock faster than the spring holds, so on calm music free particles pile on one
round rim. Three Self-held tries on `bowl-fix` kept the rim or traded it for a dimmer halo.

## Decision

On calm music each showing whose bound has a band draws an outline (`BoundOutline`): an
ellipsoid of the sphere's volume, its long axis 20 to 50% longer and turning at 0.02 to 0.05
rad/s about a drawn pivot, its radius moved in and out by up to 8 to 18% by three low waves
whose phases drift at their own rates, so the outline changes shape without turning as one.
A pass after the steer takes back the sphere's spring the steer gave each particle and gives
it the outline's, whose wall is the sphere's scaled by that radius in the particle's way from
the bound's centre, and adds a band over that wall that bleeds a calm flock's outward speed as
the steer's band (ADR 0346) does a fast one's, so the wall is a falloff the particles thin out
over. The grid's guard and the spring still hold every particle.

**The director** (rule 7): the amount is Bound outline times the calm's share, none under a
calm of 0.25 and whole from 0.65, eased over a showing (4 s) and again by the renderer's
follow. Hard music and the one showing in ten that keeps the hard wall keep the sphere. The
stretch and lobes are drawn per showing from the track's seed. The panel row's marker is the
amount (`Direction.value(of:)`).

**Lever:** Bound outline, 0 to 1, look group, default 0.

## Alternatives considered

- **A self-held flock with no sphere** (`bowl-fix`, three tries): kept the rim or dimmed it.
- **A factor on the wall in the steer kernel**, behind a uniform's early-out, as the earlier
  branch (61bc3741) built it: on the phase tip that never-taken branch changed the calm
  run's positions by frame 600 (ADR 0378), and as a helper after the wall, or not inlined,
  too. A function-constant twin of every steer kernel would double the compiles.
- **The outline's band on the sphere's wall**: the band's turn-back radius would pull the
  long axis back inside the sphere.

## Consequences

- At 0, and with the director off, every lane is 0 and the pass doesn't run.
  `BoundOutlineHash` (16k particles, 600 directed frames on calm and on hard music, every
  position and light, every 50 frames) matched the phase tip bit for bit.
- The pass corrects the velocity a frame after the steer's spring, outside the steer's soft
  speed limits; it reads and writes a position and a velocity a particle while it runs.
- In the wiring test (20k particles, 24 s of the generated calm signal) the flock's extent
  along the outline's axis over its extent across rose from 0.90 to 1.02.
- The outline's long axis reaches about 1.8 of the sphere's radius, so the camera, which
  frames the reach, may stand back on an outlined showing.
- Not judged on the corpus (out of a builder's reach) nor at the owner's moments: Billie
  Jean 290 to 293 s, Beethoven 180 and 262 s, One More Time 178 s. Fog and lit share there
  are unmeasured.

2026-12-20: with Density Drag the outline tipped `pausesAcrossSeedsDoNotCollapseIntoClumps` to
7 of 20 seeds clumped (the bound is 6) at the new default; either alone at 0 passed. In a rest
the amount now gives way by the rest's depth (`IdleSleep.apply`), as Density Drag's does.
