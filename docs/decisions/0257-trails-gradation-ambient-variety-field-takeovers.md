# 0257. Trails gradation, ambient variety and energetic field takeovers

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99r. Three things made tracks look alike:

1. The slow trails (ADR 0248, ADR 0252) were on for calm music and off for the rest. The only
   gate was the flock's top speed against Trails End at Speed, so every calm track ran the
   same trail-heavy look and no fast track ever left a trail.
2. Calm tracks differed only by the wanderers' seeds, which move values inside fixed ranges.
   The push of the haze, the pull of the formations, the spread and the pace were the same
   for every one.
3. The calm's pixel fields (the haze's layers, cloud and banks, ADR 0248 and 99i3/99j) were
   gated by the calm alone, so medium and fast music never had a sand, cloud, fog or haze.

## Decision

### Trail gradation (`TrailGradation`)

One trail level, 0 to 1, per track and step: the lean toward trails from the calm (0.8 at
full calm, 0.1 at none), plus the track's seeded appetite (`2 * (appetite - 0.5)` levels),
the trail wanderer and the panel's Trail Bias. Music that isn't calm is held under 0.55, so
its trails stay thin. From the level come, as multipliers on the panel's values:

- the trails' light (`weight`, a smoothstep over levels 0.12 to 0.4, so a low level is none),
- the trailing share, the length (`Slow trail length`), the dark share,
- the speed the trails end at (`Trails end at speed`), lifted up to 9 times where the music
  isn't calm so a fast flock can leave a trail,
- the tails' fade (`Tails fade when full`).

