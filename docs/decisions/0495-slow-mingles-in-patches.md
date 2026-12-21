# 0495. Slow mingles, in patches, held between

- **Date:** 2026-12-21
- **Status:** accepted

## Context

Round 9 (plan entry 4l), the owner. Lightning Bolt 1:14: "across all our transitions i
think we can lengthen them quite a bit to allow emergent changes ... we can allow other visual
queues to keep up the excitement even if the forms change slowly". Eastman 2:29: "one form
decaying and turning into another slowly and in patches". Squarepusher 2:15: "looks can be
partially one look and partially the other ... toggle back and forth". A mingle (ADR 0281)
ran Mingle Length's bars, 10 to 13 s on the noted tracks, at one share for every particle.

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

**In patches** (Mingle in Patches, default 1). The director draws for each mingle a noise
scale (0.9 to 1.5 per unit) and a drift, from the seed and the count of changes, moving 0.03
noise units a second. In the steer pass a particle's share is a dissolve over the snare's
two-octave noise at its place, stretched to 0 to 1: `saturate(s (1 + k) - k n)`, k = 1.5
times the weight, exactly 0 everywhere at share 0 and 1 at share 1. Its side then churns at
that share as before. The ring spread's and form variety's passes keep the one share.

**Held between** (Hold Between Looks, default 1). From the seed and the count of changes,
15 to 40% of mingles by softness, none on a track that cuts on phrases (its next cut would
wait), stop at a share of 0.3 to 0.7 for 8 to 32 bars; a third then go back 0.15 to 0.3 and
hold 4 to 16 bars, then go on (`MingleHold`). The look's ease is these legs, each a
smoothstep over its share of the mingle's length, the holds added to it. A boundary that
ends a held mingle eases on from the shape it holds.

## Alternatives considered

- **Raise Mingle Length's own ranges in the orchestrator** — rejected: it would move every
  orchestrated value's seeded phase and the lever-0 hash, and gives no per-change variety.
- **Draw from the director's stream** — rejected: `mingleSeconds` is asked on every beat, so
  each ask would move every later pick. A draw per beat moved the drift's due time each beat.
- **Patches behind a runtime branch on the weight** — tried: a branch that never ran still
  moved the mingle twin's rounding. The code is in the twins alone (`steerMingle`), so the
  plain kernels stay bit for bit (PopulationsHash unchanged); at weight 0 a twin's flock is
  3e-5 from before after 30 frames of a mingle, rounding grown by the flock's chaos.
- **A third kernel family with the patches' code** — rejected: one more twin of every
  variant to compile at open, for rounding the eye can't see.

## Consequences

A running mingle holds off the next phrase's change, so a long mingle on a calm or neutral
track also means fewer changes of look: that is the owner's ask, the forms changing slowly.
The ambience's hold, the free looks' band, the cast's and the downbeats' counts were tested
at the old cadence; those tests run with the levers at 0 (`beforeSlowMingles`). Repetition is not
read; calm stands in for it. Unjudged on Eastman 2:29 and Lightning Bolt 1:14.
