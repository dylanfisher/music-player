# 0294. Soft speed limits relative to the top speed

- **Date:** 2026-12-12
- **Status:** accepted; on by default at Speed Headroom 2 since 2026-12-15 (below; slice 5
  turned it on, its fix round off again)

## Context

Phase 99, build-order item 6 (the owner, 2026-12-12): particles should get a wider range of
speeds, and calm music should still look calm. The hard clamp at the end of the steer kernel pins
every speed between the lowest and the top speed. The old soft limits replaced it with a drag,
`Speed Limit Drag × (speed − top)`, and a guard at four times the top. The drag settles a pushed
particle about push ÷ drag past the top in absolute units, while the director lowers the top for
calm music and leaves the forces as they are, so on calm music the overshoot was several times
the top speed, up to the guard: ambient tracks and fields ran too fast with soft limits on.

## Decision

Soft Speed Limits is on by default (2026-12-15, below). Off keeps the hard clamp:
every change is on the soft path, so with it off the kernel and the director's top speed are as
before, bit for bit (rule 2).

**The clip** (`FlockSpeedShaders.softSpeed`). A speed passes unchanged up to the knee, Speed
Knee × top. Past it the excess is the ceiling's room times `tanh(z)`, room = (Speed Headroom −
Speed Knee) × top, where z is a drive the step's push past the knee raises (over the room) and
which decays at `rate`, 8 a second, the old drag's default. A steady push settles where the old
drag would have put it, bent toward the ceiling, which nothing passes: the top itself for most
particles, and Headroom × top at most for a few (`softCeiling`, slice 5's fix round). The decay
is integrated exactly over the step (the share `(1 − e^(−rate·dt)) / (rate·dt)` of the push
stays), so a steady push settles at the same speed at any frame rate: 30, 60 and 120 fps agree to
1e-3 in `SoftSpeedTests`. A particle past the ceiling, left there by a fall of the top speed or
the end of a hit, eases down to it at `ceilingRate`, 16 a second, and no push adds to it there.
The 4× guard and Speed Limit Drag are deleted.

**The floor.** Under the lowest speed the shortfall eases away at `rate`, integrated the same
way, so a particle that slows dips under the floor and comes back instead of being lifted to it
in one step.

**Turn and speed** (`turnAndSpeed`). A force's part along the velocity is scaled by the
particle's top speed (its own, raised by a hit, a hold or a kick's allowance) over the panel's
Top Speed, up to 1; its part across is kept whole. A top raised past the panel's, by hard
music or an event, lifts the ceiling but doesn't strengthen the push: uncapped, the split
strengthened the along part up to twofold on hard techno, which loosened its forms past their
bound and halved their order (slice 5). A lower top speed slows the flock's speeding up but
not its turns, so forms and fields still bend paths on calm music. From rest all of a force is
along. The bound's wall and a macro-event's spring act whole: the wall is a safety limit, and
the spring's damping assumes its own strength.

**Calm from the forces** (`CalmForces`). Force Scale is a new `Direction` value. With soft
limits on, the director's calm terms on the top speed (the pace, with Calm Slows the Motion and
the ambience's pace in it, the build's slowing, the swell's lift and the wind-down) keep a third
of their cut, in stops, on the top speed and give the other two thirds to the force scale. The
kernel multiplies every steering force by it (alignment, cohesion and separation, the flow, the
orbs, the centering pull, the haze's wind, the formations' and shapes' pulls and holds, the
swarm's), but not the bound's wall, a macro-event's spring or the events (shocks, comets, the
piano's notes, the kick's pushes). `ParameterOrchestrator`'s per-force factors are untouched, so
each force's share still varies by track. A field form eases it to the panel's with the rest of
its motion (`FlockOrganicMotion`), and `Paced` paces it with the other drifted values. The lowest
speed and the flow speed keep the pace as before: the floor stays under the top either way, and
the flow speed is how fast the field changes, not a push.

