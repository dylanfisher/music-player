# 0589. A change of speed leaves a trail, and a stillness that spreads

- **Date:** 2026-12-25
- **Status:** accepted, unseen live

## Context

Plan entry 4y's second and third slices. Braking leaves a trail that lingers, and release draws a long
streak, from the speed a particle really goes at, not a timer. Then a stillness that passes from
neighbor to neighbor, which a kick breaks from where it lands. The owner wants trails sparse, no thin
lines like lightning, and some particles nearly still but never all. Catch and Release (ADR 0547)
stops a part of the flock at once and lets it go, and shortens a held particle's streak to its step.

## Decision

**One eased number a particle.** A pass after the flock's own time compares how far each trailing
particle went in the step with what its velocity says, and keeps an eased copy of the share it is
short by (`SpeedTrailShaders`), 2 bytes by identity. Slower than that copy, it has braked, and its
streak is longer by the difference, which goes as the copy catches up. Faster, it was let go, and
the streak grows and shrinks as the copy falls. It runs from a catch until two and a half memories
after it, so a kick on a free flock draws as before.

**Drawn as the particle's own streak.** The extra seconds go to the draws in the w of the place
before the step, below 0; every other particle has its own number there, 0 or more. So the draws
bind nothing new. 8 to 20% of the particles trail, each with a length of its own, few near the
longest, 90 pixels or a tenth of the frame's height. None where few fly or near the eye.

**Half the catches spread.** A stop's, a held note's or an entrance's catch may start at one place and
pass through the body instead (`SpreadingFreeze`), with no hit in the last 1.3 beats unless the sound
stopped. A 64-cell grid keeps how long each cell has been frozen and how long broken; a cell takes
its neighbors' time less the time to cross to it, which is its own, by a noise, and long where few
fly. The particles read it, each a little early or late, so neither the front nor a cell has an edge.
It reaches 0.55 to 1.05 body radii, and the catch's movers never stop. A kick breaks it from where
its wave starts, across its reach in 0.12 s; with none it thaws from where it began,
after 3 s at most.

**What stands still dims,** by 40 to 75%, through the same w, and lights again as it breaks. Without
it stills with the freeze and with a region's catch could hardly be told apart.

The levers are Speed Trails and Spreading Freeze, default 1. At 0 nothing of theirs runs.

## Alternatives considered

- **The slow trails.** They light what is slow by its stored velocity, fade on one clock for the whole
  picture, and are off in hard music.
- **A tail that follows each particle.** One more buffer in every draw, still drawn as a chord.
- **Streaks on every sudden change of speed.** Each kick would draw them over the flock.
- **A front worked out from the distance to a place.** It is a sphere whatever the body's shape.

## Consequences

A streak is straight, along the velocity, so on a tight curve it leaves the path. While either runs,
the pass that lists the lines works both out for the parts of the flock that take no forces in a
step, and keeps where each was (ADR 0590). A freeze takes some light from the picture until it breaks.
