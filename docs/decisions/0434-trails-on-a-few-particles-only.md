# 0434. Trails on a few particles only

- **Date:** 2026-12-17
- **Status:** accepted

## Context

Phase 99, item 23, part 5. The owner, on Andrés's "Genos Pimp Suite" at 2:56.8 (2026-12-15):
"i like when the particle trails come in from time to time, but on a fast song they
immediately blur the image. only a small amount of particles, tracers, etc. should be trailed
so they get maximum effect". The other notes of round 1 ask for the same thing in other
words: sharp, thin structure on dark, and no soft fuzz, the less the faster the song.

## What made trails

Three things drew a particle's motion (lines at 6ac114d3), and one drew it for every particle:

- **The streak** (`streakOf`, `FlockDrawShaders.swift:111`): each particle is a line back
  over `u.look.y` frames of its motion (`streakTail`, `FlockDrawShaders.swift:20`), Streak
  Length 2.47 frames moved by the director (`Director.swift:863`, up to Longest Streak
  6.2), its light spread over the pixels it passes. The tiles (`tileLines`,
  `FlockTileShaders.swift:181`) and the drawn lines (`drawVertex`) both take it. On fast music
  every particle of the flock was a hair of 10 to 40 pixels, and the body read as felt: this
  is what the owner's frame shows.
- **The slow trails** (ADR 0248, 0257; `SlowTrails.swift:73`): a share of the flock
  (`ambience.trailShare`, Slow Trails 0.4 times the track's grade) draws its segment from
  last frame into a picture that fades over seconds, weighted out above Trails End at Speed.
  At the owner's frame they were nearly off (weight 0.015); on calm music they are on.
- **The tracer palette's lengthening** (`tracerLonger`, `FlockDrawShaders.swift:29`, ADR
  0248): saturated particles of the mono and tracer palettes draw a longer streak.

The Trails toggle, the scene's running average, is a diagnostic, off by default; it is left
alone. The takeover's sprites are soft capsules by design and are left alone too.

**What the streaks cost the picture.** ADR 0406's snapshot render, the owner's moments as he
saw them (his seed, look and camera pose), 2,000,000 particles: lit edge p99 (ADR 0400) / fog
/ lit share, the old streaks against Streak Length 0.25 with no slow trails.

| moment | pace | trails as they were | trails off |
|---|---|---|---|
| Genos 2:56.8 (the note), vortex | fast | 0.080 / 0 / 0.421 | 0.134 / 0 / 0.361 |
| Love Hurts 2:22.0, sheets | fast | 0.109 / 0 / 0.327 | 0.188 / 0 / 0.243 |
| Bushido 2:28.7, vortex | fast | 0.186 / 0 / 0.286 | 0.268 / 0 / 0.207 |
| Breathe 0:58.6, galaxy | slow | 0.260 / 0.080 / 0.354 | 0.266 / 0.103 / 0.260 |
| Worm 0:33.0, field | slow | 0.229 / 0.259 / 0.509 | 0.245 / 0.247 / 0.404 |

On the fast tracks the streaks take 30 to 40% of the edge; on the slow ones, whose particles
move a pixel or two a frame, almost nothing. The fog figure does not see them: the fast
frames have no fog either way. The lit share falls with them, since a streak spreads a
particle's light over more pixels.

## Decision

**Tracers** (`tracers`, particles group, 0 to 1, default 0.03, `Tracers`): only a share of the
flock draws a streak, the tracers; the rest draw sharp.

- **Which particles.** A particle is a tracer when the hash of its own number's bits, salted
  (`random01(as_type<uint>(number) ^ salt)`), is under the share. The number is set once at
  seeding, so a particle is a tracer for the whole play, and a larger share holds every
  tracer a smaller one did.
- **The rest** draw a streak of at most `Tracers.sharpFrames`, half a frame of motion: on
  fast music a point or a dash of a few pixels, at rest the one pixel ADR 0251 draws.
- **A tracer** draws the directed streak, the tracer palette's lengthening on it, three times
  longer (`Tracers.longer`, the 48-pixel cap still holding), with eight times its light
  (`Tracers.light`), so a single particle's line reads over the dark and at the body's edge.
  A share s adds 7s to the frame's light, 5% at 0.7%; the light ceiling (ADR 0252)
  takes it as it takes any other.
- **The slow trails** are drawn for no more of the flock than the tracers' share
  (`FlockTracerShaders.slowTrailShare`), so a trail that comes in on fast music is a few lines,
  not a veil. On calm music they keep their light and their fade; only fewer particles draw
  them.
