# 0440. Swimmers feel the body

- **Date:** 2026-12-17
- **Status:** accepted

## Context

Phase 99, item 23. The owner, 2026-12-17, on Aleksi Perälä's "FI3AC2381010" at 0:36.4
(snapshot `2026-12-17T07-59-03`): "i like this swimmer background, but it looks like the
particles in the foreground sit separate from the swimmers in the background. is this true? i
want to make sure they are the same set of particles and simulation and can interact with each
toher." Told they share the density grid but a released swimmer skips the formation, the orbs
and the hits: "yes, more interaction with swimmers". And on Traversable Wormhole at 1:24.7, the
snare "could scatter parts, highlights, swimmers away from the scene, little moments and
fragments".

Before this, a swimmer (ADR 0433) left the steer kernel at its top (`FlockShaders.swift`,
`if (u.swim.x > 0.0 && swims(identity, u)) return;`) and `swimParticles`
(`SwimmerShaders.swift`) stepped it under the paused balance alone: the density's separation
against the swimmers' settling density, the slow flow, the bound and the guard, plus the
shoot-off (`SwimShoot`). The formation, the shapes, the orbs and every hit were left out.

## Where the swimmers sat

Measured at the still from the particles read back (`SwimmerPlacement`, a test helper): the
body's density where the swimmers are against where its own particles are (1 mixed through it
evenly), the share of swimmers in the body's denser half, their mean distance from the body's
centre over the body's own; and on the screen, in bins 48 by 27, the share off the body and, of
the rest, the shares in front of the body's nearest quarter in their bin, among its middle half
and behind its farthest quarter. At the owner's moment, his draw held (share 0.248), 2 million:

| | mingle | inside | radius | off the body | in front | among | behind |
|---|---|---|---|---|---|---|---|
| Swimmers feel the body 0 | 0.004 | 0.002 | 1.55 | 0.67 | 0.19 | 0.01 | 0.79 |
| 1 | 0.013 | 0.005 | 1.30 | 0.59 | 0.28 | 0.04 | 0.68 |

So the owner read it right: the swimmers were a shell round the body, half again as far out,
and where the body covers the frame four in five were behind it. The shared grid did it. A
swimmer's separation pushes it down the density's gradient wherever the density passes the
swimmers' settling density, a share of the whole spread's 1.14; the body settles at 6.45 and
stands at three times that (the swimmers read the body's median cell at 3.3 times the body's
settling density, their own at 0.1), so at the body's edge every swimmer is pushed out, hard.
The body is pushed off the swimmers' cells the same way, but its own pulls hold it. Behind, not
in front, is the camera: the shell's near side is off the frame or thin, its far side lies
under the body.

## Decision

**Swimmers feel the body, a directed value** (`Swimmers.Frame.feel`), the panel's **Swimmers
feel the body**, 0 to 1, default 1, in the look group. Its value goes to the uniforms' new
`swimFeel.x` (the uniforms grow by one float4, to 132), and the swimmers' kernel reads the
body's forces only where it is over 0: at 0 its step is ADR 0433's, bit for bit. Each share
below is of the body's own force at that place, times the lever:

- **Drawn in:** toward the bound's centre at 1 times the body's pace a second, at full
  strength from 0.3 of the radius out, against the push of the body's density. At 2 the
  swimmers gathered into one cloud in the middle of the owner's moment and lost cells on track
  15 (15 to 9); at 1 they hold.
- **The orbs:** 0.3 of each orb's push and pull.
- **The hits**, each a share of the body's, so cells bend and scatter and re-form: the kick's
  throw (ADR 0438) 0.4, the snare's throw 0.25 (unless the swimmers are thrown, below), a piano
  glint's push 0.4, a drop's burst and the build's release 0.4, their light at the same shares
  but a glint's, which lights a swimmer whole, as the body: a light, not a force.

The formation's and the shapes' springs are not among them. A spring pulls each particle to a
place of its own on the shape, which would make a swimmer a part of the shape and end its cell;
and the shapes' code sits behind the steer kernel's function constants, which the swimmers'
kernel would have to be compiled with once for each steer kernel.

**Tried and taken out: carried by the body, and its separation given up.** A swimmer among the
body (told by its grid cell moving past it at 1.5 to 3 times a swimmer's top speed: the
density can't tell them apart, since on track 15 the swimmers' cells are denser than the body)
took on its cell's mean velocity at 1.5 a second and gave up 0.9 of its separation. Rendered
without both at the owner's moment and on track 15, the swimmers sat where they did with both
(in front 0.26 against 0.28, behind 0.69 against 0.67; on 15, 0.40 against 0.38 and 0.45
against 0.41) and kept as many cells or more (24 against 16, 24 against 20): too few swimmers
reach the body's moving cells for either to act, and no test at 16,000 particles could show
them. They are out (rule 4).

