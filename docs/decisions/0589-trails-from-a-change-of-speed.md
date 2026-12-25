# 0589. A change of speed leaves a trail

- **Date:** 2026-12-25
- **Status:** accepted, unseen live

## Context

Plan entry 4y's second slice: braking leaves a trail that lingers, release draws a long streak, from
the speed a particle really goes at and from its change, not from a timer. The owner wants trails
sparse and no thin lines like lightning. Catch and Release (ADR 0547) stops a part of the flock and
lets it go, and shortens a held particle's streak to its step.

## Decision

**One eased number a particle.** A pass after the flock's own time compares how far each trailing
particle went in the step with what its velocity says, and keeps an eased copy of the share it is
short by (`SpeedTrailShaders`), 2 bytes by identity. Slower than that copy, it has braked, and its
streak is longer by the difference, which goes as the copy catches up. Faster, it was let go, and
the streak grows and shrinks as the copy falls. Nothing knows when the catch began.

**Drawn as the particle's own streak.** The extra seconds go to the draws in the w of the place
before the step, as a number below 0; every other particle has its own number there, 0 or more. So
the draws bind nothing new. The streak may be 90 pixels long, or a tenth of the frame's height,
against 48, which is what the tiles hold.

**A soft edge, not lines.** 8 to 20% of the particles trail, drawn for each catch, each with a length
of its own, few near the longest. None where few fly or near the eye. A streak's pixel has 5.5% of
the particle's light added, since spread out whole it couldn't be seen.

**Only around a catch.** It runs from a catch until four memories after it. A kick on a free flock
draws as before, so its snap is the same.

The lever is Speed Trails, default 1; at 0 nothing runs and the flock steps the same.

## Alternatives considered

- **The slow trails.** They light what is slow by its stored velocity, fade on one clock for the whole
  picture, and are off in hard music.
- **A tail that follows each particle.** The place is 8 bytes and one more buffer in every draw, and a
  curved way is still drawn as a chord.
- **Every sudden change of speed, not a catch's alone.** Each kick would draw streaks over the flock.

## Consequences

A streak is straight, along the velocity, so on a tight curve it leaves the path. While streaks run,
the parts of the flock that take no forces in a step move in a pass of their own, since the pass
reads where each was (ADR 0568).