**Events keep their lift** (`FlockSpeedShaders.lift`). Top Speed when Hit and Top Speed in a
Scatter still raise the top before the clip, so the ceiling follows them, by the hard clamp's
factor: a fast particle's room past the unlifted top counts toward the lift, not on top of it,
so a hit raises every ceiling to where the hard clamp's top is. The panel defaults are unchanged, so the off picture is too. A shock on a calm flock with the
forces at 0.3 carries about 2% of the particles past twice the median, the rest well under the
ceiling (`calmStaysUnderTheCeilingAndAFewStillRun`).

**Directed values** (rule 7), each with its panel row, help, marker and ADR 0267 row:

| value | range | default | director |
|---|---|---|---|
| Speed Headroom | 1–4× | 2 | orchestrated: calm 0.8–1.1×, hard 0.95–1.25×, drop +0.15, break −0.1, 130 s wander |
| Speed Knee | 0.3–0.95× | 0.9 | orchestrated: calm 0.95–1.1×, hard 0.85–1.05×, 140 s wander |
| Force Scale | 0.05–2× | 1 | `CalmForces`: two thirds of the calm terms' stops, soft limits only |

The two orchestrated specs are appended last, so every older value keeps its seeded phase.
`rate` and `ceilingRate` are fixed: they set how fast the clip answers, which the headroom and
the force scale already move, and the old drag's panel value was never directed.

## Slice 5: on by default

Measured with `hardTechnoStaysTightWithoutCollapsing` on every formation (this Mac, load 40 to
100, at 4de4758d): with soft limits on and the uncapped split, 13 formations failed a bound.
Lowering the base Top Speed 25% (0.45 to 0.34) raised the order a little (lattice 0.28 to 0.32)
and left the occupancy where it was (lattice 0.342 to 0.340); a lower headroom and knee (1.5,
0.6) made both worse; leaving out `CalmForces` changed nothing on hard music. Fixing the
split's scale at 1 brought every formation back, so the cap is the fix and the base Top Speed
stays 0.45. With the cap the flock sits a little tighter than with the hard clamp, and the
sphere went under its floor (0.119 against 0.12, 10% collapsed); Speed Knee 0.8 brings it to
0.122. Occupancy (framed) and order, on before, on after, off:

| formation | on, uncapped, knee 0.7 | on, capped, knee 0.8 | off |
|---|---|---|---|
| attractor | 0.283, 0.459 | 0.186, 0.680 | 0.223, 0.665 |
| cells | 0.258, 0.817 | 0.203, 0.945 | 0.200, 0.935 |
| columns | 0.317, 0.278 | 0.184, 0.465 | 0.222, 0.474 |
| cymatics | 0.298, 0.278 | 0.206, 0.603 | 0.241, 0.594 |
| director | 0.255, 0.339 | 0.181, 0.615 | 0.206, 0.603 |
| field | 0.333, 0.308 | 0.200, 0.624 | 0.228, 0.624 |
| lattice | 0.375, 0.248 | 0.228, 0.430 | 0.271, 0.432 |
| mirror | 0.362, 0.301 | 0.212, 0.535 | 0.250, 0.531 |
| nova (known issue) | 0.407, 0.377 | 0.301, 0.669 | 0.341, 0.648 |
| ribbons | 0.352, 0.309 | 0.192, 0.650 | 0.225, 0.653 |
| rings | 0.321, 0.345 | 0.237, 0.685 | 0.288, 0.668 |
| sheets | 0.317, 0.314 | 0.203, 0.595 | 0.235, 0.593 |
| shells | 0.336, 0.293 | 0.188, 0.592 | 0.212, 0.596 |
| subFlocks | 0.298, 0.389 | 0.200, 0.676 | 0.238, 0.663 |
| torusKnot | 0.299, 0.361 | 0.203, 0.616 | 0.235, 0.603 |
| tunnel | 0.269, 0.375 | 0.228, 0.614 | 0.269, 0.593 |
| vortex | 0.323, 0.314 | 0.195, 0.704 | 0.254, 0.697 |
| galaxy (field form) | 0.220 | 0.163 | 0.176 |
| helix (field form) | 0.208 | 0.150 | 0.160 |
| sphere (field form) | 0.180 | 0.122 | 0.130 |
| torus (field form) | 0.193 | 0.141 | 0.151 |

