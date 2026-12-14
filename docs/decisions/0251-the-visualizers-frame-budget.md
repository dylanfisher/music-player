# 0251. The visualizer's frame budget

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99l. The owner: "our goal is steady 120 fps even at 2 million particles", and "make sure
that selecting different particle counts doesn't change the size of particles. i like when
particles look like 1 crisp pixel". At 120 Hz a frame has 8.33 ms, on the CPU and on the GPU
each. The owner's M5 Max at 5120×2880 drew 1.25M particles in 6.15 ms of GPU time while the
panel's "step" read 9.02 ms. This machine is an M1 Max with 32 GPU cores and a 3456×2234 screen.

## Decision

### How it is measured

`FlockPerfTests`, run with `VISUALIZER_PERF=<label>`, draws 240 frames of each state at each
count and scene size after 20 s of warm-up, with the scene cap off, and writes the CPU time of
encoding a frame, the GPU time of the frame, and the GPU time of each pass, mean, p95 and worst,
to `.build/visualizer-perf/<label>.txt`. The states: hard (the director over the hard test
pattern), calm (the ambient haze, its banks and slow trails) and burst (a burst every second).
Timing a pass puts it on a command buffer of its own and waits for it, so passes don't overlap;
the frame's own time is taken without that. CPU times are from the debug build `swift test`
makes, so they overstate a release build.

### What "step" was

The panel's "step X of Y ms" is the smoothed timestep: the mean interval between frames as they
were shown, against the screen's. Over 8.33 means frames missed the screen's refresh, whatever
the GPU time. Two things caused it at 6.15 ms of GPU:

- **The beat clock's vote, on the main thread, at every beat.** Each vote tried some 130 beat
  lengths and paired the kept onsets again for each, up to 276 pairs: 9.2 ms in a debug build.
  The pairs are now made once a vote (2.5 ms in debug), with the same result to the bit.
- **The GPU's own time near the budget.** The window server composites the 5120×2880 drawable
  on the same GPU, so 6.15 ms of the flock's leaves little for it; the passes below take that
  down.

### Why the draw grew with the screen

Before this phase the particles' draw took about 3.5 ms a million at 1920×1080 and 8.5 at
5120×2880, so it grew with the count and the screen both. Measured at 2M in the hard state:

- **Not the lines' length.** Drawn as lines, two million particles each made one pixel long took
  6.0 ms at 1080p and 13.5 at 5K, against 7.7 and 16.7 at their own lengths. Each line costs the
  hardware's tiler a primitive, and that cost grows with the target's size, whatever the line
  covers: at 5K the scene is 14.7 million half-float pixels, and a draw of millions of tiny
  primitives makes the tiler flush and reload it many times over.
- **Not the atomics as such.** The first builder's compute pass added each short line by atomics
  straight into three planes of counts the size of the scene. Two million single pixels that way
  took 0.8 ms at 1080p and 5.1 at 5K: at 5K the counts are 177 MB, past the M1 Max's 48 MB of
  system cache, and every add misses it.
- In the hard state nearly every line is over two pixels (99.7% at 1080p), so that pass listed
  them all for the hardware, which is why it gained nothing there.

### The changes kept

Ms a frame on the M1 Max after them, the scene 1:1 with the screen; the passes' means, each
timed alone. CPU is the debug build's encoding:

| State | Count | Size | GPU mean / p95 / worst | CPU mean / p95 | Splat | Steer | Trails | Lines | Last pass |
|---|---|---|---|---|---|---|---|---|---|
| hard | 1M | 1920×1080 | 3.78 / 3.98 / 4.09 | 0.19 / 0.17 | 1.53 | 0.32 | – | 0.91 | 0.23 |
| hard | 1M | 3456×2234 | 4.59 / 4.82 / 4.96 | 0.19 / 0.18 | 1.45 | 0.31 | – | 1.31 | 0.78 |
| hard | 1M | 5120×2880 | 5.91 / 6.25 / 6.36 | 0.18 / 0.15 | 1.51 | 0.32 | – | 1.81 | 1.46 |
| hard | 1M | 6016×3384 | 6.67 / 6.89 / 7.02 | 0.20 / 0.33 | 1.47 | 0.32 | – | 1.97 | 1.80 |
| calm | 1M | 1920×1080 | 3.64 / 3.74 / 3.80 | 0.11 / 0.12 | 1.47 | 0.32 | 0.41 | 0.65 | 0.19 |
| calm | 1M | 3456×2234 | 4.61 / 4.71 / 4.76 | 0.14 / 0.25 | 1.46 | 0.32 | 0.83 | 0.76 | 0.62 |
| calm | 1M | 5120×2880 | 5.82 / 5.95 / 6.08 | 0.12 / 0.19 | 1.44 | 0.32 | 1.41 | 0.92 | 1.09 |
| calm | 1M | 6016×3384 | 6.76 / 6.90 / 7.02 | 0.11 / 0.13 | 1.52 | 0.32 | 1.78 | 1.07 | 1.49 |
| burst | 1M | 1920×1080 | 3.51 / 3.69 / 3.99 | 0.19 / 0.19 | 1.52 | 0.33 | – | 0.70 | 0.23 |
| burst | 1M | 3456×2234 | 4.50 / 4.84 / 5.00 | 0.19 / 0.18 | 1.58 | 0.32 | – | 0.95 | 0.78 |
| burst | 1M | 5120×2880 | 6.03 / 6.35 / 6.46 | 0.19 / 0.21 | 1.34 | 0.33 | – | 1.68 | 1.48 |
| burst | 1M | 6016×3384 | 6.62 / 6.80 / 6.94 | 0.18 / 0.17 | 1.34 | 0.32 | – | 1.92 | 1.81 |
| hard | 2M | 1920×1080 | 5.99 / 6.26 / 6.40 | 0.20 / 0.17 | 1.56 | 0.61 | – | 1.83 | 0.23 |
| hard | 2M | 3456×2234 | 6.87 / 7.10 / 7.22 | 0.19 / 0.17 | 1.45 | 0.60 | – | 2.50 | 0.78 |
| hard | 2M | 5120×2880 | 8.66 / 9.25 / 9.46 | 0.21 / 0.35 | 1.62 | 0.61 | – | 3.32 | 1.46 |
| hard | 2M | 6016×3384 | 9.21 / 9.44 / 9.63 | 0.19 / 0.22 | 1.51 | 0.61 | – | 3.57 | 1.81 |
| calm | 2M | 1920×1080 | 5.73 / 5.94 / 6.02 | 0.11 / 0.15 | 1.45 | 0.61 | 0.66 | 1.48 | 0.19 |
| calm | 2M | 3456×2234 | 6.75 / 6.83 / 6.96 | 0.12 / 0.16 | 1.57 | 0.61 | 1.07 | 1.77 | 0.60 |
| calm | 2M | 5120×2880 | 8.01 / 8.13 / 8.17 | 0.13 / 0.27 | 1.50 | 0.61 | 1.63 | 1.92 | 1.08 |
| calm | 2M | 6016×3384 | 8.89 / 9.19 / 9.28 | 0.12 / 0.17 | 1.50 | 0.61 | 2.04 | 2.06 | 1.48 |
| burst | 2M | 1920×1080 | 5.59 / 5.97 / 6.30 | 0.19 / 0.18 | 1.57 | 0.62 | – | 1.60 | 0.23 |
| burst | 2M | 3456×2234 | 6.91 / 7.26 / 7.53 | 0.19 / 0.18 | 1.64 | 0.61 | – | 2.07 | 0.78 |
| burst | 2M | 5120×2880 | 8.87 / 9.39 / 9.64 | 0.19 / 0.20 | 1.39 | 0.62 | – | 3.07 | 1.46 |
| burst | 2M | 6016×3384 | 9.41 / 9.70 / 9.80 | 0.19 / 0.17 | 1.41 | 0.62 | – | 3.49 | 1.80 |
| hard | 4M | 1920×1080 | 11.78 / 12.29 / 12.44 | 0.20 / 0.18 | 1.72 | 1.19 | – | 4.87 | 0.23 |
| hard | 4M | 3456×2234 | 13.39 / 13.96 / 14.09 | 0.20 / 0.22 | 1.63 | 1.17 | – | 7.09 | 0.78 |
| hard | 4M | 5120×2880 | 17.23 / 18.82 / 19.09 | 0.19 / 0.21 | 1.71 | 1.19 | – | 9.12 | 1.46 |
| hard | 4M | 6016×3384 | 17.25 / 17.88 / 22.04 | 0.21 / 0.28 | 1.66 | 1.18 | – | 9.22 | 1.81 |
| calm | 4M | 1920×1080 | 10.92 / 11.09 / 11.18 | 0.13 / 0.25 | 1.69 | 1.18 | 1.25 | 3.75 | 0.18 |
| calm | 4M | 3456×2234 | 12.65 / 12.79 / 12.89 | 0.12 / 0.15 | 1.67 | 1.18 | 1.64 | 4.83 | 0.60 |
| calm | 4M | 5120×2880 | 13.79 / 13.91 / 13.98 | 0.13 / 0.23 | 1.64 | 1.18 | 2.13 | 5.09 | 1.08 |
| calm | 4M | 6016×3384 | 14.77 / 14.91 / 14.94 | 0.11 / 0.14 | 1.59 | 1.18 | 2.55 | 5.24 | 1.48 |
| burst | 4M | 1920×1080 | 11.01 / 11.92 / 12.54 | 0.20 / 0.21 | 1.72 | 1.22 | – | 4.36 | 0.23 |
| burst | 4M | 3456×2234 | 13.85 / 14.40 / 14.76 | 0.22 / 0.38 | 1.76 | 1.19 | – | 5.91 | 0.78 |
| burst | 4M | 5120×2880 | 17.98 / 19.62 / 19.89 | 0.19 / 0.20 | 1.53 | 1.21 | – | 8.69 | 1.46 |
| burst | 4M | 6016×3384 | 17.88 / 18.74 / 18.80 | 0.20 / 0.27 | 1.55 | 1.20 | – | 9.56 | 1.81 |

So on this M1 Max 2M holds 120 frames a second at its own 3456×2234 in every state (7.26 ms at
p95 at worst) and not at 5120×2880 (8.0 to 8.9 ms mean); 1M holds at every size up to 6016×3384
(7.0 ms worst); 4M holds nowhere. Above 1080p the lines and the last pass grow with the pixels,
the splat and the steering with the count only. The owner's M5 Max drew the old path 2.5 times
as fast as this one (1.25M at 5K in 6.15 ms, against 15.5 here), and if it draws the tiles as
much faster it would take 2M at 5120×2880 in some 3.5 ms and 4M in about 6.9 to 7.5, with room
left for the window server's composite. That is an estimate from one clip of the old path, not a
measurement.

After the review's fixes (the lists' overflow rule, the trail's jump and fade, the eased one
pixel, the clip, the exact pixel counts), the same run at 2M, ms a frame; none is more than
0.12 ms from the table above:

| State | Size | GPU mean / p95 / worst | Last pass | Lines | Slow trails |
|---|---|---|---|---|---|
| hard | 1920×1080 | 6.01 / 6.25 / 6.37 | 0.23 | 1.86 | – |
| hard | 3456×2234 | 6.93 / 7.14 / 7.31 | 0.78 | 2.56 | – |
| hard | 5120×2880 | 8.71 / 9.32 / 9.48 | 1.45 | 3.38 | – |
| calm | 1920×1080 | 5.74 / 5.97 / 6.03 | 0.18 | 1.50 | 0.68 |
| calm | 3456×2234 | 6.84 / 6.98 / 7.05 | 0.60 | 1.82 | 1.12 |
| calm | 5120×2880 | 8.13 / 8.25 / 8.50 | 1.08 | 1.97 | 1.70 |
| burst | 1920×1080 | 5.59 / 5.92 / 6.17 | 0.23 | 1.63 | – |
| burst | 3456×2234 | 6.96 / 7.32 / 7.72 | 0.78 | 2.12 | – |
| burst | 5120×2880 | 8.90 / 9.45 / 9.57 | 1.45 | 3.11 | – |

- **The lines drawn in compute, a tile at a time.** Each particle's line is worked out once and
  counted into the 32-pixel tiles it crosses; one threadgroup scans the counts into where each
  tile's list starts; each line is listed in its tiles; and one threadgroup a tile adds its
  lines' pixels in threadgroup memory, three fixed-point counts a pixel at 65,536 to 1.0, and
  writes the tile once into a half-float texture the last pass reads. A line lights the pixels
  whose centers it passes along its longer axis, as the hardware's lines do: a test holds the
  lit pixels and the light within 3% of the drawn lines' (the hardware's diamond rule lights a
  few more pixels at the ends of short lines). It needs an Apple GPU, the scene 1:1 with the
  target, no lens and no running trail, since the last pass reads each pixel at its own place;
  otherwise the lines are drawn as before. Hard at 2M: 14.1 to 6.0 ms at 1080p, 21.8 to 8.5 at 5K.
- **The slow trails in the same tiles.** Their segments are listed the same way, and each tile's
  threadgroup fades the trails' counts, adds its segments and writes the counts back, so the
  last pass only reads them. Calm at 2M, 5K: the trails 2.7 to 1.6 ms, the last pass 1.5 to 1.1.
  A segment longer than a streak, 48 pixels, is a jump (a respawn or a takeover), not a trail,
  and neither the tiles nor `trailVertex` draw it: it had drawn every pixel at a light divided
  by 48 at most, up to N/48 times too bright for the trail's life. The fade rounds each count up
  or down by chance, by a hash of the pixel and the time: truncating took a whole count off a
  frame, so a count under 1/(1-fade) decayed linearly, and 40 counts faded by 0.98 a frame were
  gone in 40 frames, not at 5 after 100.
- **The orbs' lens and burst skipped where they add nothing.** The last pass worked out every
  orb's terms within 16 radii of it, millions of pixels at 5K, with an exp, an atan2 and a cos
  for the lens and the burst though the lens is off whenever the lines are in tiles and the
  burst is zero between onsets. The last pass at 2M, 5K: 1.9 to 1.45 ms.
- **The banks' ways once a frame.** The four waves' directions were built at every particle; the
  uniforms carry them now. No measurable gain (the steer pass stays at 0.31 ms at 1M).
- **The beat clock's pairs once a vote**, above.
- **A calm frame far short of its lit share lets its banks and mirror go.** Untitled12, in its
  mirror look with the camera pushed in (36:56 to 40:12), sat under 0.6 lit for 9% of its
  settled time at 1M, with two thirds of its banks given and the light at its most. The banks
  now give the rest of the way from 0.15 short of the share (`Ambience.bankSparse`) to 0.3
  short (`bankEmpty`), and the mirror's share of folded particles goes with them; calm music
  only, and a frame at its share keeps both whole. Under 0.6 lit: 9% to 2%; contrast p95 1.89
  to 1.45, p50 1.05 as before; its dense banks still read white with detail.

### One pixel, and the trails' light

- **A streak under a speed is one pixel, and eases into the line over as much again.** At the
  slowest speed on a 5K or 6K screen a particle moves about a pixel a frame, and a line that
  long lights two pixels at half light each. Under `FlockRenderer.stillSpeed`, 90 pixels a
  second (a pixel and a half a frame at 60 fps), a streak is drawn as a particle at rest is:
  its head's pixel at the whole of its light. Between that and twice it the head eases from
  its pixel's center to where it is, and the length from 0.75 of a pixel to the line's, by a
  smoothstep, so nothing pops where the speed passes the threshold. The threshold is a speed,
  its step the frame's own (`u.motion.x` times the frames a streak spans), so 60 and 120 fps
  ease at the same speeds; under it the 120 fps streak is under 0.75 of a pixel. A line's light
  is divided by the pixel centers it passes (at least one), not its length, so its light is
  the same at every speed and phase: `aParticlesLightIsContinuousThroughTheOnePixelThreshold`
  holds it within 3% from 10 to 400 px/s at both rates. `trailVertex` and `trailLines` use the
  same rule, a trail's segment being a frame's travel. A tile line that passes no center lights
  its head's pixel, as the hardware's does. The hardware's lines light the same pixels but for
  a few at the ends, so their light for a line a few pixels long is up to 5% over (45% at 2
  px at 60 fps, in the ease).
- **A streak with an end behind the eye is clipped to a clip w of 0.05** in `streakOf`, so the
  tiles draw the part in front, as the hardware's clipper does, where they skipped the streak.
- **A slow trail lays light down by time, spread along it.** A segment lit each pixel it crossed
  with the trail's share of the particle's light, so a segment p pixels long laid down p times
  the light of one under a pixel, and fast trails were spiky; dividing by the pixels alone makes
  the light follow the frame rate. A segment now lays down light for the frame's time, spread
  over the pixels it covers, up to what crossing a pixel gave at `FlockRenderer.trailReach`, a
  pixel a frame at 60 fps on 1080 rows, so a slow or still particle doesn't pile light on its
  pixel. A second of trail holds the same light at 60 and 120 fps, and at twice the speed.

### Tried and dropped

- Walking every line with atomics into counts the size of the scene, however long: 90 ms at 1M
  at 6016×3384 in the hard state (the first builder).
