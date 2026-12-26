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
beats. Noise is a heading of each particle's own that turns to the next over 0.5 s
(`FlockRenderer.noiseSeconds`), at 14 top speeds a second (`noiseShare`) times the Swarm
Jitter tune. As first built it was a direction drawn anew each frame at 0.8 top speeds a
second, which moved the flock's polarisation by under 0.01 over the whole tune; at 50 drawn
each frame it crossed the transition, but by shaking each particle in place, and the calm
soak's frame went dark. The turning heading crosses it while particles still travel
(`theNoiseTipsTheFlockThroughItsTransition`, 65,536 particles, polarisation in 16-cube cells):

| Swarm Jitter | 0 | 0.25 | 0.5 | 0.75 | 1 | 1.5 | 2 |
|---|---|---|---|---|---|---|---|
| Polarisation | 0.97 | 0.88 | 0.52 | 0.32 | 0.26 | 0.22 | 0.20 |

The panel's default, 0.5, sits at the knee; a build reads 0.97, a main part 0.52, a breakdown
0.23.

Hard music keeps the same noise in every part, so its main part sits at the transition too,
but the noise circles (`SwarmPhysics.Frame.circling`, none at hardness 0.5 to all at 0.8,
`circlingHardness`, eased; not in a breakdown, which loosens with the wandering heading). A
wandering heading walks each particle away from where it was, so at the knee hard techno
filled 40 to 53% of the sphere against ADR 0247's tight ribbons (the hard soak's bound is
30%). A circling heading turns about a plane of the particle's own, four turns a second
(`FlockRenderer.circleTurn`), at 2.4 times the noise (`circleGain`): each particle loops
back every quarter second, so the disorder is in the headings, not in the flock's size.
Raising the cohesion ninefold with the noise instead left the sphere 46% full, the centre
pull made it fuller (it draws particles back inside the sphere the count looks at), the
settling density did nothing, and small eddies of the ABC flow left it 49 to 54% full. As
first built (2026-12-10) hard music held its noise back to none instead, so a hard main
part, build and drop never left the ordered side and the drop's snap never showed.

The transition band (0.3 to 0.75 in the hard soak) holds while no field form is up. A field
form (ADR 0276) takes away the jitter by its share, eases the flock's own steering toward the
panel's and streams the flock along its guide, so its order is the form's: 0.86 to 0.89 on hard
music over the helix, galaxy, sphere and torus with the director on or held from the panel. The
soak keeps that apart, counting a sample under a form where the step's field share
(`organicD.w`) is over half and under none where it is 0, and bounds it at 0.6 to 0.95: above
0.6 the form streams, under 0.95 it still moves as a flock rather than one frozen stream.

Polarisation with the director on, 250,000 particles, over `DirectorTests.hard` with a map
(main, build, drop, breakdown; each part from 6 s in), hard 0.9, after against the noise
held back:

| Part | Main | Build | Drop | Breakdown |
|---|---|---|---|---|
| Held back (before) | 0.81 | 0.82 | 0.80 | 0.15 |
| Circling | 0.50 | 0.69 | 0.67 | 0.14 |
| Middling track, 0.65 | 0.43 | 0.70 | 0.66 | 0.14 |