The order under a field form is 0.81 to 0.87 in every column.

What reads speed reads it over the frame's top speed (the palettes, the light, the white-hot
heat) or in absolute units (streak length, Trails End at Speed). With the cap, the flock's
speeds over the frame's top are the hard clamp's within a few hundredths: the run's median,
95th percentile and fastest, every 2 s, are 1.17, 2.06, 3.03 on, 1.18, 2.17, 3.08 off on
Vapourspace's Breathe, and 1.31, 2.04, 3.00 on, 1.16, 2.01, 2.97 off on Caspa's Louder. So
none of them is retuned, nor Top Speed when Hit and Top Speed in a Scatter: the picture's
brightness is the hard clamp's (the stills' mean light within 2% on Breathe, 9% and 18%
brighter on Wormhole and Louder). The other side of it: by these measures the flock's range of
speeds is no wider than the hard clamp's; the few fast particles show on calm music (a few
more long streaks on Breathe's sphere) and after a hit, not as a wider spread.

With soft limits on, `MusicLegibilityTests.eachShapeReadsFromItsFramingCamera` finds the
cymatics plate filled 0.89 against its 0.9 floor (0.91 off): a finding, not re-bounded.

`aCalmTrackMovesSlowerAndAHardOneDoesnt` read the director's top speed, which with soft limits
on keeps a third of calm's cut; it now reads the top speed times the force scale, where the
rest goes. Off, the force scale is 1 and its figures are the old ones. The ambience read the
director's top speed too, so the slow trails (which come in under a speed), the haze's wind
and the banks' slide now read the top speed times the force scale, the flock's pace: with the
ceiling alone, the ambient signal's trail reached 0.26 against the 0.3 that
`aHardSignalGetsNoTrailAndACalmOneDoes` asks. No seed-pinned share test moved. Three GPU
tests held a flock's speed with the hard clamp as the default (`theKickSpeedAllowanceAt0KeepsTheHardClamp`, and
`onlySlowChosenParticlesLeaveATrail` and `aLiftedEndSpeedLetsAFastFlockLeaveATrail` through
their helper); they set soft limits off, so each says what it said.