- Adding short lines by atomics and listing the rest for an indirect draw (the first builder's
  pass, ae6d89b2), with a switch to drawn lines when few were short (5305f0c2): replaced by the
  tiles, which cost less in every state and size.
- The three counts side by side in one plane: the last pass took 0.7 ms longer at 6016×3384.
- **The splat in compute**, each sample added by atomics into four fixed-point counts a cell and
  written into the atlas: the splat went from 1.5 to 0.7 ms and the frame about 1.5 ms faster.
  But blended in half floats the momentum sums lose small adds, about a quarter of their size in
  a test frame, and the calm haze was tuned on that: with exact sums the even haze clumped (its
  contrast 0.91 to 1.16, above the banks' 1.08) and `theLitShareHoldsOnACalmSignal` failed.
  Holding each cell to the half floats' ceiling didn't bring it back. It would need the haze
  tuned again.
- The A/B the first builder left open: 11780e8e against 5305f0c2 at 5120×2880, hard, three runs
  each alternating, came out the same to 0.1 ms (1M 12.4, 2M 25.0); the 21.7 ms baseline at 2M
  was an earlier session's.

### Scaling before frames drop

`FeatureScale` watches the GPU's frame time. While it averages over 90% of the screen's interval
for half a second, it steps down; once under 60% for three seconds, it steps back. In order:

1. The density field is splatted from half its sample, every frame (ADR 0252: splatted every
   other frame instead, the whole frame's light pulsed at that rate).
2. From a quarter of its sample.

A sample is taken once and only while younger than four intervals, and a pause, a hidden
window or a resume starts the average and the timer over, so a frame that wasn't drawn doesn't
step it down. A step back saves more than the 0.3 between the thresholds can undo: stepping
down at 0.9 after a step back at 0.6 within 15 s doubles the wait for the next step back, 3 s to
at most 48 s, and a step down after a calm minute starts it over at 3 s.

The stats line says which step is in force. The particles' count and size never change for it:
only halving, when the user turns it on, changes the count. Nothing else scales: the rest of
the frame's cost is the particles' own (steering and drawing), which is the count.

### The device tier

The default is the most a Mac holds at 120 frames a second at its own screen's size. The frame's
cost is all but proportional to the count, so the tier grows with the cores, 2M at the M1 Max's
32, which holds them at 3456×2234 (above), times the generation's speed, rounded down to one of
the panel's counts, and at most 4M (`ParticleTier.most`): 5M would take an M5 Max about 8.6 ms
at 5120×2880, by the estimate above. A count picked in the panel is always drawn as picked:

| GPU | Cores | Default |
|---|---|---|
| Intel (the 2015 MacBook Pro) | – | 150,000 |
| M1 | 8 | 500,000 |
| M1 Pro | 16 | 1,000,000 |
| M1 Max | 32 | 2,000,000 |
| M1 Ultra | 64 | 4,000,000 |
| M2 Max | 38 | 2,000,000 |
| M4 | 10 | 500,000 |
| M4 Max | 40 | 3,000,000 |
| M5 | 10 | 1,000,000 |
| M5 Max | 40 | 4,000,000 |
| M5 Ultra | 80 | 4,000,000 |

Only the M1 Max's row is measured; the rest scale from it by cores and generation.
`ParticleTierTests` tables the M1 to M5 base, Pro, Max and Ultra, and a generation newer than
known, which takes the newest's speed. An Apple GPU that doesn't say its cores is taken for 8,
a base M1's, and logged: too many particles late-frames every frame and `FeatureScale` can only
slow the field, while a pick of more in the panel is one click, so an unreadable Max gets the
least that is safe, 1M on an M5.

### One crisp pixel

A particle whose streak is under a pixel and a half lights exactly its own pixel, at the whole
of its light: its head is snapped to the pixel's center and its tail drawn 0.75 px behind, inside
the same pixel, in the tiles and on the drawn lines alike. `OnePixelTests` checks it at 4096
particles at rest and with every streak between one and 1.5 pixels, in tiles and as lines, and
with `VISUALIZER_ONE_PIXEL` set at 150k, 1M, 2M, 4M and 5M at 1920×1080, 5120×2880 and
6016×3384 with the cap off, where the scene is the target's size. The count changes each
particle's light, not its size:

| Count | 1920×1080 | 5120×2880 | 6016×3384 |
|---|---|---|---|
| 150k | 91,636 heads, 2 strays, light 0.069 | 138,356, 4, 0.016 | 141,437, 0, 0.012 |
| 1M | 178,768, 0, 0.106 | 626,232, 10, 0.067 | 701,692, 16, 0.055 |
| 2M | 195,880, 0, 0.110 | 891,284, 12, 0.088 | 1,061,868, 18, 0.079 |
| 4M | 204,524, 1, 0.112 | 1,122,103, 14, 0.100 | 1,410,056, 24, 0.095 |
| 5M | 205,880, 0, 0.112 | 1,184,814, 6, 0.103 | 1,508,382, 17, 0.099 |

Heads are the pixels the particles' heads fall in, strays the lit pixels outside them (at most
24 in 1.4 million, where a tail crosses a pixel's corner), light the frame's mean. The lit
pixels match the heads to within 0.01%; the light, not the size, is what the count changes.

### The performance lane

Phase 99's last pass aims at 120 frames a second at 120 Hz, full screen, in HDR, on an XDR
panel. It is measured on mbp2021 (M1 Max, 32 GPU cores, built-in 3456×2234 XDR at 120 Hz, on AC
power), the slower of the owner's two Macs, so builders keep this Mac's GPU.

- **The sync.** `scripts/remote <host> <command…>` copies the checkout's tracked and unignored
  files to `~/remote-worktrees/<checkout folder>` on the host, without `.git` and keeping the
  host's `.build`, runs the command there under the GPU lock `scripts/test` takes for the
  host's own checkout (ADR 0270), and copies `--back` paths to `.build/remote/<host>/`. It
  refuses to send a file with a music extension. `scripts/perf-lane run <label> [VAR=value…]`,
  `ratchet` and `record` call it for mbp2021.
- **The matrix.** `VISUALIZER_PERF_MATRIX=lane` draws what the app draws full screen on an XDR
  panel: the scene 1:1 with 3456×2234 (mbp2021) and 5120×2880 (the primary Mac's Studio Display
  XDR), into a half-float target made as `MTKView`'s drawable is (private, a render target
  only), mapped to a headroom of 4, which takes the last pass's EDR branches as any headroom
  from 1.5 does. The counts are the device tier of the Mac it runs on and 2M: on mbp2021 both
  are 2M, on the primary Mac 4M and 2M. The states: hard, calm and burst as before; takeover, a
  fog field takeover at full weight over the hard pattern; lightning, the hard state with a
  chain-lightning strike forced every 90 frames at weight 1; and macro, the flock pulled whole
  into a macro-event's sphere. Takeover and macro set their frames with the director off, as
  calm does, since its own frame would replace them; so in those three the species run at the
  panel's value, where the director would gate them. Timed, each of the tiles' four kernels
  (bin, scan, list, raster) is a pass of its own, and the tiled pass's time is their sum.
- **The noise floor.** Three runs at one commit: the mean GPU frames of a row were at most
  0.12 ms (1.5%) apart, 0.03 ms on average.
- **The keep threshold.** An experiment is kept when it takes at least 0.2 ms, or 2% where that
  is more, off the mean GPU frame of the rows it aims at, in three runs each side, and the
  ratchet passes. From the sixth round, also when it takes at least 0.2 ms off their p95 or
  worst frame, with the mean no worse and no other row's p95 worse past the noise: at 120 Hz
  a frame over 8.33 ms is a frame missed whatever the mean, and the sort's frame, every 16th,
  sets the p95.
- **The ratchet.** `FlockPerfRatchet`, run only with `VISUALIZER_PERF_RATCHET` set (`1` checks,
  `record` records), draws the lane's matrix and fails when a row's mean GPU frame is more than
  3% (at least 0.2 ms) over its row in `Tests/VisualizerTests/Fixtures/perf-lane.tsv` for the
  Mac's `hw.model`, or its p95 more than 5% (at least 0.3 ms) over; a model with no rows fails.
  Each row's line gives its worst frame and its frames over 8.33 ms beside them, ungated. A
  gain past the margin prints how to record it again. It isn't part of `./scripts/check`: it
  needs a quiet GPU. The mean's floor was 0.15 ms until the owner widened it to 0.2 on
  2026-12-12: rows moved 0.05 to 0.1 ms between sessions on the same host, the code unchanged
  (calm and landscape in the nineteenth round), and performance no longer holds a feature's
  landing; the savings are collected in performance passes of their own.
- **The picture.** `FlockPerfPicture`, run with `VISUALIZER_PERF_PICTURE=<label>`, writes
  digests of what each state draws and of the particles' buffers, so a change meant to leave
  the picture alone is checked against its base to the bit.

The baseline on mbp2021 at 2M, ms, the means of three runs (each pass timed alone, the frame's
spread across the runs; CPU is the debug build's encoding):

| State | Size | GPU mean (runs) | p95 / worst | CPU mean / worst | Splat | Species | Steer | Slow trails | Tiles: bin / list / raster | Last pass |
|---|---|---|---|---|---|---|---|---|---|---|
| hard | 3456×2234 | 8.78 (8.76–8.82) | 9.07 / 9.39 | 0.36 / 2.78 | 1.54 | – | 3.35 | – | 0.60 / 0.58 / 1.08 | 1.02 |
| hard | 5120×2880 | 9.51 (9.49–9.54) | 9.75 / 9.92 | 0.35 / 3.03 | 1.50 | – | 3.29 | – | 0.54 / 0.50 / 1.15 | 1.87 |
| calm | 3456×2234 | 10.95 (10.94–10.97) | 11.24 / 11.50 | 0.14 / 0.33 | 1.30 | 1.23 | 4.31 | 1.43 | 0.48 / 0.43 / 1.01 | 0.83 |
| calm | 5120×2880 | 12.62 (12.61–12.63) | 12.80 / 12.94 | 0.14 / 0.33 | 1.34 | 1.26 | 4.30 | 2.23 | 0.49 / 0.45 / 1.16 | 1.50 |
| burst | 3456×2234 | 8.37 (8.36–8.38) | 8.72 / 9.02 | 0.36 / 2.80 | 1.35 | – | 3.77 | – | 0.51 / 0.44 / 0.85 | 1.03 |
| burst | 5120×2880 | 9.56 (9.56–9.57) | 9.88 / 9.99 | 0.36 / 3.01 | 1.38 | – | 3.74 | – | 0.59 / 0.61 / 1.30 | 1.88 |
| takeover | 3456×2234 | 9.22 (9.20–9.23) | 9.69 / 9.92 | 0.14 / 0.32 | 1.69 | 1.67 | 3.25 | – | 0.56 / 0.49 / 0.88 | 0.86 |
| takeover | 5120×2880 | 9.89 (9.88–9.90) | 10.36 / 11.22 | 0.14 / 0.31 | 1.68 | 1.67 | 3.15 | – | 0.52 / 0.46 / 0.92 | 1.55 |
| lightning | 3456×2234 | 9.66 (9.66–9.67) | 10.77 / 10.86 | 0.39 / 2.75 | 1.56 | – | 4.06 | – | 0.61 / 0.60 / 1.09 | 1.02 |
| lightning | 5120×2880 | 10.50 (10.49–10.50) | 11.70 / 11.90 | 0.37 / 2.80 | 1.52 | – | 4.25 | – | 0.55 / 0.51 / 1.17 | 1.87 |
| macro | 3456×2234 | 7.85 (7.78–7.90) | 8.11 / 8.41 | 0.14 / 0.25 | 1.94 | 1.87 | 2.53 | – | 0.58 / 0.50 / 0.63 | 0.85 |
| macro | 5120×2880 | 8.86 (8.85–8.87) | 9.19 / 9.38 | 0.14 / 0.33 | 1.94 | 1.88 | 2.60 | – | 0.53 / 0.49 / 0.81 | 1.54 |

The gradient, the swarm's waves, the count and the tiles' scan take under 0.1 ms each. Only
the macro-event holds 8.33 ms at 3456×2234; the hard state, 6.9 ms in the table above, is now
8.8, most of it the steering, 0.6 ms then and 3.3 now. Where the time goes, from these rows and
a run at 1M at 3456×2234:

1. **The steering, 2.5 to 4.3 ms, the largest pass in every state.** It follows the count: 1.68
   ms at 1M, 3.35 at 2M in the hard state, the same at both sizes. A forced strike puts its p95
   at 5.3 to 5.5 ms; the calm haze takes 4.3.
2. **The tiled lines, 1.8 to 2.6 ms.** Bin and list follow the count (0.32 and 0.29 ms at 1M,
   0.60 and 0.58 at 2M). The raster follows it more than the pixels: 0.62 to 1.08 ms from 1M to
   2M, 1.08 to 1.15 from 3456×2234 to 5120×2880; a gathered flock (macro) rasters in 0.63.
3. **The splat, 1.3 to 1.9 ms, at any size and any count from 1M**, since it splats at most a
   million; the most in takeover and macro (1.7 to 1.9).
4. **The species, 1.2 to 1.9 ms**, in calm, takeover and macro only, the panel's value with the
   director off, at any count from 1M (they splat the same sample).
5. **The last pass, 0.83 to 1.03 ms at 3456×2234 and 1.50 to 1.88 at 5120×2880**: it follows
   the pixels (×1.83 for ×1.91 the pixels) and not the count.
6. **The slow trails, calm only, 1.43 and 2.23 ms**: their raster follows the pixels (0.89 to
   1.66 ms), the rest the trailing particles.
7. **The CPU's encoding, 0.14 to 0.39 ms**, with the director's frames up to 3.1 ms at worst in
   a debug build: far from the GPU's time, but a worst frame to watch.

### The lane's first round: the steer pass (2026-12-10)

After the shape library and three fix passes the baseline was recorded again at 596842f2, the
means of three runs (at most 0.11 ms apart): hard 9.01 and 10.31 ms at 3456×2234 and
5120×2880, calm 11.15 and 12.91, burst 8.85 and 10.15, takeover 10.48 and 11.66, lightning
9.46 and 10.79, macro 7.84 and 8.81. The steer pass was 3.4 to 4.8 ms in all but macro.

**What each feature costs the steer pass.** `VISUALIZER_PERF_STEER_OFF` switches one feature
off at a time through the steer pass's uniforms alone, 120 frames from the same particles (their
buffers are copied before and put back after), at 3456×2234. Ms saved, against the mean of a
run with nothing off before and after them; – where the feature was already off:

| Feature off | hard | calm | burst | takeover | lightning | macro |
|---|---|---|---|---|---|---|
| steer, nothing off | 3.41 | 4.42 | 4.03 | 4.71 | 3.86 | 2.67 |
| (the two runs apart) | 0.09 | 0.01 | 0.17 | 0.06 | 0.02 | 0.02 |
| alignment | +0.08 | – | -0.04 | +0.01 | +0.06 | 0.00 |
| cohesion and separation | +0.10 | 0.00 | +0.07 | 0.00 | +0.11 | +0.28 |
| flow | -0.05 | 0.00 | -0.06 | -0.04 | -0.19 | -0.04 |
| noise | -0.44 | 0.00 | 0.00 | +0.29 | -0.53 | 0.00 |
| waves | +0.32 | +0.65 | +0.59 | +0.76 | +0.10 | +0.38 |
| lightning | – | – | – | – | +0.40 | – |
| slime | +0.39 | +0.40 | +0.42 | +0.45 | +0.40 | +0.10 |
| cells | +0.07 | +0.05 | +0.06 | -0.01 | +0.11 | -0.09 |
| species | – | +0.46 | – | +0.55 | – | +0.11 |
| orbs | +0.27 | +0.36 | +0.35 | +0.26 | +0.14 | +0.22 |
| planets | +0.08 | +0.11 | +0.01 | +0.08 | +0.06 | +0.03 |
| self-stir | +0.05 | +0.09 | +0.06 | +0.12 | +0.14 | -0.07 |
| macro pull | -0.08 | 0.00 | -0.04 | +0.01 | -0.08 | -0.94 |
| haze (the takeover's field) | – | +0.11 | – | +0.13 | – | – |
| banks | – | +0.03 | -0.06 | +0.08 | – | – |
| layers' color | 0.00 | – | +0.18 | – | -0.01 | – |
| formations, shapes, mirror, notes | – | – | – | – | – | – |
| all of them | +1.71 | +2.50 | +2.07 | +2.64 | +2.15 | +1.52 |
| the particles sorted by cell | +0.73 | +2.56 | +0.83 | +1.68 | +0.90 | +0.95 |

A feature switched off moves the flock for those 120 frames too, so a negative cost (noise in
hard and lightning, the macro pull) is the flock spreading over more cells, not the feature
being free. The features that cost most are the ones that read a grid: the waves, the slime,
the species and a strike each take 0.3 to 0.8 ms, about what one more texture costs; the orbs'
loop 0.14 to 0.36. With all of them off the pass still takes 1.2 to 2.0 ms: the atlas and the
gradient, the light and the particles' own reads and writes. Laid out in the order of their
cells, the same particles steer in 0.7 to 2.6 ms less.

Every feature at weight 0 is behind a branch on its uniform, so the formations, the shapes, the
mirror and the notes cost nothing here. Three paths aren't skipped at weight 0: the flow field's
sines when Flow Strength is 0, the gradient's read when cohesion, separation and bursting cells
are all 0, and the orbs' forces when all four of their weights are 0, though the loop still runs
for the planets and their light. In the lane's states those weights aren't 0, and branching
on them measured slower (below).

**Why the takeover's steering rose.** A particle's grid reads are scattered: particles sit in
the buffers in no spatial order, so the 32 threads of a SIMD group read 32 unrelated cells of
each grid, and how often those reads miss the texture cache follows how many cells the flock
covers. The fix pass's noise spreads the takeover's flock over more of the grid:

- With the noise kept off from the warm-up on (`VISUALIZER_PERF_WARM_OFF=noise`) the takeover's
  flock fills 3% of the grid's cells, and its steer pass takes 2.49 ms; with the noise, 53%
  and 3.17 ms (after the changes below; the same kernel and uniforms but for the noise).
- Switching the noise off for 120 frames from the spread flock saves 0.25 to 0.29 ms, its own
  arithmetic and the first second of the flock gathering; the rest is where the flock is.
- Sorting the spread flock's particles by cell takes 1.68 ms off the takeover (before the
  changes below), 0.7 off the ordered hard state: the same reads, in cache order.
- The takeover reads 12 grid samples a particle (the atlas, the gradient, the curl, the slime,
  the waves and the species, two slices each), 14 before the first change below; the grids'
  layout, not the count, moved it most.

**The experiments**, each against the one before it, three runs a side, all of VisualizerTests
passing on mbp2021 for each kept one:

1. Kept, 7417f68f: the bolt in the slime slope's w and the excitation in the wave slope's w,
   which the swarm kernel writes beside its own state, so the steer pass samples two of the
   swarm's textures where it sampled three. The picture to the bit. 0.21 to 0.49 ms off every
   row (hard 9.01 to 8.60, takeover 10.48 to 10.01, macro 7.84 to 7.60 at 3456×2234).
2. Dropped: the grids as 3D textures sampled once, with the hardware's trilinear filter. 0.35
   to 1.10 ms off, but the filter's weights are 8 bits (257 levels, measured), so the steering
   moved by up to 1/256 of a slice's difference, and `denseCellsEscapeAndBurstBackIntoTheField`
   failed (occupancy 0.609 against 0.610 wanted). It was also slower than the next one.
3. Kept, 9419009c: the grids as 3D textures, read in the same two slices at their centers and
   mixed as before. A cell's slices were a 64-pixel tile apart in the atlas, and the texture
   cache missed each separately; in a 3D texture they're close. 0.25 to 1.17 ms off every row
   (hard 8.60 to 8.20, calm 10.73 to 9.72, takeover 10.01 to 8.89 at 3456×2234); the steer
   pass 2.95 to 2.53 in hard, 4.00 to 3.01 in calm, 4.31 to 3.22 in takeover. Its reads
   differ from the atlas's in the last bits (the 2D and 3D filters are the same, 8-bit
   weights, measured), and the flock is chaotic: on the M5 Max
   `denseCellsEscapeAndBurstBackIntoTheField`'s one seed then filled 2.6% more of the sphere
   where it asked 3% (3.4% the commit before). Over sixteen seeds at 260 steps, the flock turned whole for
   each, the gain is the same on both trees and both Macs: 4.22% before and 4.17% after on
   the M5 Max, 4.34% and 4.26% on the M1 Max, one seed 1% from the mean (standard deviation),
   so the change moved the noise, not the behaviour. The test asks its 3% of the mean over
   six seeds now, 4.7 to 5.3% on both trees and Macs.
