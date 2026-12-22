# 0469. A flock at its transition: Local Order and Flock Order

- **Date:** 2026-12-20
- **Status:** accepted, built off by default (Local order 0, Flock order 0) for the owner to try
- **Flock Order's default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture, and Local
  Order stays 0.

## Context

Almost every lever is one number for the whole flock, so the flock is in one state
everywhere. The owner liked bodies that form, merge and split (round 5, plan entry 6), in
frames where the alignment was far above the panel's 0.09. The Local Order spike measured that
at the panel's alignment the flock never orders at any noise: the transition between a stream
and a boil exists only from an alignment of about 8, and only there does a local rule decide
which side a patch falls on.

## Decision

**Local order** (Flock, -2 to 2, 0): each particle's noise scaled by how well its cell agrees
on a heading, read from the density grid the steer already samples, no new pass. Over 0 an
ordered patch gets more noise and a loose one less; under 0 the reverse. **Test scenes** in
the panel's Actions (Bare Field, Flock and Noise, Flow Alone) load over the defaults as a
preset does, keeping the structural values but the audio, with the director, audio, orbs'
forces and orbit off and each particle coloured by its heading.

**The transition, measured** (`FlockTransition`, from `FlockTransitionTable`): the noise at
which the Flock and Noise scene's cells score 0.5, one bisection of six 600-frame runs a point.

| alignment | 32,768 | 262,144 | 32,768, flow | 262,144, flow |
|---|---|---|---|---|
| 2 | 0.031 | 0.059 | 0.147 | 0.160 |
| 8 | 0.174 | 0.223 | 0.263 | 0.286 |
| 30 | 0.554 | 0.711 | 0.602 | 0.772 |

Read between points on a log scale of alignment and count, straight in the flow (0 to its
default 1.512), held at the ends, and falling to 0 under alignment 2.

**Flock order** (Flock, 0 to 1, 0), in the renderer after the swarm's values (`FlockOrder`):
the steer's alignment is moved the lever's share of the way up to 8, before the mood's
multiplier, and its noise the lever's share of the way to the table's noise for the
resulting alignment times the mood's share of the transition (`SwarmPhysics`' noise, 1 at it),
which is held to 0.6 to 1.6. A noise of 0 stays 0. Only the steer's two numbers change; the
flock's own forces do the rest (rule 17).

**The director** (rule 7) moves Local order only under Flock order: the mood sets -1 to 1
(build -1, drop 0, main 0.3, breakdown 0.8, calm 1), widened under 0 by hardness to -2 and
over 0 by calm to 2, eased over two beats; the panel's value is moved the lever's share of
the way to it, and the row's marker shows it. Flock order itself is the owner's to set while
he tries it, so the director leaves it fixed.

## Alternatives considered

- **Raise the looks' alignment and make the moods' noise of 1 the measured transition by
  default** (entry 6, step 3 as planned): it changes every track's picture before the owner
  has seen it. The lever does the same and can become the default.
- **The cap's place**: without it a build (noise share 0.15 at six times the alignment) locks
  the flock into one stream and a breakdown (2.5) boils past the transition.
- **Lifting in the steer kernel**: a branch there can change rounding at 0 (ADR 0378); the
  uniforms are moved in Swift and the kernel is unchanged.

## Consequences

- At Flock order 0 the uniforms are those of before: `BoundOutlineHash` (16k particles, 600
  directed frames, calm and hard) matched the phase tip bit for bit.
- With Flock order at 1 by default, `hardTechnoStaysTightWithoutCollapsing` (22 cases) and
  `SphereGiveTests` passed: the cap is `FlockOrder.shares` and `FlockOrder.alignment`.
- At the panel's alignment the Flock and Noise scene's cells score 0.16 (spread 0.07) at 0
  and 0.48 (spread 0.17) at 1.
- The Swarm Jitter and Alignment rows' markers don't show the lifted values.
- Measured with the director off, at Force Scale 1, on one Mac; the app's 2M tier reads the
  262,144 row. With the flow on, the cells read as ordered by the current, so the flow's rows
  are higher; order against the flow (entry 6, step 4) is ADR 0480.

2026-12-21: at the new default the cells look's order read 0.52 in `hardTechnoStaysTight…`
(the band is 0.6 to 0.95) and 0.66 now. The cells look sets a noise of 0.05 to 0.3 so each cell
streams (ADR 0275), and the lever's transition noise is higher. The lever gives way by the cells
look's weight, with the foam share (ADR 0470), so on the cells look it leaves the look's own
noise and alignment.

2026-12-22 (plan entry 17): a drop's lead-in, the quietest moment and the drums' dropout scaled
only the directed noise, which the lever replaces, so none of the three reached the steer at
Flock Order 1. `Direction.scaleNoise` now scales the mood's share with it. The cap holds after
them, so what an answer adds depends on the mood it lands in. The noise against the
transition's, each answer at its fullest over none (all were 1):

| mood | build or stop | quietest | drums out |
|---|---|---|---|
| main (1) | 0.60 | 0.60 | 1.60 |
| drop (0.6) | 1 | 1 | 2.00 |
| breakdown (2.5) | 0.38 | 0.78 | 1 |
| build (0.15) | 1 | 1 | 1 |
| calm (1.6) | 0.38 | 0.50 | 1 |

Asked for were 0.1, 0.5 and 2. The arc's roughness (`ArcAnswer`, up to 0.3 of the noise either
way, for a whole track) had the same fault and goes through `scaleNoise` too since the same day,
once at any Flock Order: a rough track's main part boils 1.3 times the transition's noise and a
smooth one's 0.7. A drop, already at the cap's 0.6, can only be roughened, and a calm part or a
breakdown, at its 1.6, only smoothed.