Two claims fail with soft limits on, findings left as they are: hard music's circling noise
disorders the flock less (`aCirclingNoiseDisordersTheFlockWithoutSpreadingIt`: order 0.865
against none's 0.978, the bound 0.2 below it), and the slime gathers it a little less
(`theSlimeGathersTheFlockIntoVeins`: 0.707 against 0.95 × 0.736 = 0.699). Under the hard
clamp a flock at its top speed turned the whole of such a push into a turn; under the soft
limits its part along the velocity changes the speed instead.

## Slice 5, fix round: most stop at the top, and off by default

Measured at the phase tip 40695122 plus this round, with soft limits on, against off (this
Mac). Under loud forces the soft path let the whole flock run past its top speed: in
`aCirclingNoiseDisordersTheFlockWithoutSpreadingIt` the median speed was 1.29 to 1.36 times the
top, against 1.00 clamped, so the noise turned the faster flock less (order 0.865 against
0.703 off), and in `theSlimeGathersTheFlockIntoVeins` the 95th percentile was 1.11 against 1.00.
The last round's reading, that the soft path turns a push's along part into speed instead of
a turn, didn't hold up: letting a braking push act whole near the ceiling, where `tanh` had
damped it, changed neither test (order 0.866, veins 0.708). On hard techno a hit's lift, taken
over the headroom, gave the bulk half the hard clamp's lift, which with the bulk's lower speed
left the forms tighter.

The ceiling is now each particle's own (`softCeiling`): the top speed for three quarters of
them, as under the hard clamp, and for the rest, picked by their own number, up to Speed
Headroom times the unlifted top, along the square of how far into that quarter each is, so the
fastest are fewest. The events' lift is the hard clamp's for every particle (the division by
the headroom is gone), and a fast particle's room past the unlifted top counts toward the lift:
the kernel divides it by the hit's factor and the scatter's (`FlockUniforms.softSpeed.w`).
Speed Knee goes from 0.8 to 0.9, which took the bulk's bleed below the top from 10% to 2% of
the occupancy. A fast share of 0.25 with Speed Knee 0.8 left the forms 2 to 11% tight and the
sphere 10% collapsed; with 0.9 and the lift still divided, 2 to 10% tight; with the lift
undivided, within 2%. `mostStopAtTheTopAndAFewMayRunToTheHeadroom` holds the share, the
headroom and the lift's division.

`hardTechnoStaysTightWithoutCollapsing`, occupancy (framed) and order, on (this round) and off,
and on's speeds over the frame's top at the end (median, 95th percentile, fastest):

| formation | on | off | on's speeds |
|---|---|---|---|
| attractor | 0.224, 0.665 | 0.223, 0.665 | 0.63, 1.80, 2.75 |
| cells | 0.200, 0.935 | 0.200, 0.935 | 1.51, 1.73, 2.45 |
| columns | 0.222, 0.475 | 0.222, 0.474 | 0.89, 1.60, 2.85 |
| cymatics | 0.242, 0.594 | 0.241, 0.594 | 1.06, 1.81, 2.77 |
| director | 0.205, 0.604 | 0.206, 0.603 | 1.43, 2.34, 3.38 |
| field | 0.229, 0.624 | 0.228, 0.624 | 1.37, 2.05, 3.28 |
| lattice | 0.270, 0.432 | 0.271, 0.432 | 0.86, 1.56, 2.70 |
| mirror | 0.250, 0.532 | 0.250, 0.531 | 1.31, 1.90, 3.07 |
| nova (known issue) | 0.344, 0.647 | 0.341, 0.648 | 1.00, 1.78, 3.10 |
| ribbons | 0.226, 0.652 | 0.225, 0.653 | 1.20, 2.02, 3.29 |
| rings | 0.290, 0.670 | 0.288, 0.668 | 1.52, 2.20, 3.74 |
| sheets | 0.235, 0.593 | 0.235, 0.593 | 1.19, 1.82, 2.84 |
| shells | 0.212, 0.595 | 0.212, 0.596 | 1.15, 2.05, 3.49 |
| subFlocks | 0.240, 0.664 | 0.238, 0.663 | 1.04, 1.79, 3.43 |
| torusKnot | 0.235, 0.604 | 0.235, 0.603 | 0.99, 1.73, 3.50 |
| tunnel | 0.268, 0.596 | 0.269, 0.593 | 1.05, 1.77, 2.81 |
| vortex | 0.258, 0.698 | 0.254, 0.697 | 1.26, 1.86, 3.10 |
| galaxy (field form) | 0.174 | 0.176 | 2.25, 3.02, 4.03 |
| helix (field form) | 0.158 | 0.160 | 2.16, 3.14, 6.10 |
| sphere (field form) | 0.129 | 0.130 | 1.41, 3.36, 5.65 |
| torus (field form) | 0.150 | 0.151 | 1.36, 3.33, 5.79 |

Off, the speeds are within a few hundredths of on's (lattice 0.86, 1.57, 2.64; sphere 1.38,
3.26, 5.71): on hard music the speed spread and the hits already spread the speeds.

