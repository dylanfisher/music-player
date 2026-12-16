# 0403. Less flicker on single particles

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Plan item 23, part 2. The owner's snapshots on Otan Osaa (38) at 73.3, 163.2, 183.9 and 185.0 s
and on Love Hurts (33) at 241.1 s: "too much strobing in the highlight colors", "the quick
explosions of particles is a little too disorienting", "a very fast pulsing/flicker of
particles". Two things lit single particles many times a second:

- **The mid and high onsets' shocks:** each onset of a group started a shell at each of its
  orbs, 6 to 8 a second with no cap, which lit what it passed by Light When Hit (3×) toward
  white, the same as a kick's of the same size, and raised its top speed. They follow the
  shocks' scale, not the kick, so at 163.2 s, with the kick at 0.05, the highlights still
  strobed.
- **The hat's sparkle (ADR 0326):** up to about eleven a second on sixteenth hats, each lighting
  a new random 15% of the flock tenfold for the 80 ms its jolt lasts, a two-frame flash, scaled
  by the kick, which a loud track keeps whether or not it is hard.

The owner also wants high synth blips to show as highlights later, so highlights stay, rising
and fading rather than blinking.

## Decision

- **A gap per minor group:** a mid or a high onset within `FlockEvents.minorGapSeconds`
  (0.25 s) of its group's last shocks starts none. The kick's group has no gap.
- **A minor shock lights less:** `FlockEvents.minorLight`, 0.45 of what a kick's shock of the
  same size lights. Its push is the same. The light is also what raises a struck particle's top
  speed, so a minor shell throws a little less far.
- **The sparkle's light has a rise and a fall of its own:** it rises over 60 ms and fades over
  300 ms (`HatSparkle.rise`, `fall`), smooth at both ends. The jolt, a force, is unchanged:
  the same move over the first 80 ms, and none after.
- **A gap between sparkles:** a hat within `HeardHat.gapSeconds` (0.4 s) of the last that
  counted starts none. The sparkle's light is out before then, so the renderer never drops
  one the director started.
- **A smaller share and less light:** 10% of the flock, not 15%, lit at most 4 times, not 10.
  At 8% and 9% the pinned and rebuilt steer kernels (ADR 0363) read a particle's light 2 units
  in the last place apart on the loud-music test, which holds them to 1: the kernels round
  some particle's light differently, and which particles sparkle decides whether that one
  shows.
- **The sparkle's light follows hardness:** `Direction.hatSparkleLight`, from 1 on a hard track
  (`LookDirector.hardCuts`) down to `HeardHat.softShare`, a quarter, on one that is not. Only the
  light: the jolt's size stays the kick's, which the GPU test of the sparkle reads.

## Results

Sheets at 500,000 particles, seed of the run, the same moments before (61a61b31) and after,
in `snapshots-round-1/fix-strobe/{before,after-B}/` of the round's scratchpad. Frame flicker
and cell blinks a second (ADR 0402):

| Track, s | Frame flicker | Cell blinks |
|---|---|---|
| 38, 39.9 | 0.84 → 0.46 | 0.58 → 0.54 |
| 38, 73.3 | 2.46 → 0.88 | 2.92 → 3.57 |
| 38, 163.2 | 0.12 → 0.10 | 0.25 → 0.30 |
| 38, 183.9 | 2.56 → 0.95 | 1.96 → 1.45 |
| 38, 185.0 | 3.29 → 0.82 | 1.91 → 1.23 |
| 33, 241.1 | 2.59 → 0.76 | 2.05 → 0.96 |
| 17 (hard), 64.0 | 2.21 → 1.43 | 1.57 → 1.19 |
| 17 (hard), 304.0 | 4.83 → 4.77 | 0.66 → 0.67 |
| 36, 18.4 | 0.28 → 0.29 | 3.60 → 3.61 |
| 36, 146.0 | 6.11 → 1.80 | 2.72 → 2.42 |
| 36, 344.5 | 1.83 → 0.80 | 5.45 → 5.38 |

The timeline's mid and high shocks a second fell from 6.2 to 4.2 on 38, 7.5 to 4.9 on 33, 9.5 to
4.7 on 17; its hat sparkles from 2.8 to 1.2, 1.2 to 0.9 and 3.3 to 1.3. On the strips the
train of motion spikes at 183.9 s is gone and the shells' filaments read sharper; the kick's
own swell remains. The hard track's beats still show in its motion curve, and its 304 s
moment, a pump on each beat, is unchanged. On Otan at 73.3 s the cell blinks rose: the sphere
there is a diffuse haze whose drift the measure counts; its frame flicker fell by two thirds. Steam's liked moments keep their shapes; their cell
blinks are fine detail moving fast, which the measure also counts. No sheets figure left its
band that was in it before (38's white share came back in; 33's fog was out before).

## Consequences

- The whole frame's pumping on the beat is ADR 0404's.
- A high synth blip that should read as a highlight now gets at most four shells a second and
  each lights less; a later item may give it a light of its own.
