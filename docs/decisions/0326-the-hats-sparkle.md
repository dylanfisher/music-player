# 0326. The hat's sparkle

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, item 10, slice 4. The kick has a wave and a thump (ADR 0292) and the snare a sweep
(ADR 0296), but the hats, the fastest and finest of the drums, had no answer: their only trace
was chain lightning, rare and gated. The research proposed a light alone on a share of the flock;
rule 17 asks for a force, and a light that moves nothing reads as a flicker of the picture, not of
the flock.

## Decision

**A heard hat** (`HeardHat`) is a tracker hat at `DrumReading.heard`, read once (the tracker's
own wait, 90 ms), nothing from a grid or an onset. Its size is Hat Sparkle times the director's
kick (`KickWave.size`), so it is near nothing on calm music, given way to what holds the flock
and held off a burst or comet as the kick's wave and the snare's sweep are (rule 8). The director
puts it in `Direction.hatSparkle`.

**The sparkle is a force** (`HatSparkle`, `hatJolt` in the steer pass; rule 17). A hashed 15%
of the flock, a new share each hat, is jolted out a small way and back: each particle along a
way and a length of its own (a point in the unit ball), at most 0.08 radii at size 1, its move a
Gaussian in time 20 ms wide, centered 40 ms into the sparkle's 80 ms, early since the tracker
hears a hat 52 ms late. The acceleration is the exact change of that move's speed over each
step, so a particle ends where it would have been, at the speed it had. Each jolted particle
glows while it moves, up to 10 at size 1, a glow it keeps no hit of, and its top speed is raised
by the jolt's speed while it acts, so the clamp keeps it. A first round (a fifth of the flock,
0.04 radii, a light of 3, peaking 60 ms in) could not be told from Hat Sparkle 0 on the sheet.

Against the kick and the snare, so the three read apart at a glance: scattered points over the
whole body where the kick is a ring and the snare a line; each its own way where those carry
the flock one way; out and back in a tenth of a second where they leave it moved; and a
sixth of the snare's shove. One sparkle runs at a time, and a hat during one starts none:
at 16ths up to 185 BPM every hat starts its own.

**One uniform lane** at the end of `FlockUniforms`, `hat`: x the acceleration along a jolted
particle's way, y which share (the sparkles' count), z its light, w the speed it adds. At Hat
Sparkle 0, or with no hat heard, the lane is 0 and the steer pass skips it.

**Value** (rule 7), its panel row, help and ADR 0267 row:

| value | range | default | driven by |
|---|---|---|---|
| Hat Sparkle | 0–1 | 0.8 | the heard hat, times the director's kick, as Kick Wave |

The share, the move and the light are constants in `HatSparkle`; the director sizes each hat.

## Consequences

- At Hat Sparkle 0 the flock moves bit for bit as before.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- Measured figures and stills are in plan item 10's Result for slices 3 to 5.