With soft limits on, the six claims the soak found failing at slice 5: the circling noise
(order 0.732 against none's 0.972, the bound 0.2 below it) and the slime (0.701 against 0.95
× 0.740) pass; the cymatics plate from its framing camera is filled 0.90, passing its 0.9
floor (0.91 off); the sphere under hard techno is 0.129 and passes its collapse bound; the
sphere's kernel steps as the fields-only one within its bound on this Mac (velocities 3.5e-6
on, 1.3e-6 off, the bound 5e-6). Explicit `fma` and `precise::` functions in `softSpeed`
changed that figure by nothing: both kernels already take the one `softSpeed`, and the
difference enters before it, in the sphere's own arithmetic (ADR 0251), whose part along the
velocity the hard clamp erases and the soft path keeps. The M1, where it read 5.8e-6, is still
to be measured. `theLitShareHoldsOnACalmSignal` still fails: the banks' contrast is 0.797
against the even haze's 0.795, the margin 0.04 (off 0.92 against 0.855). Keeping the haze's
wind out of the force scale, since its speed already carries the flock's pace, changed it by
nothing (0.803 against 0.799). So the default is off again.

The range of speeds on calm music is still the hard clamp's. Over the frame's top, the run's
median, 95th percentile and fastest, every 2 s: Breathe 1.23, 2.15, 3.22 on, 1.23, 2.20, 3.16
off; Louder 1.18, 2.05, 3.01 on, 1.15, 2.05, 2.96 off; Wormhole 0.95, 1.55, 2.83 on, 0.94,
1.58, 2.79 off. On calm music the ceiling seldom binds: the speed spread and the floor set the
speeds, so a higher ceiling for a few changes little. Letting the fast quarter keep the whole
force where calm music weakens it moved Breathe the other way (1.18, 2.14, 3.11), and was
dropped. The stills (`.build/item6-soft/round3/`) match the hard clamp's, a few more long
streaks on Breathe's sphere.

## 2026-12-14: the bulk at the pace, the few to the headroom

**Cause.** The fix round gave the bulk a ceiling at the top speed. With soft limits on, the
director gives calm music two thirds of its cut through the force scale and keeps a third on
the top speed, so on calm music the bulk's ceiling barely fell and the flock ran about as fast
as under the hard clamp. The fast quarter's ceilings, along the square of their pick, put few
past the bulk, and their drive past the knee decayed as fast as the bulk's, so a hit's speed
was gone in a fraction of a second. The range of speeds was the hard clamp's.

**Changes** (dd983730, 3bbb83f1):

- The bulk's ceiling and the knee are the flock's pace, Force Scale times the top
  (`softCeiling`, `softSpeed`), so calm music, which lowers the force scale, slows the bulk.
- The fast quarter's ceilings spread evenly from the pace to Speed Headroom times the top.
- Past the knee a particle's drive decays at `softRate` times (pace / ceiling)^3, so the fast
  few keep a hit's speed longer. The square read the same on medium and calm music and
  narrower on hard (below); the cube was kept.
- The bound's band acts whole whatever the force scale. It had been counted twice, once in
  the scaled forces and once in the whole ones, so it acted at 2 minus the force scale.
- The haze's wind, whose speed is the pace already, and the formations' and shapes' pulls
  leave the force scale: weakened with the rest, a calm haze's banks no longer stood out from
  an even one (`theLitShareHoldsOnACalmSignal`, which failed in the fix round).
