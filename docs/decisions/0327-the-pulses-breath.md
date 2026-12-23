# 0327. The pulse's breath

- **Date:** 2026-12-13
- **Status:** accepted; its front superseded by ADR 0357's swell

## Context

Phase 99, item 10, slice 5. The beat shows through the kick: its wave, its thump and the light
pump (ADR 0292). On calm and medium music the director's kick is small and the tracker may hear
no kick at all, so a steady beat the music plainly has shows nowhere in the flock's motion.

## Decision

**The breath** (`Director.stepBreath`, into `Direction.breath`): while the beat clock is locked
and the drums tracker hears no kick (`HeardKick`'s hearing, none for 2 beats), Pulse Breath,
eased in and out over 2 beats (rule 4), given way to what holds the flock. Where kicks are heard
the kick's own answers carry the beat and the breath stands down, so it adds nothing to a thump.
It carries the clock's phase and beat length to the renderer.

**It is a front through the body** (`PulseBreath`, `breathFront` in the steer pass; round 2):
once a beat a soft front travels out from the center to the reach, which it reaches `lead`
(0.08 of a beat) before the beat. What it passes, a band `width` (0.12 of the reach) wide, glows
as a kick's wave does (`light` 1.2 at size 1), and is pulled a little toward the front (`pull`
3 units a second squared), what is ahead of it back and what is behind it on, so the flock's
light and density breathe along it while the mean radius stays. Its size fades in from the
center and out at the edge, `sin π·place` (rule 4), and the front's place wavers with the way
out from the center by 15%, so it is no drawn sphere. One lane, `breath` (x the front's place,
y its size, z its light, w its pull); at Pulse Breath 0, unlocked, or with kicks heard, all are
0 and the steer pass skips it.

The first round swung the flock's scale (`depth · size · cos 2π(phase + lead)`, an acceleration
out from the center in proportion to the distance). At 3% it could not be seen on 02's stills,
and at 6% it took `AmbienceGPUTests.theLitShareHoldsOnACalmSignal`'s lit share under its line
19% of the time against a bound of 10%: a calm flock that draws in each beat covers less of the
frame. The bound stands, so the breath is no longer a scale swing: a lit front adds light and
moves nothing out or in on the whole.

**Value** (rule 7), its panel row, help and ADR 0267 row:

| value | range | default | driven by |
|---|---|---|---|
| Pulse Breath | 0–1 | 1 | the locked clock with no kick heard, eased over 2 beats, given way |

The lead, the width, the light and the pull are constants in `PulseBreath`.

## Consequences

- At Pulse Breath 0 the flock moves bit for bit as before.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- On music whose clock never locks there is no breath. Where the map has no steady beat the
  clock runs on the live low onsets, and a vote needs 10 of them within 6 s
  (`BeatClock.historyOnsets`). 02-vapourspace-breathe's map has none, and its low onsets rise
  only about once a second, 6 to 25 in each 10 s, under one a beat at the 95 to 126 BPM it locks at. At the
  corpus timeline's 120 frames a second its clock locks at 11, 69, 123 and 226 s, and the breath
  is whole over 125 to 170 s and 250 to 275 s (fields and heard kicks take the rest). The strips
  step at 60 frames a second and take every other cached frame, which loses about a third of
  those rises, and the clock first locks at 300 s. So the late lock is the onsets' sparseness
  and the strips' sampling, not the lock rule, which stays: lowering the onsets a vote needs
  would let random onsets lock every track. (2026-12-22: a sparse vote now takes fewer onsets
  over longer and asks far more of them, ADR 0248's amendment; the breath is as deep as that
  lock's confidence.)
- Measured figures and stills are in plan item 10's Result for slices 3 to 5.