4. Kept, 56b39d4f: the species splatted by the flock's own splat into a second target, in place
   of a second draw of the same million points. The same sums in the same order. Calm 9.72 to
   8.69, takeover 8.89 to 8.12, macro 7.36 to 6.96 at 3456×2234 (0.4 to 1.0 ms at both sizes);
   the species pass 1.2 to 1.8 ms to 0.06, the splat 0.05 longer. The other states don't run
   the species.
5. Dropped: the tiles' scene in `rg11b10Float`, half the bytes the raster writes and the last
   pass reads. Nothing measurable (the raster 1.13 to 1.11 ms, the last pass the same), for 6
   and 5 bits of mantissa.
6. Dropped: skipping the three weight-0 paths above and the kick's exp between onsets, and
   giving the light the new position and velocity in place of reading them back. The picture to
   the bit, but 0.06 to 0.11 ms slower in hard, calm, burst and takeover, 0.03 slower and 0.08
   faster in lightning, 0.10 to 0.13 faster in macro: the branches cost about what they save
   where the weights are on.
7. Dropped: the steer pass in groups of 64 threads in place of 256. Within 0.05 ms everywhere.
8. Dropped: the grids sampled as halves. 0.01 to 0.11 ms slower, and a filtered value rounded
   to a half.

The steer kernel's pipeline holds at most 640 threads a group on the M1 Max (1024 on the M5
Max): its registers limit it. Cutting the cells, the species, the orbs, the macro pull, the
haze and the events all at once only raises it to 896, so no one feature holds the registers.

The baseline after them, at 56b39d4f, the means of three runs (at most 0.04 ms apart), ms:

| State | Size | GPU mean before | after | Steer before | after | Species before | after |
|---|---|---|---|---|---|---|---|
| hard | 3456×2234 | 9.01 | 8.20 | 3.39 | 2.54 | – | – |
| hard | 5120×2880 | 10.31 | 9.51 | 3.26 | 2.48 | – | – |
| calm | 3456×2234 | 11.15 | 8.69 | 4.39 | 2.99 | 1.35 | 0.06 |
| calm | 5120×2880 | 12.91 | 10.30 | 4.46 | 3.00 | 1.32 | 0.06 |
| burst | 3456×2234 | 8.85 | 7.57 | 4.06 | 2.78 | – | – |
| burst | 5120×2880 | 10.15 | 8.85 | 4.08 | 2.82 | – | – |
| takeover | 3456×2234 | 10.48 | 8.12 | 4.77 | 3.17 | 1.41 | 0.06 |
| takeover | 5120×2880 | 11.66 | 9.27 | 4.78 | 3.18 | 1.42 | 0.06 |
| lightning | 3456×2234 | 9.46 | 8.50 | 3.82 | 2.82 | – | – |
| lightning | 5120×2880 | 10.79 | 9.74 | 3.88 | 2.85 | – | – |
| macro | 3456×2234 | 7.84 | 6.96 | 2.66 | 2.23 | 1.81 | 0.06 |
| macro | 5120×2880 | 8.81 | 7.67 | 2.71 | 2.26 | 1.68 | 0.06 |

On the primary Mac (M5 Max) at 5120×2880 and 2M, one run each of d0094570 and 56b39d4f: hard
5.39 to 5.20 ms, calm 7.22 to 6.20, takeover 6.41 to 5.70 (its steer pass 3.45 to 3.14, the
species 0.83 to 0.02). Its caches are larger and the steer kernel's registers don't limit it
(1024 threads a group); the gains there are smaller.

At 3456×2234 burst, takeover and macro now hold 8.33 ms on mbp2021, and hard, calm and
lightning are 0.2 to 0.4 ms over. Two runs during this round had one row 0.9 ms slow while
something else ran on mbp2021; a row whose three runs disagree by more than the noise floor is
run again.

The same switches at 56b39d4f, ms saved, the rows that changed most:

| Feature off | hard | calm | burst | takeover | lightning | macro |
|---|---|---|---|---|---|---|
| steer, nothing off | 2.64 | 3.00 | 2.91 | 3.16 | 2.93 | 2.24 |
| (the two runs apart) | 0.14 | 0.01 | 0.20 | 0.03 | 0.14 | 0.01 |
| waves | +0.04 | +0.27 | +0.14 | +0.31 | +0.06 | +0.12 |
| lightning | – | – | – | – | +0.19 | – |
| slime | +0.11 | +0.26 | +0.13 | +0.31 | -0.04 | +0.12 |
| species | – | +0.24 | – | +0.30 | – | +0.12 |
| orbs | +0.38 | +0.34 | +0.41 | -0.04 | +0.17 | +0.34 |
| self-stir | +0.04 | +0.21 | +0.10 | +0.26 | +0.06 | 0.00 |
| all of them | +1.42 | +1.69 | +1.67 | +1.85 | +1.72 | +1.13 |
| the particles sorted by cell | +0.32 | +1.21 | +0.27 | +0.75 | +0.38 | +0.51 |

A grid's read now costs 0.1 to 0.3 ms where it cost 0.3 to 0.8, and sorting the particles
would still take 1.2 ms off calm and 0.75 off the takeover.

Not done in this round, for later: sorting the particles by cell every few frames (the largest
gain measured here, but each particle would need an identity of its own, since its noise, its
place on a shape, the sprites' share and the trailing share are chosen by its index), the
on-screen experiments (direct to display, pacing, the HUD's log), and per-pass times from
`MTLCounterSampleBuffer`.

**Rebased on the circling noise.** The round was rebased on the director's own module, hard
music's circling noise (ADR 0259) and the lightning front's carry at any frame rate. The bolt
the slime slope carries in its w is the one the carry leaves in the swarm's state, written
after it, so the packing holds; `aStrikeTravelsAtItsSpeedAtAnyFrameRate`,
`aCirclingNoiseDisordersTheFlockWithoutSpreadingIt` and the soak tests pass on both Macs. The
baseline at 6fd923ce, the means of three runs (at most 0.04 ms apart), against the round's
own and the fix pass's measure before the round:

| State | Size | Round, before the fixes | Fix pass, before the round | Rebased | Steer, round | rebased |
|---|---|---|---|---|---|---|
| hard | 3456×2234 | 8.20 | 9.50 | 8.76 | 2.54 | 2.63 |
| hard | 5120×2880 | 9.51 | – | 10.01 | 2.48 | 2.56 |
| calm | 3456×2234 | 8.69 | – | 8.76 | 2.99 | 3.08 |
| calm | 5120×2880 | 10.30 | – | 10.33 | 3.00 | 3.11 |
| burst | 3456×2234 | 7.57 | 9.72 | 8.44 | 2.78 | 2.89 |
| burst | 5120×2880 | 8.85 | – | 10.17 | 2.82 | 2.90 |
| takeover | 3456×2234 | 8.12 | 10.42 | 8.25 | 3.17 | 3.29 |
| takeover | 5120×2880 | 9.27 | – | 9.41 | 3.18 | 3.30 |
| lightning | 3456×2234 | 8.50 | – | 9.00 | 2.82 | 2.87 |
| lightning | 5120×2880 | 9.74 | – | 10.16 | 2.85 | 2.83 |
| macro | 3456×2234 | 6.96 | – | 6.97 | 2.23 | 2.24 |
| macro | 5120×2880 | 7.67 | – | 7.71 | 2.26 | 2.27 |

The circling costs the steer pass about 0.1 ms: 0.09 in hard, 0.11 in burst, 0.04 in
lightning, the states it runs in. Most of what the fixes added to hard, burst and lightning is
in the tiles: the bin, the list and the raster take 0.34 ms more in hard and 0.95 more in
burst at 3456×2234, the disordered flock's particles covering more of the screen. Against the
wandering noise it replaced, the circling is cheaper: with it kept off from the warm-up on, so
the noise wanders, the hard flock fills 65% of the grid's cells against 22% and its steer pass
takes 3.14 ms against 2.6 to 2.9. Switched off for 120 frames alone, the circling's own
arithmetic measured within the run's drift, 0.15 ms either way.

A cheaper form with the same motion exists: one random direction as the circle's axis and a
basis of its plane made from it without a square root, in place of two random directions, a
cross product and its length, the same uniform planes and phases. It would save two hashes, a
sine and cosine and two square roots a particle, a few hundredths of a ms where all of the
noise measures 0.11 to 0.21 in the states that circle, under the lane's 0.2 ms or 2%, so it wasn't made.

### The lane's second round: the tiles, the splat and the last pass (2026-12-10)

The baseline at e8bc3483, three runs, matched the recorded one within 0.01 ms (one takeover run
at 3456×2234 was 0.38 ms slow). Nothing in this round was kept, so it stands. Each experiment
below is against it, three runs a side, on mbp2021, 2M particles, GPU mean ms at 3456×2234 and
5120×2880.

1. Dropped: 512 threads a tile in place of 256, for every tile kernel. The particles' raster
   took 0.10 to 0.24 ms longer, the slow trails' raster 0.10 to 0.19 less: hard +0.11 and
   +0.19, burst +0.13 and +0.24, calm -0.05 and -0.16.
2. Dropped: each raster's threads of its own, 128 for the particles and 512 for the trails.
   The particles' raster 1.30 to 1.52 ms in hard (+0.28 and +0.33 the frame), less in calm and
   macro; 256 suits the particles. 1024 for the trails was slower than 256 (1.43 to 1.78 ms
   in calm). The trails' best, 512, saves 0.10 to 0.19 ms in calm alone.
3. Dropped: the slow trails' raster skipping a tile that held nothing and gets no segment,
   each tile's flag kept from frame to frame. Calm +0.35 and +0.40 with the flag set by every
   pixel holding light, +0.21 and +0.16 with one store a SIMD group: in calm the faint trails
   reach nearly every tile, so little is skipped and the check costs.
4. Dropped: one atomic for each SIMD group's lines in the same tile, in the bins and the lists.
   The bins 0.71 to 2.01 ms and the lists 0.73 to 2.91 in hard: the particles sit in no order,
   so a group's lines rarely share a tile and the loop runs once a lane. The tiles' atomics
   weren't contended; their scattered reads bound them.
5. Dropped: the drawn lines packed by the bin, one atomic a SIMD group, and the list's kernel
   run over them alone by an indirect dispatch the scan sizes. 0.01 to 0.04 ms off: nearly
   every line is drawn.
6. Dropped: the orbs' lens, core and burst terms skipped where their exponent is past 88 and
   the exp 0 in float, and the burst's rays (an atan2 and a cosine) skipped past its ring. The
   picture to the bit (a checksum of 120 frames with four orbs and bursts), but the last pass
   0.09 to 0.23 ms slower: the branches cost more than the exps they skip.

What bounds the splat and the last pass, from one run each with a part taken out:

- The splat takes half the time with half the points (1.89 to 1.01 ms in hard, 1.94 to 0.97
  in macro): it's bound by its points, not a fixed cost, so only fewer points or points in
  order would make it cheaper, and neither keeps the picture without the sort below.
- The last pass reading the tiles' scene and writing it, and nothing else, takes 0.27 to 0.58
  ms of its 0.83 to 1.85. Without the orbs' loop it takes 0.47 to 0.98: the orbs' halos,
  cores and lens, over the 16 radii each orb draws, cost 0.5 ms at 3456×2234 and 0.95 at
  5120×2880 in hard, burst and lightning, the rest the trails, the roll-off and the count of
  white.

**A design note: the particles sorted by cell.** Built in the third round below.

*What it would gain.* The steer pass's grid reads, the tiles' gathers and the splat's blends
all miss the cache because the particles sit in the buffers in no spatial order. Sorting the
same particles by cell (a CPU sort in the lane, `VISUALIZER_PERF_STEER_OFF=sorted`, since replaced by the renderer's own sort and `VISUALIZER_PERF_SORT_STEPS`) took off the
steer pass, 120 frames from the same particles, at 3456×2234: calm 1.26 ms, takeover 0.76,
macro 0.50, hard, burst and lightning about none at the rebased tree (the circling flock is
already tight there); before this round's changes 0.7 to 2.6 ms in every state. The tiles
would gain too (a SIMD group's lines in the same few tiles, the raster's gathers close), but
not measured: the experiments on them here found no cost in their atomics and the bins
themselves bound by their scattered reads.

*What it needs.* Each particle's index stands for its identity today:
- its noise heading and circle (`jitterOf`: `hash(id)`), a burst's way (`blastWay`) and its
  place on a shape (`shapeNumbers(id)`);
- the sprites, the first `spriteCount` particles in a takeover's morph, and the trailing
  share, a range from `trailStart`;
- the splat's sample, every `splatStride`-th particle;
- a count change, which keeps the first particles.

`positions.w` already holds a random number of each particle's own that moves with it (its
number, read for its species, its layer, its accents, its speed and the trails); `previous.w`
is a copy of it, written each step and read by nothing. An identity kept there instead (the seed's index, as bits) would take `id`'s place in
the hashes and the shape places, so the motion stays exactly what it is. The ranges need it
too: sorted, the first `spriteCount` particles are a region of the flock, not a sample. A
sprite and the trailing share would be picked by the identity (`identity < spriteCount`, as a
test in the sprite and trail kernels over all particles, or a list the sort writes); the
splat's stride stays fair (a stride through sorted particles is an even sample of space); a
count change would have to drop by identity, not by place.

*Where and what it costs.* A counting sort on the GPU every N frames, after the steer pass:
a histogram of the 262,144 cells (the splat's atlas counts only the sample, so its own atomics
over every particle), a scan of the cells (one kernel, as the tiles' scan, or a few groups),
and a scatter of the four buffers (positions, velocities, previous, lights: 56 bytes a
particle, 112 MB read and 112 MB written at 2M, about 0.6 ms on the M1 Max's bandwidth, 1 ms
with the atomics), into a second set of buffers that then swap. A cell is 0.05 world units;
the order that matters is a SIMD group's, 32 neighbours in a few cells, and how fast it decays
as the particles move isn't measured. Every 8 frames the sort would cost about 0.12 ms a frame; the gain above, if most of it holds between
sorts, is 0.5 to 1.3 ms in calm, takeover and macro. The first step would be to measure how
fast the gain decays, sorting once in the lane and timing the steer pass 8, 16 and 32 frames
after.

### The lane's third round: the particles sorted by cell (2026-12-10)

**How fast the gain decays.** Sorted once (the CPU sort above) and timed over windows of frames
after it, one run on mbp2021 at 3456×2234, 2M. What the sort took off the steer pass, frames 0
to 7, 8 to 15, 16 to 31 and 32 to 63: calm 1.29, 1.28, 1.28, 1.26 ms; takeover 1.42, 1.38,
1.28, 0.88; macro 0.54, 0.52, 0.50, 0.50; hard and lightning 0.75, 0.72, 0.65, 0.49; burst 0.92,
0.56, 0.21, 0.08. The particles' raster gained 0.71 ms in calm, 0.40 in takeover and 0.27 in
macro, and the list 0.15 in each, holding as long. A splat in the sorted order was 2.7 to 6.5
ms slower for the first 8 frames: runs of points on the same texel serialize the blending. So
the sort runs every 16 steps, and the splat doesn't follow it.

**Kept: the sort, every 16 steps (`ParticleSort`).** At the start of a step that's due, a
counting sort on the GPU: each particle's cell of the 64³ grid counted with atomics, the counts
scanned by one threadgroup, and the four buffers scattered into a spare set that swaps in; the
particles not drawn go past the last cell, so the first `particleCount` are the drawn ones. A
change of the count drawn sorts at once.

Each particle's identity, its index at the seed, is kept as a float in `previous.w` (exact to
16.7M), which nothing read; `slots` holds where each identity lies. Everything that read the
index as the particle's own reads the identity: the noise (`jitterOf`), a blast's way
(`blastWay`), a shape's place (`shapePull`), the sprites (the first `spriteCount` identities),
the trailing share (a run of identities from `trailStart`), the splat's sample (every
`splatStride`-th identity) and a cut of the count (the first identities). Each part takes the
particles in the order that keeps its sums:

- The steer pass is a particle's own, in any order.
- The particles' and the trails' tiles add whole numbers, so they take the particles as they
  lie, a line skipped when its identity isn't in the share; the sorted order is what speeds
  their lists and rasters.
- The splat blends half floats, whose sum depends on order: a kernel first gathers the sample by
  identity into the spare buffers, which the splat reads in that order.
- The sprites, the lines drawn as lines and the slow trails drawn as lines blend too, and read
  through `slots`.
- The readbacks put the particles back in identity order first, so a test reads and writes
  each particle as before.

So the flock moves and draws to the bit as unsorted. `ParticleSortTests` steps a flock sorted
every 3 steps beside one never sorted, through the tiles, lines drawn as lines, sprites, slow
trails, bursts, shocks, a shape, and a cut of the count and its return: the frames, the slow
trails and every particle's position, velocity, previous position and light match to the bit.
It fails with the noise reading the index. The 120-frame picture checksum is the same before
and after.

On mbp2021, 2M, three runs a side, GPU mean ms against the baseline (3456×2234, 5120×2880):

| State | Before | Sorted | Sort off |
|---|---|---|---|
| hard | 8.75, 10.00 | 8.52, 9.65 | 9.21, 10.45 |
| calm | 8.75, 10.33 | 7.93, 9.59 | 9.48, 11.05 |
| burst | 8.44, 10.17 | 7.92, 9.61 | 8.87, 10.60 |
| takeover | 8.38, 9.48 | 7.09, 8.32 | 8.81, 9.84 |
| lightning | 9.00, 10.17 | 8.59, 9.60 | 9.44, 10.60 |
| macro | 6.96, 7.71 | 7.08, 7.66 | 7.33, 8.05 |

The sort's own pass is in the frame's mean. By pass at 3456×2234:

- **Steer:** 2.2 to 3.3 ms before, 1.8 to 2.0 sorted.
- **Particles' list:** 0.13 to 0.22 less in every state.
- **Particles' raster:** 0.71 less in calm, 0.35 in takeover, 0.28 in macro.
- **Splat:** 0.57 to 0.62 ms more. Its gather costs 0.35 even unsorted ("Sort off": the
  identities but no sort), and gathering from sorted buffers costs 0.25 more.
- **Slow trails' tiles:** 0.34 more in calm, since they look at every particle for the share.

Macro, whose flock is already tight, is 0.11 ms slower at 3456×2234 and 0.06 faster at 5K,
inside the ratchet. VisualizerTests and the soaks passed on mbp2021, the helper at most 2.2 GB
resident. The second set of buffers costs 56 bytes a particle (112 MB at 2M). The sort runs on
an Intel GPU too, unmeasured there.

A first build that read the splat and the trails' tiles through `slots` gave the steer pass's
gain back: random reads made the splat 1.3 ms slower and the trails 3 ms slower in calm.

**Kept: each orb drawn only as far as its light reaches.** The last pass drew every orb's
lens, core, halo and burst over 16 radii. An orb that isn't drawn (Draw the Orbs is off by
default) still cost every pixel in that reach three exps. Now the CPU works out, once a frame,
how far each orb's terms stay above their share of `orbFloor` (1/8192, under half the first
8-bit sRGB step over black), split over the three terms and every orb:
- the core's Gaussian out to `coreSize · √ln(top/floor)` radii;
- the halo's exponential out to `haloReach · ln(top/floor)`;
- the burst's ring out to its radius plus `ringWidth · √ln(top/floor)`.

