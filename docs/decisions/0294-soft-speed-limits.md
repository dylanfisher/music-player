# 0294. Soft speed limits relative to the top speed

- **Date:** 2026-12-12
- **Status:** accepted for slices 1 to 4; slice 5, on by default, not built

## Context

Phase 99, build-order item 6 (the owner, 2026-12-12): particles should get a wider range of
speeds, and calm music should still look calm. The hard clamp at the end of the steer kernel pins
every speed between the lowest and the top speed. The old soft limits replaced it with a drag,
`Speed Limit Drag × (speed − top)`, and a guard at four times the top. The drag settles a pushed
particle about push ÷ drag past the top in absolute units, while the director lowers the top for
calm music and leaves the forces as they are, so on calm music the overshoot was several times
the top speed, up to the guard: ambient tracks and fields ran too fast with soft limits on.

## Decision

Every change is on the soft path. With Soft Speed Limits off the kernel, the director's top
speed and every exact-match test are as before, bit for bit (rule 2).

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
Top Speed; its part across is kept whole. A lower top speed slows the flock's speeding up but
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
| Speed Knee | 0.3–0.95× | 0.7 | orchestrated: calm 0.95–1.1×, hard 0.85–1.05×, 140 s wander |
| Force Scale | 0.05–2× | 1 | `CalmForces`: two thirds of the calm terms' stops, soft limits only |

The two orchestrated specs are appended last, so every older value keeps its seeded phase.
`rate` and `ceilingRate` are fixed: they set how fast the clip answers, which the headroom and
the force scale already move, and the old drag's panel value was never directed.

## Not done

Slice 5, Soft Speed Limits on by default, with its help text rewritten and what reads speed
retuned (the speed and ember palettes, tracer fire, White Hot, streak length, Trails End at
Speed, the base top speed), and the seed-pinned share tests re-recorded. Until then the off
setting, the hard clamp, is the default and the first-run picture is unchanged.

## Consequences

- With soft limits on, the director's top speed on calm music is higher than with them off
  (about 1.3× or more on the ambient test signal), and the forces carry the slowing:
  `aCalmTrackMovesSlowerAndAHardOneDoesnt`, which reads the top speed, is a measure of the off
  setting only.
- The steer kernel's soft path costs a few more instructions a particle (an `atanh`, a `tanh`
  and two `exp`); the off path is unchanged.
- Measured with the toggle on (a local flip of the default, this Mac, load about 25),
  `hardTechnoStaysTightWithoutCollapsing` fails in 10 of 22 formations: every free formation's
  occupancy rises by 0.06 to 0.1 (vortex 0.254 to 0.323, rings 0.288 to 0.321, lattice 0.259
  to 0.342, sheets 0.235 to 0.317, columns 0.236 to 0.316, against 0.3) and its order falls
  from about 0.6 to about 0.3 (lattice 0.28, cymatics 0.28, shells 0.29, under the 0.3 band).
  The field forms hold (helix 0.208, torus 0.193, galaxy 0.220). Slice 5 starts from this.
- The `.soak` suites that read the steer kernel run with the default, off, so they are
  unchanged until slice 5.
