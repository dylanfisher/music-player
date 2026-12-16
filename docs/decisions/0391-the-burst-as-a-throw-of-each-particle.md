# 0391. The burst as a throw of each particle

- **Date:** 2026-12-15
- **Status:** accepted; amends the burst's shock (ADR 0246): its trigger, its shell, its
  speed, its reach, Burst Kick and the scatter stand

## Context

Phase 99, item 10. A quality round over 30 rendered tracks found the drop reading as a camera
zoom on about 10 of them, and traced it to three forces that give every particle the same law:
the release (ADR 0387), the build's gather (ADR 0392) and the burst's shock. The shock's shell
passes the whole flock from a point near the center and pushes what it passes out along the
line from that point, `shape.x · shell · offset / |offset|`, alike for every particle: once it
has crossed the body, the body has dilated as one sheet. The owner's rule (2026-12-14): no
"super quick and obvious lens style adjustment"; particles pushed, not an effect on top.

## Decision

**A burst's shell pushes each particle its own way and strength** (`ShockPush.shockWay`; rule
17). Its way is the unit way from the shock's start plus a point of its own in the cube from
−1 to 1 on each axis (`aside` 1, `throwTurn`, the release's turn), and its strength is
`spreadStrength`, the snare's and the release's spread (`throwStrength`) about a mean of 1,
taken 0.15 of the way (`spread`). A burst's shock carries less its number and 1 in `shape.w`,
negative, which picks its strengths and ways; an orb's shock (w 0) pushes straight out as
before, and a kick's wave (w above 0) is skipped as before.

The spread was set in the steer test's flock (16k particles, 50 frames after a burst; mean
move out from the shock's start, affine share, and `aThrownParticleSlowsBeforeTheGridsEdge`'s
largest drop of speed in a frame near the grid's edge, bound 1 with Soft Speed Limits off):

| spread | move out | affine | edge drop, soft off / on |
|---|---|---|---|
| every particle alike (before) | 0.196 | 0.34 | 0.49 / 2.31 (the test's note) |
| 1 | 0.059 | 0.03 | not run |
| 0.3 | 0.150 | 0.13 | 1.07 / 1.02 |
| 0.3, capped at 1.5 | 0.148 | 0.13 | 0.89 / 0.54 |
| 0.15 (chosen) | 0.167 | 0.14 | 0.69 / 0.60 |
| 0, the turn alone | 0.177 | 0.14 | 0.53 / 0.64 |

The whole spread sends the strong particles past the top speed, which the clamp cuts, so the
push out falls to a third; at 0.3 the strongest reach the grid's edge faster than its brake
slows them, and the edge test fails. Most of the unevenness is the turn aside's.

The shocks' loop moved out of `FlockShaders.swift` into `ShockPush.source` (`shockPush`), so
that file is at 990 lines. `throwTurn` and `spreadStrength` sit beside `throwStrength` in
`SnareThrow.source`, one definition each for the release, the burst and the gather.

## Measured

`HitStills.measureAnAnswersRigidity`, `VISUALIZER_RIGID_EVENT=burst`, 300k particles, frames out
to 1.5 s (the shell takes 0.4 to 0.6 s to cross the body). Affine share, translation in
brackets, rms move:

| burst | 0 ms | 67 | 150 | 250 | 400 | 600 | 1000 | 1500 |
|---|---|---|---|---|---|---|---|---|
| 06-caspa-louder 192.4 s, before | 0.00 (0.00) 0.001 | 0.04 0.014 | 0.15 0.065 | 0.26 0.150 | 0.29 (0.02) 0.259 | 0.24 0.347 | 0.14 0.255 | 0.05 0.244 |
| after | 0.00 (0.00) 0.001 | 0.00 0.016 | 0.02 0.077 | 0.05 0.185 | 0.04 (0.01) 0.335 | 0.02 0.465 | 0.02 0.362 | 0.01 0.297 |
| 11-led-zeppelin-black-dog 98.0 s, before | 0.02 (0.00) 0.000 | 0.04 0.009 | 0.17 0.045 | 0.44 0.132 | 0.66 (0.40) 0.290 | 0.57 (0.48) 0.359 | 0.24 0.342 | 0.10 0.387 |
| after | 0.01 (0.00) 0.001 | 0.02 0.012 | 0.07 0.062 | 0.17 0.179 | 0.22 (0.16) 0.372 | 0.17 (0.14) 0.504 | 0.13 0.472 | 0.07 0.466 |
| 11-led-zeppelin-black-dog 153.2 s, before | 0.00 0.000 | 0.00 0.001 | 0.01 0.005 | 0.06 0.014 | 0.21 (0.09) 0.031 | 0.28 (0.17) 0.047 | 0.04 0.106 | 0.01 0.159 |
| after | 0.00 0.000 | 0.00 0.001 | 0.00 0.006 | 0.02 0.019 | 0.06 (0.02) 0.045 | 0.09 (0.05) 0.076 | 0.02 0.140 | 0.01 0.194 |

The drop stays as big: the rms move is larger after at every frame past 67 ms (the turn aside
adds a move across the way out).

**Whether the measure misses what the strips show.** At the frames it reads by default (0 to
400 ms), it reads the burst low before the change too: at 0 to 150 ms the shell has reached only
the particles near its start, and a thin shell's push is not affine. On 11 at 98.0 s, the
strip's dilation shows in the measure at 250 to 600 ms (0.44, 0.66, 0.57), with a large
translation share (0.20 to 0.48), the dilation from an off-center start being a scale and a
shift. So the measure does not miss it; its default frames end before the shell has crossed
the body. Read a burst out to a second.

## Consequences

- `FlockEventsTests.aBurstThrowsParticlesEachTheirOwnWay`: 50 frames after a burst, against
  Burst Kick 0, the flock has moved out from the shock's start and an affine map explains under
  a quarter of the moves (0.14; every particle pushed alike, `shockWay` returning its way for a
  burst too, measures 0.34 and fails it).
- The steer kernel changed: the soak runs on `mbp2021` before landing.
