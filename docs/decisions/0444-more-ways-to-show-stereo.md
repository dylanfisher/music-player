# 0444. More ways to show stereo

- **Date:** 2026-12-17
- **Status:** accepted; amends [0322](0322-the-stereo-sides-as-a-force.md) (its force, lever and
  default stand)

## Context

Phase 99, item 16. The owner looked at the stereo stills of 2026-12-13 and asked why on and
off look alike. The analysis reads each band group's pan and the mix's width; the orbs' lean
and the spread (ADR 0320) can't be seen, and the sideways force (ADR 0322) is off by default
because it empties the frame on a wide mix. The plan asked for three prototypes, each behind
a lever and judged on frames over time: light by side, colour by side and hits by side; and a
reading of why the force darkens the frame.

### The corpus's stereo image

`StereoSurvey` (`VISUALIZER_STEREO_SURVEY=all`, the cached features, no GPU) to
`.build/visualizer-corpus/stereo-survey.tsv`. The width's mean is 0.04 to 0.48 (a usual
master 0.1 to 0.25); the size of a group's pan, its mean, is 0.05 to 0.2 on most tracks and up
to 0.58 (Miles's So What, the high group). Four files are mono (04, 19, 32, 33: width 0). The
passages judged:

| use | track, second | what the survey reads there |
|---|---|---|
| light | 20 Floyd, Happiest Days, 11 s | the hits' pan 0.85, left |
| light | 39 Vladislav Delay, Kaikki Hyvin, 39 s | 0.76, left |
| tone | 38 Vladislav Delay, Otan Osaa, 20 s | width 0.63 |
| tone | 02 Vapourspace, Breathe, 171 s | width 0.71 |
| hits | 42 Aleksi Perälä, FI3AC2381010, 23 s | the hits' pan 0.42, right |
| hits | 35 Emahoy, Homeless Wanderer, 269 s | a solo piano, its hits panned 0.48 right |
| control | 06 Caspa, Louder, 70 s | width 0.04 over the track, its groups' pan under 0.16 at p90 |

## Decision

**Three directed values, each a lever in the events group, default 1**, from `StereoShow`
(Choreography, held in `StereoVisuals`, stepped in `stepStereo`): the music's amount times the
lever, on `Direction.stereoLight` and `stereoTone`, to two new lanes, `stereoSide` (the
camera's right and the hue's turn) and `stereoLight` (the left and right light, the hat's and
the snare's lean). A band group's pan under 0.15 counts as none (`deadPan`): most groups' mean
pan on the corpus sits under it, so a centred mix shows nothing, and a hard pan is still 1.

A particle's side (`StereoSideShaders.stereoSideOf`) is tanh of 1.8 times its place along the
camera's right in radii from the bound's centre, bent by two slow waves through the body of
0.3 radii: soft over the whole body, following its particles, with no line between the sides.

- **Stereo lights its side:** each group's onset times its pan past the dead zone, times 3,
  summed to a left and a right light, rising over 0.03 s and falling over 0.12 s (rule 4). In
  the steer pass the particle's glow is the most of the kick's wave's, the snare's and this:
  the side's light weighted by the particle's side, most on a few particles a hash picks (one
  in about seven takes over twice the mean), so a side sparks, not glows as one sheet. A light,
  no force (rule 17).
- **Stereo tints the sides:** the width from 0.15 to 0.45, smoothed, eased over 2 s, turns
  each particle's light about the gray axis by up to 0.35 radians times its side: the right
  warmer one way, the left the other, the brightness kept. A mix under 0.15 wide keeps one hue
  exactly.
- **Hits start on their side:** each group's pan past the dead zone, eased over 0.25 s. The
  hat's share of the flock is 0.1 times 1 plus its lean times the particle's side, the lean
  1.6 times the high group's pan, at most 0.85; the snare's throw and its light are weighted
  the same way by the mid and high groups' pan, and a snare that takes a side (ADR 0442) turns
  that side's axis toward its pan; each piano note's place moves across the frame by half the
  mid group's pan, held within 0.92 of the edge. Each hit keeps its own forces and their mean;
  the near side takes more and the far side less, each particle its own way, so nothing moves
  as one sheet. No camera move.

**At a lever's 0** its lanes are 0 and the steer pass takes the old expressions. A probe
digest of every particle's position and light after 900 and 1,200 frames of kicks, snares,
hats and piano notes at 16,384 particles, on a mono mix and on one panned and wide, matched
the tip without this change, with the three levers at 0 and, on the mono mix, at 1
(`bd2133b2…`, `eb0bd81e…` mono; `14779e4a…`, `345c293c…` wide).

## Why a wide mix darkens the frame under ADR 0322's force

Read on Ed Rush's Mystery Machine (23), at 20 and 36 s, the moments ADR 0322's stills went
dark, Stereo Pulls the Sides at 0 and at 1, a frame each half second (`StereoShowStrips`'
`sides`, 2M particles):

| moment | inside the frame, off / on | spread along the right, radii | mean light | lit share |
|---|---|---|---|---|
| 20 s | 0.11 to 0.55 / 0.02 to 0.04 | 0.24 to 0.27 / 1.46 to 1.48 | 0.007 to 0.020 / 0.0001 to 0.0017 | 0.08 to 0.12 / 0 to 0.02 |
| 36 s | 0.54 to 0.60 / 0.02 to 0.06 | 0.18 to 0.19 / 1.23 to 1.38 | 0.0012 to 0.0016 / 0.0007 to 0.0037 | 0.010 to 0.014 / 0.007 to 0.018 |

The flock leaves the camera's framing: the push apart spreads it five to seven times wider
along the camera's right, well past the sphere, and only 2 to 6% of the particles stay in the
frame where a quarter to three fifths did. The push levels off a radius out, but at its most
it is stronger than the bound's pull there, and the camera, framing the flock's figure, does
not follow it out. The light per lit cell is not what falls. Not fixed here: it needs the
push to give way to the bound past the sphere and a round of its own stills; ADR 0322's lever
stays at 0.

## Measured

**Blind pairs** (`StereoShowStrips`, 2M particles, 960 by 540, 60 frames a second, each
passage from the track's start with its own seed and map): a strip of every fourth frame over
2 s, the whole frame, the lever at 0 against the prototype's lever at 1 and the others at 0,
sides drawn at random. In the scratchpad's `stereo/pair-N/` (`A-strip.png`, `B-strip.png`,
`what.txt`; the sides in `key.txt`), not kept in the repository. Lit edge p99 (ADR 0400) and
fog (ADR 0273), the mean of a frame in 6 over the 2 s; GPU ms of every frame drawn from a
second before, on a Mac shared with another builder's GPU runs (load 7 to 10 on 18 cores at
the start), so the times do not gate:

| pair | passage, lever | lit edge p99 off, on | fog off, on | GPU ms mean, p95, worst, off / on |
|---|---|---|---|---|
| 1 | Floyd 11 s, light | 0.1553, 0.1730 | 0, 0 | 9.17, 14.17, 65.8 / 9.28, 14.07, 63.0 |
| 2 | Kaikki Hyvin 39 s, light | 0.1482, 0.1914 | 0.192, 0.138 | 9.19, 14.89, 60.7 / 9.30, 15.53, 53.1 |
| 3 | Otan Osaa 20 s, tint | 0.3078, 0.3070 | 0.0003, 0.0003 | 19.13, 27.34, 142.6 / 20.36, 27.32, 158.6 |
| 4 | Breathe 171 s, tint | 0.2706, 0.2720 | 0.056, 0.055 | 10.72, 17.84, 68.4 / 10.87, 17.75, 70.8 |
| 5 | Perälä 23 s, hits | 0.3870, 0.3853 | 0.0013, 0.0045 | 16.88, 23.21, 123.2 / 15.07, 21.08, 115.2 |
| 6 | Emahoy 269 s, hits | 0.2503, 0.2581 | 0, 0 | 15.95, 23.38, 111.8 / 9.89, 14.80, 75.5 |
| 7 | Caspa 70 s, all three (control) | 0.2506, 0.2501 | 0, 0 | 10.38, 14.64, 81.4 / 11.30, 16.70, 86.1 |

What reads, judged on the strips: the light, on both passages, the panned side brighter on
its hits and fading between them, and its lit edge higher; the tint on Breathe's two-hued
palette (the left side bluer, the right more violet), not on Otan Osaa's many hues; the
piano's answers on Emahoy, its punch-outs held right of the middle where the panned-out run
puts them at the centre; the hat's and the snare's lean not on Perälä at 23 s, where the frame
is a field of strands and no snare throws in the window. The control's strips look alike, its
figures within the noise. All three are kept at 1; the tint is the weakest.

**Open: the hat's and the snare's lean are not seen in any strip**, only in the wiring test
(the snare's move 0.043 radii on its side against 0.005 on the other). Hits Start on Their
Side stays at 1 because what it adds costs nothing measured: the lean is one tanh and two
sines a particle, and only while a hat's or a snare's answer runs; the hits pairs' GPU times
with it on (15.07 and 9.89 ms mean) are no higher than off (16.88 and 15.95 ms), the noise
between runs on a shared Mac being larger than either. A strip held on a panned snare, or a
hat panned hard on a sparse look, is what would show whether the lean reads.

The wiring test's figures at 4,096 particles on a mix panned hard left: the light rises 8.6
times on the left against 1.2 on the right; the hue turns −0.18 radians on the left and +0.18
on the right; the snare moves the left side 0.043 radii rms against 0.005 on the right.

## Consequences

- Three levers, Stereo lights its side, Stereo tints the sides, Hits start on their side
  (events group, 0 to 1, default 1).
- `FlockUniforms` grows by two float4s (`stereoSide`, `stereoLight`);
  `theUniformsHaveNoPadding` counts 136. `hatShare` takes the particle's place.
- Tests: `StereoShowTests` (Choreography: the light by side and the dead zone, the tint by
  width, the hits' lean and the notes' move, the levers' 0 through the director);
  `StereoShowWiringTests` (GPU, 4,096 particles, about 0.7 s: light, tint and the snare's
  throw by side, and the levers' 0 to the bit). `StereoVisualsTests`' first test sets the
  three new levers to 0 with the older three, as its claim, the levers at 0 give the mono
  frame, asks.
- `StereoSurvey` (VisualizerCorpusTests) reads the corpus's image; `StereoShowStrips` draws
  the blind pairs and measures the sides' framing.
