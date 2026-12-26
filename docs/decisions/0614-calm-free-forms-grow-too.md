# 0614. Calm free forms grow with no composition

- **Date:** 2026-12-26
- **Status:** accepted, amending [ADR 0462](0462-a-bound-that-is-not-always-a-sphere.md) and
  [ADR 0525](0525-a-compositions-body-grows.md)

## Context

A composition's body grows out of its own edge, but 70 to 85% of looks have none. On calm music
their free forms were one round body, alike from play to play. `BoundOutline` was meant to vary
them and barely did: a calm flock gathers well inside its bound, and the budget of answers holds the
outline back in a quiet part.

## Decision

On calm music a free look's flock takes a composition's growth (`BodyGrowth`, the same pass and
forces) without its place on the frame, its paring back or its second mass (`FreeGrowth`). Each
showing draws its lean, length, noise's cells, hollow and how long or flat it runs, over wider
ranges than a composition's. No body has a name: every value is drawn on its own.

**Over a song** the field drifts through the body and its long way turns, and the length and droop
follow the music's course as a composition's do.

**One field at a time.** The two growths share one pass. A composition that comes in goes on from
the free body's place in the noise, and the free body keeps to the composition's while it shows, so
only the numbers ease between them. Going from one place to another in the noise would sweep every
shape between through the body. A wide canvas has a field of its own, so the free growth goes while
one shows and eases back after.

**Bound Outline scales it.** At 0 the flock is as before, and Ikebana still scales only the
composition. The budget of answers doesn't hold it back: it is the body, not an answer.

**Swimmers grow too.** They step in a kernel of their own and the growth's pass left them out, so a
look that hands them 60% or more of the flock (`SwimmerShowing`) kept the sphere. The pass now takes
the sphere's spring back from a swimmer and gives it the same field, in compositions as well. Their
separation, cells and pace are their own. On a wide canvas they are held as before.

**The edge lets go of what a hit flings.** It held a flung particle as hard as the rest, and a
kick's hardest thrown twentieth went 4% less far in 100 ms. It now eases off a particle from 0.4 to
1 reach a second, and they go as far as with no growth.

## Alternatives considered

- **More compositions** — rejected: they also hold the camera and move the body off centre.
- **Wider lobes and stretch in `BoundOutline`** — rejected: ADR 0525 found that a calm flock doesn't
  reach its bound.
- **Draws down to no lean and no run** — tried: at both a showing is the ball again, so each has a
  least.

## Consequences

- The growth's pass, about 0.2 ms at 2M on an M5 Max by ADR 0525, now runs through most calm free
  looks in place of the outline's. Not timed again.
- A composition that starts on calm music takes its place in the noise from the free body, so its
  shape is no longer the one its own stream drew.
- Close to the camera an edge can run straight for a short way, along the noise's cells.
- A kick that travels (Hits Travel) takes longer to cross a grown body, whose parts are thin.
- Judged on stills of two calm songs at five seeds, unjudged in motion.
