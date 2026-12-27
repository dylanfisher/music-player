# 0661. A glint on the turn

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0636](0636-a-predator-the-flocks-dart-from.md) and
  [ADR 0647](0647-light-the-flocks-carry.md)

## Context

The fright crosses a flock in under a second, but every particle in it was lit alike, so it showed only as the flock's
changing outline. The flash that crosses a shoal is the fish's own sides as they turn (plan entry 27 D).

## Decision

**A particle out of the body catches the light by its own turn** (`TurnGlint`). Nothing asks where the front is.

- **Fed by how fast its heading turns** in its own step, from none at 3.5 radians a second to whole at 11, times how fast
  it goes, by the slower of before and after. So a drifter that wobbles gives nothing, and one that a hit throws off a
  slow way gives little.
- **By the side it turns with,** against a point half way between the eye and a light that wanders slowly. Those
  that turn alike flash alike, and one turned away from it has a quarter.
- **Only in a flock that goes as one:** by how dense the flocks are there, and how fast those round it go together
  against its own pace. A flock that a kick throws apart would sparkle, and so would thin dust.
- **Nothing is remembered.** The dart turns for a few steps, and the turn back in to the flock, slower, is its decay.
- **Up to 3 times its light, and paler,** by three quarters of the way to gray at the most. With what it carries it comes to
  no more than 4 times. What doesn't turn gives up 8% in hard music, which keeps the picture's light.

The lever is Turn Glint, default 1. At 0, and with Many Flocks at 0, nothing runs and nothing is made: `carriedParticles`
then runs as before, from the same source. The body has none, or every kick would light all of it.

**How it runs.** One pass over the flocks' list before `temperParticles` keeps each one's heading and pace, 4 bytes by its
place in the list. After every turn one kernel gives both lights, in place of `carriedParticles`, so the light and the
grid are read once.

| Seed 3, 1M | All particles' light, with it over without |
|---|---|
| BIOS (Fear), 0:36 to 0:38 | 0.998 |
| Hardcore Raver, 1:10 to 1:16 | 0.998 |
| Scarlatti, 0:40 to 0:44 | 0.999 |

Two runs of one seed drift apart, so it is turned off in every other frame of one run, each against those beside it. With
none in either, the same measure reads 1.002 to 1.009.

## Alternatives considered

- **The speed as the step leaves it** — tried: a kick throws nearly all of them a new way, and the light rose by 6%.
- **Lower and wider thresholds** (2.5 to 9) — tried: easier to see, and 6% more light.
- **More light without the paler color** — tried: a dense flock is near the top of the range and hardly changes.
- **A mark each particle keeps, for a longer decay** — not taken: 4 bytes a particle more to sort.
- **The time since the fright, held in its mark** — rejected: that lights the front's place and not a turn.

## Consequences

- A flock of the size songs mostly have is crossed in about a tenth of a second, so it flashes nearly whole.
- In a pale color scheme it can hardly be told ("Hardcore Raver").
- 2 bytes a particle of the whole flock, made with the first flocks. Not timed on `mbp2021`.
