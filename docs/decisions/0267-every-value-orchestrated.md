# 0267. Every value orchestrated

- **Date:** 2026-12-10
- **Status:** accepted

## Context

Phase 99t3. Several parameters in `Tune`—notably flock steering (`alignment`, `cohesion`, `separation`, `crowdDensity`, `centerPull`), spread field scaling, orb force/path parameters, and event magnitudes/timings (`burst*`, `shock*`, `comet*`, `directorBurst`/`Comet`/`Shift`)—were read directly from the panel as static values even with the director on. Long tracks held a single look's physics across changing sections and multi-minute arcs.

Rather than adding per-parameter ad-hoc fields and smoothing timers in `Director`, 99t3 introduces a single table-driven orchestrator (`ParameterOrchestrator`) that drives all remaining musical, motion, orb, spread, and event parameters through `Direction` so every orchestrated row displays a live panel marker (`TuningPanelModel`) and flows into `DirectedTuning` (`FlockRendererUniforms`, `Orbs`, `FlockEvents`, `Director`).

## Decision

### `ParameterOrchestrator`

- Implemented in `Sources/Features/Visualizer/ParameterOrchestrator.swift` with an inline, allocation-free `Values` struct inside `Direction` and a static `[Spec]` table covering 50 parameters.
- Each `Spec` declares: `tune`, `calmFactor` and `hardFactor` multiplier ranges, `buildLift`, `dropLift`, `breakLift` section shifts, optional `spanShift` (for `.alignment` and `.onsetSwell` whose panel defaults sit near the bottom of wide ranges), dual-oscillator `wanderSeconds` (`90...185 s`), multi-minute `morphSeconds` (`260 s`), and smoothing time constant (`6 s`).
- `startTrack(seed:)` captures active offsets and crossfades to new seeded phases over `8 s`. Every step fades in smoothly over `Director.easeInSeconds`, skips zeroes set on the panel, and clamps frame deltas to `0.22` spans/s (well inside `DirectorTests`'s `0.5` spans/s limit).
- Updated `FlockEvents.advance` to accept `DirectedTuning` so burst, shock, comet, and onset-scale values read the director's live frame rather than fixed panel values; updated `Director` to read orchestrated `directorBurst`, `directorComet`, `directorShift`, `burstSeconds`, and `selfStir`.

### Complete `Tune` audit

| `Tune` | Group | Today / 99t3 driver | Range of motion | Speed / rate | Fixed reason (if fixed) |
|---|---|---|---|---|---|
| `timestep`, `streaks`, `softLimits`, `sceneCap`, `upscale`, `trails`, `orbForces`, `orbDrawing`, `cameraOrbit`, `halving` | Diagnostics | Fixed panel switch | Fixed toggle/choice | Static | Diagnostic isolation, render mode, quality/safety switches |
| `audio`, `audioSmoothing` | Audio | Fixed panel config | Fixed | Static | Audio capture routing & user smoothing config |
| `alignment` | Flock | `ParameterOrchestrator` (`0.7–2.2×` + `0.04` spanShift) + `SwarmPhysics` alignment | `0.06...1.5` | `95 s` wander, `<= 0.22` span/s | — |
| `cohesion` | Flock | `ParameterOrchestrator` + `spread` attenuation | `0.55–1.65×` + section lifts | `110 s` wander | — |
| `separation` | Flock | `ParameterOrchestrator` + `Ambience.separation` | `0.78–1.28×` + section lifts | `105 s` wander | — |
| `crowdDensity` | Flock | `ParameterOrchestrator` | `0.72–1.42×` + section lifts | `140 s` wander | — |
| `flowStrength` | Flock | `Director` (`LookShape.flow` + wanderer `w(5)` + `IdleSleep`) | `exp2(±0.6)` × shape | `Drift` period, `8 s` ease | — |
| `flowSpeed` | Flock | `Director` (`pace` + `IdleSleep`) + `flow` sign flip | `pace` (`0.1–1×`) + sign | `CalmSlowing` + `2 s` flip | — |
| `flowScale` | Flock | `Director` (wanderer `w(6)` + `mids` + `IdleSleep`) | `exp2(±0.6)` × mids | Wanderer + `1 s` mids | — |
| `centerPull` | Flock | `ParameterOrchestrator` + `spread` attenuation | `0.55–1.55×` + section lifts | `120 s` wander | — |
| `boundPull` | Flock | Fixed panel value | `8` | Static | Safety wall keeping particles in sphere |
| `topSpeed` | Flock | `Director` (`LookShape.pace` + `w(1)` + `dynamicSpeed` + `pace` + `build`/`swell`/`contrast`) + `IdleSleep` | Full `0.05...2` | Clamped smooth | — |
| `lowestSpeed` | Flock | `Director` (`pace` + `IdleSleep`) | `pace` × `0.15` | `CalmSlowing` | — |
| `headroom` | Flock | `ParameterOrchestrator` via `DirectedTuning` (`limits.x`, soft limits only) | `2`, range `1...4` | calm `0.8–1.1×`, hard `0.95–1.25×`, drop `+0.15`, break `−0.1`, `130 s` wander | The fast few's highest ceiling under the soft limits, over the top speed (ADR 0294) |
| `speedKnee` | Flock | `ParameterOrchestrator` via `DirectedTuning` (`softSpeed.x`, soft limits only) | `0.9`, range `0.3...0.95` | calm `0.95–1.1×`, hard `0.85–1.05×`, `140 s` wander | Where the fast few's clip starts to bend under the soft limits, over the flock's pace; the bulk has none (ADR 0294) |
| `forceScale` | Flock | `Director` via `CalmForces` (soft limits only: `pace`, `build`, `swell`, wind-down, two thirds of their stops) + `Paced` + `FlockOrganicMotion` ease (`softSpeed.y`) | `1`, range `0.05...2` | Follows the calm terms the top speed did | — |
| `levelPace` | Flock | Fixed panel value | `0.4` | Static | Direct instantaneous level sensitivity |
| `speedSpread` | Flock | `Director` (`0.65 + 0.9 * calm` + `fade`) | `0.65–1.55×` base | Follows `shown.calm` | — |
| `swarmJitter` | Flock | `Director` × `SwarmPhysics.noise` + `IdleSleep` | `0.3–1.8×` base | Section ease (`2 s`) | — |
| `slimeTrails` | Flock | `Director` × `SwarmPhysics.slime` + `IdleSleep` | `0–1.5×` base | Section ease (`4 s`) | — |
| `cellEscape`, `cellExplode` | Flock | `Director` × `SwarmPhysics.cells` + `IdleSleep` | `0–1.5×` base | Section ease | — |
| `cellBranch` | Flock | Fixed panel value | `0.5` | Static | Geometric branching angle symmetry |
| `speciesLife` | Flock | `Director` × `SwarmPhysics.species` (Apple GPU only) | `0–1×` base | `6–10 s` ease | — |
| `speciesBands` | Flock | Fixed panel value | `0.5` | Static | Spectral coupling scale |
| `planetGravity` | Flock | `Director` × `SwarmPhysics.gravity` + `IdleSleep` | `0–1.3×` base | Section ease | — |
| `orbAttraction` | Orbs | `Director` (`LookShape.attraction` + `w(3)`) + `IdleSleep` | `exp2(±0.8)` × shape | Wanderer | — |
| `orbRepulsion`, `orbShell`, `orbReach`, `onsetKick`, `onsetStrength`, `onsetSwell`, `idleStrength`, `bandStrength`, `orbRadius`, `bandSwell`, `pathRadius` | Orbs | `ParameterOrchestrator` | Character range `0.5–1.75×` + section lifts (`onsetSwell` `+0.03` spanShift) | `90–185 s` wander | — |
| `orbSpin` | Orbs | `Director` (`LookShape.spin` + `w(4)` + `pace`) + `IdleSleep` | `exp2(±0.8)` × shape + sign | Wanderer + `2 s` flip | — |
| `orbAttack`, `orbEase` | Orbs | Fixed panel values | `0.04 s`, `0.25 s` | Static | Audio onset envelope filter time constants |
| `pathSpeed` | Orbs | `Director` (`LookShape.pace` + `w(2)` + `pace`) + `IdleSleep` | `exp2(±0.7)` × pace | Wanderer | — |
| `orbCount` | Orbs | `LookDirector` when `directorOrbs` is on; else fixed | `2...8` | Section / burst ease | — |
| `spread` | Events | `Director` (`LookShape.spread`, `Ambience`, `spreadShift`, `loosen`, `w(0)`, `dynamicSpread`, `build`/`swell`/`contrast`) + `IdleSleep` | `0...1` | Smooth / phrase | — |
| `spreadDensity`, `spreadSeparation`, `spreadFlowScale`, `spreadFlowSpeed` | Events | `ParameterOrchestrator` | `0.65–1.75×` + section lifts | `118–155 s` wander | — |
| `shockKick`, `shockSpeed`, `shockWidth`, `shockReach`, `minorShocks`, `chainLightning`, `rippleSpeed`, `hitLight`, `hitWhite`, `hitSpeed`, `hitSeconds`, `beatPulse`, `cameraPunch`, `thump`, `burstKick`, `burstSeconds`, `burstSpeed`, `eventAim`, `cometKick`, `cometRadius`, `cometWake`, `cometSeconds`, `cometGlow` | Events | `ParameterOrchestrator` via `DirectedTuning` (`FlockEvents`, `FlockRendererUniforms`, `ChainLightning`) | `0.5–1.65×` + section lifts | `92–175 s` wander | — |
| `kickRipples` | Events | Fixed panel toggle/weight | `0.5` | Static | User weight toggle (`0` = instantaneous) |
| `kickWave` | Events | Scaled internally by `direction.kick` (`KickWave.size`, given way to a takeover, macro-event, field or drop move) | `0.8` | `0–1` × `direction.kick` | Base kick wave strength, as `kickHardness` (ADR 0286) |
| `kickWaveSpeed`, `kickWaveWidth` | Events | Fixed panel values | `2` radii/s, `0.4` radii | Static | The wave's shape, set from clips in item 10's retune (ADR 0286) |
| `kickWavePush`, `thumpPush` | Events | `ParameterOrchestrator` via `DirectedTuning` (`KickPush`) | `1` | calm `0.6–1.1×` / `0.5–1.15×`, hard `0.85–1.55×` / `0.82–1.6×` + section lifts, `96 s` / `110 s` wander | How hard the kick's wave and thump push in the steer pass (ADR 0292) |
| `kickSpeedAllowance` | Events | `ParameterOrchestrator` via `DirectedTuning` (`KickPush`) | `1` | calm `0.6–1×`, hard `0.85–1×`, break `−0.2`, `120 s` wander | The share of the pushes' speed that may pass the top speed, 0 the hard clamp (ADR 0292) |
| `snareTwist` | Events | Scaled internally by `direction.kick` (`KickWave.size`, given way and held off a burst as the kick's wave), signed by `HeardSnare`'s sense | `0.8` | `0–1` × `direction.kick` | Base snare shear strength, as `kickWave` (ADR 0296, ADR 0356) |
| `snareTwistPush` | Events | `ParameterOrchestrator` via `DirectedTuning` (`SnareShear`) | `1` | calm `0.55–1.05×`, hard `0.8–1.45×`, build `+0.12`, drop `+0.25`, break `−0.2`, `104 s` wander | How far the snare's shear carries the flock across in the steer pass (ADR 0356) |
| `snareSpeedAllowance` | Events | `ParameterOrchestrator` via `DirectedTuning` (`SnareShear`) | `1` | calm `0.6–1×`, hard `0.85–1×`, break `−0.2`, `126 s` wander | The share of the shear's speed that may pass the top speed, 0 the hard clamp (ADR 0356) |
| `buildRise` | Events | Scaled internally by the director's build (or the lead-in's), times one less the calm, given way to a takeover, macro-event or drop move, and to 0.7 of a field takeover, whose haze it also winds up (`Director.stepRise`, ADR 0358) | `1` | `0–1` × build × (1 − calm) | How hard a build gathers and winds the flock in the steer pass (ADR 0325) |
| `buildRelease` | Events | Scaled internally by the rise at a drop's burst, eased out over 2 beats, none on a drop whose burst starts no shock, given way to a takeover, not to a field takeover or the drop's move (`Director.stepRise`, ADR 0358) | `1` | `0–2` × the rise at the drop | How hard the drop throws out the flock a build gathered (ADR 0325) |
| `hatSparkle` | Events | Scaled internally by `direction.kick` (`KickWave.size`, given way and held off a burst as the kick's wave), on each hat `HeardHat` hears | `0.8` | `0–1` × `direction.kick` | Base hat sparkle strength, as `kickWave` (ADR 0326) |
| `pulseBreath` | Events | Eased in over 2 beats while the clock is locked and `HeardKick` hears no kick, given way to a takeover, macro-event, field or drop move (`Director.stepBreath`) | `1` | `0–1` × the lock | How far the beat's breath swells the flock in the steer pass (ADR 0327, ADR 0357) |
| `kickHardness` | Events | Scaled internally by `direction.kick` | `1.5` | `1.5–1.0×` × `direction.kick` | Base kick intensity scale |
| `occupiedDensity`, `spreadLight`, `cometDrag` | Events | Fixed panel values | `0.25`, `1.5`, `0.35` | Static | Occupancy detector threshold & brightness conservation law |
| `stereoSpread`, `stereoOrbs` | Events | Fixed panel levers (ADR 0320) on what the live analysis's width and pan move: `StereoVisuals` eases them in the director, faded in with the track | `0–1`, default `1` | Static (eased `2 s` and `0.5 s`) | A wide mix's spread and the orbs' lean toward the pan; `0` is the old picture to the bit |
| `stereoSides` | Events | Fixed panel lever (ADR 0322) on a force along the camera's right: `StereoVisuals` eases each band group's pan and the width over a usual master's in the director, faded in with the track | `0–1`, default `0` | Static (eased `0.5 s` and `2 s`) | Each group's particles pushed toward its pan, a wide mix's sides pulled apart; `0` is the old picture to the bit |
| `voiceFigure` | Color | Fixed panel lever (ADR 0321) on the voice's figure: `VoiceFigure` turns it on and off by the voice detector's held confidence and eases its weight in the director | `0–1`, default `0` | Static (eased in `1 s`, out `1.5 s`) | How hard a share of the particles gathers round the sung voice; `0` gathers none |
| `directorBurst`, `directorComet`, `directorShift` | Director | `ParameterOrchestrator` | `0.6–1.48×` + section lifts | `134–154 s` wander | — |
| `director`, `driftDepth`, `driftRate`, `phraseLength`, `barAccent`, `clumpOccupancy`, `intensityLight`, `intensityWhite`, `burstIntensity`, `entranceRise`, `cometIntensity`, `dynamicSpread`, `dynamicSpeed`, `dynamicDistance`, `dynamicStreak`, `dynamicShocks`, `calmSlowing`, `litShare`, `ambientWind`, `hazeLayers`, `hazeBanks`, `ambientHold`, `ambientFade`, `slowDrift`, `calmLightCeiling`, `planFromMap`, `planLead`, `arrivalSwell`, `mapLead`, `cameraCuts`, `melodyColor`, `melodyOrder`, `pianoNotes`, `ambientVariety`, `fieldTakeovers`, `fieldExcitement`, `macroEvents` | Director | Fixed director meta-controls / thresholds / configuration | Panel-set weights & thresholds | Static | Directing policy knobs (avoid feedback loops) |
| `formation`, `palette`, `brightnessLaw`, `cameraMove`, `orbArrangement`, `directorOrbs` | Look | `LookDirector` | Look enum choices | Per section / burst | — |
| `formationPull`, `selfStir`, `cometSpin`, `cometSpinSeconds` | Look | `ParameterOrchestrator` (+ `Ambience.formationPull` / `ringsGive`) | `0.55–1.9×` + section lifts | `115–172 s` wander | — |
| `jetEntrainment`, `jetGirth`, `jetKink`, `jetBillows` | Look | Fixed panel levers on the fountain jet's body, which `FountainJets` draws per showing and wanders (ADR 0290) | `0...1`, default `1` | Static | Each scales a drawn, wandering value; the music moves the values in the shader; 0 gives ADR 0287's jet |
| `terrainBend`, `terrainSaddle`, `terrainTwist`, `terrainWaves` | Look | Fixed panel levers on each terrain showing's draw (`TerrainBend`, ADR 0289), which the music moves | `0–1`, default `1` | Static (the draw eases over `2.5 s`) | The share of the showing's drawn bend, saddle, twist and wave range shown |
| `terrainPulls` | Look | Fixed panel lever on each terrain showing's drawn pulls (`TerrainBend`, ADR 0293); the spectrum's bands drive each well and column | `0–1`, default `1` | Static (the draw eases over `2.5 s`) | The share of the showing's drawn pulls shown: 0 the old rings |
| `shapeProportions` | Look | Fixed panel lever on each showing's drawn proportions (`ShapeProportions`, ADR 0302, 0304; `LorenzForm`, ADR 0303): the torus knot's core and tube and the Möbius strip's ring and width, which the bass breathes and hard music opens, the attractor's ρ and σ, which the intensity and the build move, and the helix's coil, loop radius and clumping (ADR 0335) | `0–1`, default `1` | Static (the draw eases over `2.5 s`) | The share of the showing's drawn offsets from the old proportions shown: 0 the old shape |
| `bodyThrow` | Look | Fixed panel lever on the thrown body (`ThrownBody`, ADR 0334); each kick's onset and hardness throw it | `0–1`, default `0` | Static | How far a kick throws the flock's bound and its flock: 0 the old bound to the bit |
| `edgeBand` | Look | `ParameterOrchestrator`, read by the renderer as the bound's band (ADR 0346): past the bound's wall its spring stiffens and a particle's outward speed is bled off over a band of its own depth, so fast music thins the flock there instead of piling it on the grid's guard, times each showing's band (`FormBody`, one showing in ten keeps the hard wall) | `0–1`, default `1`; calm `0.6–0.9×`, hard `0.85–1×` | `150 s` wander | — |
| `calmStructure` | Look | Fixed panel lever (ADR 0291); scales each showing's drawn structure, which `LookDirector` draws and hard music halves | `0...1`, default `1` | Static | The drawn structure moves; the lever only scales it, `0` is the old picture |
| `latticeBend` | Look | Fixed panel lever (ADR 0388); scales each showing's drawn bend of the lattice's lines, which `LookDirector` draws with the structure | `0...1`, default `1` | Static (the bend drifts in the shader) | The drawn bend and its drift; `0` steps the straight lattice's particles to the bit, its lights within one half-float step |
| `formationLight` | Look | `ParameterOrchestrator` via `DirectedTuning` (the older formations' light, ADR 0298) | `0...1`, default `0.8`; calm `0.25–0.5×`, hard `1–1.25×`, the character's range in full | `150 s` wander | `0` is the old light to the bit |
| `edgeSwing` | Look | `ParameterOrchestrator` via `DirectedTuning` (the edge's swing with the music, ADR 0330) | `0...1`, default `1`; the push is scaled by how far the music isn't calm (ADR 0374); calm `1–1.25×`, hard `0.6–1×` | `140 s` wander | `0` is each showing's drawn softness to the bit |
| `coilFamily` | Look | `ParameterOrchestrator` via `DirectedTuning` (the helix's coil, loops and beads, ADR 0335) | `0...1`, default `0` (ADR 0335's amendment), so the director's factors multiply 0; calm `1–1.25×`, hard `0.7–1×` | `150 s` wander | `0` is the old helix to the bit |
| `novaBurst` | Look | `ParameterOrchestrator` via `DirectedTuning` (the nova's burst's throw, ADR 0350) | `0...1`, default `0.8`; calm `0.5–0.8×`, hard `1–1.25×` | `120 s` wander | `0` throws nothing; the nova's core and lobes still swell |
| `cymaticsBands` | Look | `ParameterOrchestrator` via `DirectedTuning` (the bands' weights on cymatics' standing waves, ADR 0332) | `0...1`, default `0.8`; calm `0.6–0.9×`, hard `1–1.25×` | `130 s` wander | `0` weighs the three waves alike, to the bit |
| `orbPairing`, `orbFade`, `monoAccents`, `strobe`, `takeoverZoom`, `takeoverSprites` | Look | `Director` scales effect activations directly | Panel-weighted scales | Static | Mode weights & burst transition timing |
| `particles`, `sceneCap`, `sceneMegapixels` | Scene / Particles | Fixed structural / GPU budget | User choice / GPU tier | Static | Frame-budget & buffer-rebuild constraints |
| `streakFrames`, `trailSpeed`, `tailFade`, `slowTrails`, `slowTrailSeconds`, `darkTrails`, `whiteHot`, `heat` | Particles | `Director` + `Ambience` + `TrailGradation` | Character & wander | `Drift` / `slowDrift` | — |
| `longestStreak`, `spriteWidth`, `brightness`, `trailSeconds`, `tracerLength`, `trailVariety`, `trailBias` | Particles | Fixed calibration / variety knobs (`brightness` scaled by `direction.light`) | Panel calibration | Static | Optical calibration & user preference |
| `coreLight`, `coreSize`, `coreWhite`, `haloLight`, `haloReach`, `ringLight`, `ringWidth`, `ringTravel`, `ringRays` | Orb Light | Fixed calibration (scaled when `orbDrawing` enabled) | Panel calibration | Static | Optional orb light (off by default); the lens went with ADR 0292 |
| `baseHue`, `hueBand`, `hueStep`, `saturation` | Color | `Director` + `Colorist` + `w(11..14)` + `hueJump` | Full wheel / range | Wanderer + `hueJump` | — |
| `hueDriftSeconds`, `heatColor`, `trailCooling`, `depthHue`, `densityRamp`, `keyColor`, `timbreColor`, `elementColor` | Color | Fixed user color-mix depth & drift clock | Panel preference | Static | User aesthetic preference scales |
| `orbitSpeed`, `cameraDistance`, `fieldOfView` | Camera | `Director` + `Ambience` + `LookShape` + `CameraCuts` + `IdleSleep` | Full range | Wanderer + cut/ease | — |
| `cameraTurnCeiling` | Camera | `ParameterOrchestrator`, read by `CameraCuts` through the director (the comfort ceiling on the camera's turn over a bar, ADR 0316) | `0.2...6` rad/s, default `2.5`; calm `0.5–0.8×`, hard `1–1.2×`, drop `+0.1` | `160 s` wander | — |
| `cameraRollCeiling` | Camera | `ParameterOrchestrator`, read by `CameraCuts`' calm path through the director (the ceiling on the camera's roll, ADR 0317) | `0...0.5` rad/s, default `0.06`; calm `0.6–1×`, hard `1–1.2×` | `170 s` wander | — |
| `knee`, `whiteCeiling` | Scene | Fixed tone-curve & HDR highlight ceiling | `0.691`, `0.10` | Static | Display HDR headroom safety & white ceiling |
| `denseLight` | Scene | Read through the director's values (no driver yet); the dense cores' tone (ADR 0285) | `1` | Static | Display tone calibration |

## Consequences

- `Direction.value(of:)` now drives **82** parameters (`32` existing custom drivers + `50` table-driven in `ParameterOrchestrator`), all displaying live markers in `TuningPanelModel`.
- `OrchestratorTests` + `DirectorTests` verified over 10-minute (36,000-frame) synthetic calm and hard runs: every orchestrated value starts at the panel default (`< 0.02` span delta on frame 0), moves continuously (`<= 0.22` spans/s, no frame-to-frame jumps across track or section changes), stays strictly inside `tune.range`, moves `> 0.02` spans over the track, diverges between calm and hard music, and preserves zero overrides set on the panel.
- Real-library `FlockTrackTests` ("Breathe" / techno tracks) could not run in this environment because `/Volumes/music` is inaccessible (`Operation not permitted`), so 10-minute verification rests on synthetic calm and hard stand-in tracks.
- `Director.swift` gained ~13 lines (keeping it under the 1,000-line ceiling); `ParameterOrchestrator.swift` keeps the table and stepping logic isolated and zero-allocating.

## Fix pass (2026-12-10)

- A spec's neutral factor, for music that's neither calm nor hard, is its ranges' middle
  ground (`Spec.neutralFactor`: at least the lowest low or 0.85, at most the highest high or
  1.2), not 1, so medium music wanders too. The calm and hard weights are normalized so their
  sum is at most 1 and the neutral share is what's left: a track both calm and hard no longer
  doubles a range.
- The event odds are orchestrated: Burst Intensity (calm 1 to 1.08, hard 0.94 to 1.04, a drop
  0.03 lower), Comet Intensity (calm 1 to 1.1, hard 0.9 to 1.05, a drop 0.05 lower, a breakdown
  0.05 higher), Macro Events (calm 0.6 to 1, hard 0.7 to 1.3) and Field Takeovers (calm 0.7 to
  1.2, hard 0.8 to 1.3, a breakdown 0.1 higher), and the Speed Spread (ADR 0266). The director
  reads each from the orchestrator; the small drop's shock reads Director Burst.
- Excitation Waves now moves with the music (`SwarmPhysics.wave`): it's no longer held still.
- A running shock, comet or burst keeps the values it started with (speed, width, kick, life;
  seconds), so a value that wanders on doesn't reshape an event mid-flight.
- Asking `Values` for a tune it doesn't hold stops the app (`preconditionFailure`), instead of
  answering the panel's value.
- Key, timbre and element color stay fixed here: they belong to part 99u2.
