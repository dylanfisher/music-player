# 0624. A held flock drawn half at a time

- **Date:** 2026-12-26
- **Status:** accepted; ends an exception of [ADR 0615](0615-a-half-moves-when-it-is-drawn.md) for the
  flock's own time of [ADR 0547](0547-local-time.md)

## Context

A frame draws half of the lines, and since ADR 0615 moves only that half; the other waits a frame. A flock
held by its own time, or leaving streaks for a change of speed (ADR 0589), moved whole in every frame, since
the lines' kernel then also writes where each particle was. That was taken for a rare state. It isn't: quiet
music's rest holds the flock in 87% of Beethoven's op. 74 from 60 to 150 s, and catches and freezes in 8% of
One More Time, which were half of its slowest twentieth.

## Decision

A held flock's frame leaves the other half where it is, as any other frame does.

- **A particle takes its share of the step it is behind by**, with the share it has when it moves:
  `tileLinesTimed` for one that takes no forces, and `noteLocalTime` for one the steer moves next. The
  steer moves a particle on by all of that step, so what is held back is taken off its place first.
- **`previous` holds where each particle was, but for the half left** (`CarriedFlock.wrote`). A settling
  pass then moves that half alone.
- **That pass and the slow trails take the half left on by the share of its way it last went**
  (`movedShare`).
- **A streak's lag moves on by both steps** when its particle does (`speedTrailed`).
- **The first held frame still moves the flock whole**, so that `previous` is right for both halves, and so
  does the first with streaks, whose lags start together.

Songs at 4M as in ADR 0623, mean / p95 / p99 in ms and the frames over 8.33 of about 10,600, those the
test waited for a kernel to compile in left out:

| | before | after |
|---|---|---|
| Beethoven, op. 74 | 5.76 / 6.77 / 7.23, 1 | 5.47 / 6.49 / 6.96, 0 |
| Daft Punk, One More Time | 5.29 / 6.32 / 7.15, 4 | 5.25 / 6.25 / 6.95, 2 |

Let go by a catch, the slowest tenth of the particles, the held ones, go 8% farther in the first three
frames than in a flock moved whole, 5% in the next four, and the same by the sixteenth: a late step takes the
share of a frame later. The middle and the fast ones stay within 1%, and so does a flock let go by a rest. As
a freeze breaks, the slowest tenth go 9% farther in the seventh to sixteenth frames, and the rest within 3%.

## Consequences

A pass after the tiles that reads `previous` in a held frame must ask which half is behind
(`secondsBehind`), or settle the flock first (`settleCarried`).