**The snare may throw the swimmers** (`SnareTarget`, Choreography, held in `HeardSnare` beside
the spray). With each change of look the director draws who the snare's throw takes, from a
stream of its own (the track's seed `^ 0x04395A4E`, one number a draw): the body alone (0.4),
the swimmers alone (0.3) or both (0.3). It counts only while swimmers are out and Swimmers feel
the body is over 0; otherwise the body, as before. Thrown, the swimmers go each along its own
heading, turned aside up to half that way on each axis, as hard as the snare's throw picks (most
a little, a few far), out at up to 1.2 radii a second at strength 1 over 40 ms and back as far
over the next 0.46 s (`SwimThrow`, out and back as the kick's throw is), sized by the snare's
throw and the lever. With the swimmers alone the body's snare lanes are 0: the body holds.
The partial scatter's other parts (parts of the body, highlights, fragments) are not built.

## Measured

**Cells** (`SwimmerCells`, ADR 0433), 2 million, the director held to a swimmers draw, the
swimmers' own count first and the whole flock's in brackets. Tracks 05 and 15 use the copies
of Steam's snapshot ADR 0433 made; 36 at 60 s Steam's own snapshot with the camera free.

| moment | share | feel 0 | feel 1 |
|---|---|---|---|
| 05 at 80 s | 0.15 | 15 (6) | 9 (5) |
| | 0.4 | 4 (5) | 9 (3) |
| 15 at 150 s | 0.15 | 3 (5) | 6 (8) |
| | 0.4 | 15 (16) | 14 (18) |
| 36 at 60 s | 0.15 | 15 (0) | 6 (1) |
| | 0.4 | 18 (9) | 14 (10) |
| 42 at 36.4 s | 0.15 | 25 (0) | 7 (4) |
| | 0.4 | 11 (10) | 14 (7) |
| 42, the owner's draw | 0.248 | 11 (1) | 17 (5) |
| 42, the owner's draw, 4 million | 0.248 | 23 (2) | 15 (4) |

111 cells against 140 over the ten, 55 against 58 in the whole flock's count. Counts at one
still move by half either way from run to run (an earlier render of the same build, with the
trail and the pass, gave 151): fewer at share 0.15, where a few swimmers drawn toward the body
crowd into one or two loose clouds, and as many at 0.4 and at the owner's moment.

**Where the swimmers sit**, feel 0 then 1 (mingle, radius, off the body, in front, behind):

| moment | mingle | radius | off the body | in front | behind |
|---|---|---|---|---|---|
| 05, 0.4 | 0.001, 0.002 | 2.91, 2.54 | 0.85, 0.89 | 0.03, 0.22 | 0.97, 0.75 |
| 15, 0.4 | 0.021, 0.043 | 2.02, 1.77 | 0.75, 0.63 | 0.21, 0.40 | 0.68, 0.41 |
| 36, 0.4 | 0.003, 0.002 | 2.18, 2.11 | 0.29, 0.14 | 0.01, 0.01 | 0.97, 0.97 |
| 42, the owner's | 0.004, 0.013 | 1.55, 1.30 | 0.67, 0.59 | 0.19, 0.28 | 0.79, 0.68 |
| 42, 4 million | 0.004, 0.011 | 1.55, 1.30 | 0.67, 0.56 | 0.20, 0.28 | 0.78, 0.67 |

The swimmers come in a sixth to a quarter of the way, more of them lie over the body and in
front of it, and fewer behind; on 36 the camera, where the director put it, sees the body from
the side the swimmers aren't. Inside the body's dense core there are still few (the share in its
denser half 0.005 at the owner's moment): its edge pushes harder than the gather draws in.
Letting them through the core is the owner's call (below).

**Sharpness and fog** (lit edge p99, ADR 0400; fog), feel 0 then 1:

| moment | sharp | fog |
|---|---|---|
| 05, 0.15 / 0.4 | 0.370, 0.402 / 0.360, 0.411 | 0.304, 0.234 / 0.538, 0.450 |
| 15, 0.15 / 0.4 | 0.302, 0.325 / 0.295, 0.320 | 0.293, 0.362 / 0.558, 0.525 |
| 36, 0.15 / 0.4 | 0.213, 0.217 / 0.231, 0.238 | 0.330, 0.313 / 0.392, 0.344 |
| 42, 0.15 / 0.4 | 0.236, 0.275 / 0.246, 0.295 | 0.074, 0.083 / 0.246, 0.173 |
| 42, the owner's, 2M / 4M | 0.245, 0.282 / 0.235, 0.271 | 0.142, 0.146 / 0.152, 0.155 |

The edge is as sharp or sharper everywhere; the fog lower or the same but on 15 at share 0.15,
0.07 higher, at the noise's edge for one still. The lit share moves by 0.02 at most.

**The hits on the swimmers** (`SwimmersFeelTests`, 16,384 particles, share 0.4; rms in radii,
affine share by `HitStills.rigidity`, 1 a sheet):

| hit | swimmers' move, feel 0 / 1 | affine share |
|---|---|---|
| a kick of wave 1, 133 ms on | 0.0034 / 0.0124 | 0.004 |
| the snare, the swimmers alone, 83 ms on | 0.031 | 0.002 |

The kick's change to the swimmers' velocities is 0.29 as the throw goes out and 0.12 by 0.4 s,
which is where the flock's own drift apart has them at feel 0 (0.11): they are back at their
pace. The snare with the swimmers alone moves the body 0.001 against 0.141 with the body thrown;
the swimmers' moves point along their own headings (mean cosine 0.52, against 0.20 when the
body's throw takes them). The body's own figures don't change: its kernel is not touched, and
with the target the body its lanes are as they were.

**Frame time** (`FlockPerfTests`, the hard state, 2 million, 1920 by 1080, swimmers at 0.4,
this Mac, feel 0, 1, 0, 1 in turn; GPU ms mean, p95, worst; none over budget):

| feel | GPU | steer pass, swimmers' step in it |
|---|---|---|
| 0 | 5.04, 6.13, 6.53 / 4.61, 5.95, 6.18 | 3.21, 3.77, 4.17 / 2.60, 3.74, 3.85 |
| 1 | 4.97, 6.38, 6.59 / 4.66, 6.39, 6.59 | 2.31, 4.02, 4.33 / 2.39, 4.10, 4.20 |

The mean holds; p95 and the worst frame rise by about 0.3 to 0.4 ms, the orbs and the hits
read for 800,000 swimmers.

## Consequences

- One new lever, Swimmers feel the body, in the look group; 0 is ADR 0433's swimmers.
- `FlockUniforms` grows by one float4 (`swimFeel`); `theUniformsHaveNoPadding` counts 132.
- `SwimmersWiringTests.theReleasedFeelNoFormationPull` now runs at Swimmers feel the body 0,
  where it states what it did; at 1 the swimmers do feel the orbs (`SwimmersFeelTests`).
- `PianoKeysTests.aStruckNoteLightsTheFlockAtItsPlace` runs at Swimmers feel the body 0 too:
  seed 1's look has swimmers, and coupled they gather into its field and change who lies at
  the key's place (its place 2.2, 3.1 and 1.5 times as bright at gathers 0, 0.5 and 1,
  against 4.0 uncoupled: one still, which moves with any change to the swimmers). The glint lights the
  swimmers by `SwimmersFeelTests.aStruckNoteLightsTheSwimmers`.
- Open for the owner: whether swimmers should pass through the body's core (a stronger gather,
  which gathered them into one cloud, or the separation given up by density, which cost the
  cells on track 15, where the swimmers' cells are denser than the body); whether the gather
  toward the bound's centre, which on the owner's moment fills the form's hollow with cells,
  should rather go to the nearest part of the body; and the snare's target weights (0.4, 0.3,
  0.3).
- Plan item 27 (hits that travel through the body, bonds) is not built here; the swimmers read
  the same lanes the body does, so a travelling hit reaches them through `swimFelt` too.
- At 0 the step is ADR 0433's to the bit: a probe digest of every particle's position after 600
  frames of swimmers at 0.4 with shoot-offs matched the code before this change.
- **2026-12-22:** the gather is 1.5, was 1 (the owner: strengthen the pull). Features defaulted
  on since had narrowed `coupledSwimmersAreDrawnIn`'s radius ratio from 0.91 to 0.956, over
  its limit of 0.95. At 1, 1.5 and 2, the test's seed: 0.956, 0.916, 0.897; director seed 7:
  0.990, 0.970, 0.962; seed 1234: 1.002, 0.978, 0.950. Swimmers' cells (`SwimmerCells`, 2
  million, the test's music, share 0.4, mean of stills at frames 600, 900 and 1200) on the
  same three seeds: 12.7, 6, 9 at 1; 11, 8.7, 10.3 at 1.5; 8, 7.3, 9 at 2. 1.5 keeps them,
  and no run of dense cubes held over 1.5% of the swimmers. The owner's moment and track 15
  were not rendered again.
