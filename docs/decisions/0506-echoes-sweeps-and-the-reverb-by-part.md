# 0506. Echoes, sweeps and the reverb by part

- **Date:** 2026-12-22
- **Status:** accepted

## Context

Plan entry 18's "Space over time" had one reading answered, the reverb, once per track (ADR
0471). Echoes, auto-pan, widening and a reverb per section were left.

## Decision

**Echoes, live.** `EchoTracker` finds hits in the bands from 213 Hz up. A hit's level and colour
are what the bands rose by, so a held sound under it doesn't count. Three hits one gap apart (0.1
to 1 s), of one colour, each falling to 0.25 to 0.8 of the last by about the same share, are a
delay. Once it is known, one hit a gap after a louder one is a repeat too. A steady pattern
never falls. A pattern of accents falls and then climbs part of the way back, which a delay
doesn't: that ends the reading and keeps it from firming for 10 s.

**Echo Answer** (default 1). Each repeat re-fires the answer its hit had, times its level against
the hit's: a snare's, tom's or clap's throw on a few pieces of the body, its way turned by the
golden angle, or a hat's sparkle. Never the flash or the drum's verb. The answers are remembered
after the budget (ADR 0482) gave them their shares, and re-fired after it, so a repeat has its
hit's share and wants nothing itself. The repeat is read before the drums tracker reports the
same strike as a new hit, which is then hushed.

**Auto-pan, live.** `PanSweep` reads the mid and the high group's pan each: five evenly spaced
crossings of its slow mean, 0.1 to 1.5 a second, that glide. Hats on one side and a snare in the
middle cross as evenly but jump, so a slope over 2.2 times a sine's steepest is no sweep. The
stereo answers follow a sure sweep at its period, where their own eases keep a third of its
swing: the orbs' lean, the sides' force and the hits' side, and a third of a hit's light goes
with it. **Widening** is the last second's width over the last 8 s's; it adds up to 0.2 to the
spread through Stereo Width Spreads. No new lever.

**The reverb's course.** `DeepMap.reverb` is a `Course` (ADR 0496) on a log scale from 0.15 to
6 s: each second the median fall of the hits within 8 s that ring alone, where four or more agree.
A hit is strong against those around it, not the track's strongest, so a quiet verse is read from
its own. Space Answer reads it where the track plays, eased over a bar, and the whole track's
reading where it has none. `SongMapStore.analysisRevision` is 10: every map is made again once.

## Alternatives considered

- **Repeats predicted from the gap and the fall** — rejected: a delay thrown on one hit in
  eight, as dub does, would be answered on all of them, and the backbeat itself lands where a
  quarter's second repeat would.
- **Weighing the gap against the beat** — rejected: it favours the patterns it should reject,
  which are always on the beat; a free-running delay is not.
- **Answering a repeat whose hit had no answer** (a chord stab) — not now: there is nothing to
  repeat, and the onset shocks already follow the mids.
- **A reverb a section** — rejected: a verse can turn wet with nothing else to mark a boundary,
  and a section of few hits has no reading of its own.

## Consequences

- A repeat under a louder sound isn't heard, so it isn't answered. A low tom (under 213 Hz) and
  a kick have no echo here.
- Three hits a gap apart that fall evenly and start again whole read as an echo even where a
  drummer played them.
- A part whose hits never ring alone for 0.35 s, as under fast hats, has no reverb of its own.
- The constants are guesses, checked on generated audio only.
