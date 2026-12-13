# 0327. The pulse's breath

- **Date:** 2026-12-13
- **Status:** accepted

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

**It is a force** (`PulseBreath`, in the steer pass; rule 17): the flock's scale follows
`depth · size · cos 2π(phase + lead)`, most out `lead` (0.08 of a beat) before the beat, and the
steer pass gives each particle the exact change over the step of that scale's speed, times its
position, an acceleration out from the center in proportion to the distance, then back. A free
particle swings out and in once a beat; the flock's forces answer it. The speed it adds passes
the top speed while it acts. It reuses the `pulse` lane's z and w (ADR 0325). At Pulse Breath 0,
unlocked, or with kicks heard, both are 0 and the steer pass skips it.

**Value** (rule 7), its panel row, help and ADR 0267 row:

| value | range | default | driven by |
|---|---|---|---|
| Pulse Breath | 0–1 | 1 | the locked clock with no kick heard, eased over 2 beats, given way |

The depth (0.03 of each particle's distance at size 1) and the lead are constants in
`PulseBreath`. At 0.06 the breath took `AmbienceGPUTests.theLitShareHoldsOnACalmSignal`'s
lit share under its line 19% of the time against a bound of 10% (0.06 passes with Pulse Breath
0): a calm flock that draws in each beat covers less of the frame. The bound stands; the depth
was halved, which passes.

## Consequences

- At Pulse Breath 0 the flock moves bit for bit as before.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- On music whose clock never locks there is no breath.
- Measured figures and stills are in plan item 10's Result for slices 3 to 5.
