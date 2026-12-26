# 0586. A hit's pushes between the turns

- **Date:** 2026-12-25
- **Status:** accepted

## Context

At 120 Hz a big flock takes its forces a quarter at a time (ADR 0558). For 0.08 s after a kick or a
snare the turns were half as long, so the hit reached everyone by the next frame. Half the flock then
ran every force and every pass after the steer in each of those frames: 5.7 to 6.2 ms where the rest took
4.1 to 4.3, at 2M particles and 3456x2234 on an M1 Max. They were nearly all of the slowest 5%. The
swimmers' kernel was the longest pass of them, 1.4 ms, the steer 0.85 and the passes after it up
to 0.57.

## Decision

- **After a hit the turns stay as long, and each part takes the hit's pushes alone half a turn
  later** (`HitStrike`), 0.17 ms a frame. Its next turn takes the hits of the steps since then, so
  each part gets the whole push once. The strike also brings the particle's light up to date, by the
  ratio of the hits' light now to that at its last turn.
- **A strike's top speed rises by what the hits' speed has risen by since the last turn.** Held to the
  particle's own top, which a shape raises, the sphere's kick was 2% low. With the hits' whole speed
  added again, hard music's was 3 to 4% high.
- **A comet, a burst, a crash's shell, a macro-event, a hit that travels and the passes `isPlain`
  names shorten the turns as before**, and so does a rate at which the flock steps in odd parts.
- **The swimmers read what they looped over**: the orbs' spin from the steer's cells (ADR 0510), their
  shapes' lattice (ADR 0478) from a 32-cell texture filled each step, and the waves' push and light
  from one loop. 1.41 ms to 0.86 for 773,000 of them.

Two runs of 460 frames each way, by turns, mean / p95 in ms:

| | hard | sphere | helix | lightning | calm |
|---|---|---|---|---|---|
| before | 4.42 / 6.28 | 4.57 / 6.22 | 4.66 / 6.35 | 4.57 / 6.47 | 3.17 / 3.60 |
| after | 3.98 / 4.62 | 4.32 / 5.19 | 4.20 / 4.72 | 4.13 / 4.77 | 3.17 / 3.58 |

Over 17 kicks a run, against the same runs before: the mean speed peaks on the same frame within 0.2 of
one, 0.4% lower on the sphere to 0.7% higher on hard music; the fast particles' peak is level to 2.5%
higher; the picture's mean light is within 0.3%. Averaged over the kicks, hard music's light rises by
2.9% where it rose by 3.7.

## Alternatives considered

- **Longer turns with no strike** — rejected: the owner found the drums soft (ADR 0558).
- **Strikes without the breath, the shocks and the hat** — rejected: the sphere's kick was 3% low.
- **A swimmers' kernel without the snare's code** — rejected: 0.04 ms.
- **A struck swimmer lit against its own top** — rejected: no closer.
- **Moving the sort out of a hit's frames** — not built: those frames are no longer the slowest.

## Consequences

A sudden force added to the steer or the swimmers has to be added to the strike and scaled in
`HalfSteer.joined`, or half the flock feels it a turn late. In the first 0.08 s after a kick the passes
after the steer now step at the rate they have the rest of the time. Without its kernel the turns
shorten as before.
Since ADR 0591 a strike gives nearly every hit.
