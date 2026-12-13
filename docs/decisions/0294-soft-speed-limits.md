# 0294. Soft speed limits relative to the top speed

- **Date:** 2026-12-12
- **Status:** accepted; slice 5 turned it on by default

## Context

Phase 99, build-order item 6 (the owner, 2026-12-12): particles should get a wider range of
speeds, and calm music should still look calm. The hard clamp at the end of the steer kernel pins
every speed between the lowest and the top speed. The old soft limits replaced it with a drag,
`Speed Limit Drag × (speed − top)`, and a guard at four times the top. The drag settles a pushed
particle about push ÷ drag past the top in absolute units, while the director lowers the top for
calm music and leaves the forces as they are, so on calm music the overshoot was several times
the top speed, up to the guard: ambient tracks and fields ran too fast with soft limits on.

## Decision

Soft Speed Limits is on by default. Off keeps the hard clamp, for comparison: every change is
on the soft path, so with it off the kernel and the director's top speed are as before, bit for
bit (rule 2).

**The clip** (`FlockSpeedShaders.softSpeed`). A speed passes unchanged up to the knee, Speed
Knee × top. Past it the excess is the ceiling's room times `tanh(z)`, room = (Speed Headroom −
Speed Knee) × top, where z is a drive the step's push past the knee raises (over the room) and
which decays at `rate`, 8 a second, the old drag's default. A steady push settles where the old
drag would have put it, bent toward the ceiling, Headroom × top, which nothing passes. The decay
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
Scatter still raise the top before the clip, so the ceiling follows them. With soft limits on
their factor is taken over the headroom, so the ceiling a hit raises is where the hard clamp's
top was (Top Speed when Hit 8 at Headroom 2 raises the top fourfold, the ceiling to 8 × top).
The panel defaults are unchanged, so the off picture is too. A shock on a calm flock with the
forces at 0.3 carries about 2% of the particles past twice the median, the rest well under the
ceiling (`calmStaysUnderTheCeilingAndAFewStillRun`).

**Directed values** (rule 7), each with its panel row, help, marker and ADR 0267 row:

| value | range | default | director |
|---|---|---|---|
| Speed Headroom | 1–4× | 2 | orchestrated: calm 0.8–1.1×, hard 0.95–1.25×, drop +0.15, break −0.1, 130 s wander |
| Speed Knee | 0.3–0.95× | 0.8 | orchestrated: calm 0.95–1.1×, hard 0.85–1.05×, 140 s wander |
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
- The `.soak` suites that read the steer kernel run with the default, now on.