`Ambience` applies them and carries `trailEndScale`, `tailFadeScale` and `trailLevel` in its
frame; the renderer multiplies the trail speed and the tail fade by them. Trail Variety blends
each multiplier to 1 (the old split, the panel's values as they are): at 0 a calm track has
full trails and a fast track none. Calm tracks, over 200 seeds, have none about one in six
and full trails in the majority; fast ones have some trails about one in four.

### Ambient variety (`AmbientVariety`)

Each track's seed draws a push (the haze's steer and the sphere's widening), a pull (the
formations' pull and the banks), a spread added to the director's, a pace multiplier and a
looseness of formations, each within a few tenths of an octave of neutral. Calm Variety scales
them from neutral (0) to full (1). They ease in over 20 seconds on a track change, and apply
only as the calm gate opens: push and pull are blended toward neutral by the larger of the
gate and a field takeover's weight, spread and pace by the gate. The formation pull's old
clamp at 1.3 is gone, since with the pull it flattened the top of calm tracks' range. `LookDirector` multiplies a calm track's formation weights by the
looseness: ribbons, field, sheets and shells for a loose track, vortex, rings, mirror and
takeover for a tight one.

### Field takeovers (`FieldTakeover`)

On a phrase's downbeat, medium and fast music (not calm, drive over 0.25, not idle) may start a
sand, cloud, fog or haze, with odds of 10 to 30% by drive times the panel's Field Takeovers.
It lasts one to three phrases, ends on a downbeat, and rests two phrases. Its weight eases in
over two beats and out over four, and a change of track eases it out the same way instead of
cutting it. `Ambience.step` takes the frame and lets the weight stand
in for the calm's gate for the haze's push, banks, settling and whitening, and the kind sets
the cloud's share, the banks' strength and scale, the layers and the whiteness: sand holds
the banks tightly, cloud curls, fog whitens, haze balances.

Inside it the beat excites the field, scaled by Field Excitement and the kind's profile:

- each beat pulses the orbs' core light (`FlockRenderer.pulsed`, up to 3 times at the top),
- each kick (and each bar's downbeat, as an accent) starts a parting shock at a random place
  near the center, which pushes the
  particles outward through `FlockEvents.startPart`, the same shock the kicks start at an orb,
- each bar's downbeat starts a burst, `FlockEvents.startShake`, which also loosens (shakes) the
  flock for `burstSeconds`; the takeover's first beat opens with a larger one. A shake is
  skipped while a director or drop burst runs or starts that step, so it never shrinks or
  restarts one (both land on phrase downbeats); only another shake is replaced.

A parting shock and a shake's shock take only a free shock slot or one of the takeover's own,
never a director's, drop's or orb's shock; with none free, they are skipped.

The event cadence (rule 8): no takeover starts, and no bar shakes, on a step with a director's
burst or comet, within `CameraCuts.afterBurstBeats` of a burst, or while the flock gathers for
a planned event (`build` at `CameraCuts.preparing` or more), the moments a camera cut waits out
too (`Director.holdsCadence`). A phrase whose roll wins while the cadence holds starts its
takeover on the phrase's first bar downbeat after the hold lifts, so takeovers keep their
rate: without that, hard music lost the takeovers that land on a burst's downbeat, and the
hard-techno soak's galaxy fell to 0.116 occupancy, under its 0.12; with it, 0.139. The
soak's vortex fired the unclump three times in its 150 s, against the test's two, each a few
seconds after a takeover ended. The takeover wasn't the cause: each came on a phrase's spin
flip, which a takeover's end often meets. The vortex is held together by the orbs' spin (2.2
times the panel's); turning it around stalls the orbit for a second, and the flock falls into
the orbs, to 1% occupancy. A look whose spin is past `Director.spinHeld`, 1.8, flips its flow
instead (`Director.held`); the soak's vortex now fires it once. The spin it's held against is
the larger of the shape's and the look's it changes to (`Director.phraseSpin`): a look change
on the phrase's own downbeat had left the shape still the old look's, so a vortex coming in
there could still get a spin flip. A kick inside a takeover
still parts the field, as the spec asks. A shake whose shock finds no slot still loosens the
flock with its scatter.

A seek ends a takeover: the field goes out over its four beats and the run rests two phrases,
since the music it came in for is gone. A seek back with the map, which puts the beat count
before the takeover's start, ends it the same way. A seek also drops a takeover the cadence
held, and a held takeover starts on its bar only if the music is still one a takeover is for
(not calm, the same gate as the roll's), so music that turned calm meanwhile gets none.

These ride on `Direction.field` (`part`, `shake`, `pulse`), not on `Direction.burst`, so the
director's burst timing, which the plan and its tests count, doesn't change. New tuning values:
`trailVariety`, `trailBias`, `ambientVariety`, `fieldTakeovers`, `fieldExcitement`. The
director leaves these five fixed: each scales how far the director's own draws go (the trail
level's spread, the calm tracks' variety, a takeover's odds and its events' sizes), so moving
them would wander the wanderers.

Every slow-trail value is a panel row the director moves: Slow Trails (share), Slow Trail
Length, Trails End at Speed, Tails Fade When Full, Dark Trails, and from the 2026-12-10 review
Slow Trail Light (a trail's light against its particle's, 0.8, until then a constant) and Slow
Trail Spread (how many octaves shorter the shortest trail is than the longest, 2, the
wanderer moving it by up to three quarters of itself). Each shows its marker through
`Direction.value(of:)`.

## Consequences

- No new GPU pass or shader: the takeover reuses the haze's steer path and the existing
  shock slots. At 1920 by 1080 and 2M particles the passes measured the same before and after
  (hard 8.36 / 7.60 ms, calm 8.68 / 8.56 ms, burst 7.76 / 7.31 ms mean GPU; run to run noise
  is about 0.5 ms).
- `Director.swift` stays under 1,000 lines (955): the three concerns are value types in their
  own files.
- Tests: `TrailGradationTests` (gradation spread, smoothness, bias, variety, ambient variety,
  formation looseness), `FieldTakeoverTests` (timing, rest, calm and quiet gating, the beat's
  excitement, the haze for each kind, a parting shock, the director's takeovers on hard music
  and none on calm), and a GPU readback that a lifted end speed lets a fast flock leave a trail.
- The existing ambience tests that assume the old split (a hard signal has no trail, the
  slow values' ranges) set Trail Variety, Calm Variety or Field Takeovers to 0.
- The panel's live markers for the trail rows follow `Direction.value(of:)`: the panel's value
  times the track's grade and the wanderer, kept on the slider. `Direction` starts with the
  panel's values for them, so a frame with no director shows none moved. The renderer reads the
  panel's Trails End at Speed itself and multiplies the grade once. The start-from-the-panel
  test sets Trail Variety to 0, since at 1 the rows start at the track's grade by design.
- Trail Bias moves the level only through the gradation, so at Trail Variety 0 (the old split)
  it does nothing; its help text says so.

## 99r2 Amendment (2026-12-10)

- **`Tune.darkTrails` default changed from `0.35` to `0`:** black trails drawn over lighter
  regions created harsh dark smudges; the shader/uniform path stays intact for manual panel
  control, and `LightCeilingTests.darkTrailsCutBlackLinesIntoAFullFrame` remains tested.
- **HDR blowout control without dark trails (`Tune.whiteCeiling` default `0.15` to `0.10`):**
  `toneFragment` compresses stacked slow-trail RGB values above `0.5` toward `1.25` before
  adding to `sampled`, and applies a soft highlight roll-off above `knee` toward
  `min(headroom, knee + 2)` (`FlockRenderer.highlightRoom`), leaving SDR `headroom == 1` and
  sub-knee EDR unchanged while preventing 4×–16× white slabs. The roll-off (`rolledOff`) has
  slope 1 at the knee; a softness of up to 2.2, from the first version, made it 1/2.2 there,
  so on an HDR screen highlights flattened at SDR white and gradients banded. The cap alone
  holds the highlights back.
- **High-energy trails restraint & gestural gating (`TrailGradation.Moment`):** high-energy
  driving music keeps `drivingLean = -0.35`, `drivingMost = 0.18`, tight share, and short
  trail length (`lengthBase = 0.25`) so energetic beats stay crisp instead of blurry or swirly.
  An eased `gestural` gate (2.5 s rise, 1.2 s fall) detects slow/gestural passages (breakdowns,
  intros/outros, `drive < 0.35`, active piano, or low onset density) and lifts the trail ceiling
  to `0.52`, clearing swiftly when driving energy returns.