- What reads speed for the light (the light itself, White Hot's heat, the speed palettes)
  reads it over the pace with soft limits on, over the top speed off, so a slow bulk isn't a
  dim one.

**Figures** (`SoftSpeedCorpus`, `VISUALIZER_SPEEDS`, soft limits on, Speed Headroom 3; the
99th percentile of the speeds over the pace, and the median speed in u/s; off, then the
square, then the cube):

| track | off | square | cube |
|---|---|---|---|
| medium, 02 Breathe | 1.94, 0.463 | 2.45, 0.463 | 2.54, 0.465 |
| calm, 03 Incandescent | 3.35, 0.2645 | 3.35, 0.242 | 3.49, 0.244 |
| hard, 06 Louder | 1.86, 0.598 | 2.25, 0.601 | 2.29, 0.596 |

The fast few run further past the bulk on medium and hard music, and calm music's median is
lower than the hard clamp's. The share at the grid's guard stays at most 0.0024.

**The five claims** that failed with the default on at Speed Headroom 3 (this Mac, load 40
to 67): `aStreamSlowsAsItsShapeFadesOut` (soft, 2.17 times the top lost in a frame against 2),
`aCirclingNoiseDisordersTheFlockWithoutSpreadingIt` (occupancy 0.238 against 0.232),
`aShockMovesOnlyWhatItsShellPassedAndLightsIt` (light 7452 against 7454),
`theSlimeGathersTheFlockIntoVeins` (0.715 against 0.701) and
`aCellsShowingClumpsAndAnotherCalmOneDoesNot` (median clumping 0.277 against 0.481).

Bisection, the default on at Headroom 3, one change reverted at a time (pass, or the figure
against its bound):

| reverted | stream | circling | shock | slime | cells |
|---|---|---|---|---|---|
| none | 2.17 / 2 | 0.238 / 0.232 | 7452 / 7454 | 0.715 / 0.701 | 0.277 / 0.481 |
| bulk at the pace | 2.17 | 0.238 | 7452 | 0.715 | 0.320 / 0.455 |
| even spread (back to pick squared) | pass | pass | 7443 / 7447 | 0.708 / 0.703 | 0.271 / 0.369 |
| the cube's coast (decay at `softRate`) | pass | pass | pass | pass | pass |
| band whole | 2.17 | 0.238 | 7452 | 0.715 | 0.319 / 0.468 |
| wind whole | 2.17 | 0.238 | 7452 | 0.715 | 0.293 / 0.508 |
| shapes' pulls whole | 2.11 | 0.238 | 7452 | 0.715 | 0.277 / 0.481 |
| light over the pace | 2.17 | 0.238 | 7452 | 0.715 | 0.277 / 0.481 |
| all | pass | pass | pass | pass | pass |

The cause is the coast: every fast particle's drive decayed up to 27 times slower than the
bulk's, so a steady push carried the fast quarter to its ceiling at any force scale, and at
Force Scale 1 that ran a loud flock looser. The square's and the linear coast fail too (the
linear one only the slime, 0.704 against 0.703).