The pass reads these reaches from a fragment buffer. With the lens on, an orb still draws all
16 radii, since a bend is a shift, not a light. An orb not drawn reaches nowhere, so its pixels
skip it.

Its picture, over 120 frames at 1280×720, 200k particles, bursts every 30 frames, against the
sort's commit:
- With the orbs undrawn, the same to the bit.
- Drawn, at SDR: at most 4.9e-4 off in linear light, one 8-bit sRGB code in 0.016% of the
  values.
- Drawn, at headroom 4: at most 2.0e-3 off in linear light, one code in 0.027% of the values.

The light left out goes into the white count, and the ceiling it sets spreads the change over
more of the frame.

A first try worked the reach out per pixel in the shader: no faster, since three logs per orb
cost as much as the exps they skipped.

On mbp2021, 2M, three runs a side, against the sorted build: the last pass 0.26 to 0.35 ms
less at 3456×2234 and 0.41 to 0.69 at 5120×2880. The frame (3456×2234, 5120×2880):
- hard -0.13, -0.65;
- calm +0.01, -0.04, where the slow trails, which the change doesn't touch, ran slow;
- burst -0.32, -0.47;
- takeover -0.09, -0.39;
- lightning -0.31, -0.67;
- macro -0.29, -0.58.

The runs spread wider than usual: hard 8.13 to 8.80, calm 9.16 to 10.32 at 5K. Every other
pass ran 0.02 to 0.15 ms slower in them, so the frame's gain is less than the last pass's.
VisualizerTests and the soaks passed on mbp2021, the helper at most 2.1 GB resident. A per-tile
list of the orbs reaching each tile wasn't built. In hard the pass is now 0.65 ms at 3456×2234
and 1.20 at 5K, about 0.2 ms over its time with no orbs' loop at all (0.47 and 0.98), so a list
has little left to take.

### The lane's fourth round: the splat in compute (2026-12-10)

**The baseline after Legibility.** Eleven commits since round 3 (each held particle's normal
and light, a Shape Share, a wipe crossfade, held particles giving up steering) moved no row
past the ratchet. Three runs at 99d116a9, at most 0.08 ms apart, against the fixture, GPU mean
ms (3456×2234, 5120×2880):

| State | Fixture | Now |
|---|---|---|
| hard | 8.39, 9.00 | 8.29, 9.09 |
| calm | 7.94, 9.56 | 7.91, 9.26 |
| burst | 7.60, 9.14 | 7.69, 9.15 |
| takeover | 7.00, 7.93 | 6.95, 7.92 |
| lightning | 8.27, 8.93 | 8.33, 9.09 |
| macro | 6.78, 7.07 | 6.95, 7.23 |

Macro's steer pass is 0.15 ms slower (1.78 to 1.93): the shape hold took the steer kernel's
threads a group from 640 to 576, its registers. Working the shading's facing out where the
normal is, so the normal isn't held to the end, kept 576 and measured within 0.05 ms, so it
wasn't made. The fixture was recorded again at 87fa248b.

**Kept: the splat in compute (`GridSplat`).** The splat was the largest pass, 1.9 to 2.5 ms:
a million points blended into the atlas in half floats, gathered first into identity order
(0.6 ms of it), since the sum of half floats depends on their order. Now a kernel takes the
particles as they lie: each of the sample (every `splatStride`-th identity) adds its velocity
times its weight and its weight, and with the species their one-hot weights, to its cell as
whole numbers of 1/16384, each rounded alone, with `atomic_int`; a second kernel writes the
sums to the atlas and the species' atlas as half floats. Whole numbers sum the same in any
order, so the gather goes, and a SIMD group's run of particles in the same cell, as the sort
lays them, adds up by shuffles first and takes one atomic a value.

The sums are finer than the blend's where a cell holds much: 1/16384 is a half float's step
just under 1/8, and the blend's sum of a cell at 100 was rounded to 1/16 each point. A lone particle's
weight, 0.0335 at 2M, rounds to 1/16384, 0.1% of it, where a half float keeps 0.05%. The
largest sum is 131,072, twice a half float's; a cell's density sums at most the sphere's
33,510 cells' worth, the whole flock in one cell. So the steering moves in the last bits and
the flock, chaotic, moves on another path. `GridSplatTests` splats 8,192 particles in runs of
cells, repeats and particles outside the grid, in that order and shuffled, against the sums
worked out on the CPU: the same to the bit, both atlases. `ParticleSortTests` still steps a
sorted flock to the bit as an unsorted one. VisualizerTests and the soaks passed on mbp2021.

On mbp2021, 2M, three runs a side, GPU mean ms (3456×2234, 5120×2880):

| State | Before | Compute splat | Splat pass before | after |
|---|---|---|---|---|
| hard | 8.29, 9.09 | 6.85, 7.54 | 2.47, 2.24 | 0.85, 0.92 |
| calm | 7.91, 9.26 | 6.68, 8.13 | 2.03, 1.93 | 0.83, 0.82 |
| burst | 7.69, 9.15 | 6.24, 7.57 | 2.24, 2.08 | 0.77, 0.79 |
| takeover | 6.95, 7.92 | 5.87, 6.83 | 2.09, 2.10 | 1.06, 1.06 |
| lightning | 8.33, 9.09 | 6.88, 7.56 | 2.45, 2.22 | 0.86, 0.90 |
| macro | 6.95, 7.23 | 5.54, 5.96 | 2.53, 2.39 | 1.25, 1.22 |

Every state now holds 8.33 ms at both sizes. The atlas and the species' atlas are written by
compute, so they're no longer render targets. A cell's momentum and species sums side by side,
eight to a cell, made macro's splat 0.17 ms slower than in planes of their own: a dense cell's
two runs of atomics fell on one cache line. The fixture was recorded with the planes. Dropped on the way: the gather by `slots`, one
thread a sample reading the sorted buffers at random in place of writing at random, made moot
by the compute splat before it was measured.

**Kept: the trails' lines packed.** Since the sort, the slow trails' bin looks at every
particle for the trailing share, wrote a dark line for each of the rest, and the list read all
2M lines back. Now the bin keeps only the lines that light anything, packed by one atomic a
SIMD group at a count past the tiles' counts; the scan sizes the list's dispatch from that
count, an indirect dispatch, so the list reads the packed lines alone. The tiles add whole
numbers, so the trails are the same to the bit: `theTrailingShareLaysDownWhatItsLinesDoAlone`
lays a share that wraps past the last identity down beside its lines alone. Calm, the one state
with trails, against the baseline, three runs: 7.91 to 7.66 ms and 9.26 to 9.02 (the trails'
bin 0.63 to 0.48, their list 0.19 to 0.14); the others within 0.03.

**Kept: the last pass loops over the orbs it draws.** With Draw the Orbs off, the default, every
orb reaches nowhere, yet each pixel still looped over all of them to find that out: 0.15 ms of
the last pass at 3456×2234 and 0.28 at 5K. The last pass's uniforms now count the orbs up to the
last that reaches anywhere (`orbsReaching`), none while none is drawn; an orb that reaches
nowhere was already skipped by every pixel, and at a pixel exactly on its center an undrawn
orb adds nothing, so the picture is the same.
Against the baseline, three runs, GPU mean ms (3456×2234, 5120×2880): hard -0.15, -0.29; burst
-0.14, -0.26; lightning -0.14, -0.28; macro -0.12, -0.24; takeover -0.06, -0.14; calm -0.03,
-0.05. The last pass in hard is 0.49 and 0.88 ms.

**Kept: a run of lines in one tile takes one atomic.** In the bin and the list, a SIMD group's
lines that fall in a single tile and sit side by side in it (sorted particles mostly do) are
found by a ballot; the run's last lane adds the run's count to the tile's count or cursor, and
each lane takes its place from that by its distance in the run. A line over several tiles goes
on as before. The tiles add whole numbers and the raster reads a tile's list in any order, so
the picture is the same: `aTightClumpIsTheSameInBothPaths`, `aRendererWithoutTilesDrawsLines`
and `aSortedFlockStepsAndDrawsAsAnUnsortedOne` each fail if a run's lanes share one place.
Against the three earlier changes, three runs, GPU mean ms (3456×2234, 5120×2880): macro
-0.27, -0.21 (its bin -0.06, its list -0.09); calm -0.09, -0.06; the others within 0.02.

### The lane's fifth round: identities, the sort's scan (2026-12-10)

**The baseline.** Three runs at c23c36e7 matched the fixture within 0.12 ms: hard 6.72, 7.11;
calm 6.35, 7.76; burst 6.14, 7.39; takeover 5.80, 6.70; lightning 6.76, 7.16; macro 5.43,
5.87. The lane now lists every kernel's threads a group and times the sort as a pass. On
mbp2021 every kernel holds 1,024 but the steer. Before 678bba88 the steer held 576. Since
then it is three kernels: 640 with no shape up, 576 with the first wave's shapes, and 448
with the audio-reactive ones.

**The branch's tip.** The three audio-reactive shape commits (aa703330 to 9726ea3f) made
calm, burst, takeover and macro 0.3 to 0.7 ms slower in the lane. A run at 9726ea3f matched
the tip within 0.06 ms. Most of that came back at 678bba88, which steers without the shapes'
code when none is up. Burst is still 0.2 ms over the round's baseline, its 5K row 7.57
against the fixture's 7.14: a heavier steer and more lit lines in the tiles.

**Kept: the splat's runs kept whole across the sample.** Every drawn particle in the grid
now takes part in its SIMD group's runs, so a sorted run stays one atomic, but only the
sample adds; the species' shuffles run only with the species on. `GridSplatTests` splats
with and without the species. Calm 6.35 to 6.06 and 7.76 to 7.52; macro 5.43 to 5.09 and
5.87 to 5.49; the others within noise.

**Kept: the sort's scan across the GPU.** One threadgroup walked 262,145 counts, 2.5 ms
of a 3 ms sort. Now one threadgroup sums each block of 1,024 cells, one scans the 257 sums,
and each block is scanned from where it starts: 0.04 ms. The sort runs every 16th step, so
the mean moves only 0.04 to 0.07 ms. That frame, the one most likely to miss 8.33 ms, is
0.8 ms lighter in every state. `theSortLaysTheParticlesOutByCell` fails if a block starts in
the wrong place.

**Kept: each identity in a buffer of its own.** The identity sat in the previous
position's w, so the steer, the splat, the bins and the sort's count read 16 bytes for 4.
`ParticleSort` now keeps `identities`, moved with the particles. Against the splat change,
three runs: macro -0.21, -0.17; calm -0.15, -0.13; takeover -0.12, -0.11; the others -0.09
to -0.11 (steer -0.05 to -0.12, splat -0.03 to -0.07). The sort, moving one more buffer, is
0.06 to 0.29 ms slower every 16th frame. The picture is the same to the bit.

**Dropped.**
- The steer at more threads. The shape hold's registers cost the 64. Moving the hold or the
  shading kept 576, and so did 192-wide groups, within noise. Forcing 768 measured
  +0.02 to 0.34 ms and 1,024 +0.55 to 1.0 (spills).
