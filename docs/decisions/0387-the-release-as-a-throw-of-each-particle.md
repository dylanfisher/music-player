# 0387. The release as a throw of each particle

- **Date:** 2026-12-15
- **Status:** accepted; supersedes ADR 0325's throw of the release out from the center alike
  for every particle (its trigger, its timing, Build Release and the lanes stand, as does
  ADR 0355's hold)

## Context

Phase 99, item 10. The owner, 2026-12-14: "we cant have anything that looks liek the super
quick and obvious lens style adjustment. the whole idea is particles getting pushed around, and
we don't want it looking like a cheap effect on top of that". The snare's shear was replaced
for that by a throw of each particle (ADR 0370). The build's release (ADR 0325) is a force too,
but every particle took the same push, `release.x` along its unit radial from the climbed
center, so the body opened as one sheet: an outward scale, which reads as a zoom.

By `HitStills.measureAnAnswersRigidity` (ADR 0370) on `mbp2021`, 300k particles, the share of
the release's move the best affine map of where the particles were explains (translation share
in brackets):

| release | 0 ms | 17 | 33 | 67 | 100 | 150 | 250 | 400 | rms move at 150 ms |
|---|---|---|---|---|---|---|---|---|---|
| 06-caspa-louder at 192.4 s | 0.88 (0.10) | 0.88 | 0.88 | 0.86 | 0.84 | 0.79 (0.14) | 0.65 | 0.42 | 0.070 |
| 18-goldie-inner-city-life at 74.5 s | 0.89 (0.15) | 0.89 | 0.89 | 0.88 | 0.89 | 0.89 (0.11) | 0.87 | 0.79 | 0.077 |

The generated bar (`bar`) has no build and no drop, so no release to measure: 18's drop
stands in for it.

## Decision

**The release throws particles, each its own way** (`releaseThrow`, in `BuildRise.source`;
rule 17). A particle's push is `release.x · strength · way`: `way` its unit radial from the
climbed center plus a point of its own in the cube from −1 to 1 on each axis (`aside` 1),
and `strength` the snare's spread, `throwStrength` (`3 · pick⁴ · band`, ADR 0370), so most
are pushed a little, a few far, and a band of the body new to each drop barely moves. The speed it may pass the top speed by is
`release.y · strength · |way|`, that particle's own, not the whole flock's. Each drop's release
takes a number (`FlockRenderer.releases`, the lane's w) that picks its strengths, bands and
ways, held while it runs.

`throwStrength` is the snare's band and pick, moved out of `snareStrength` so both throws read
one definition; the snare's throw is unchanged. Its band is a triangle wave, not a `sin`
(ADR 0363). The turn aside is a point in a cube, not `inBall` as the snare's is: with
`inBall`'s `sin` and `cos`, `OrganicShapeTests.aPinnedKernelStepsLoudMusicAsTheRebuiltOne`
put the mirror's lights on its pinned kernel and on the rebuilt one two units apart in their
last place, where they must agree to one.

**Kept:** the trigger on the drop's burst and its giving way (ADR 0325, 0358), the hold through
a stop (ADR 0355), the envelope (in over a tenth of a beat, out by 2 beats, one push, never
back), Build Release and its range, the constants' values (`throwing` 10, `throwSpeed` 1.5),
the `release` and `lift` lanes. No new value. Idle, the steer pass skips it as before, on
`release.x`.

## Measured

The same releases after:

| release | 0 ms | 17 | 33 | 67 | 100 | 150 | 250 | 400 | rms move at 150 ms |
|---|---|---|---|---|---|---|---|---|---|
| 06-caspa-louder | 0.14 (0.01) | 0.14 | 0.14 | 0.14 | 0.13 | 0.11 (0.02) | 0.07 | 0.04 | 0.076 |
| 18-goldie-inner-city-life | 0.15 (0.02) | 0.15 | 0.14 | 0.13 | 0.14 | 0.14 (0.04) | 0.09 | 0.04 | 0.100 |

The size holds: rms at 150 ms 0.070 to 0.076 on 06, 0.077 to 0.100 on 18. The affine share is
the snare throw's (0.14 to 0.19). A first build with the turn from `inBall` measured 0.14 to
0.19 and rms 0.067 and 0.089; no other tuning.

The own read against Build Release 0 (ADR 0328), every frame of the track drawn: on 06 one
release, before 0.00 (null 0.00), median response 1.03, after 0.00, 1.01; on 18 two, before
0.00, 1.34, after 0.00, 1.10. The release never read by this measure: it peaks past its
250 ms window, over the 2 beats it lasts, and the drop's own burst moves the light grid in
both runs. Half-second strips across both drops, Build Release 1 against 0, look alike before
and after at a glance; the burst opens the ball in both.

## Consequences

- `FlockEventsTests.aDropsReleaseThrowsParticlesEachTheirOwnWay` replaces
  `aDropThrowsOutWhatTheBuildGathered`, which pinned the release by the stored flock's mean
  radius growing 1.1 times, a scale's figure: it keeps the burst-frame checks and asks for a
  move out from the center a tenth of a second in that an affine map explains under a quarter
  of: 0.09 in the test's 16k flock; strength 1 and no turn aside, a uniform push out, measures
  0.46 and fails it. `theReleasePushesOnceAndRingsNot` checks the
  lane through a release: always out, one number, an allowance that only falls after its peak.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
