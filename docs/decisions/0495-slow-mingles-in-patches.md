# 0495. Slow mingles, in patches, held between

- **Date:** 2026-12-21
- **Status:** accepted

## Context

Round 9 (plan entry 4l). The owner at Lightning Bolt 1:14: "across all our transitions i
think we can lengthen them quite a bit to allow emergent changes ... we can allow other
visual queues to keep up the excitement even if the forms change slowly". A mingle (ADR 0281)
ran Mingle Length's bars as the orchestrator moved them, 10 to 13 s on the noted tracks.

## Decision

**Longer** (Longer Mingles, default 1). Each mingle's length is Mingle Length's bars times a
stretch drawn from the track's seed and the count of changes (`MingleLength`), so it moves
none of the director's own draws and holds between changes, where the calm drift's due time
reads it. The range follows how soft the part is, half how far it is from cutting on phrases
and half its calm: 1.5 to 3 on the hardest, 4 to 8 on the softest. A stretched mingle runs at
most 64 bars or 120 s and never less than it would have. On a hard track a mingle still ends
before the next phrase's cut, so there the stretch reaches the phrase at most. A calm drift
waits for a section's start within its length before the stretch, since a section's change
ends a running mingle at once. At 0 the length is Mingle Length's.

## Alternatives considered

- **Raise Mingle Length's own ranges in the orchestrator** — rejected: it would move every
  orchestrated value's seeded phase and the lever-0 hash, and gives no per-change variety.
- **Draw from the director's stream** — rejected: `mingleSeconds` is asked on every beat, so
  each ask would move every later pick. A draw per beat moved the drift's due time each beat.

## Consequences

A running mingle holds off the next phrase's change, so a long mingle on a calm or neutral
track also means fewer changes of look: that is the owner's ask, the forms changing slowly.
The ambience's hold, the free looks' band and the cast's ten-minute count were tested at the
old cadence; those tests run at Longer Mingles 0 (`beforeSlowMingles`). Repetition is not
read; calm stands in for it. Unjudged on the two moments.
