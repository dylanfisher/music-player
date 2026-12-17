# 0433. Small swimmers

- **Date:** 2026-12-17
- **Status:** accepted, a prototype for the owner to snapshot

## Context

Phase 99, item 23, part 7. The owner, on Vapourspace's "Steam" (2026-12-15, paused at 266 s):
"i also like when pausing we get the more boid like emergent strcutures (head-tail spermlike
behaviors) ... making it so these emergent mini-cells can appear and move around the bigger
forces if possible"; and on "Sweep" (2026-12-16): "i wish we could replicate this kind of
slow emergent behavior in some of the director variations. i imagine the effects of the drums
and whatnot would be a bit more subtle, or could be reflected in the sperm creatures shooting
off".

## What makes the paused cells

Rendered offline from the owner's snapshot of 2026-12-15 at 20:10 (`./scripts/visualizer-corpus
snapshot` with `VISUALIZER_CORPUS_PAUSE`, 4 million particles, his 266.6 s and a 40 s pause):
the cells come back (sharp 0.35 against his frame's 0.26, lit 0.44 against 0.48, fog 0.68
against 0.69). Then at 2 million, from 30 s with a 40 s pause, one force at a time taken away
or set to its playing value, counted by `SwimmerCells` (below): the paused run has 2,009
dense structures and 51 cells; playing, 202 and 7.

| change from the paused balance | structures | cells |
|---|---|---|
| none (paused) | 2009 | 51 |
| no separation | 23 | 0 |
| plain separation (Spread Separation 1, not 2.9) | 1179 | 31 |
| settling density at the playing 6.45, not the spread's 1.14 | 159 | 5 |
| top speed 0.15, 0.2, 0.3, 0.45 (paused 0.1) | 1487, 759, 285, 96 | 50, 20, 7, 2 |
| spread 0 (cohesion, alignment and orb pulls back) | 272 | 9 |
| no wind, no jitter, no cell escape, no flow, no orb repulsion | 2012 to 2402 | 51 to 69 |
| the pause 5, 10, 20 s long | 230, 192, 1703 | 4, 2, 21 |

The cells are the density's separation alone, and three values make them:

- **Separation at a whole spread's strength:** Separation 1.5 times Spread Separation 2.9,
  about 4.4 (`FlockRendererUniforms.swift`, `flock.x`; the kernel's
  `pull * crowding * gradient / (density + 1)`, `FlockShaders.swift`).
- **A whole spread's low settling density**, 1.14 a cell of the density grid against the
  playing 6.45 (`settle`, Spread Density against Crowd Density): the flock is denser than
  that everywhere, so every particle is pushed down its density's gradient and none pulled
  back. The push from a clump's dense side is its head; the particles that trail out behind,
  where the density falls, are its tail.
- **No cohesion and no alignment**: at spread 1 `loose` is 0 (`FlockRendererUniforms.swift`),
  so nothing holds a clump to its neighbours or turns it with them.
- **A top speed at or under about 0.15 u/s**: IdleSleep's floor, 0.22 of the panel's 0.45, so
  0.1. Faster, the separation's push is spent on speed and the clumps smear into the sheets
  the playing flock makes.

A cell is about 400 to 450 particles at 2 million, 0.065 of the radius long, swimming at
0.1 u/s, and they form over 10 to 20 s once the sleep has reached that balance. Flow, wind,
jitter, cell escape and the orbs play no part. Nothing in it needs the song to be paused: a
playing look can hold the same balance for a share of the flock.

## Decision

**Swimmers, a directed value** (`Swimmers`, Choreography, kept in `HeardSnare` beside the
snare's spray so the director's own state stays as it was). With each change of look the
director draws, from a stream of its own (the track's seed `^ 0x04335A1D`), so its other
draws keep their order:

- whether the look has swimmers: a chance of 0.08 up to 0.5 by how quiet the music is (0.6
  calm, 0.4 slow), times `1 − 0.75 · driving` (`PulsePeriod.driving`), so rare on hard
  driving music;
- their share, 0.1 to 0.4 of the flock, larger on quieter music; on music at least 0.6 quiet,
  one swimmers look in five is of swimmers only, share 1;
- the scale of the body's answers to the drums while they hold, 0.3 to 0.7 (the director's
  kick, and with it Kick Wave and the snare's throw, which it sizes);
- the chance a kick or a snare shoots cells off, 0.3 to 0.7, its size, 0.5 to 1, and the
  share of places it shoots, 0.15 to 0.5;
- the ease, 1 to 2 bars: the share and the drums' scale move from where they were to the
  draw's by a smoothstep, so swimmers rise and fall through the change of look.

Each draw takes as many numbers whatever it decides. The hits draw from a second stream, so
how many hits a look heard moves no later look's draw.

**The released particles** are picked by their own number (a hash against the share), so the same
ones swim through a look and a larger share holds every one a smaller did. The steer kernel leaves a
released particle alone, and a kernel of its own after it (`SwimmerShaders`, `swimParticles`) steps
it: the density's separation at the whole spread's strength, settling at the whole spread's density
times the share released (the paused flock settles there whole, a share of it at as much of it), no
cohesion, no alignment, the slow flow, the bound and the guard, and a top speed 0.25 of the panel's,
under the soft limits. The formation, the shapes, the orbs and every answer to the music are left
out. Its light is the paused flock's, its speed against its own top, raised by `1/√share` up to
twice, so a few cells show beside the body.

**A shoot-off** (`SwimShoot`, rule 17): on a kick or a snare the director lets through, at the
look's chance, the swimmers in a share of places (cubes of 0.12 of the radius, about a cell
and its tail, so a cell goes as one) are pushed along their own velocities for 0.1 s, up to
0.4 u/s more at size 1, the hit's size half on the softest music and whole at the hardest
kick; the top speed's lift fades over 0.4 s. Each cell goes the way it swims; no sheet moves.

**Swimmers**, a row in the panel's look group, 0 to 1, default 1: the share and the drums'
scale's departure from 1 are multiplied by it. At 0 the uniforms' two new lanes (`swim`,
`swimFlock`) are 0, the swimmers' kernel is not dispatched, and the frame is today's bit for
bit.

## Measured

**Cells while playing.** `SwimmerCells` (a test helper) counts them from the particles read
back at the still: 26-connected runs of cubes 0.02 of the radius on a side, each holding at
least twice the mean occupied cube's count, of 30 particles or more; a run is a cell when
its velocities agree (coherence over 0.7), it is at least 2.5 times as long along its
heading as it is wide, and its densest cube lies ahead of its centroid by a fifth of its
length: a head with a tail behind. Counted over the whole flock and over the swimmers
alone, 2 million particles, the director held to a swimmers draw (`VISUALIZER_SWIMMERS`)
from the first frame, the camera where the director puts it. The paused reference is 51.
Tracks 05 and 15 have no snapshot of the owner's, so their moment is a copy of Steam's with
the track changed: Steam's look is pinned on them.

| moment | none | share 0.15 | 0.4 | 1 |
|---|---|---|---|---|
| 05 at 80 s, cells (swimmers' own) | 0 | 3 (10) | 8 (7) | 4 (4) |
| 15 at 150 s | 3 | 5 (5) | 13 (12) | 19 (19) |
| 36 at 60 s | 1 | 1 (12) | 5 (11) | 24 (24) |
| at 4 million: 15 at 150 s | 5 | | 17 (31) | |
| at 4 million: 36 at 60 s | 1 | | 10 (10) | |

"None" is Swimmers at 0: on 15 at 150 s the director had drawn a swimmers look of its own,
share 0.16.

The cells are the paused ones' shape: 0.05 to 0.08 of the radius long, swimming at 0.1 to
0.14 u/s. A playing look has a fifth to a half of the paused flock's cells; at share 0.4
they show as a scatter of small curled cells round and through the body, most where the body
is not. Settling at the whole spread's density, not its share of it, made half as many and
left them hidden in the body's haze; the light's raise brings them up beside it.

**Sharpness** (lit edge p99, ADR 0400), the same moment at Swimmers 0 first: 05 0.356,
then 0.358, 0.365, 0.344 at share 0.15, 0.4, 1; 15 0.207, then 0.283, 0.275, 0.287; 36 0.186,
then 0.189, 0.209, 0.265; at 4 million, 15 0.162 then 0.259 at 0.4, and 36 0.160 then 0.187.
At or above the moment without everywhere but 05 at share 1, 0.012 under. The fog figure
rises with the share (36: 0.26 to 0.50; the owner's paused frame is 0.69): the swimmers'
scatter is fog by that measure.

**A shoot-off** (`aShootOffPushesSwimmersAlongTheirOwnWays`, 16k particles, every place
shot): the moves' mean cosine with each swimmer's own velocity 0.72, the affine share 0.03,
the translation 0.001. Rendered on Steam (2 million, share 0.4, half the places, size 1), the
shot cells streak along their headings at +60 and +120 ms and are back at the swimmers' pace
by +500 ms; the cells beside them go their own ways.

**Frame time** (mbp2021, 2 million, 1920 by 1080, the perf test's hard state with the
director held to a swimmers look, mean, p95 and worst in ms):

| swimmers | steer pass | frame on the GPU | frames over budget |
|---|---|---|---|
| none | 4.34, 4.47, 7.20 | 7.38, 8.32, 10.22 | 11 |
| none, again | 4.51, 6.17, 8.50 | 7.39, 8.38, 9.83 | 13 |
| share 0.4 | 3.39, 4.47, 6.92 | 6.07, 6.51, 9.68 | 5 |
| share 1 | 1.72, 3.67, 3.87 | 3.14, 3.46, 3.68 | 0 |

A swimmer's step is cheaper than the body's, and a scattered flock draws faster.

**The kernel.** The swimmers' step was first a branch inside the steer kernel. On this Mac
(M5 Max) that moved the steer kernels' rounding apart, and `theKernelSwitchIsInvisibleInAFade`
failed on the helix (2e-4 apart, held to 1e-6) with no swimmer out; mbp2021 passed it. In a
kernel of its own (`swimParticles`), dispatched after the steer on its encoder only while
swimmers are out, with an early return in the steer kernel, the test passes and the
shoot-off's figures are the same to the last digit.

## Consequences

- The owner snapshots it. Open for him: how often a look has swimmers (0.08 to 0.5), the
  share (0.1 to 0.4, or whole), and whether the cells should keep the body's colour.
- `FlockUniforms` grows by two lanes; `theUniformsHaveNoPadding` counts them.
- Director.swift is at its 1,000 lines, so the swimmers' calls live in `HeardSnare`'s
  drum step.
