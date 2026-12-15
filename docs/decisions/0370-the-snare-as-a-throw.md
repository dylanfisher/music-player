# 0370. The snare as a throw

- **Date:** 2026-12-14
- **Status:** accepted; supersedes ADR 0356's shear (its lanes, its values, one throw at a
  time and each snare the other way stand)

## Context

Phase 99, item 10. The owner watched the app and saw "a horizontal kind of jitter" that looked
like a lens effect laid over the flock, not particles pushed, and named the snare's shear (ADR
0356): "the whole idea is particles getting pushed around, and we don't want it looking like a
cheap effect on top of that". The shear was made of forces (rule 17), but every particle
followed one exact affine shape, so the body skewed as one sheet, and it rang at 5 Hz for 0.45 s,
a few swings back and forth.

`HitStills`' own read (ADR 0328) says whether an answer shows at a hit, not how it moves the
body. **A new measure, the answer's rigidity** (`HitStills.measureAnAnswersRigidity`): two runs
of a track, alike up to an event and then one with the event's answer at 0; a particle's
displacement is its place in the first less its place in the second, and the measure is the
share of the displacements' summed squares the best affine map of where the particles were
explains, beside the share a translation explains. 1 is a body moving as one sheet; near 0,
particles moved each their own way. Every frame is drawn and waited for in those runs: the
director hears the GPU's counts when a buffer completes, and with only some frames drawn two
runs of one seed had parted by 0.3 radii before the event.

The shear, by that measure (affine share, 300k particles):

| frame after the snare | 0 ms | 17 | 33 | 50 | 67 | 100 | 150 | 250 | 400 |
|---|---|---|---|---|---|---|---|---|---|
| the generated bar | 1.00 | 1.00 | 0.99 | 0.98 | 0.77 | 0.87 | 0.77 | 0.41 | 0.43 |
| 06-caspa-louder at 59.3 s | 0.99 | 0.99 | 0.98 | 0.93 | 0.73 | 0.69 | 0.67 | 0.63 | 0.57 |

Nothing else gives a uniform sideways move on a hit: the camera's punch narrows the field of
view on the kick (a scale of the frame, not a shift), Body Throw (ADR 0334), which translates
the whole flock on a kick, is 0 by default and no director drives it, and no draw pass moves a
particle from where the steer pass put it.

## Decision

**The snare throws particles, each its own way** (`SnareThrow`, `snareThrow` in the steer pass;
rule 17). One push along the camera's right, signed, given in its first 40 ms, smooth at both
ends, then nothing: no push back and no ring. A particle's strength is `3 · pick⁴ · band`, its
own number's pick to the fourth, so most are thrown a little and a few far, times a band of the
body, a smoothed triangle wave along a way and at a phase new to each snare, one period every
2π/3 radii, so part of the body is thrown and part barely moves (a sine there put the kernel
pinned to a form and the rebuilt one two units apart in the light's last place, ADR 0363). Its way is the throw's, turned aside its own way by
up to a radius (`aside` 1) and fanned out from the middle along the camera's up (`fan` 0.6).
The flock's own forces and its top speed take a thrown particle back in: the speed the throw
gave may pass the top speed by Snare Speed Allowance, and that allowance falls by e over 0.12 s
after the push. A particle of strength 1 is thrown at 4 radii a second at size 1 and Snare Twist
Push 1. Its light, 6 at size 1, is on a particle by four times its strength, whole from a
quarter of the most, so the thrown part is lit, fading with the allowance.

Against the kick, which pushes the body out from the center and back, a crack sideways that
scatters a lit part of the flock; against the hat's sparkle (ADR 0326), a few percent jolted a
tenth of a radius each its own way and back, a larger part thrown one way.

**Kept:** the three lanes, `snare` (now the acceleration and the given speed per unit of
strength, the light, the allowance), `snareWay` (the camera's right, signed; its w now the
throw's number, which picks its band and strengths) and `snareAxis` (the camera's up); Snare
Twist, Snare Twist Push and Snare Speed Allowance and their orchestration; one throw at a time,
a snare during one starting none; each snare the other way. No new lane or value.

## Measured

Rigidity after, the same frames (affine share; translation share in brackets):

| frame after the snare | 0 ms | 17 | 33 | 67 | 150 | 400 |
|---|---|---|---|---|---|---|
| the generated bar | 0.18 (0.14) | 0.18 (0.14) | 0.18 (0.14) | 0.19 (0.14) | 0.19 (0.15) | 0.19 (0.15) |
| 06-caspa-louder | 0.15 (0.12) | 0.15 (0.12) | 0.15 (0.12) | 0.14 (0.12) | 0.14 (0.11) | 0.14 (0.10) |

In the steer test's flock (16k particles), a throw of every particle alike, the same speed and
way, measures 0.98 three frames after its push.

The own read against Snare Twist 0, before (the shear) and after, measured on this code in the
same session (the director's snares and the tracker have moved since ADR 0356's figures, which
are in the last column):

| track | snares | before: read (null), median | after: read (null), median | ADR 0356's after |
|---|---|---|---|---|
| 06-caspa-louder, first 90 s | 17 | 0.59 (0.18), 2.15 | 0.53 (0.06), 1.60 | 0.65 |
| 18-goldie-inner-city-life, first 45 s | 7 | 0.86 (0.00), 2.29 | 0.57 (0.00), 1.59 | 0.43 |
| 14-mj-billie-jean, first 45 s | 69 | 0.86 (0.39), 3.51 | 0.86 (0.32), 2.91 | 0.36 |
| the generated bar | 28 | 0.57 (0.32), 2.05 | 0.36 (0.21), 1.19 | 0.54 |

The read falls on 06 (0.59 to 0.53, its margin over the null up from 0.41 to 0.47), on 18 (6 of
7 to 4 of 7) and most on the generated bar (0.57 to 0.36, its margin over the null from 0.25 to
0.15), and holds on 14. Against ADR 0356's own figures it is below on 06 and the bar, above on
18 and 14. A move of the whole body changes more of the light grid `HitResponse` reads than
particles thrown inside it do, so a per-particle answer reads lower by this measure; the owner
chose particles pushed with a lower read over a whole-body move. A first try at 3 radii a
second, lit by strength alone, read 0.24 on 06.

## Consequences

- At Snare Twist 0 no throw starts, the lanes are 0, and the steer pass adds exactly 0
  (`FlockEventsTests.aHeardSnaresThrowMovesParticlesEachTheirOwnWay`, which also fails if every
  particle is thrown alike; `theSnaresThrowPushesOnceAndRingsNot` fails on a push back).
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- The rigidity measure is for any answer: `VISUALIZER_RIGID_EVENT` names it (snare, kick, hat,
  release, rise, breath, burst).
