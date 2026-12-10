# 0266. Particle lightning, varying particle speeds, and varied resting states

- **Date:** 2026-12-10
- **Status:** accepted

## Context

Phase 99t2 addressed four visual issues reported against the baseline swarm and color passes:

1. 99s drew chain lightning in `toneFragment` as 2D polylines over the simulation (`FlockUniforms.bolt`), violating the visualizer rule that everything drawn comes from particles.
2. Under tight alignment and density-gradient steering, particles in slow passages moved too uniformly in identical streaming clumps.
3. On pauses or track changes, `IdleSleep` and `Director` relaxed into a single dense clumping attractor instead of holding distinct mellow resting shapes across track seeds.
4. `FlockRenderer.encodeSteer` did not re-bind `atlas`, `field`, and `curl` (textures `0...2`) before `swarmGrid.bind`, so whenever `swarmField` ran between `gradient` and `steer` (`excitationWaves > 0`, `slimeTrails > 0`, or `chainLightning > 0`), `swarmField` left `states[0]` and `states[1]` bound in slots 1 and 2 instead of `field` and `curl`, collapsing separation and collapsing the flock into clumps.
5. `PianoKeys` glints sat too low in bright mixes and lacked extra emphasis during prominent or solo piano phrases.

## Decision

### 1. Particle-grid chain lightning (`ChainLightning`, `SwarmShaders.swarmField`, `FlockShaders.steerParticles`)

- Removed `FlockUniforms.bolt`, `ChainLightning.shader`, and `boltLight` from `FlockDrawShaders`.
- Replaced `FlockUniforms.bolt` with `lightning` (`x`: strength, `y`: front cells/s = `56`, `z`: branch seed, `w`: seed pulse) and `lightningOrigin` (`xyz`: world seed position, `w`: strike duration `0.35...1.05 s`). `ChainLightning` seeds on the inner dense shell of a visible orb (`2.4 * max(radius, 0.07)` toward origin) because `orbRepulsion` carves an empty shell around the orb center; when no orb is visible, it seeds at the origin. It resets cleanly on track change or seek (`lastLightningSeeks`).
- `swarmField` writes the propagating front into the `.w` channel of `states` (`bolt`), crossing only between adjacent occupied cells (`density >= 0.20 * occupied`) with deterministic branching (`branchMask < 0.72`) so empty gaps stop propagation and `chainLightning == 0` costs one uniform branch.
- `steerParticles` reads `states.w`, pulls particles briefly into filaments along the front's gradient, and flashes only particles reached by the front toward hot white-violet.

### 2. Per-particle speed character (`Tune.speedSpread`)

- Added `Tune.speedSpread` (`0...1.5`, default `0.65`, mapped in `FlockUniforms.macroAt.y`).
- `steerParticles` assigns each particle a smoothly drifting speed multiplier `exp2(speedSpread * trait)` from its own stable identity and time, so some cells crawl while others race in the same frame.
- `Director` widens `speedSpread` on calm passages (`1 + fade * ((0.65 + 0.9 * shown.calm) - 1)`), keeping frame-0 panel alignment intact while slowing median motion in calm tracks.

### 3. Seeded resting archetypes & `encodeSteer` texture binding fix (`IdleSleep`, `FlockRenderer`)

- Added five deterministic `IdleSleep.RestKind` archetypes per seed: `.haze`, `.looseSphere`, `.sheets`, `.veins`, and `.clumps` (so clumps remain one choice among five rather than a universal attractor), plus a smooth track-change haze dissolve (`dissolveSeconds = 5`) and opening spread envelope (`openingSeconds = 18`).
- `IdleSleep.apply` clears tight formations (`LookShape.mixed`), `orbAttraction`, and bank pinching for non-clump rests during sleep entry while preserving `flowStrength`/`flowScale` curl mixing and a brief entry drift bell (`open = 4 * d * (1 - d)`) so dense clumps can bloom open before settling to slow breathing (`sleepSpeedFloor = 0.28`).
- Fixed `FlockRenderer.encodeSteer` to explicitly bind `atlas` (`0`), `field` (`1`), and `curl` (`2`) before `swarmGrid.bind` so `swarmField` never shadows the density gradient or curl field.

### 4. Brighter piano glints (`PianoKeys`, `FlockRenderer.notePush`)

- Raised `FlockRenderer.noteLight` from `16` to `24` and `notePush` from `0.6` to `0.9`, and added an eased `lift` (`1...1.8`) in `PianoKeys` that responds to prominent or solo piano phrases (`piano > 0.35` with low beat clutter or loud piano level) and eases back once busy ensemble accompaniment returns.

## Consequences