**The coast on a hit or calm music** (c330e2f7). The coast's exponent is 3 while a hit
lights the particle (`struck` past a quarter, eased below) or once calm music has cut the
force scale by a third (eased between 1 and two thirds); otherwise the drive decays at
`softRate`, and a steady push settles where the old drag put it. With the default on at
Headroom 3 the five pass, as do `theLitShareHoldsOnACalmSignal` and the soft speed tests.
A coast on the hit alone passed the five but left calm music's fast few in the bulk
(`calmStaysUnderTheCeilingAndAFewStillRun`'s fastest 0.586 against 0.9, the calm track's 99th
percentile 3.04 against the hard clamp's 3.35).

Figures on c330e2f7, over phase/99-visualizer at 08de3266, Headroom 3:

| track | off | on |
|---|---|---|
| medium, 02 Breathe | 1.93, 0.4635 | 2.06, 0.4648 |
| calm, 03 Incandescent | 3.40, 0.2649 | 3.51, 0.2502 |
| hard, 06 Louder | 1.89, 0.5976 | 2.36, 0.5958 |

With the cube, Breathe at 100 s showed a crisp circle on the haze's right, the share at the
grid's guard 0.048 against the hard clamp's 0.023. With the coast on a hit or calm music it is
0.030 against 0.022, and the edge thins out in streaks as the hard clamp's does
(`.build/item6-soft/medium-100s-on-edge.png` beside `-off-edge.png`).

**Still off.** Two things keep the default off:

- Breathe's 99th percentile over the pace is 2.06, short of 2.2. Breathe runs at Force Scale
  about 1, where only a hit coasts. Every coast that reached 2.2 there with no hit (the cube,
  the square, and `softRate` times (pace / ceiling)^1 unstruck, 2.29) failed
  `theSlimeGathersTheFlockIntoVeins` at Force Scale 1, by 0.0003 to 0.014; at the hit-only
  coast its margin is 0.0005 (0.7004 against 0.7009).
- At Headroom 3 `calmStaysUnderTheCeilingAndAFewStillRun` fails: it asks that a kick carry
  one particle past Speed Headroom times the top, 1.35, in five frames, and the fastest
  reaches 1.013. It passes at Headroom 2, the default. With the default on and Headroom 3
  `hardTechnoStaysTightWithoutCollapsing` also fails on the tunnel (occupancy 0.117 against
  its 0.12 floor; the sphere 0.122).

**At Headroom 2.** Headroom 3 is not taken: `calmStaysUnderTheCeilingAndAFewStillRun` is
written for 2, and the tunnel's 0.12 floor stands. With the default on at Headroom 2 the even
spread failed `theSlimeGathersTheFlockIntoVeins` (0.707 against 0.701); along the square
again (78c5e2bd) the five claims, `calmStays`, the lit share and the soft speed tests pass.
Speeds, off against on: Breathe 1.93 to 1.94 (median 0.4627 to 0.4658), Incandescent 3.39 to
3.22 (median 0.2659 to 0.2386), Louder 1.89 to 2.03 (median 0.5967 to 0.5957). The default
stays off for one claim: `hardTechnoStaysTightWithoutCollapsing` on the tunnel, 0.1170 against
0.12 (the sphere 0.1221; off 0.1216 and 0.1244). The knee causes it: with Speed Knee at 1
the tunnel reads 0.1218 and the sphere 0.1247, while no coast (0.1169) or every ceiling at the
pace (0.1165) changes nothing. At Force Scale 1 the knee holds a loud bulk under its pace,
slower than the hard clamp holds it, and the tunnel's flock is tighter for it.

**The knee was not the cause; the bulk's floor was** (adb6a820). With the bulk at its pace
and no knee below it, the tunnel still read 0.1170; with the fast few's knee at the pace too,
0.1173; with no fast few at all, 0.1168. Speed Knee 1 had passed because the director wanders
the knee up to 1.05 times, past the pace, which let the bulk run up to 5% faster. What tightened
the tunnel was the floor: eased up at `softRate`, a slow particle of a field form lingers under
the lowest speed. Lifted at once, as the hard clamp lifts it, the tunnel reads 0.1217.

So the bulk, every particle whose ceiling is the pace, is held as the hard clamp holds it, with
the pace for the top: no knee, the floor at once, and a speed past a pace that fell eased down
at `paceRate`, 64 a second. Cut at once, `softLimitsChangeTheSpeedGradually` fails; eased at
the few's 16, the shock's light fails (1.0978 against 1.1), the calm flock lit brighter. Only
the fast few bend through Speed Knee toward their ceiling, ease up to the floor and coast.

**Still off.** With the default on at Headroom 2, every claim passes but one:
`hardTechnoStaysTightWithoutCollapsing` reads the tunnel 0.1214 and the sphere 0.1246 (off
0.1216 and 0.1244), the shock's light 1.1009 (off 1.1017), and the five claims,
`theLitShareHoldsOnACalmSignal`, `calmStaysUnderTheCeilingAndAFewStillRun` and the soft speed
tests pass, but `theSphereKernelStepsAsTheFieldOnlyOne` fails: its velocities come apart by
5.79e-6 against 5e-6 (off, it passes). The bulk's floor lifts one particle to 0.15 at once, and
the lift scales the step's rounding by the floor over the particle's speed. The hard clamp
lifts the same way; off, no particle of that flock sits where the rounding shows. An eased lift
passes the bound and fails the shock: a growth rate of 40 a second passes the sphere kernel
(and the tunnel, 0.1217) with the shock at 1.0998; at 50 to 80 the sphere kernel fails too.
The shock's light sat between 1.098 and 1.102 across every variant here, the hard clamp's
1.1017 included: that claim and the sphere kernel's bound decide the default, not the tunnel.

Headroom 2.5 was not tried: Headroom 2 is not yet green. Speeds at Headroom 2 after adb6a820
(`.build/item6/speeds-knee-h2`): the 99th percentile over the pace, then the median in u/s.

| track | off | on |
|---|---|---|
| medium, 02 Breathe | 1.93, 0.4633 | 1.95, 0.4668 |
| calm, 03 Incandescent | 3.41, 0.2653 | 3.24, 0.2401 |
| hard, 06 Louder | 1.90, 0.5988 | 2.02, 0.5979 |

The calm median is under off's, hard music's 99th percentile above it, and the medians on
medium and hard within 1% (+0.8%, -0.2%).

## 2026-12-15: on by default

The owner, asked whether to loosen the one rounding bound to turn soft speed limits on: "yes do
this and turn them on". Soft Speed Limits defaults to on, Speed Headroom stays 2, and the lever
stays for the hard clamp. `OrganicShapeTests.sphereRounding`'s velocity bound goes from 5e-6 to
7e-6, the only assertion changed: on this Mac (M5 Max) the sphere's kernel and the fields-only
one step the velocities 5.789e-6 apart with the default on. The same bound holds
`theKnotKernelStepsAsTheFieldOnlyOne`. No other test changed: the tests that compare off and on,
or that hold the hard clamp, already set the lever.

With the default on (this Mac, load 18 to 41), `VisualizerTests` with its soak tests (388
tests, the 5 standing issues of `eachShapeReadsFromItsFramingCamera`), `ChoreographyTests` (716)
and `VisualizerCorpusTests` (90) pass. `hardTechnoStaysTightWithoutCollapsing` reads the tunnel
0.1219 and the sphere 0.1245 against their 0.12 floor.

Speeds (`SoftSpeedCorpus`, `.build/item6/speeds-on-default`): the 99th percentile over the
pace, then the median in u/s.

| track | off | on |
|---|---|---|
| medium, 02 Breathe | 1.93, 0.4640 | 1.94, 0.4695 |
| calm, 03 Incandescent | 3.42, 0.2652 | 3.21, 0.2400 |
| hard, 06 Louder | 1.91, 0.6056 | 2.03, 0.6063 |

Stills (`Note17Stills`' director-edge shots, off in the top row and on below, at calm 03 100 s
and 110 s, medium 02 100 s and 120 s, hard 06 20 s and 30 s, `.build/item6/on/sheet.png`):
on reads as off. The hard and medium stills are all but the same; on the calm track on shows
fewer of the bright cyan and green accents and a slightly hazier frame at 110 s.

## Consequences

- With soft limits on, the director's top speed on calm music is higher than with them off
  (about 1.3× or more on the ambient test signal), and the forces carry the slowing: a
  measure of calm reads the top speed times the force scale, not the top speed alone.
- The steer kernel's soft path costs a few more instructions a particle (an `atanh`, a `tanh`
  and two `exp`); the off path is unchanged.
- Before slice 5's cap, measured with the toggle on (a local flip of the default, this Mac,
  load about 25), `hardTechnoStaysTightWithoutCollapsing` failed in 10 of 22 formations: every
  free formation's occupancy rose by 0.06 to 0.1 (vortex 0.254 to 0.323, rings 0.288 to 0.321, lattice 0.259
  to 0.342, sheets 0.235 to 0.317, columns 0.236 to 0.316, against 0.3) and its order fell
  from about 0.6 to about 0.3 (lattice 0.28, cymatics 0.28, shells 0.29, under the 0.3 band).
  The field forms held (helix 0.208, torus 0.193, galaxy 0.220). The cap fixed it.
- The `.soak` suites that read the steer kernel run with the default, on since 2026-12-15.
