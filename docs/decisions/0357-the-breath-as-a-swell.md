# 0357. The breath as a swell

- **Date:** 2026-12-14
- **Status:** accepted

## Context

Phase 99, item 10, round 3. ADR 0327's breath is a lit front that travels out through the body
once a beat. On corpus strips it could not be told apart from no breath: on
03-tma3-incandescent at 140 to 150 s, 8 beats with a whole breath, its own read (ADR 0328) was
0.00 against Pulse Breath 0. A front that moves nothing out or in on the whole is a light
pattern, and a light pattern under the haze's own grain does not read. The breath went to a
front because ADR 0327's first round, a scale swing that drew the flock in each beat, took a
calm flock's lit share under `AmbienceGPUTests.theLitShareHoldsOnACalmSignal`'s line.

## Decision

**The breath is a one-sided swell of the whole body by force** (`PulseBreath`, rule 17). On
each beat the body swells out from its center by `depth` (5%) of each particle's distance at
Pulse Breath 1, over the first `swell` (half) of the beat, smoothstepped, and settles back over
the rest. A beat shorter than `slowest` (0.6 s) swells less, in proportion, so the swell is
never faster than a 0.6 s beat's: the speed lights the body, and a first round that rose over a
fifth of the beat flashed the whole frame on each beat of 05's clock, locked at 180 BPM. It
never draws in past where it rests, so a calm flock covers no less of the frame than with no
breath, and it adds no light: where the body swells it thins, where it settles it
gathers, and the light follows the density.

The force is the second difference of that shape, worked out on the CPU each frame, so a free
particle follows the swell exactly, as the snare's shear does (ADR 0356): the `breath` lane
holds x, the acceleration out from the center per unit of distance, and y, the swell's rate
per unit of distance, which the steer pass adds to the speed allowed past the top speed
(`|p · rate|`), so the swell isn't clipped. z and w are unused. With no breath and nothing
left to settle, the lane is 0 and the steer pass adds nothing.

The renderer gives the swell way to the share of the flock a field form holds
(`FlockOrganicMotion.share`): a swell from the world's center fights a form's own framing. On
the phase tip with the tunnel framed as a field form, the breath took
`FlockRendererTests.hardTechnoStaysTightWithoutCollapsing`'s tunnel occupancy from 0.121 to
0.1195, under its 0.12 line; given way, it is 0.122.

The director's side is ADR 0327's, unchanged: Pulse Breath while the clock is locked and no
kick is heard, eased over 2 beats, given way to what holds the flock.

## Measured

- **Own read** (ADR 0328, `HitStills.stripASpan` with Pulse Breath, over the beats in the span
  with a whole breath):

| span | beats | before (front) | after (swell) |
|---|---|---|---|
| 03-tma3-incandescent, 140–150 s | 8 | 0.00 (null 0.00), median 1.14 | 0.00 (null 0.00), median 1.05 |
| 05-harry-hunt-c-u-soon, 80–90 s | 31 | 0.00 (null 0.00), median 1.03 | 0.77 (null 0.84), median 4.48 |

  The null reads as high as the breath on 05 because the breath is on every beat: random times
  fall inside a swell too. The median response, 4.5 against 1.0, is the reading. On 03 the camera
  is inside the cloud, where a radial swell moves little across the frame.
- **Lit share:** `AmbienceGPUTests.theLitShareHoldsOnACalmSignal` passes alone, in both
  rounds.
- **Wiring:** `FlockEventsTests.thePulsesBreathSwellsTheStoredFlock` runs a flock to a whole
  swell and expects its mean radius further out than the swell over the still flock's, and
  half the swell further out than where it settles at the beat's end. With the push removed
  and the speed allowance kept, the flock spreads but neither swells nor settles, and the test
  fails on the second.
- Stills: `.build/item10-rest/round3/breath/`, a half-second across a beat on 05.

## Consequences

- ADR 0327's front, its light and its pull are gone. Its gate, value and director side stay.
- On 05's fast clock (a beat of 0.33 s) the swell still spreads streaks to the frame's edges
  about three times in half a second, which reads closer to a flicker than a breath. Left as
  it is for now.
- At Pulse Breath 0 the flock moves bit for bit as before.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
