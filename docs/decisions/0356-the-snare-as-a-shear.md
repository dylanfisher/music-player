# 0356. The snare as a shear

- **Date:** 2026-12-14
- **Status:** accepted; supersedes ADR 0296's sweep (its heard snare, its values and its
  tracker fix stand); its shear superseded by ADR 0370's throw

## Context

Phase 99, item 10. The snare's sweep (ADR 0296) moved the flock, but the owner could not
connect it to the snare: a front that crosses the flock in a third of a second and shoves a band
along the frame's up reads as one more motion among the kick's, and on a dense cloud it did not
show at all. Its read on the corpus, measured with `HitStills` (own read, ADR 0328, against
Snare Twist 0, every other lever on):

| track | snares | own read (null) | median response | measure's window, on / Snare Twist 0 |
|---|---|---|---|---|
| 06-caspa-louder, first 90 s | 17 | 0.35 (0.06) | 1.34 | 0.59 / 0.65 |
| 18-goldie-inner-city-life, first 45 s | 8 | 0.57 (0.00) | 1.64 | 0.12 / 0.12 |
| 14-mj-billie-jean, first 45 s | 78 | 0.25 (0.12) | 1.02 | 0.45 / 0.49 |
| the generated bar | 28 | 0.46 (0.25) | 1.37 | 0.81 / 0.78 |

## Decision

**The snare shears the whole flock at once** (`SnareShear`, `snareShear` in the steer pass; rule
17). What lies above the flock's middle along the camera's up is carried along the camera's
right, what lies below the other way, in proportion to its height: the body skews across the
frame in its first 40 ms and rings back in a few swings, `exp(-t/0.12 s) · sin(2π · 5 Hz · t)`
after a 10 ms rise, run out in 0.45 s. Each snare shears the other way. Against the kick, which
pushes out from the center and comes back, a snap sideways that wobbles; against the old sweep,
the whole body moves on the snare instead of a band a front reaches later.

The acceleration is the exact second difference of the shear's shape, per unit of height,
computed on the CPU each frame, so a free particle follows the shape and ends where it began at
the speed it had; the flock's own forces act on top. The speed it adds passes the top speed by
Snare Speed Allowance. What it moves is lit, most at the top and the bottom, as the shear swings
fastest (`light` 6 at size 1, the sweep's line's). Its most is 0.6 radii at size 1 and Snare
Twist Push 1: a first try at 0.2 could not be seen on the corpus, and its reads barely moved.

The lanes are the sweep's three, renamed: `snare` (the acceleration and the rate per unit of
height, the light, the allowance), `snareWay` (the camera's right, signed) and `snareAxis` (the
camera's up). No new uniform lane and no new value: Snare Twist, Snare Twist Push and Snare
Speed Allowance keep their rows, now the shear's. One shear runs at a time.

## Measured

`HitStills` after, the same runs:

| track | own read (null) | median response | measure's window, on / Snare Twist 0 |
|---|---|---|---|
| 06-caspa-louder | 0.65 (0.18) | 3.08 | 0.76 / 0.71 |
| 18-goldie-inner-city-life | 0.43 (0.00) | 1.27 | 0.50 / 0.12 |
| 14-mj-billie-jean | 0.36 (0.20) | 1.03 | 0.62 / 0.49 |
| the generated bar | 0.54 (0.29) | 2.09 | 1.00 / 0.78 |

The director starts a shear on few of the heard snares: 27 of 78 on 14 in 45 s, 5 of 8 on 18,
10 of 17 on 06, since a snare is held off within `CameraCuts.afterBurstBeats` of a burst or
comet and gives way to what holds the flock (rule 8). The own read counts every heard snare, so
it is capped near the share that starts one. On the generated bar the strip shows the body
skewed and lit at +33 to +67 ms after the snare and swinging back by +150 ms, plain against
Snare Twist 0.

## Consequences

- At Snare Twist 0 no shear starts, the lanes are 0, and the steer pass adds exactly 0
  (`FlockEventsTests.aHeardSnaresShearSkewsTheStoredFlock`).
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- How often the director lets a snare through is unchanged and is the next limit on its read.