- **Fewer on fast music.** The share is the lever to the power 1 + 0.5 × the track's pace
  (`Tracers.share`, from the director's shown traits): 3% on the slowest music, 1.2% at a
  pace of 0.5, 0.7% at 0.8 (Genos, Bushido). The director sets it each frame
  (`Direction.tracers`); with the director off, the panel's value is the share. A track's
  pace rather than the moment's energy, so the share holds through a track and no particle
  flips between a line and a point on each drop.

**At 1, as before, bit for bit.** At a share of 1 the uniform is (1, 0, 1, 1) and the shader
returns the old streak scale before any tracer test. A frame hash (200,000 particles, 60
frames, loud, the director on and off, tiles and drawn lines) is the same on this branch at
Tracers 1 as at the tip, 6ac114d3, all four. At 0, no particle draws a streak.

The uniforms grow by one float4, `tracers`.

## Evidence

The same render, the five moments at 2,000,000 and three at 4,000,000, the old streaks (Tracers
1) against the new default: lit edge p99 / fog / lit share. Blind pairs, sides shuffled, in
`/private/tmp/claude-501/s/685908227486/scratchpad/trails/` (`index.html`, `pairs/`,
`pairs/key.txt`), not checked in. Runs of the same tree differ by 0.001 to 0.004 (ADR 0416).

| moment | count | before | after | trails off |
|---|---|---|---|---|
| Genos 2:56.8 | 2M | 0.080 / 0 / 0.421 | 0.126 / 0 / 0.378 | 0.134 / 0 / 0.361 |
| Love Hurts 2:22.0 | 2M | 0.109 / 0 / 0.327 | 0.184 / 0 / 0.262 | 0.188 / 0 / 0.243 |
| Bushido 2:28.7 | 2M | 0.186 / 0 / 0.286 | 0.254 / 0 / 0.201 | 0.268 / 0 / 0.207 |
| Breathe 0:58.6 | 2M | 0.260 / 0.080 / 0.354 | 0.270 / 0.106 / 0.287 | 0.266 / 0.103 / 0.260 |
| Worm 0:33.0 | 2M | 0.229 / 0.259 / 0.509 | 0.252 / 0.255 / 0.428 | 0.245 / 0.247 / 0.404 |
| Genos 2:56.8 | 4M | 0.071 / 0 / 0.407 | 0.097 / 0 / 0.391 | 0.105 / 0 / 0.388 |
| Bushido 2:28.7 | 4M | 0.146 / 0 / 0.307 | 0.220 / 0 / 0.236 | 0.232 / 0 / 0.237 |
| Worm 0:33.0 | 4M | 0.227 / 0.259 / 0.592 | 0.230 / 0.257 / 0.525 | 0.227 / 0.245 / 0.507 |

The fast moments get back 85 to 95% of the edge that taking every trail away gives, and keep
their tracers: on Bushido the tracers are thin lines through the dark round the body and
across its rim; on Genos, at its pace, few. Breathe's fog rises 0.080 to 0.106, as it does
with every trail off (0.103): its galaxy's particles drawn as points read as grain where their
streaks had read as strands. On Worm the slow trails, now on a share of the flock, show as
before at this size.

A variant with the tracers twice as long and four times as bright drew the same edge (0.249
and 0.124 at Bushido and Genos) with the lines hard to see over the body; the default's three
and eight make them lines there.

**Frame time** (mbp2021, 2,000,000, 1920 by 1080, the perf test's states, mean, p95 and worst
in ms):

| state | pass | before (Tracers 1) | after |
|---|---|---|---|
| hard | frame on the GPU | 7.33, 8.19, 10.05 | 6.26, 6.80, 7.16 |
| hard | particles | 2.48, 2.96, 4.47 | 1.17, 1.36, 1.97 |
| hard | frames over budget | 10 | 0 |
| calm | frame on the GPU | 7.24, 7.54, 7.66 | 6.88, 7.24, 7.33 |
| calm | slow trails | 0.77, 0.83, 1.06 | 0.41, 0.42, 0.66 |

Shorter lines touch fewer tiles, and fewer particles draw slow trails. An earlier run with
the tracers twice as long and four times as bright was within these (hard 6.29, 6.90, 9.79).

## Consequences

- Tests: `TracersTests` (the lever's ends, fewer tracers on faster music, the director's
  share by the pace), `TracerTests` (the slow trails' cap, the uniform at 1, and a GPU wiring
  test on the tiles and the drawn lines: no tracers light under 0.7 of the pixels with every
  particle a tracer at the same light, and 3% add their extra light within a quarter).
- Open for the owner: the share (3% on slow music, under 1% on fast), and at 4,000,000 the
  tracers are many lines at the body's dim edge; the tracers' length and light; whether the
  slow trails on calm music should keep their old share; and whether the tracer palette's
  hot particles should all streak again, since only its tracers do now.

## Amended 2026-12-22: a sharp particle stays a point close up

The owner on Windowlicker 4:42, the camera at 0.45: a dense knot "starts to look pixelated (like
we enlarged the image, rather than made the big particles out of smaller ones)". Half a frame of
motion is a time, so on the screen it grows as the camera nears: at 3456 by 2234 each of the
"sharp" particles drew a dash of 20 to 40 pixels, combed one way and run together. **Nearer than
1.2 the streak now shortens by the square of the distance** (`Tracers.sharpFrom`, a guess), so a
near knot is points with a few thin tracers through it. A line's light is divided by the pixels it
lights, so the total stays (3.7% apart in `TracerTests`). Past 1.2, for a tracer and at Tracers 1,
nothing changes. No lever: it is a fault. A frame at 0.45 of 2M particles took 3.0 ms on the
primary Mac against 6.0, one run each.