- The bin fused into the steer. It held 576 and the frames matched to the bit, but frames
  were 0.24 to 0.56 ms slower in every state, over two runs.
- Run aggregation in the sort's count and scatter: within noise, 0.2 ms off a sort.
- An empty tile's fast path in the raster: within noise.

**Where the frame goes now.** At 3456×2234, three runs at the tip with the round's changes,
GPU mean ms. One run's first size ran 0.6 ms high in every state; the frame column takes
the other two and the fixture's run. The sort is shown at a sixteenth.

| State | Steer | Sort/16 | Splat | Grids | Bin | List | Raster | Trails | Tone | Frame |
|---|---|---|---|---|---|---|---|---|---|---|
| hard | 1.80 | 0.12 | 0.78 | 0.10 | 0.63 | 0.50 | 1.18 | – | 0.49 | 5.90 |
| calm | 1.69 | 0.10 | 0.54 | 0.15 | 0.47 | 0.23 | 0.31 | 1.51 | 0.71 | 5.65 |

Against the tip without them, three runs a side (3456×2234, 5120×2880): hard -0.21, -0.22;
calm -0.47, -0.33; burst -0.14, -0.17; takeover within noise, -0.22; lightning -0.19,
-0.22; macro -0.28, -0.40. The steer is still the largest pass. Next ideas:
- The shape kernels' registers, 576 and 448 threads.
- The raster in hard and burst, 1.2 to 2.0 ms.
- The calm trails, 1.5 and 2.5 ms.

**HDR.** The lane draws into a private rgba16Float target. That is the same format as the
app's extended-linear Display P3 drawable, and the tone path takes the same branches at any
headroom over `sdrHeadroomEnd`. What HDR adds is the WindowServer's compositing, outside the
app's command buffers, so the lane has no HDR state.

### The lane's sixth round: the frame the sort runs in (2026-12-10)

**The baseline, with its p95.** The matrix now draws two more states, shape (a torus knot
held over hard music, the director off) and landscape (the spectrum landscape), which run the
steer kernel with the shapes' code (576 threads a group) and with the audio-reactive kinds'
(448). Its table counts each row's frames over 8.33 ms. Three runs at 01962b1b, mbp2021's load
0.9 to 2.6 with its virtual machine running: the means at most 0.18 ms apart but in one calm
run that was 0.3 ms slow throughout, the p95s at most 0.18 (2.4%). The ratchet records both
now. Against the fixture last written by 02897764, four rows were slower than its 3%: burst,
0.36 ms at both sizes; hard at 5120×2880, 6.41 to 6.65 and 6.70 ms; lightning at 5120×2880,
6.41 to 6.75 and 6.84; and lightning at 3456×2234, 5.96 to 6.09 and 6.11, within the 3% but
not the noise. The new fixture takes those figures in. No commit made them slower: run again on
mbp2021, 02897764 itself measures hard 5.95 and 6.62 ms, burst 6.54 and 7.43, lightning 6.10
and 6.74, as 01962b1b does, and so do the three visualizer commits between them, each within
0.08 ms. The same code is slower on mbp2021 than when 02897764 recorded it; the host drifted
(its virtual machine, its system or its heat). Each round now runs its base three times before
an A/B, which catches the next drift.

The p95 was the sort's frame. The sort ran every 16th step, 6% of the frames, and took 1.65 to
2.7 ms on its frame. GPU ms at 3456×2234 and 5120×2880, the three runs; the frames over 8.33 ms
are from the three base runs of the experiment below, 720 frames a row:

| State | Mean | p95 | Worst | Frames over 8.33 |
|---|---|---|---|---|
| hard | 6.01, 6.65 | 7.15, 7.85 | 7.55, 8.10 | 0, 0 |
| calm | 5.72, 7.02 | 6.97, 8.28 | 7.58, 8.42 | 0, 18 |
| burst | 6.59, 7.48 | 8.37, 9.21 | 9.10, 9.68 | 39, 45 |
| takeover | 5.27, 6.11 | 6.95, 7.78 | 7.16, 7.96 | 0, 0 |
| lightning | 6.09, 6.75 | 7.29, 7.98 | 7.72, 8.30 | 0, 0 |
| macro | 4.74, 5.16 | 5.90, 6.26 | 6.05, 6.40 | 0, 0 |
| shape | 5.63, 6.31 | 7.07, 7.75 | 7.32, 7.92 | 0, 0 |
| landscape | 6.14, 6.75 | 7.63, 8.26 | 7.83, 8.36 | 0, 10 |

**Kept: the sort over two frames.** The step before a sort now ends, after the steer, by
ranking the particles where it left them: each one's cell and its place among the cell's,
from the count's atomic, and where each cell starts. The sort's step begins by moving each
particle to its place, with no atomics. Nothing moves a particle between the two, so the
sort is the one it was; and should something move one, the places still make a permutation.
The sort's step also leaves the previous positions where they are, since its steer writes
each drawn one anew from the position; a step of zero, which keeps the last streaks, still
moves them, and so does a step that isn't a number, as the steer reads it. The move holds
each place inside the buffers, so ranks left by a frame whose commands failed can't write
past them; the ranks are marked ready on the CPU when they're encoded, before the GPU runs.
`aSortedFlockStepsAndDrawsAsAnUnsortedOne` now ends on steps of zero and fails if they don't,
and cuts the count on a sort's step after its ranks, which fails if the sort uses them. The
lane's picture digests are the same to the bit as before it.

When the count changes between the two steps, the sort's step ranks and moves in one frame,
the old 1.65 to 2.7 ms. Short of turning halving off, the count changes only when frames that
run late halve it, so this fallback lands where frames are already late, and it wastes the
ranks of the step before too.

Against the base, three runs a side, the rows' p95 fell 0.29 to 0.70 ms and the means stayed
within the noise. Burst at 3456×2234 went from 39 frames over 8.33 ms in 720 to 3. Burst at
5120×2880 still misses 45 in 720: its frames are 7.4 ms and its sort's two halves 1.0 to 1.2.

| State | p95 before | after | Worst before | after |
|---|---|---|---|---|
| hard | 7.27, 7.86 | 6.81, 7.49 | 8.31, 8.03 | 7.16, 7.71 |
| calm | 6.93, 8.28 | 6.28, 7.69 | 7.90, 8.84 | 6.40, 7.87 |
| burst | 8.38, 9.20 | 7.71, 8.58 | 9.08, 9.66 | 8.60, 9.04 |
| takeover | 7.04, 7.76 | 6.38, 7.10 | 7.66, 7.90 | 7.29, 7.28 |
| lightning | 7.28, 7.98 | 6.95, 7.62 | 7.74, 8.18 | 7.81, 7.83 |
| macro | 5.89, 6.28 | 5.60, 5.88 | 6.09, 6.44 | 6.26, 6.04 |
| shape | 7.01, 7.75 | 6.50, 7.20 | 7.21, 7.91 | 7.11, 7.74 |
| landscape | 7.63, 8.25 | 6.99, 7.55 | 7.77, 8.41 | 7.69, 7.76 |

Moved onto the phase branch's later tip, where the nova's fixes (eb6af7ba, a0b6d593) change
what the director picks and how the nova's shell draws, the base's rows moved past the noise:
hard 0.55 ms slower at 3456×2234 and 0.17 at 5120×2880, lightning 0.57 and 0.14, burst 0.31
faster at 3456×2234. The fixture was recorded again there, the sort still in one frame, in a
commit of its own. One lane run at each commit puts the whole move on a0b6d593, which holds the
nova out of the director's pick: against eb6af7ba, hard 0.55 and 0.28 ms slower, lightning 0.45
and 0.21, burst 0.30 and 0.02 faster. The particles pass grew 0.16 to 0.22 ms (its raster 0.10)
and the steer shrank 0.16 at 5120×2880: the looks picked instead draw more streak pixels, and no
kernel got slower. Against that base,
three runs a side, the split sort took 0.19 to 0.69 ms off every row's p95 but hard at 3456×2234,
within the noise, with the means within the noise, and the fixture after it takes its p95s and
keeps the base's means. Holding each place inside the buffers costs nothing measured: with and
without it the rows agree within 0.05 ms.

On the way:
- Ranking at the start of the step before, not its end, left the places a step old by the
  sort. The means were 0.05 to 0.14 ms slower, macro's splat most, its fast spring having moved
  particles to other cells.
- Clearing the counts with a blit between the frame's compute passes made the first frame that
  ranked after the warm-up 3 ms longer, once a run. The counts are now cleared by a kernel.

### The lane's eighth round: the field forms' kernel (2026-12-11)

**The cost.** The field forms (ADR 0276) made the shape row 0.55 ms slower and the landscape
row 0.9, though neither runs a field: the torus knot and the spectrum landscape are shapes of
places, and the landscape's prominence stays 0. The fields' code sat in the shapes' and the
audio-reactive kinds' steer kernels, and its registers took both to 384 threads a group on
mbp2021, from 576 and 448. A third function constant, `steerField`, now takes it out of them,
and two more variants keep it. `FlockPipelines.steer(for:)` picks one with the fields only
with a field form in either slot and the prominence over 0, the test `shapeHold` makes before
it runs a field. The shapes' kernel is back to 512 threads, the music one to 448.

The lane draws two more states, both under the director over hard music: helix, a field form,
which runs the fields' kernel, and cells, the cells look (ADR 0275). Three runs a side, GPU ms
at 3456×2234 and 5120×2880, frames over 8.33 ms of 720:

| State | Mean before | after | p95 before | after | Worst before | after | Over before | after |
|---|---|---|---|---|---|---|---|---|
| shape | 6.44, 7.09 | 5.92, 6.59 | 7.71, 8.37 | 7.27, 7.96 | 8.07, 8.66 | 7.66, 8.27 | 0, 38 | 0, 0 |
| landscape | 7.04, 7.69 | 6.38, 6.96 | 8.35, 9.02 | 7.71, 8.32 | 8.63, 9.35 | 7.95, 8.55 | 39, 76 | 0, 29 |
| helix | 7.71, 8.26 | 7.69, 8.16 | 8.76, 9.23 | 8.70, 9.13 | 8.99, 9.78 | 9.11, 9.68 | 45, 202 | 45, 123 |
| cells | 6.44, 7.03 | 6.41, 7.05 | 7.64, 8.24 | 7.61, 8.25 | 8.11, 8.56 | 8.01, 8.53 | 0, 29 | 0, 28 |

The other rows stayed within the noise. The fixture takes the new figures for shape and
landscape, and helix and cells join it. Helix is now the slowest row.

**The picture moved by rounding, and that was accepted.** The digests of helix, cells and the
six older states are the same to the bit; shape's and landscape's are not. Without the fields'
code the compiler rounds the rest of the kernel differently: after one step from the same
particles, landscape's velocities differ by at most 3.0e-8, a unit or two in the last place,
and shape's lights by one half-float unit in 3 of 8M. The flock grows such a difference
chaotically, to 75% of the positions apart by the 400th step, so a digest can't tell rounding
from a change of behavior here. Two tests stand in for it.
`theFieldKernelStepsAsThePlainOneWithNoProminence` steps the two variants from the same
particles at prominence 0 and holds them within 1e-6 (0.21 s). `theKernelSwitchIsInvisibleInAFade` fades from the knot into the
helix and back, the helix entering and leaving its slot at a weight above 0, beside the same
fade on the fields' kernel throughout: the particles stay within 1e-6 and no frame's change of
velocity stands out from its neighbors' (0.32 s). A pick a frame late put a particle 0.066
apart in the frame the helix entered; a pick keyed to the first slot alone did too, and jumped
2.7 times its neighbors as the helix left the first slot. The lane's base digests are
recorded again at this commit; they aren't checked in.

**The other rows moved, and why.** At the tip the ratchet failed hard, calm, burst, takeover,
lightning and macro as well: p95 0.35 to 0.9 ms over the fixture, means up to 0.5. The host
had not drifted this time: 4186d36f, run again, matched its own fixture within 0.16 ms in each
of those rows. One lane run at each commit since puts the move on two:

