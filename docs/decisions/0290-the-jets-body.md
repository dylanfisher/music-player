# 0290. The fountain jet's body

- **Date:** 2026-12-12
- **Status:** accepted

## Context

The owner's seventeenth note, on the running app: the fountain's jet "still doesn't look at
interesting. needs more big and exciting emergent behavior, like the helix. helix results in big
swirling masses of 3 dimensional space that are really interesting, and the light plays off it
in unique ways. this is fountain, too small, stuck in sphere".

ADR 0287 gave the jet the helix's frame: the close camera, the size and place off the center, the
coherent steering and the organic light. Its stills showed what was left. On calm music at 12 s a
tall thin bright column with the disc crossing it as a sheet, at 40 s almost nothing in the frame;
on hard music the frame filled with even streaky fur, a thin seam of colour where the column was.
No body, no large-scale flow. The jet's channels were 2.5 to 12% of its radius wide; the free
flock followed the flow at 1.2 a second times a nearness that halved 0.45 radii off the
structure, so most of it never felt the jets; and the axis was a straight line.

## Decision

**A body per showing, from forces inside ADR 0283's flow.** `FountainJets` draws a body as the
fountain comes in, on a stream of its own (`seed ^ 0x0290_B0D7`), so the jets' own draws keep
their order: the entrainment (0.35 to 1), the girth (0.6 to 2.5), the churn (0 to 1), the kink
(0 to 1) and its waves (4 to 9 a shape radius), the bend (-0.4 to 0.4 radii) and its way across
the axis, and the billow (0 to 1). Each but the waves and the way wanders a quarter of its range
at most each way over 12 to 40 s while the fountain shows; the bend's way turns at up to 0.05 rad
a second. In the shader the entrainment runs at three quarters of its value between kicks, and
a kick, as strong as the drive and fading over 1.5 s, raises it to up to 1.25 times and the girth
by up to 35%; the jets' power, which the drive raises, sets the cell's speed and size and the
corkscrew's travel out along the jets. Nothing snaps: every value is continuous in time.

- **Entrainment** (`FlockFountainBodyShaders.fountainEntrain`): the structure's nearness reaches
  0.9 radii farther at whole entrainment and the free flock eases to the flow at up to 3 a second
  in place of 1.2. Round each jet a cell the size of the form turns: in toward the axis near the
  disc, up along the column, out at the head and back down outside it, gathering toward its core,
  a ring round the axis whose core wobbles with the time. Its middle is half the jet's reach out
  and its size 0.45 of the reach plus 0.1 radii, so its inner side is the column. The ring's core
  is lit and its particles toned by their side of the ring, so `organicLight` shades it as it
  shades the helix's filaments.
- **Girth and churn:** the channel and its capture widen by the girth and swell and thin along
  the length by the churn; the churn adds turbulence through the column, strongest at its edge.
- **Kink and bend:** the axis bends, the two jets an S, and corkscrews from a fifth of the way
  out. The flow is worked out across the bent axis and its part along the axis is carried with
  the axis's slope, so particles follow the curve, not the old straight line.
- **Billows:** the lobes grow by up to twice, churn harder and spread out from their middles into
  the field, where the cell brings them back.

**Four levers, the Look group, 0 to 1, default 1:** Jet Entrainment, Jet Girth (the girth and
the churn), Jet Kink (the kink and the bend) and Jet Billows. Each scales its drawn values into
`FlockUniforms.fountainBody` and `fountainBend` (32 B). At 0 each gives ADR 0287's jet.

**Its own lines.** The body is a second copy of the flow with its terms among the old ones, in
`FlockFountainBodyShaders`; `fountainHold` runs it while the body's uniforms aren't 0 and ADR
0283's flow, untouched, while they are. Written as skipped blocks inside the old flow, the body
changed how the compiler rounded the old flow even with every block off: the jet's digest moved.
With the separate copy, all four levers at 0 give the jet of the commit before this one bit for
bit: positions, velocities and lights of 16,384 particles after 300 frames of the hard stand-in
track, director off and on, digests `2563a0f6…`, `ad34dcd3…`, `21a510b7…` and `eb1ea146…`,
`a8acca55…`, `77dd3e1f…`, on both trees; the helix and the wave terrain the same.

## Alternatives considered

- **Making the jet a field form** (`organicField`, with a guide along the two half-axes): it would
  get the helix's wells, warp and cross-drag, but adds a field kind to the steer kernel family
  (ADR 0284) and to the kernel-switch test, and its places would be the guide's, not the flow's.
  Kept for a later slice if the body doesn't read.
- **One lever for the whole body:** the four parts read differently (a curve, a mass, a cell);
  the owner can judge each.
- **Drawing from the jets' stream:** a later showing's power, collimation and lobe would change
  with the body's draws, and the director-off frames with them.

## Consequences

- Measured with the levers at their default: `theFountainJetIsFramedAsAFieldForm` 0.91 of the
  flock in frame (0.95 before), the core at 0.14 of the half frame (0.14), 0.71 out along the
  axis (0.43); `aFramedShapeReachesTheRenderer(.fountain)` the free flock's light 1.65 of the
  twin's (2.4), over its 1.5; `eachShapeHasNoFogAndNoWhiteCore`, fountain on calm music: fog 0
  (0.185 before), white 0, pastel 0.0013 (0.0036). The same run's landscape on hard music, fog
  0.214 over its 0.2, is the same at the commit before and not this change's.
- The body lowers the treatment's lit gain on the jet's free flock, to 1.57 of the twin's on the
  primary Mac and 1.41 on the M1 Max, with the fog fix's cover in: the cell gathers the free flock
  away from the jet's light and packs it, so the crowd caps dim it. Lighting the ring to win it
  back would bring back the haze the fog fix took out, so this is accepted, and
  `aFramedShapeReachesTheRenderer` measures the jet with Jet Entrainment at 0 (1.89).
- Not done from the research note's list: the disc's slow tilt and the light's change in the
  knots and channels (knot 3 to 1.5, jet 0.8 to 0.5).
- Cost: the body's flow runs only while the fountain shows with a lever above 0; the perf lane's
  matrix has no fountain state, so its rows don't move.