- `SwarmShaderTests`: verified `lightningFrontReachesCellsInDistanceOrderAndStopsAtAGap` crosses dense cells in order and stops across an empty gap.
- `ColorShaderTests`: verified `lightningShowsOnABigAccentAndLightsOnlyParticles` flashes `> 20` particles and leaves empty background pixels dark.
- `SwarmRendererTests`:
  - `eachParticleVariesSmoothlyInSpeed`: passed on both calm (`+0.3` p10–p90 / p50 spread lift at `speedSpread = 1.2` vs `0`) and hard (`+0.15` lift at `0.5` vs `0`) signals.
  - `pausesAcrossSeedsDoNotCollapseIntoClumps`: passed across 20 seeds (2 s loud + 10 s pause at 65,536 particles, `<= 6` of 20 exceeding `contrast > 1.55`).
  - `swarmGridPassDoesNotClobberDensityGradient`: regression test passed (`lit > 0.5`, `occupancy > 0.6` with `excitationWaves = 0.4` active).
- `PianoKeysTests` (`loudAndSoloPianoPassagesLiftGlintsAndEaseBack`): verified lifted glint brightness exceeds `28` (vs the old peak `16`) and eases back on busy accompaniment. Real-library playback on "C U Soon" could not be run in this environment because `/Volumes/music` is inaccessible; piano prominence was verified on synthetic struck-note fixtures instead.
- No new files outside `Sources/Features/Visualizer` and `Tests/VisualizerTests`; weight-0 gates preserve free opt-out for `chainLightning == 0` and `speedSpread == 0`.

## Fix pass (2026-12-10)

- A strike starts at the densest cell, not a fixed shell: on the strike's first frame
  `swarmField` scores each dense cell by its density and its nearness to the chosen orb (a
  reach of 0.3; anywhere when no orb is seen) and keeps the best in one atomic max
  (`SwarmGrid.densest`); the next frame lights the dense cells within two of it.
  `lightning.w` holds the stage: the reach on the find frame, −1 on the light frame, 0 after.
  With no orb a strike had started at the origin, which is often empty.
- A strike fades out over its last 0.15 s instead of stopping.
- A flash keeps the particle's color: violet over the particle's own light, washed toward the
  tint only near its peak (`boltLight`), so a struck cell stays near its light, not a fixed
  white-violet.
- A change of rest eases over 2 s (`IdleSleep.RestShape`), whether the music pauses or the
  rest kind changes while paused, instead of switching its clumps, slime, cells, gravity,
  noise and sheets at once.
- `lowOccupancyFiresAnEventWithinABound` now runs every rest kind's seed. It had been narrowed
  to the clumps' seed because the four other rests are wide, and its spread check, the first
  spread plus 0.3, can't be met by a rest that's already near the widest: the check is now the
  first spread plus 0.3 or near the widest. The unclump fires in every rest.
- The Speed Spread is orchestrated (ADR 0267): calm 0.85 to 1.25 times the panel, hard 0.8 to
  1.2, 0.1 lower in a build and 0.1 higher in a drop or breakdown, wandering over 120 s, on top
  of the calm widening above.
- A piano phrase's `lift` isn't reset on a change of track or seek: it eases back over 1.5 s
  on its own, and a reset would jump a glint caught at the change.

## Second fix pass (2026-12-10)

- A strike's front crosses cells at its 56 a second at any frame rate. It had gone a cell a
  step (60 cells a second at 60 Hz, 120 at 120 Hz): a dark cell took a share of `56 · dt` of
  its lit neighbor's, which passed the next cell's threshold in one step. As the waves' front
  does (ADR 0259), a dark cell now takes the flash it would have had, had it been reached
  1/56 s after its youngest lit neighbor, whose flash, falling over 0.14 s, tells its age. In
  0.3 s it reaches 19 cells along a slab at 60 Hz and 20 at 120 (`aStrikeTravelsAtItsSpeed…`),
  against 21 and 35 before; the branching's dark cells make it go round, so it averages about
  40 cells a second along a slab.
- A strike keeps the Chain Lightning weight it struck with: the orchestrated weight (ADR 0267)
  wandering under a flash on its way had brightened or dimmed it.
- The speed spread with the director on, on real music (`FlockTrackTests` with
  `VISUALIZER_RENDER`, 300,000 particles, the spread from the 10th to the 90th percentile of
  the particles' speeds over their median, read every 2 s; the p10, p50 and p90 of those
  reads): the Liebing remix (hard 0.90, calm 0.03) 0.62, 0.94, 1.14; Vapourspace's "Breathe"
  (calm 0.17) 0.56, 0.66, 0.98. The director asks "Breathe" for the wider trait (the panel's value
  times 0.65 + 0.9 · calm, 0.80 against the hard track's 0.68), but the hard track's measured spread is wider all
  the same: its bursts, drops and formations move its speeds too, and this run doesn't
  separate them from the trait.
- A wave front doesn't keep the Ripple Speed it started with: it would need a fifth channel in
  the swarm's grid, per cell, for a speed the orchestrator moves by a few percent over a
  front's second (a section's lift of up to 20% eases in over 6 s).