- 6c89c992, the density grid moved a fraction of a cell each step (ADR 0277): p95 0.2 to 0.6
  ms slower in every row, means 0.03 to 0.33, all of it in the splat (calm's 0.52 to 0.84 ms,
  macro's 0.95 to 1.20). The splat sums a SIMD group's runs of lanes in one cell as the sort
  lays them, and the sort's cells are the unmoved ones, so each step's shift splits a sorted
  cell's particles over up to eight cells, interleaved, and the runs fall apart into lone
  lanes, an atomic each.
- 8c7eea19, the cells look: the director picks other looks, burst 0.48 and 0.17 ms slower,
  hard at 3456×2234 and lightning about 0.3 faster. It also makes the ratchet's rows at
  5120×2880 for the director's states over hard music read 0.3 to 0.45 ms above the lane's
  matrix, which reaches that size later in the music: the two draw different moments.

Summing each distinct cell of a SIMD group once (its lowest pixel first, a SIMD sum, one
atomic) drew the same picture to the bit but cost 0.5 to 1.5 ms more in most rows, where a
spread flock gives a group up to 32 cells and the loop as many rounds; only macro, the densest,
gained 0.34. It was dropped. The fixture is recorded again at the tip, every row by the
ratchet itself, so each row is the moment the ratchet draws.

### The lane's ninth round: the helix (2026-12-11)

**The helix row moved before any change.** At cf04b672 the ratchet read helix 1.1 to 1.3 ms
under its fixture (6.35 and 7.49 ms, p95 7.37 and 8.46) and every other row within 0.15. Its
steer pass was unchanged, 3.68 ms; the particles pass fell from 2.64 to 1.57 ms at 3456×2234
and from 2.38 to 1.98 at 5120×2880. ADR 0276's framing from inside and close, with its near
fade and the dimmer free flock, draws far fewer streak pixels.

**Where the helix's steer goes.** Four patches, each for measuring only, two runs each:

| Patch | Steer, 3456×2234 | Frame mean / p95 / worst | Steer, 5120×2880 | Frame mean / p95 / worst |
|---|---|---|---|---|
| none | 3.69 | 6.31 / 7.33 / 7.63 | 3.64 | 7.66 / 8.77 / 8.88 |
| the field returns at once | 2.93 | 5.79 / 6.79 / 7.22 | 2.91 | 6.91 / 8.00 / 8.31 |
| no places' code | 3.31 | 5.96 / 6.95 / 7.33 | 3.30 | 7.27 / 8.40 / 8.51 |
| no waves | 3.64 | 6.25 / 7.20 / 7.54 | 3.57 | 7.61 / 8.68 / 8.84 |
| one strand | 3.53 | 6.20 / 7.15 / 7.46 | 3.55 | 7.51 / 8.55 / 8.75 |

The waves' 24 sines a particle cost 0.05 to 0.07 ms, so a table or fewer octaves, which would
change the picture, isn't worth it. The places' code costs a helix that never runs it 0.36 ms:
its registers held the fields' kernel to 384 threads a group.

**A kernel with the fields' code alone.** A fourth function constant, `steerPlaces`, takes the
places' code out of a sixth variant, which `steer(for:)` picks with a field form up and no slot
at a weight over 0 holding a kind that is neither a field nor none. That kernel runs 512
threads a group. The picture is the same to the bit in all ten states, the helix's included.
`theFieldOnlyKernelStepsAsTheFieldOne` steps both kernels one step from the same particles:
measured 0 apart (0.05 s). Three runs a side:

| State | Mean before | after | p95 before | after | Worst before | after | Over before | after |
|---|---|---|---|---|---|---|---|---|
| helix | 6.34, 7.64 | 5.93, 7.24 | 7.32, 8.72 | 6.93, 8.34 | 7.70, 8.85 | 7.26, 8.51 | 0, 45 | 0, 33 |

The other rows stayed within the noise.

Turning each strand's angle on from the last, with the radii and girths as constants, found
the same guide to 5e-7 but took only 0.05 ms off the steer. It was dropped.

### The lane's tenth round: the helix's guide (2026-12-11)

**Where the field's 0.84 ms goes.** The field's results thrown away at the end of
`shapeHold`, so the flock moves alike in every run, and the field returning early at each
stage, on a branch decided at run time so the code after it stays compiled. Steer pass, two
runs each:

| Field returns | Helix, 3456×2234 | 5120×2880 | Galaxy, 3456×2234 | 5120×2880 |
|---|---|---|---|---|
| at once | 2.49 | 2.51 | 2.48 | 2.47 |
| after the warp | 2.54 | 2.56 | 2.57 | 2.54 |
| after the guide | 2.89 | 2.87 | 2.77 | 2.77 |
| after the skeleton's lines | 3.02 | 2.99 | 2.90 | 2.88 |
| after the wells | 3.19 | 3.14 | 3.02 | 3.01 |
| at its end | 3.33 | 3.29 | 3.20 | 3.17 |

The guide is the largest share, 0.33 ms for the helix and 0.21 for the galaxy, whose guide is
a few lines. With the kind fixed at compile time it fell by 0.11 and 0.12 ms: the compiler had
worked out the other kinds' guides beside the one taken. The skeleton's lines, 12 sines for a
seventh of the particles, cost 0.17 ms, since nearly every SIMD group holds one of them.

**A kernel with the helix's guide alone.** A fifth function constant, `steerFieldKind`, set
only for a seventh steer variant, fixes the guide's kind; `steer(for:)` picks it where it
would pick the fields' code alone and no field form but the helix is up. Only the helix has
one: compiled alone, the galaxy's and torus's guides round a step's velocities up to 7e-7 and
1e-5 from the fields' kernel's at 2M, and the sphere's 2.2e-6 at 4,096, past the 1e-6 the
kernels are held to. `theHelixKernelStepsAsTheFieldOnlyOne`
measures the helix's 0 apart (0.16 s), as at 2M; over 60 steps at 2M the two first part
between the 37th and 41st step, by 1e-6, so the helix's picture digests differ, and the
other nine states' are the same to the bit. Three runs a side:

| State | Mean before | after | p95 before | after | Worst before | after | Over before | after |
|---|---|---|---|---|---|---|---|---|
| helix | 5.92, 7.24 | 5.76, 7.08 | 6.91, 8.35 | 6.75, 8.19 | 7.29, 8.47 | 7.08, 8.33 | 0, 35 | 0, 0 |

The other rows stayed within 0.06 ms. The helix's rows were recorded again. The strands
turned on from the last, tried again on this kernel, took nothing off and were dropped.

The cell sort's ranks are timed apart now, as "cell rank": 0.37 to 0.49 ms on their frame,
against 1.25 to 1.51 for the scatter on the next.

### The lane's eleventh round: the sort's scatter (2026-12-11)

**What the order is worth.** The scatter moves about 100 bytes a particle, 1.0 ms in a calm
flock to 2.0 in a burst, whose particles land far from their neighbours, on one frame in 16, so
that frame set the p95. With the sort off, the steer took 0.46 to 1.40 ms longer every frame,
the particles pass 0.16 to 0.94 and the splat up to 0.44, against about 0.1 ms a frame for the
sort: sorting less often could not pay. What was left was to take the scatter's frame apart.

**Kept: the scatter made in the splat.** The splat reads every drawn particle first in the step
and adds whole numbers, so their order doesn't change its sums. On a sort's step each of its
threads now moves its particle to the place the step before ranked, and then splats it from
where it lay; the steer reads them sorted, as before. The picture digests of the ten lane states
are the same to the bit. Three runs a side, 3456×2234 and 5120×2880:

| State | Mean before | after | p95 before | after | Worst before | after | Over before | after |
|---|---|---|---|---|---|---|---|---|
| hard | 6.24, 6.89 | 6.19, 6.80 | 7.50, 8.10 | 6.90, 7.44 | 7.80, 8.51 | 7.10, 7.86 | 0, 16 | 0, 0 |
| calm | 5.90, 7.34 | 5.86, 7.35 | 6.77, 8.20 | 6.43, 7.86 | 6.97, 8.39 | 6.60, 8.26 | 0, 5 | 0, 0 |
| burst | 6.73, 7.56 | 6.73, 7.54 | 8.18, 9.09 | 7.71, 8.53 | 9.04, 9.48 | 8.51, 8.93 | 24, 45 | 2, 43 |
| takeover | 5.32, 6.16 | 5.25, 6.09 | 6.84, 7.64 | 6.13, 6.96 | 7.02, 7.89 | 6.27, 7.12 | 0, 0 | 0, 0 |
| lightning | 6.37, 6.92 | 6.28, 6.87 | 7.70, 8.19 | 6.99, 7.52 | 8.00, 8.61 | 7.33, 7.94 | 0, 22 | 0, 0 |
| macro | 4.90, 5.33 | 4.86, 5.28 | 5.89, 6.36 | 5.52, 5.91 | 6.14, 6.55 | 5.63, 6.04 | 0, 0 | 0, 0 |
| shape | 5.90, 6.58 | 5.79, 6.51 | 7.25, 7.94 | 6.51, 7.24 | 7.63, 8.26 | 6.69, 7.38 | 0, 0 | 0, 0 |
| landscape | 6.26, 6.92 | 6.27, 6.92 | 7.59, 8.24 | 7.00, 7.66 | 7.83, 8.49 | 7.20, 7.81 | 0, 16 | 0, 0 |
| helix | 5.77, 7.09 | 5.73, 7.05 | 6.78, 8.19 | 6.26, 7.66 | 7.11, 8.33 | 6.50, 7.76 | 0, 0 | 0, 0 |
| cells | 5.82, 6.37 | 5.81, 6.34 | 6.72, 7.38 | 6.33, 6.92 | 7.25, 7.58 | 6.81, 7.08 | 0, 0 | 0, 0 |

Hard's first size after is from the two runs not disturbed at the start. The splat is 0.04 to
0.13 ms longer on average, its sort's frame carrying the moves.

**Dropped.**
- The scatter made in the steer. Its p95 fell as far, but the steer kernel with the moves in it
  ran 0.10 to 0.35 ms longer on every frame, sorted or not, however the moves were written: in
  place unless sorting, after the steer from registers or read back, without the move of the
  particles not drawn. Binding the sort's buffers alone cost nothing. A twin kernel for the
  sort's step rounds differently, so a sorted flock would no longer step as an unsorted one.
- One atomic a run of a cell's particles in the ranks, again: the rank pass took up to 0.2 ms
  less on its frame, in calm, macro and landscape, but no row's p95 or worst moved past 0.1.

The cells rows of the fixture were recorded again: they had run 0.5 to 0.6 ms under it since
the cells look gathers its flock (88f4087b).

**Fast math and the field forms' own kernels.** The galaxy's, the torus's and the sphere's
guides compiled alone round a step apart from the fields' kernel with fast math on; with it off,
both compiled the same way, they step alike to the bit. The precise math functions alone change
nothing. Turning fast math off would move every kernel's rounding and its cost is unmeasured, so
it is left as a choice.

### The lane's twelfth round: the burst's sort frame (2026-12-11)

**Where the burst's slow frames come from.** Each frame's passes timed, by where it falls in the
sort's 16 steps: at 5120×2880, 14 of every 15 sort frames ran over 8.33 ms, and no other frame
did. The burst is heavy throughout, 7.2 to 7.6 ms (its steer 3.4 to 3.8 ms against hard's 1.9,
rising over the cycle as the order decays), so the sort's frame, about 1 ms longer than its
neighbours, went over where other states' stayed under. Its splat took 2.8 ms against 1.2: the
moves, written far apart, as the burst's particles change cells most.

**Kept: the splat gathers.** On a sort's step the splat's encoder first turns the ranks round
into the particle each place takes, a 4-byte write a particle, and each splat thread then fills
its own place in order, reading its particle where it lies, where it used to write 56 bytes a
particle far apart. The same permutation, so the picture digests of the ten lane states are the
same to the bit. Three runs a side, 3456×2234 and 5120×2880:

| State | Mean before | after | p95 before | after | Worst before | after | Over before | after |
|---|---|---|---|---|---|---|---|---|
| burst | 6.72, 7.52 | 6.68, 7.48 | 7.69, 8.53 | 7.48, 8.13 | 8.49, 8.92 | 8.01, 8.47 | 3, 42 | 0, 9 |
| takeover | 5.28, 6.12 | 5.25, 6.10 | 6.14, 6.97 | 5.99, 6.84 | 6.29, 7.12 | 6.14, 6.97 | 0, 0 | 0, 0 |
| shape | 5.85, 6.52 | 5.80, 6.51 | 6.57, 7.26 | 6.44, 7.15 | 6.75, 7.39 | 6.61, 7.29 | 0, 0 | 0, 0 |

Every other row within 0.01 of its mean and 0.08 of its p95. The burst's sort frame at 5120 now
takes 8.18 ms on average, against 8.62.

**Dropped.**
- The same gather with the ranks turned round at the end of the frame that ranks them: that
  frame took 0.15 ms longer, the cells rows' p95 0.10 longer, and the burst gained less at 3456
  (worst 8.17 against 8.01).
- The particles sorted by half-cell, eight keys a cell, so the splat's shifted cells keep longer
  runs: the splat took 0.11 to 0.16 ms less in calm, shape and landscape, and the means fell
  0.14 to 0.28 ms in calm, macro and landscape. But the ranks over eight times the counts took
  0.2 ms longer on their frame, which sets the p95 of hard, burst, takeover and lightning:
  0.10 to 0.20 ms worse there, the burst at 5120 32 frames over against 11.

### The lane's thirteenth round: the ratchet's calm row (2026-12-11)

The burst's rows were recorded again from a `record` run after the gather: 6.78 and 7.67 ms to
6.65 and 7.53, p95 7.67 and 8.61 to 7.43 and 8.14.

**Why the ratchet read calm at 5120×2880 0.26 ms slower than the lane.** The ratchet times each
size's frames once; the lane draws them untimed, then again pass by pass, so its 5120×2880 frames
come 250 frames later in the flock's life. In the ratchet's order the row read 7.35 ms before the
splat made the sort's move (e08d550b) and 7.60 to 7.65 after it, in six runs of seven; in the
lane's order 7.31 and 7.28, and drawn first at 5120×2880 7.43 and 7.40. Every frame of the 16 was
0.25 ms longer, the sort's or not, while every pass timed alone at the same frames took the same
time but the splat's 0.06 on the sort's frame: the frame as one command buffer had grown, not a
kernel. Since that commit the splat's encoder had bound the sort's buffers on every frame, the
particles' spares among them, though it reads them only on a sort's step.

**Kept: the sort's buffers bound to the splat only when it gathers.** Off a sort's step one small
buffer of the sort's stands in for them. In the ratchet's order calm at 5120×2880 took 7.32 to
7.35 ms in six runs of six, against 7.62 to 7.66 in five of six before, p95 7.85 to 7.90 against
8.20 to 8.27, and the ratchet passes with the row at 7.35 and 7.88. Three runs a side of the
lane's matrix read every row within 0.07 ms of its mean and p95; the picture digests of the ten
states are the same to the bit. Why the bindings cost only that row at that moment is not
known; binding nothing it doesn't read is cheaper wherever it shows.

**Dropped, again: the particles sorted by half-cell.** This time the counts were cleared on the
sort's frame, after the gather has read them, so the frame that ranks doesn't. Three runs a side
against the change above:

| State | Mean before | after | p95 before | after | Worst before | after | Over before | after |
|---|---|---|---|---|---|---|---|---|
| hard | 6.11, 6.83 | 6.07, 6.84 | 6.77, 7.44 | 6.91, 7.60 | 7.20, 7.79 | 7.28, 7.98 | 0, 0 | 0, 0 |
| calm | 5.90, 7.33 | 5.70, 7.14 | 6.48, 7.87 | 6.30, 7.69 | 6.70, 8.10 | 6.57, 7.96 | 0, 0 | 0, 0 |
| burst | 6.64, 7.48 | 6.65, 7.50 | 7.39, 8.09 | 7.46, 8.28 | 7.95, 8.43 | 8.12, 8.62 | 0, 9 | 0, 30 |
| lightning | 6.17, 6.92 | 6.19, 6.91 | 6.89, 7.53 | 7.06, 7.69 | 7.31, 7.90 | 7.59, 8.08 | 0, 0 | 0, 0 |
| macro | 4.95, 5.38 | 4.66, 5.12 | 5.63, 6.07 | 5.45, 5.95 | 5.83, 6.25 | 5.69, 6.13 | 0, 0 | 0, 0 |
| landscape | 6.19, 6.84 | 6.14, 6.76 | 6.91, 7.54 | 6.86, 7.49 | 7.05, 7.75 | 7.02, 7.59 | 0, 0 | 0, 0 |

The splat took 0.14 to 0.19 ms less in calm and macro, as before, and with the clear moved the
ranks took less in calm and macro too; but in the flocks spread wide (hard, burst, takeover,
lightning) they still took 0.07 to 0.18 ms longer, the eight times as many counts' atomics and
scans, and their frame sets those rows' p95. One atomic a run of a cell's particles in the
ranks changed nothing there. Adding up each block's count in the ranks' atomics, so no pass sums
the blocks, made the ranks 0.86 to 1.04 ms longer in the spread flocks: a spread flock's SIMD
groups touch many blocks, whose 2,049 counts the atomics then crowd.

**The burst's steer pass was never 3.4 to 3.8 ms.** The lane's tables read it at 1.95 and 2.00
ms, against hard's 1.86 and 1.92, as in the twelfth round's own runs (1.96, 1.99). The frame
dump that read 3.4 to 3.8 drained the pass times after each frame with a 2 ms wait, and read
every pass about twice as long (the splat 1.40 against 0.83, the particles 6.8 against 3.35),
the GPU likely clocking down between frames; its whole frames, untimed, stand. The burst's 0.6
ms over hard is in drawing its lines, 3.35 against 2.81 ms at 3456×2234 (the raster 1.74 against
1.39), its particles moving faster.

### The lane's fourteenth round: the burst's tiles and the sort's slots (2026-12-11)

**Where the burst's raster time goes.** Each tile's list read back every 40 frames, hard and
burst, both sizes: the burst lists 4.8 to 6.5 million lines against hard's 4.1 to 5.3 and lights
78 to 112 million pixels against 57 to 82, 1.4 to 1.8 times as many, its streaks longer. Heavy
tiles are many (400 to 1,450 tiles past four times the mean carry 30 to 58% of the work) but none
is long: the heaviest, 8,000 to 9,000 lines at 3456×2234, is about a thousandth of the pass's
work, where each of the GPU's 32 cores carries a thirty-second of it, and the heavy tiles sit
mid-dispatch, where the flock is. So no tile holds the pass up at its end; the burst's raster is longer for its pixels.

**Kept: the slots written only for a draw that reads them.** On a sort's step the splat's gather
wrote each particle's slot (where its identity now lies), a 4-byte store far apart for each of
2M particles. Only the draws that go by identity read the slots: the sprites, the lines drawn
singly and the slow trails drawn as lines; a frame of the tiles has none. The gather now leaves
them and the sort notes them stale; such a draw first writes them again, a thread a place. A
scatter or a restore still writes them all. Three runs a side, 3456×2234 and 5120×2880:

| State | p95 before | after | Worst before | after | Over before | after |
|---|---|---|---|---|---|---|
| hard | 6.77, 7.45 | 6.56, 7.30 | 7.20, 7.87 | 6.94, 7.63 | 0, 0 | 0, 0 |
| calm | 6.45, 7.86 | 6.30, 7.70 | 6.69, 8.12 | 6.55, 8.17 | 0, 0 | 0, 0 |
| burst | 7.40, 8.11 | 7.22, 8.02 | 7.98, 8.45 | 7.87, 8.27 | 0, 10 | 0, 0 |
| lightning | 6.87, 7.53 | 6.71, 7.39 | 7.39, 7.91 | 7.15, 7.70 | 0, 0 | 0, 0 |
| macro | 5.71, 6.03 | 5.47, 5.87 | 5.87, 6.21 | 5.68, 6.05 | 0, 0 | 0, 0 |
| cells | 6.30, 6.86 | 6.17, 6.71 | 6.77, 7.14 | 6.53, 6.89 | 0, 0 | 0, 0 |

Takeover, shape and helix p95 0.13 to 0.18 ms less too, landscape 0.06; every mean within -0.13
and +0.02 (hard at 3456×2234 from the two undisturbed runs). The picture digests of the ten
states are the same to the bit. The ratchet passed after it, and a `record` run read every row
lower but one; those 19 rows were recorded again (hard 6.89 and 7.78 ms p95 to 6.54 and 7.49,
calm 6.76 and 8.23 to 6.28 and 7.70).

Where the tiles don't draw (`rasterizes` false: a GPU other than Apple's, such as the 2015
MacBook Pro's, or tiles given up; the lens, the scene cap or the trails toggle on), in Sprites
mode, and in the director's takeover formation (`shape.takeover` over 0), every frame reads the
slots, so each sort's frame then ran the gather and a `sortSlots` pass besides, a dispatch more
and an 8 MB read of the identities. The lane's ten states measure none of these; the fifteenth
round below does.

**Why the splat's bindings cost the ratchet's calm row.** In the ratchet's order calm at
5120×2880 took 7.31 to 7.35 ms with the stand-in and 7.58 to 7.70 with the sort's buffers bound
every frame, in every run of 15. With the particles' four spares replaced by the stand-in, the
rest bound, still 7.60 to 7.63; with only the previous positions and lights, only the counts and
ranks, or only the slots and spare identities replaced, 7.58 to 7.70 each; the spares bound to
the gradient's encoder instead, 7.29 to 7.34. So no one buffer and not the memory bound in the
frame: the splat's encoder bound to several distinct buffers its kernel never touches. Nothing
else showed the like: the ranks' encoder bound to only what its kernels read, and the tiles'
without the slots, each read within 0.09 ms of the base in every row its first run didn't
disturb (three runs a side).

**Dropped.**
- A heavy tile, 1,024 lines or more (or 256), split over two threadgroups, a half of its rows
  each, every line's steps clipped to the half: the raster took twice as long in every state,
  calm and macro included, where hardly a tile splits: the second threadgroup of every tile,
  returning at once, costs as much as a light tile's work, since a light tile's raster is mostly
  its fixed cost of clearing and writing the tile.
- Each thread a run of a tile's list rather than every 256th line, so a SIMD group's lanes take
  lines far apart in the sort and add to different pixels: the raster 0.05 to 0.20 ms longer,
  macro at 3456×2234 0.21 ms a frame. The lines that share pixels weren't the cost.

### The lane's fifteenth round: the light tile and the rank frame (2026-12-11)

**What a light tile costs.** With patches that draw a wrong picture, two runs a side in hard,
calm, burst and macro: the raster without any line takes 0.14 ms at 3456×2234 (7,560 tiles) and
0.28 at 5120×2880 (14,400) in every state, of calm's 0.29 and 0.45 and macro's 0.34 and 0.48.
Without the clear it takes the same time; without the write (one pixel a tile) 0.04 to 0.10 ms
less; without both, calm's p95 is 0.11 and 0.19 ms lower and macro's 0.01 and 0.07, hard's and
the burst's 0.04 to 0.12. So the clear is free, the rest is the dispatch and the write, and the
most a cheaper clear and write could take off is under the 0.2 ms bar.

**Where the sort's two frames go.** Each frame's passes by its place in the sort's 16 steps
(the frame dump, which reads passes about twice as long): the frame that ranks and the frame
that gathers each run 0.35 to 0.7 ms over their neighbours, the first by the rank pass, the
second by the splat's gather. In calm and macro the rank frame is as long as the sort's, and in
the landscape it sets the p95.

**Kept: the slots written in the gather for a frame that reads them.** In the takeover
formation (the director off, `Formation.takeover`) the fourteenth round's change made the p95
0.23 and 0.25 ms longer at 3456×2234 and 5120×2880, the worst 0.16 and 0.21; in Sprites mode
it moved nothing past the noise (three runs a side). The renderer now works out before the
splat whether the frame draws by the slots, from the streaks, the takeover's morph and whether
the tiles can draw; if so the gather writes them, and the sort notes them fresh. A frame the
guess misses still has `sortSlots` write them before its draw. Three runs a side: the takeover
formation's p95 17.21 and 19.12 ms to 16.98 and 18.90, its worst 17.68 and 19.47 to 17.44 and
19.36 (its frames are 16 to 19 ms, all over the budget); Sprites mode within 0.1 of its 29.7
and 34.5 ms p95; the ten lane states within 0.05 ms of their means and p95s. The picture
digests are the same to the bit.

**Kept: one atomic a run of a cell's particles in the ranks.** Dropped in the eleventh round,
when the rank frame set no row's p95; it now does. Three runs a side, 3456×2234 and 5120×2880:

| State | Rank pass before | after | p95 before | after | Worst before | after |
|---|---|---|---|---|---|---|
| calm | 0.46, 0.45 | 0.28, 0.28 | 6.26, 7.63 | 6.27, 7.65 | 6.53, 7.71 | 6.48, 7.95 |
| macro | 0.70, 0.66 | 0.48, 0.47 | 5.54, 5.87 | 5.38, 5.82 | 5.69, 6.05 | 5.61, 5.98 |
| landscape | 0.64, 0.63 | 0.48, 0.47 | 7.04, 7.59 | 6.76, 7.35 | 7.29, 7.81 | 6.98, 7.50 |

Every other row's mean and p95 within -0.05 and +0.02. Calm's worst at 5120×2880 reached 7.94
and 7.95 in two runs; the base reached 7.96 and 7.97 in runs of other A/Bs the same hour. The
picture digests are the same to the bit. The ratchet passed at the round's tip, and a `record`
run read the landscape rows past the noise under the fixture, which took them: 6.25 and 6.94 ms
mean, 6.96 and 7.64 p95, to 6.14 and 6.82, 6.68 and 7.36.

**Dropped.**
- Only a tile's lit rows written, and read: each line marks its rows (a row to spare on either
  side) in a threadgroup word, by one atomic a SIMD group; the raster writes those rows and a
  word a tile, and the last pass reads the tile's pixel only where its row is lit. The picture
  to the bit. Macro's p95 0.16 and 0.17 ms lower and calm's at 5120×2880 0.11, but every other
  state's 0.07 to 0.17 higher, the raster 0.07 to 0.17 ms longer for the marks. With the marks
  only in tiles of 256 lines or fewer, the rest written whole: macro 0.14 lower, calm 0.05 and
  0.10, the others still 0.04 to 0.13 higher.

