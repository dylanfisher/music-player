# 0587. Wiring drawn per track

- **Date:** 2026-12-25
- **Status:** accepted

## Context

A slow reading of the music always moved the same value: the mids the stirring's scale, the highs
the streaks, the reverb the trails. `DrumVerbs` (ADR 0487) already draws what each drum does per
track. And two of the three showed little: with the streaks forced from 1 to 4 frames, or the slow
trails' length halved and doubled, stills of hard music came out the same, since only the tracers, a
few in a hundred particles, draw a streak (ADR 0434), and the slow trails draw only on a slow flock.

## Decision

**Each track draws, from its seed, one quality for the mids, one for the highs and one for the
reverb, no two alike, and keeps them to its end** (`DrawnWiring`), behind one lever, Drawn Wiring (1).
At 0 the old wiring stands, to the bit.

| Reading | May move |
|---|---|
| Mids | the stirring's scale, the turn, the lines |
| Highs | the lines, the turn |
| Reverb | the slow trails, the turn, the lines |

- **The lines** are the share of particles that are tracers, a quarter to four times it, and their
  streaks' length. **The turn** is the orbs' spin, and Density Drag let go as it rises, which shows in
  the forms, where the orbs are off. These two show in the most looks, and each of the six draws has
  at least one of them.
- **Targets were chosen by eye**: 23 directed values forced low and high from one start on three
  looks, then the candidates again on six, then strips of four tracks' maps with the lever at 0 and 1.
- **One lead a value** (rules 12 and 13): while a reading is heard, its value's wanderer
  stands down. The reading gives way to a takeover and a drop's move, on the drag to the cells look,
  and on the stirring to an acid line and a synth swell. A crash, a cannon and a tracer showing
  still have their moment, as before.
- **A reading rises toward more light, not less**, but on the stirring, where a finer one is a little
  darker, so it keeps the old reach. No target is a hit's size, the exposure or the hue.
- **Calm music turns half as far** (rule 6).

## Alternatives considered

- **The grain, the spacing with the slime**: built and dropped; it showed on a helix forced to its
  ends, and not in a strip.
- **The streaks alone, cohesion, the center pull, the speeds' spread, the forms' tendrils, warp and
  thickness**: rejected; nothing showed.
- **The orbs' reach**: showed the most on a helix, but it resizes the body, and the element layers
  lead it.
- **The settled crowding and the noise**: rejected; crowding could dim a kick (ADR 0585), and the
  distortion leads the noise (ADR 0512).
- **More readings now**: rejected. The bass's pitch already sets the place (rule 14), the distortion the
  roughness and the hats' density the sparkle, and no value that shows was left to give them.
- **A draw that depends on the look**: rejected; it couldn't be learned by eye.

## Consequences

On four seeds of generated hard music the kick's rise in light stayed within 1.2% of the old and the
mean light rose 2 to 8%; the flock was up to 38% faster where the highs, high throughout, had the turn.
The slow trails and the stirring still show little: they stay because the old wiring is one of the
draws. On a form that holds the flock the turn hardly shows. More readings wait for more values that
show.