The director-on knee on hard music, a main part throughout, against Swarm Jitter: 0 gives
0.91, 0.25 0.79, 0.5 0.59, 1 0.31, 2 0.24, so the default sits half way. The hard soak
(`hardTechnoStaysTightWithoutCollapsing`, live cues, so a main part) reads an order of 0.39
to 0.70 by formation, 0.56 as the director picks, and fills 16 to 26% of the sphere (the
director's picks 24%, rings the most). The middling track's main part fills 56%: ADR 0247's
tightness is hard techno's, and a track at 0.65 circles half its noise.

### Kick ripples and excitation waves

Each orb tracks the age and size of its last onset (`Orb.ripple`). With Kick Ripples a kick
reaches a particle `distance / Ripple Speed` seconds after the onset, so it travels out from
the orb; the kick's reach widens by 50% of the tune. The excitation waves are an excitable
medium in the grid's `swarmField` kernel: excitation, rest and slime are three channels of a
ping-ponged texture. A front passes only through cells that are dense (an all-or-none
threshold on the neighbors' excitation) and rested, so it stops at a gap and never runs back
over what it just crossed. Orbs seed it at an onset. A front pushes along its way and lights
what it passes.

A front crosses a cell at Ripple Speed at any frame rate: a cell takes its neighbors' highest
excitation as if it had arrived `1 / speed` seconds ago, `high · exp((crossing − dt) / 0.25 s)`,
and only if that's no newer than now, so a front takes as many frames to cross as the speed
asks, not one a frame (it had run 48 cells a second at 60 fps against a speed of 20, and twice
that at 120). An orb's onset sets its cells to 1, not a share, so a weak seed never looks old.
The front's way is its upwind slope, the excitation's rise against what the neighbors held a
step ago. It pushes particles on along that way and a little aside, and lights them, only at
its edge (`excite · smoothstep(0.6, 1, excite)`), not the tail fading behind it. A bursting
cell throws its particles out of the cell, away from the density's slope with a spread of their
own, instead of along the flock. The slime spreads to its neighbors at a rate, `1 − exp(−dt /
0.07 s)`, so it spreads as far at any frame rate.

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
the first at 3 radii. Strongest in a breakdown (1.0) and a little gentler in calm (0.8), with flatten,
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

### Fix pass (2026-12-10)

- A macro-event holds the flock alone: the macro steps before the phrase's events, and while
  it holds, the phrase events, the bar accents, the surge comet, the small drop's shock and the
  clump count wait. A sequence that ends on a drop ends when the drop moves off: the plan's
  outlook loses it, or it lies more than a beat past where it was at the start.
- The calm gravity is 0.8 again and the calm and breakdown slime 1, as built: they had been
  cut to 0.15 and 0.3 to pass the calm soak. The soak's real conflict was the flattening and
  the rings' pull crushing a calm haze onto the orbs: both now fall with the haze's fill, and
  an orb's pull gives in a cell past the settling density, gone at twice it (`orbitRoom`).
  `Ambience.fillRise` is 40 s again.
- The lattice's points are a radius apart with a quarter radius of spread each, so it reads as
  a lattice, not a ball.
- The swarm's uniforms are the director's markers (`Direction.setSwarmValues`): what the panel
  shows is what the shader gets, the calm slime's gate and the species' GPU gate included.
- `order.y` is the alignment's share minus 1, so the panel's 1 leaves alignment whole.
- A main part's wave wanders by 30% over 37 s; a drop's is 1.2, a build's 0.85, a
  breakdown's 0.7.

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
  needing it; both were restored on 2026-12-10: the calm soak passes with them; the vortex's
  unclumps came from a spin flip, ADR 0257), gated `MacroEvents` off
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

After the fix pass (2026-12-10), `scripts/perf-lane` on mbp2021 at 2M, GPU mean ms at
3456x2234, before and after: hard 8.81 to 9.00, calm 11.08 to 11.14, burst 8.73 to 8.86,
lightning 9.01 to 9.50, macro 7.97 to 7.89, takeover 9.33 to 10.46. The takeover's steer pass
rose from 3.36 to 4.78 ms: the noise now disorders the flock before the field comes in, and
the scattered particles read the grid less coherently (with the old noise share it's 2.15 ms
on the M5 Max, 3.45 with the new; taking the noise out during the takeover leaves it at 3.45).
With Swarm Jitter at 0 the steer pass skips the noise.

The circling noise (2026-12-10), `FlockPerfTests` on the M5 Max at 1920x1080, GPU ms per
frame (mean), and the steer pass, before and after:

| State | 1M before | 1M after | 2M before | 2M after | Steer 2M before | Steer 2M after |
|---|---|---|---|---|---|---|
| hard | 3.06 | 2.99 | 4.60 | 4.43 | 2.47 | 2.18 |
| calm | 3.90 | 3.79 | 5.93 | 5.96 | 3.08 | 3.16 |

On hard music the noise had been held to none, so the steer pass skipped it; it now runs the
circle, two random directions a particle, about what the wandering heading costs, and the
difference is inside the runs' spread. `scripts/perf-lane run fixpass-circling` on mbp2021,
2M, GPU mean ms at 3456x2234 against the recorded lane: hard 9.50 (8.77), calm 11.15 (10.97),
burst 9.72 (8.39), takeover 10.42 (9.25), lightning 9.79 (9.66), macro 7.89 (8.06); the hard
steer pass 3.45 ms. At Swarm Jitter 0 the steer pass skips the noise, circling or not.

## Amendment, 2026-12-26

**The block is a lump** (`lumped`): a ball bent by a long wave and a shorter one, frayed at its edge,
its bends drawn from the event's own pick, so no later draw moves. The block's targets filled a cube
along the world's axes, and in One More Time at 50 to 62 s the whole flock stood as a box under a
drop. **The lattice's 27 spheres stand off their points**, up to 0.4 radii each way and each of a
size of its own. The sphere, the split and a drop's shapes are as they were.
