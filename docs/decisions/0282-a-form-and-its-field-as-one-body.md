# 0282. A form and its field as one body

- **Date:** 2026-12-12
- **Status:** accepted

## Context

On 2026-12-12 the owner sent two screenshots from the running app, a helix and the wave
terrain's rings, and wrote: "these shapes are still looking too much like drawn figures on top
of a separate field." The plan's item for it (the fourteenth note's item 4): "One motion: a form
and the field around it never move as two layers."

What the code did, for the two pictures:

- **The helix** (and the galaxy, sphere and torus, ADR 0276's field forms). `organicField`
  works its forces out in the shape's frame (`local`, along the axis `a`, `b`, `c`) but read
  the velocity in the world's frame and added the force to the world's acceleration as it was,
  unturned. The formation axis is never the world's x, so every force of the field pointed the
  wrong way. A probe of the helix at full prominence, one strand, no warp, 20,000 particles
  after 300 steps: the particles' median distance from the strand was 0.91 shape radii; with
  the force turned back into the world's frame, 0.24. So the flesh never gathered: past the
  narrow skeleton, the flock stayed an even haze the form did not reach. The skeleton's
  particles, the tight share, were lit at 3 times their own number's light (0.45 to 3.2), a
  bright class, against the flesh's 0.25 and the free flock's flat 0.08 to 1: a hot line on a
  flat field, with nothing between. The calm haze's drift moved the free flock and not what the
  form held (`hold.organic`), so the two moved apart.
- **The wave terrain** (the second picture, 12 concentric rings: `shapeRings`; the spectrum
  landscape shares its code). A shape of places: the Shape Share's particles sit on 12 rings
  evenly spaced in radius, each place a stiff line spring (`shapeLineSpring`), one width all
  round; the rest of the flock gets no force from it at all and keeps its own light. The rings
  are a line drawing; the field under them is the free flock, which does not know they are
  there. The organic treatment leaves the terrains alone (`organicCharacter` nil), so nothing
  dims or couples it either.

## Decision

**One lever, Form and Field** (`Tune.formAndField`, the Look group, 0 to 1, default 1), in
`FlockUniforms.oneBody.x` beside the music's level in `y`. At 0 none of the new code runs and
the forces are the old ones; the code is in `FlockOneBodyShaders` and in branches of
`organicField`.

For the field forms:

- **The field's frame is fixed.** The velocity goes into the shape's frame and the summed force
  comes back out of it, so the flesh gathers to the form as ADR 0276 meant.
- **A long reach.** Every particle feels the form by its nearness, `1 / (1 + (d / 1.2R)²)`: half
  at 1.2 shape radii, a tenth at about three times that. By it the flock's motion eases toward a
  stream along the form (its tangent, each stretch its own way, as the flesh's carry) and round
  it, faster with the level, and gathers weakly toward it, so density rises toward the form from
  anywhere on screen and the field's streaks run along it.
- **An uneven stroke.** The wells' width is multiplied by a wave along the form and over time
  (more with the level), and where a second wave is high the skeleton's fall eases by up to 0.8,
  so the line thickens, frays, sheds and regathers.
- **Light by nearness, not class.** The treatment's cover, `hold.organic`, which
  `organicLight` lights a particle by and the calm haze's drift leaves alone, reaches the free
  flock round the form: up to 0.8, falling to nothing at 0.8 shape radii from the guide. So the
  field brightens toward the form and moves with it, and the flock farther off stays the dark
  free flock. `organicLight` itself is unchanged.

For the terrains: each place's ring radius is pushed by a slow wave, up to 0.25 of a spacing,
so the rings bunch and spread; each ring is spread across and in height by a width that swells
along it and with the level; and in a third wave's gaps the spring keeps 0.6 of its pull, so
the particles there drift toward the field. The first build pushed the rings up to 0.7 of a
spacing, spread them across by twice as much, and kept 0.15 of the pull in a gap: so much of
the share then sat off its even rings that `MusicLegibilityTests` read the terrains' placed
share at 0.83 and 0.82 here, 0.830 and 0.815 on the M1, against its 0.85. The ring's push did
most of it; with these it reads 0.88 and 0.89 here. The free particles stream round the axis
along the rings and gather toward the disc by their nearness to it, lit from 0.3 far off to 1.2
on it, and kept out of the calm haze's drift as near the disc as they are.

**The flow field is rounded alike in every steer kernel.** `flowAt`'s multiply-adds are written
as `fma`, in a commit of their own under the lever's.

## Alternatives considered

- **Lighting by the density grid's crowding** in `organicLight`, the first build, and then
  through a light factor of its own in `ShapeHold`. Both failed
  `theKernelSwitchIsInvisibleInAFade` (below); the cover needs no new field and no new branch
  in the shared code.
- **Leaving the flow field to the compiler and loosening the kernel-switch test's 1e-6:** the
  test guards that a fade from a shape to a field form shows no jump; a bound loose enough to
  hold the compiler's rounding would hold a real jump too.
- **Fast math off for the steer kernels:** it costs every kernel its speed to fix one function.
- **Correcting the frame for everyone,** lever or not: it changes the picture at 0.
- **A steer pipeline of its own:** a uniform does it; no new permutation.

## Consequences

- **Why `flowAt` is written with `fma`.** With the new code compiled into the fields' kernel,
  `OrganicShapeTests.theKernelSwitchIsInvisibleInAFade` failed for the helix at the lever's 0
  as at its 1: through the fade from the torus knot to the helix, the shapes' kernel and the
  fields' kernel, stepping the same particles, parted by 2.1e-5 (lever 0) to 1.5e-4 (lever 1)
  from frame 7 or 8, against its bound of 1e-6. The knot's frames reach none of the new code.
  Written out term by term into the particles' `w`, the first term that differed was `flowAt`,
  by one ulp at frame 0 (about 6e-8 in a velocity): under fast math the compiler fused its
  multiply-adds in one kernel and not the other, by what else each compiled. The gap grew
  through the positions into the density each particle carries, 256 to 512 in size. Each
  multiply-add written as `fma` is rounded once in every kernel, and the test passes at both
  ends of the lever, unchanged.
- **The plain picture moves by rounding only.** The flow field is the same function; its
  rounding changed, so the perf lane's picture digests for every state differ from before.
  None is committed: `FlockPerfPicture` writes them under `.build/visualizer-perf/` for two
  trees to be compared, so an experiment's baseline is now recorded from a tree with the `fma`
  commit. With the lever at 0, the hard and calm digests equal those of the `fma` commit
  alone, frame for frame.
- `FlockUniforms` grows by 16 B.
- The field forms' tests pass with the lever at 1, as do the terrains' and the shapes'
  legibility tests.

## Amendment: the older formations (2026-12-12)

**Context.** The owner's fourteenth note (the centred lattice emblem) and sixteenth (rings
over an even field). The four older formations (`formationPull`, ADR 0248) read as drawn:

- every element alike: each sheet, line, ring and column the same linear spring
  (`form · off`), evenly spaced on a grid through the flock's center, so the flock settles into
  a wireframe of equal strokes;
- the lattice split in thirds by each particle's pick, its axis a world axis 60% of the time
  and its grid centred on the flock's sphere: a symmetric wire cube, small and centred, the
  emblem;
- one light for all, so nothing near the elements differs from the flock between them; and
  the calm haze's drift moves the flock between the elements as much as on them, so the
  field slides past the figure;
- fixed measures: the thirds, the rings' circulation 0.15, no spin, no unevenness.

**Decision.** Under the same lever (one lever: it is the same treatment and the same
promise, 0 is the old picture), `formationPull` hands its work to `oneBodyFormation` when
`u.oneBody.x > 0`:

- **A showing's frame.** The axis leans by up to 0.4 rad toward a side the showing draws, and
  turns about itself by the spin; the grid shifts off the center by part of a spacing; and
  the pull is strongest round a point 0.45 sphere radii off center, losing up to 0.6 of it on
  the far side (not the rings: below). So the lattice is tilted, off center and dissolving on
  one side, and no longer a centred emblem.
- **Uneven elements.** Each element, by its place on the grid and the way along it, swells
  and thins its pull by a slow wave (up to e^±1 at full unevenness), lets most of it go
  (0.85) in a second wave's crests, so its particles loosen and regather as the gap passes,
  and moves off its even place by up to 0.15 of a spacing a wave.
- **A stream.** By its nearness to its element (half at 0.4 of a spacing), a particle's motion
  along the element eases, at a quarter of the spring's own rate, toward a stream at up to
  half the flock's top speed: each line its own way, each sheet its own way in its plane, the
  rings round.
- **Light and haze by nearness.** Light goes from 0.45 to 1.3 by the nearness, a little
  dimmer on the far side, and is divided down where the density passes 1.5 times the
  settling density, so a dense element doesn't burn out. Up to 0.8 of the haze's drift is
  kept off by the same nearness.

**Force parameters per showing.** `FormationMeasures`, drawn with the geometry (or when the
panel brings a geometric formation in) from a stream of its own, `seed ^ 0x0282F0A1`, so it
moves no pick: the lattice's share on its first axis 0.15 to 0.52 (the others split the
rest; middle 1/3, today's), the stiffness 0.6 to 1.4 (middle 1), the rings' circulation 0.05
to 0.25 (middle 0.15), the spin −0.12 to 0.12 rad/s (middle 0), the unevenness 0.3 to 1
(today's is 0, which no range is centred on), and a number placing the waves, tilt and
strong side. The music's level, eased over 2 s, moves them: unevenness ×(0.75 + 0.5 level),
stiffness ×(1 + 0.3 level), circulation and spin ×(1 + level). They travel in `oneBody.zw`
(the turn, the number) and one new float4, `formMeasures`. A formation no showing drew (the
director off) has the neutral values and number 0: no tilt, shift or strong side.

**Measured.** At the lever's 0 the picture is the base's exactly: 12 frame digests each of a
lattice and a rings state (2M, seed 7, hard) match the tree before. `hardTechnoStaysTight`
(occupancy, bound 0.3), lever 0 against 1: lattice 0.266 / 0.273, rings 0.303 / 0.288, sheets
0.271 / 0.255, columns 0.250 / 0.246. The first build let the rings lose their pull on the
far side too, and with the draws not yet reaching a held formation it read 0.310; keeping the
rings' whole pull, as the terrain's push was reduced, brought it under.

**Consequences.** `FlockUniforms` grows by 16 B. `formationPull` takes the velocity, the
crowding and an out value; the steer kernel multiplies the light by it and keeps the haze's
drift off by it, both exact at 1 and 0. The kernel switch test passes unchanged.

## Deferred

- Lighting by the grid's crowding, now that the flow field no longer parts the kernels.