### The lane's sixteenth round: the takeover's sprites (2026-12-11)

**The takeover the director shows.** Two new lane states: `zoom`, the takeover formation a
drop's zoom brings, held under the director over the hard pattern (every particle a sprite of
Takeover Sprite Radius, 2.2 px, the camera at Takeover Distance inside the spread flock), and
`compress`, a drop's compression held at full weight and framed off center, which counts the
flock's reach every frame. The fifteenth round's `formtake`, the same formation with the
director off, drew within 0.25 ms of `zoom` in every row, so it was a fair stand-in. Every
frame of the takeover was over the budget, at twice it: 16.5 and 18.3 ms mean, 17.2 and 18.9
p95, at 3456×2234 and 5120×2880. The compression drew in 6.0 and 6.4 ms, p95 6.6 and 7.0; its
count every frame takes 0.02 ms.

**Where its frame went.** The sprites' render pass, 12.5 to 15.2 ms of it. One run each, with
patches that draw a wrong picture, in the takeover at 3456×2234 and 5120×2880: the vertex
shader alone, every quad culled after its reads, 2.3 ms; the fragment shader's falloff and
discard taken out, 1.3 ms off; the radius at 1 px, 0.6; every streak cut to a dot, 2.8; half
the sprites, 7.4 and 8.2 off. But the sprites drawn in the order the particles lie in, by cell,
rather than by identity through the slots, took the pass from 13.0 and 14.4 ms to 5.4 and 6.5.
So the cost was neither the reads nor the pixels: it was the hardware's, two triangles a
particle in an order the sort scatters over the whole screen. That order couldn't simply be
dropped: blended in half floats, a sum depends on its order, and a sorted flock must draw
what an unsorted one does to the bit (`aSortedFlockStepsAndDrawsAsAnUnsortedOne`).

**Kept: the sprites drawn in the tiles, as capsules.** Where the tiles draw the lines, they
now draw the sprites too: the bin works out each sprite's capsule as `spriteVertex` does (its
streak capped at the largest sprite, its light divided by the falloff's integral) and lists it
in every tile within its radius; the raster adds it column by column along the streak's longer
axis, over the rows the strip of its radius crosses, each pixel whose center lies within the
radius by the fragment shader's falloff, into the tile's fixed-point counts. Fixed-point sums
don't depend on order, so a sorted flock still draws an unsorted one's frame to the bit. A
takeover's morph lists its lines and sprites in the same tiles, and nothing draws by the slots
then, so the gather no longer writes them for a takeover or Sprites mode
(`drawsBySlot`). Where the tiles don't draw, the sprites are drawn as quads, as before.

The picture: the ten lane states' digests are the same to the bit, the takeover's differ by
the sums' rounding. Stills of the takeover at three moments, 2M at 3456×2234, the same frame
drawn both ways: the frame's light within 0.0006%, the largest difference in a channel 0.0073
(55 channels of 23 million over 1/255), side by side the same.
`theTilesDrawTheSpritesTheHardwareDoes` holds each pixel within 2% of the quads' and the light
within 0.1% (0.65% and 0.001% measured); a capsule drawn upside down or with the wrong falloff
fails it.

Three runs a side, mean / p95 / worst, frames over 8.33 ms of 720:

| State | Size | Before | After | Over before | after |
|---|---|---|---|---|---|
| zoom | 3456×2234 | 16.48 / 17.14 / 17.79 | 9.19 / 9.66 / 10.04 | 720 | 720 |
| zoom | 5120×2880 | 18.31 / 18.90 / 19.42 | 11.10 / 11.55 / 11.74 | 720 | 720 |
| formtake | 3456×2234 | 16.23 / 16.98 / 17.33 | 8.35 / 8.90 / 9.12 | 720 | 329 |
| formtake | 5120×2880 | 18.13 / 18.87 / 19.18 | 10.69 / 11.26 / 11.51 | 720 | 720 |

The particles' tiles now take 5.8 and 7.7 ms in the takeover, 5.0 and 6.8 of them the raster:
a sprite lights 4.4 px across its streak where a line lights one. The compression and the ten
states moved within -0.04 and +0.04 ms of their means and p95s but macro at 5120×2880, 0.12
higher in those three runs and 0.02 in three more of macro and hard alone.

**Kept: an atomic a particle in a SIMD group wider than 32.** The rank pass's one atomic a run
(the fifteenth round) takes its masks from a 32-bit ballot and shifts by the lane, which on a
GPU with 64 lanes (AMD) would truncate the ballot and shift past the word, and ranks would
collide. A group wider than 32 now takes an atomic a particle; the branch is the same for the
whole group, so the Apple path pays one compare, where 64-bit masks would put 64-bit shifts on
every particle. Every lane row within -0.10 and +0.04 ms of its mean and p95, the digests the
same. No GPU here has such groups, so no test reaches the branch.

**The ratchet's new rows.** `zoom` and `compress` are lane states now, recorded from a `record`
run at the round's tip: `zoom` 9.42 and 11.21 ms mean, 9.87 and 11.66 p95; `compress` 6.03 and
6.60, 6.57 and 7.16. The same run read every other row within 0.11 ms of its own, so they kept
theirs. The takeover is still over the budget, the one state that is: its raster is the next
thing to cut.

### The lane's seventeenth round: the sprites' pixels (2026-12-11)

**Where the raster went.** In the takeover the sprites' raster took 5.0 and 6.8 ms at
3456×2234 and 5120×2880. One run each, with patches that draw a wrong picture, raster ms:

| Patch | 3456 | 5120 |
|---|---|---|
| none | 4.99 | 6.79 |
| no sprite drawn | 0.23 | 0.40 |
| every capsule cut to a dot | 0.71 | 1.00 |
| one atomic a pixel, not three | 4.35 | 5.89 |
| no atomic, a sum kept instead | 4.03 | 5.38 |
| no distance test, a falloff of 1 | 3.53 | 4.82 |

So the cost was the pixels of streaks near the longest a sprite draws, and per pixel less
the atomics (1.0 and 1.4 ms) than the work around them: the falloff's test and arithmetic,
1.5 and 2.0 ms.

**Kept: a sprite's rows without branches, a step apart.** Every pixel the raster takes lies
in the tile, since its steps and rows are cut to it, so the check that it did is gone, and
the next row of a column is a step on: its place in the tile's counts, and its distance along
and across the streak, added rather than worked out again. A pixel past the radius adds 0
rather than branching away. The sums round differently (the takeover's digests differ, the
ten other states' don't); stills of the zoom at three moments, drawn by the hardware and by
the tiles, keep the base's comparison to 0.03 in 3.8 million of the frame's light, with the
same worst channel and the same channels past 1/255. Four runs a side, mean / p95 / worst,
frames over 8.33 ms of 960:

| State | Size | Before | After | Over before | after |
|---|---|---|---|---|---|
| zoom | 3456×2234 | 9.24 / 9.70 / 10.06 | 7.71 / 8.18 / 8.55 | 960 | 10 |
| zoom | 5120×2880 | 11.19 / 11.64 / 11.83 | 9.22 / 9.68 / 9.84 | 960 | 960 |
| formtake | 3456×2234 | 8.54 / 9.11 / 9.65 | 7.26 / 7.82 / 8.10 | 697 | 0 |
| formtake | 5120×2880 | 10.81 / 11.38 / 11.66 | 9.06 / 9.62 / 9.80 | 960 | 960 |

The compression and hard moved within 0.03. The takeover now holds the budget at 3456×2234
but not at 5120×2880, where its raster still takes 4.7 ms.

**A pile and the length cap.** `TiledSpriteTests` now draws 4,096 sprites on one spot astride
four tiles, where the quads' half-float blend stops adding at 512 and the tiles read 791.5:
the tiles' fixed-point counts are the reference there, and they hold 4,096 times one
sprite's light in every channel; counts scaled by 2^24 overflow and fail it. And four
streaks past the longest a sprite draws, each way and at a slant, across tiles. The stills
show the same at one of three moments: 9,914 channels in 23 million where the quads, already
before this round, lost light the tiles keep.

**Dropped.** A SIMD group drawing a long capsule together, a lane a pixel: 2.2 to 2.6 times
slower, at every length threshold. Skipping an atomic that adds 0: 1.2 and 1.75 ms slower,
the branch costing more than the atomic. Three channels packed in fewer atomics: a pile needs
26 bits a channel. A version of the flock's split into parts without its branch (below): no
faster.

