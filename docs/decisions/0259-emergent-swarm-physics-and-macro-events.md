# 0259. Emergent swarm physics, escaping cells, planetary gravity and rare macro-events

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99t. The flock's motion came from alignment, the orbs' pushes and pulls and the
formations. It had no disorder that follows the music, no waves, no memory of where particles
had been, no dense clumps that left on their own, and no moments when the whole flock acts as
one. The new effects add no per-particle state: the buffers stay the 2M-particle layout of
ADR 0244. What a particle needs it derives from its number (`stored.w`) or reads from the
64-cube grid.

## Decision

Each effect has a tune, a panel row, help text and a uniform that is 0 when it is off. At
weight 0 its texture is never made and its pass never runs; the steer kernel pays a branch.

### Order and disorder (`SwarmPhysics`)

A mood per frame from the section kind (the song plan, else the live cues): main, drop,
breakdown, build or calm. Each mood has a target for the noise, the alignment, the slime's
seconds and strength, the cells' and the gravity's share. Main sits near the transition and
wanders by 35% on a 23 s sine; a breakdown goes toward chaos (noise 2.5, alignment 0.4); a
build goes toward order (noise 0.15, alignment 6) so the drop snaps. Moods ease over two
beats. Noise is a random direction that changes 60 times a second, at 0.8 of the top speed
times the Swarm Jitter tune.

### Kick ripples and excitation waves

Each orb tracks the age and size of its last onset (`Orb.ripple`). With Kick Ripples a kick
reaches a particle `distance / Ripple Speed` seconds after the onset, so it travels out from
the orb; the kick's reach widens by 50% of the tune. The excitation waves are an excitable
medium in the grid's `swarmField` kernel: excitation, rest and slime are three channels of a
ping-ponged texture. A front passes only through cells that are dense (an all-or-none
threshold on the neighbors' excitation) and rested, so it stops at a gap and never runs back
over what it just crossed. Orbs seed it at an onset. A front pushes along its way and lights
what it passes.

### Slime trails

The slime is the density's decaying integral: it keeps a share per step set by the mood's
seconds (long in calm, 0.8 s in a drop) and adds the density up to a cap. Particles climb its
slope, toward the veins. It is per cell, so it costs the same at 100k and 2M particles.

### Escaping, branching and exploding cells

A cell past the settling density (Crowd Density) swims off along its mean velocity, bent
outward; half of the particles, by their number, turn aside to branch; a cell past twice the
density bursts, and what it lights joins the hit that raises the top speed.

### Planetary gravity and Saturn rings

Each orb pulls a particle in (falling with distance), holds it to the speed of a circle about
the orb's axis, flattens it toward the equator and draws it to the nearest of a few rings,
the first at 3 radii. Strongest in a breakdown (1.0) and gentler in calm (0.15), with flatten,
ring pull, and velocity damping scaled by the orb's strength and eased back when calm haze fills
the frame so it never crushes calm haze onto the orbs (`theLitShareHoldsOnACalmSignal` runs and
passes with the swarm at defaults).

### Multi-species particle life

Three species by `fract(number * 3571)`. A second splat of species into a 3-tall atlas gives
each a force from the others, as a chase matrix (A chases B chases C chases A, with a self
pull), driven by the bands, and shifts each species' hue while active. Default is 0.5, gated by
the director to busy sections (`main`/`drop`) with distinct energy across low/mid/high bands on
Apple GPUs (`supportsFamily(.apple1)`), and held at 0 on non-Apple GPUs until the hardware
checkpoint. At weight 0 it skips all passes and shader branches. Measurements are below.

### Macro-events (`MacroEvents`)

Rare: a sphere, a block, a split into daughter spheres, or a self-aligned grid of dense
shapes. The flock gathers (8 beats, 16 for the grid), holds, then is released as a director
burst (`BurstReason.macro`), or for a split divides into daughters and settles. Each particle
has a target from its number and a spring; the other forces fade with the event's weight.

- A roll is drawn at each phrase downbeat, gated by the Macro Events tune.
- Pre-drop: a planned drop at least 1 in size; the event starts so that its gather and hold
  end on the drop, and adds no burst of its own: the drop's shock is the release.
- Intro: only when the plan's section is an intro, one per track, and no planned event within
  its length plus 32 beats.
- Live with no plan: only 4 to 90 s into the track.
- Silence or a seek ends it with no burst. No new burst starts while one runs, and the
  field takeover is off. Because the release goes through the director's burst, it never
  evicts a drop's shock or another director burst.

## Constants

Wave rest 1.2 s; cell escape density 1.4 times the settling density; ring spacing 1.5 radii;
flatten 6; ring pull 12; species scale 0.3, chase 1, self 0.6; macro spring stiffness 14,
damping 5.3; sphere radius 0.32, daughters 0.2, grid extent 0.8; chance 0.08 per intro roll,
0.5 per pre-drop roll; at least 128 beats between events.

## Consequences

- With the director on, the effects at their defaults change the flock's look. The hard-techno
  tightness check moved the constants: the kick's reach widens by 0.5 of the tune, because
  a wider reach clumped the flock.
  Slime follows hard only in breakdowns and calm (0.1 to 0.3 in a drop and main).
- Tests that check the panel's own values with `director = 0` turn the swarm tunes off with
  `TuningValues.silenceSwarm()`.
- Review fixes (2026-12-10): capped `slimeSlope` climb near settling density (`slimeRoom`), scaled
  `gravityAt` flattening/ring pull by `min(orb.axis.w, 1)`, attenuated calm gravity and slime
  with `Ambience` fill/sparse gates (the 99r2 commit widened the cap to 2 to 5 times the
  settling density and dropped the slime's sparse and formation-pull gates with no test
  needing it; both were restored on 2026-12-10: the calm soak passes with them, and the hard
  soak's one failing case, the vortex's unclumps, fails as it did without them), lowered `Ambience.fillRise` to 15 s, gated `MacroEvents` off
  when `calm >= calmLooks`, eased `wave` and `species` through `SwarmPhysics.Frame`, reset
  `swarmGrid`, `Orbs` ripples, and `MacroEvents.resting` on track/rebuild transitions, extracted
  `DirectorNotes.swift` so `Director.swift` stays under 1,000 lines, and exposed panel markers for
  the 7 directed swarm tunes.

## Performance

`FlockPerfTests`, 1920x1080, GPU ms per frame (mean), before and after, with the effects at
their defaults (species off):

| State | 1M before | 1M after | 2M before | 2M after |
|---|---|---|---|---|
| hard | 2.31 | 2.81 | 3.70 | 4.52 |
| calm | 2.57 | 4.46 | 4.07 | 5.28 |
| burst | 2.10 | 2.68 | 3.32 | 4.40 |

The budget is 8.33 ms at 2M. The cost is the steer pass (hard, 2M: 0.36 to 1.33 ms), which
reads three more textures and runs the new forces, and the swarm kernel on the 64-cube grid.

Measured Species Life at 2M / 1920x1080 (`hard`, M5 Max, `FlockPerfTests`):

| Configuration | Mean GPU ms | p95 GPU ms | Worst GPU ms | `species` pass | `steer` pass |
|---|---|---|---|---|---|
| Species Life 0 | 4.47 | 4.67 | 5.09 | – | 1.33 |
| Species Life 1 | 5.43 | 5.72 | 6.11 | 0.73 | 1.84 |

Species Life adds 0.96 ms mean (total 5.43 ms vs 8.33 ms 120 Hz budget) with zero pairwise work.