**The ratchet's rows.** The flock's split into parts (ADR 0276's body) put code in the steer
kernel that costs 0.06 to 0.11 ms of steer a frame whether the flock is split or not: with
it taken out, hard -0.06 and -0.10 ms, calm -0.11 and -0.08, three runs a side; with the
split held off by its uniforms, within 0.02. The takeover and helix rows rose 0.15 to 0.2 ms
and failed about one run in two, so they were recorded again, from the median of six quiet
runs: takeover 5.41 and 6.22 (were 5.23 and 6.06), helix 5.89 and 6.97 (5.72 and 6.81). Of that
rise, 0.05 to 0.10 ms was not explained: the split's measured cost is 0.06 to 0.11 ms, and the
old rows sat at their own medians. Round 18 found the rest in the split's own commit, 35eb9b0b:
timed at each commit from 5057f1e2 to df859bf6, two runs each on mbp2021, the takeover and
helix rows hold within 0.05 ms through 5b5b1b8b and step up at 35eb9b0b, and nowhere else
(takeover 5.24 → 5.38 and 6.06 → 6.21, helix 5.75 → 5.93 and 7.00 → 7.17). The step is the
steer pass, 0.12 and 0.13 ms in the takeover and 0.17 and 0.21 in the helix's kernel, which
holds the fields' code too, with the splat 0.04 to 0.05 beside it. Holding the parts off in
every pass at the branch's tip moves neither row (within 0.03), so it is the code's presence
in the kernel, as round 17 found for hard and calm, larger in these two kernels. No cheap win:
the split without its branch was no faster, and kernels without it would double the steer
pipelines again. The
landscape row at 3456×2234, recorded 0.12 under its own median, failed about one quiet run in
three: now 6.22, p95 6.77 (6.14, 6.68; its runs read 6.17 to 6.39). The zoom rows came down
to 7.68 and 9.19, p95 8.18 and 9.66. Hard, calm and burst rose by less than their margins and
kept theirs.

### The lane's eighteenth round: a long sprite in chunks (2026-12-12)

**Where the raster went.** After round 17 the zoom and the takeover formation held without the
director (`formtake`, a lane state of the round's own) were the rows still over the budget at
5120×2880, 9.2 and 9.1 ms, their raster 4.7 and 4.1. A lane takes a whole capsule piece in a
tile, 1 to 32 columns, so a SIMD group waits on its longest: with every piece cut to 8 columns
the raster fell to 1.7 ms (a wrong picture).

**Kept.** The bin and list give a sprite one entry per 8 steps along its longer axis in each
tile it crosses, the chunk's number in the entry's high bits; the last chunk runs to the
capsule's end, so coverage is whole whatever a bin counts (6b8ffe09). Then the raster counts a
column's rows once and loops over an integer (872a23f8). The counts are integer atomics, so the
picture is the same bit for bit: digests of all 13 states match. Three runs a side, mean / p95
/ worst ms, frames over 8.33 ms of 720:

| Row | Before | After |
|---|---|---|
| zoom 3456×2234 | 7.69 / 8.16 / 8.44, 3 | 6.36 / 6.84 / 7.10, 0 |
| zoom 5120×2880 | 9.16 / 9.62 / 9.80, 720 | 7.47 / 7.93 / 8.06, 0 |
| formtake 3456×2234 | 7.53 / 8.12 / 9.10, 22 | 6.13 / 6.70 / 6.87, 0 |
| formtake 5120×2880 | 9.06 / 9.62 / 9.81, 720 | 7.37 / 7.95 / 8.10, 0 |

The other eleven states moved within 0.07 ms. The list pass at zoom 5120 rose 0.38 → 0.53 ms
for 3.6 entries a line, under the list's 8; a list over its size now thins chunks, so a long
streak loses pieces rather than whole streaks.

**Dropped.** The long capsules queued in the tile behind a barrier, the lanes taking chunks
from a shared counter: the counter's contention lost the win (raster 4.2 at best against 3.1).
Its threads walking the tile transposed: no gain. Chunks of 12 and 16: fewer entries, slower;
of 4 and 6: 0.05 ms faster at 5120, but 6.7 entries a line, near the list's cap.

**The mingle (ADR 0281).** Its twins' second pass over the flow, the orbs and the formations
became scales on the sums' own terms (4c2f41df): steer 3.77 → 3.55 ms between two shapes,
2.18 → 1.97 from a shape to a free flock (1.90 with none), the plain kernels unchanged. A
mingle into the sphere stays over the budget at 3456×2234 (8.07 mean, 58 frames of 960 over),
the sphere's own steer, 3.37 ms against about 1.8 for a torus knot, held plainly 7.66 mean,
being most of it: the next round's.

**The ratchet's rows.** The zoom rows were recorded again from the medians of five quiet runs
at 872a23f8: 6.37 and 7.50, p95 6.85 and 7.95 (were 7.68 and 9.19). The macro row's median over
the same five runs is 5.02 and 5.45 (runs 4.95 to 5.06 and 5.36 to 5.52) against 4.85 and 5.30
recorded, where it has sat since round 17; it is left for the orchestrator's review rather than
recorded upward here. Beside them, burst, cells and helix at 5120×2880 read 0.12 to 0.32 ms over
round 18's first runs (cells 6.42 → 6.74, helix 6.95 → 7.19), across the drop's shockwave and
morph moves (30c15e62 to 2ee8d581), which the two kernel commits here don't touch: not
attributed yet.

### The lane's nineteenth round: the sphere's own kernel (2026-12-12)

**Why a sphere cost twice a knot.** Held under the director over hard music, a sphere's steer
took 3.5 ms against 2.4 for a torus knot and 1.9 for the plain flock. The sphere is a field
form (ADR 0276): `organicField` moves every one of the 2M particles, where a knot's places move
only the Shape Share. A helix held the same way costs the same 3.5. With the shape switched off
in the steer pass alone, the sphere's steer falls to 2.0 and the knot's to 2.0. The field's
body, cut short at each stage (one lane run each, 3456×2234, steer ms): the warp 0.04, the
guide 0.16, the skeleton's peel 0.08, the wells 0.12, the force after them 0.19. With the
guide's kind fixed at compile time the steer took 0.21 ms less: the fields-only kernel compiles
the helix's strand loop and the galaxy's and torus's guides beside the sphere's. Without the
peel, 0.11 less; without `organicLight`, 0.11; without `shapeShade`, 0.01. Those two change the
picture and were left.

**Kept: a steer kernel with the sphere's guide alone,** as the helix has had since the tenth
round, picked where the only field form up is the sphere, with its mingle twin: 16 steer
pipelines, compiled uncached in 3.05 s on the M1 Max (2.68 s for 14). Three runs a side, mean /
p95 / worst ms, frames over 8.33 of 720 (`plainshape` and `mingle` are the eighteenth round's
states, a knot then a sphere held, and a mingle between them):

| Row | Before | After |
|---|---|---|
| sphere 3456×2234 | 6.04 / 6.66 / 7.09, 0 | 5.79 / 6.43 / 6.88, 0 |
| sphere 5120×2880 | 7.46 / 7.92 / 8.07, 0 | 7.20 / 7.69 / 7.86, 0 |
| plainshape 3456×2234 | 7.63 / 8.24 / 8.79, 21 | 7.28 / 7.89 / 8.53, 5 |
| plainshape 5120×2880 | 8.39 / 9.05 / 9.31, 419 | 8.05 / 8.69 / 8.97, 145 |
| mingle 3456×2234 | 8.06 / 8.94 / 9.49, 171 | 7.87 / 8.76 / 9.26, 131 |
| mingle 5120×2880 | 8.57 / 9.21 / 9.49, 475 | 8.41 / 9.07 / 9.37, 426 |

The helix and hard moved within 0.02. Unlike the helix's, the sphere's kernel doesn't step
bit for bit as the fields-only one: with the other guides' code compiled out, the compiler
orders the sphere's arithmetic otherwise. One step from the same particles at 4,096 is 3.0e-8
apart in position, 2.16e-6 in velocity and 4.9e-4 in light, past the shared 1e-6, so the sphere's
digests differ and every other state's match. The owner judged stills at three moments, before
and after: the same forms, light and colour, the particles placed apart as a chaotic flock's
are after 20 s. So the sphere has bounds of its own, and no existing bound moved:
`theSphereKernelStepsAsTheFieldOnlyOne` holds one step to 1e-7, 5e-6 and 1e-3, about twice the
figures. `theKernelSwitchIsInvisibleInAFade` now plays its fade into the sphere too, which picks
the shapes' kernel, the fields' and, with the sphere alone, the sphere's. Its helix case is
unchanged. The sphere case checks the pick and the jump in the mean change of velocity on every
frame, as the helix's does. At the sphere kernel's first step, from the same particles, the
worst particle is 1.03e-4 apart on the M1 Max and 1.4e-6 on the M5 Max, against speeds of
several units a second, and the mean over the flock 2.9e-8 and 4.2e-9. The bounds are 2e-4 and
6e-8: the mean says the difference is a few particles, not the flock. Past that step the two
flocks part as any rounding grows (0.04 at worst 25 frames on), so nothing is checked there but
the pick and the jump, which is what keeps the switch from showing. The sphere's ratchet rows
are new: 5.76 and 7.09, p95 6.44 and 7.58, the medians of three record runs.

**The rise at 5120 in burst, cells and helix.** It was not the drop's moves. Two runs at each
of twelve commits from 5057f1e2 to 810a6148 put the step at 2982bc00, where the director began
to set a mingle from the music: on a hard track every other phrase's change mingles, so these
three director-run states over the lane's hard music now run a mingle's kernel for part of the
timed frames (burst 7.58 → 7.96, cells 6.17 → 6.64, helix 7.09 → 7.68 at 5120, all steer).
4c2f41df gave back about half. At the tip with Mingle Bars at 0 the rows read as they did
before (burst 7.65, cells 6.17, helix 7.14 against 7.58, 6.17, 7.13). It is what the director
draws, not code merely present in a kernel. A ratchet run at the tip that logged the mingle saw
none in the timed frames, and yet read burst 7.73, cells 6.74 and helix 7.20: a mingle earlier
in the warm-up had changed the look the director went on to draw. So a row that times a
director's choice timed whether it happened to mingle.

**Every lane state now runs with Mingle Bars at 0,** so the director over the lane's hard music
mingles nothing and each row times its own look. Logged every 240 frames over six runs, the
timed frames hold the same look in every run: helix the helix and cells the cells, which the
state sets, and burst the director's ribbons and then its sheets. Three record runs moved only
the rows that came out under the fixture (cells 5.69 / 6.10 and 6.45 / 6.88, shape at 5120 6.36
/ 6.87, the sphere 5.63 / 6.18 and 6.76 / 7.23). hard, burst, lightning and compress came out
0.05 to 0.1 over, but so did calm and landscape, which the change can't touch, so those rows
keep their values. States for the mingle itself, the knot into the sphere and the torus into
the vortex, were tried and left for the next round: the lane's changes of look by hand didn't
take as set (the first look stayed the ribbons, and the second came in as a plain change, no
mingle in the uniforms), so neither timed a mingle.

**Why the same state differs run to run.** The director reads what the GPU counted, its
occupancy, lit share, contrast, reach and white, in command buffers' completion handlers that
the harness never waits on. Which frame's counts a step sees depends on when the GPU finished,
so two runs from the same seed can draw different looks, and with them a mingle or none. That
is the likely source. It isn't one line in the harness to fix, so it is on the backlog: the
lane's director fed from recorded counts, or the counts waited on in the harness.

**The macro row** had read 5.02 / 5.45 against 4.85 / 5.30 since the seventeenth round. No
single commit moved it: at any commit its runs spread 0.1 to 0.2 ms, the splat bimodal by run
(1.19 against 1.31 ms), and the old record caught a low run. Under that, the steer rose from
1.65 to 1.79 ms, 0.11 of it at the flock's split (35eb9b0b), the split's code in the plain
kernel as the seventeenth round found for hard and calm. A function constant for the split was
weighed and refused: 32 steer pipelines and about 3 s more compiling uncached, for 0.1 ms. The
row was recorded again upward, with the owner's review, from three record runs' medians: 5.11
and 5.50, p95 5.61 and 5.99.

This round's figures are from mbp2021, which reports itself as an M1 Max (MacBookPro18,2);
earlier rounds' "M1 Pro" meant this same machine.

**Not done.** Kernels of their own for the galaxy and the torus, which would gain the same way
for two pipelines each, and the splat's gather (the backlog's item 5). Next: what makes the
splat's runs bimodal, which is in every state.

### The lane's twentieth round: the knot's and the landscape's kernels (2026-12-14)

The phase tip, 5ed4985f, read within the noise of 44a5207b's three runs. All rows below are
from mbp2021, three runs a side, mean / p95 / worst ms, and frames over 8.33 of 240.

**The steer pass attributed by interleaved blocks.** `VISUALIZER_PERF_STEER_OFF` timed 120
frames with each feature off, one after another, so the drift of a director-run state's look
over those frames put ±0.3 to 0.5 ms on features that weren't up. It now times blocks of 32
frames with the feature off between blocks with nothing off, none-off-off-none twice, and blits
the particles back after each block. Off against itself it reads 0.03 ms with the director
off and up to 0.12 with it on. ms saved at 3456×2234, for shape (the torus knot), landscape,
helix, sphere, hard and burst:

| Off | shape | landscape | helix | sphere | hard | burst |
|---|---|---|---|---|---|---|
| the shape library | 3.02 | 2.38 | 1.93 | 1.72 | 0 | 0 |
| organic | 2.25 | 0.21 | 1.53 | 1.35 | 0 | 0 |
| orbs | 0.76 | 0.64 | 0.93 | 0.71 | 1.14 | 0.94 |
| one body | 0.13 | 0.25 | 0.23 | 0.17 | 0.52 | 0.79 |
| noise | 0.19 | 0.12 | 0.35 | 0.24 | 0.31 | 0.24 |
| everything | 4.21 | 3.55 | 3.73 | 3.60 | 3.61 | 3.83 |

The layers, planets, wave, slime, species and haze each cost 0.05 to 0.4. The kick's waves, the
thump, snare, rise, release, hat, breath, melody path, limits, parts, firm and fountain read
within the noise.

**Kept: a steer kernel with the torus knot's guide alone,** as the helix and the sphere have,
picked where the only field form up is the knot, with its mingle twin: 18 steer pipelines.

| Row | Before | After |
|---|---|---|
| shape 3456×2234 | 9.66 / 10.29 / 10.58, 240 | 8.92 / 9.65 / 9.89, 236 |
| shape 5120×2880 | 10.86 / 11.47 / 11.88, 240 | 10.16 / 10.91 / 11.36, 240 |

The steer went from 5.63 to 5.00 ms at 3456. Threads a group stayed at 384: the gain is the
other guides' code compiled out. As with the sphere, the compiler orders the knot's arithmetic
otherwise: one step from the same particles at 4,096 on the M5 Max is 3.0e-8 apart in position,
3.8e-7 in velocity and 2.4e-4 in light, and at 200,000 8.9e-8, 5.4e-6 and 9.8e-4, the mean
velocity 5.8e-9 apart. That is the sphere's order, so the knot is held to the sphere's bounds
(`theKnotKernelStepsAsTheFieldOnlyOne`, 1e-7, 5e-6, 1e-3 at 4,096), and
`theKernelSwitchIsInvisibleInAFade` plays its fade into the knot too, to the sphere's fade
bounds: at the knot kernel's first step 6e-8 worst on the M5 Max. The shape row's digests
differ, every other row's match. The knot's kernel compiled with the helix's guide in its place
fails both tests.

**Kept: an audio-reactive steer kernel with the landscape's code alone,** picked where no kind
but the landscape is in either slot and no field form is up, with its mingle twin: 20 steer
pipelines. `steerFieldKind` set to the landscape fixes `shapeMusicDelta`'s kind, and the
fountain's share and wrap compile to nothing. A slot of another kind at weight 0 keeps the
general kernel, so a fade picks the landscape's only once `ShapeMix` drops the other.

| Row | Before | After |
|---|---|---|
| landscape 3456×2234 | 10.20 / 10.84 / 11.40, 240 | 9.59 / 10.24 / 10.82, 240 |
| landscape 5120×2880 | 11.65 / 12.17 / 12.43, 240 | 11.09 / 11.63 / 12.10, 240 |

The steer went from 5.11 to 4.53 ms at 3456. One step from the same particles at 4,096 is
3.7e-9 apart in position, 6.0e-8 in velocity and 0 in light, at 200,000 3.0e-8, 1.7e-7 and 0:
inside the shared 1e-6, so `theLandscapeKernelStepsAsTheMusicOne` holds it there. The fade
test plays the tunnel into the landscape too, held to 1e-6 up to the landscape kernel's first
step (8.9e-8). Only the landscape row's digests differ, because the flock is chaotic. The
landscape's kernel compiled with the wave terrain's code in its place fails both tests.

**Dropped, exact but no gain.** Cymatics and the sub-flocks compiled out of the kernels
without the audio-reactive code: steer +0.02 on the knot, threads unchanged. The formation
light pass returning before its reads for a light with no gray: every row within ±0.06 ms.

**Kept: the orbs' hue loop skipped where the palette doesn't show the orbs' hues.** A light
loops over the orbs (up to 8) for the hue `paletteColor`'s default case takes; the other nine
palettes never read it. `orbsHued` gives the loop its bound: all the orbs while the palette
eased to, or the one still easing from, is the hues, none otherwise. Particle positions are
the same to the bit in all 13 states; the light isn't, as the compiler orders its arithmetic
otherwise: after 2 s at 2M, 0.01% of lights differ, by one half-float ulp at most (0.13%),
pixels by 5e-4 at most on a mean of 0.33, and none in the helix. The picture digests of the
director-run states differ. `aPaletteOfHuesLightsAsBefore` holds a palette eased to the hues
within a half-float ulp of the hues whatever it eased from, and
`anEaseWithTheHuesKeepsTheOrbsHues` holds each particle's light within 1% of its two
palettes' lights mixed at 0.1, 0.5 and 0.9 of the ease, either way; the loop bounded by the
palette eased to alone fails it. Against the tip at d2f45c6d, three runs a side:

| Row | Before | After |
|---|---|---|
| hard 3456×2234 | 8.52 / 9.21 / 9.68, 131 | 8.39 / 9.13 / 10.56, 115 |
| hard 5120×2880 | 9.53 / 9.93 / 10.20, 240 | 9.39 / 9.80 / 10.62, 240 |
| burst 3456×2234 | 9.21 / 9.92 / 10.37, 229 | 9.07 / 9.76 / 10.23, 225 |
| burst 5120×2880 | 10.79 / 11.63 / 12.19, 240 | 10.67 / 11.53 / 12.04, 240 |
| lightning 3456×2234 | 8.70 / 9.53 / 12.28, 165 | 8.57 / 9.38 / 16.64, 136 |
| helix 3456×2234 | 9.54 / 10.12 / 10.50, 240 | 9.36 / 9.91 / 10.31, 240 |
| helix 5120×2880 | 10.83 / 11.24 / 11.42, 240 | 10.63 / 11.05 / 11.25, 240 |
| cells 5120×2880 | 8.32 / 8.85 / 10.54, 91 | 8.17 / 8.62 / 8.88, 38 |
| sphere 3456×2234 | 8.93 / 9.77 / 10.60, 222 | 8.75 / 9.53 / 10.12, 191 |
| sphere 5120×2880 | 10.45 / 11.00 / 11.32, 240 | 10.25 / 10.80 / 11.15, 240 |

The states whose palette is the hues, which still loop, read +0.04 to +0.09 on the mean
(calm, takeover, macro, shape, landscape, zoom, compress), inside the 0.12 noise floor. The
worst frames of lightning, hard, zoom and compress each rose in one run of three, single
spikes.

## Consequences

- An M1 Max draws 2M by default and holds 120 frames a second at its own screen; at 5K it needs
  1M, or a pick of 2M runs at about 112 to 125 frames and `FeatureScale` thins the splat's sample.
- The tiles need an Apple GPU, the scene 1:1 with the target, no lens and no running trail;
  otherwise, and on an Intel Mac, the lines are drawn as lines, as before. Their kernels are
  compiled with the rest only on an Apple GPU, and if that fails the rest is compiled alone: a
  kernel that doesn't compile, a pipeline that can't be made, a count the tiles can't be made
  for, a list that can't grow and a trail the tiles can't encode each log, say so in the stats
  line and draw the lines, or the trails, as lines. No Mac loses the visualizer for them.
- **The tiles' list never draws with holes.** It starts at 8 entries a line (4 for the trails'),
  at most 16, since a streak up to 48 pixels touches up to 4×4 tiles and a fast flock averages
  3 to 6. The scan lays the lists out in tile order, and when the frame's entries are more than
  the list holds it gives every tile the same share of its count, so the frame thins evenly
  across the scene, never cutting the rows past a point: a cut had left a black band at the
  bottom that flickered on beats. The scan writes the entries wanted; the CPU reads it from a
  frame already finished, logs once that it was over, and grows the list to 1.25 times it (at
  least 1.5 times the list) before the next frame is encoded. A list that can't be made
  draws the lines as lines until it can.
- The splat, about 1.5 ms at any size, is now the largest pass at 1080p; a compute splat would
  take a millisecond off but needs the calm haze tuned again.
- The M5 Max's numbers are estimated from one clip of the old path; the owner's own run of
  `FlockPerfTests` would settle the tier's top rows.
