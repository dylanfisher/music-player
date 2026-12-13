# 0340. The ending from the deep map, and a seek eased to the sought section's look

- **Date:** 2026-12-13
- **Status:** accepted
- **Amends:** ADR 0249 (the song's plan), ADR 0313 (the score laid as a value)

## Context

Phase 99, build-order item 14, slice G, 99v0e. The plan wound the picture down over the last
section only where it guessed a fade from the map's last 3 s, though the deep map hears where a
fade starts (`fadeStart`, sure on 12 of the corpus's 30 tracks) and a last chord (`lastChord`,
on none of them, a hand map only). The wind-down was read straight from the position, so a plan
made again with an earlier fade, or a seek into the ending, moved it at once. And a seek put
the position in a section with no look of its own: the picture kept the last look until the
next boundary, so the same place looked different after a seek than after playing to it.

## Decision

**The ending.** The score lays `Score.Ending`: a last chord the deep map is sure of (0.5) in the
last section, else the start of a fade it is sure of there, else the old guess (an outro
quieter than the part before, its last 3 s quieter still) as a fade over the last section,
else a cut. The wind-down runs 0 to 1 from the fade's start or the chord to the track's end.
The director eases what it shows of it over a beat (`ScoreFollow.wind`). The song strip marks
the fade from the same start.

**A seek.** Once the position has stayed where a seek put it for half a second, the director
changes the look to the sought section's, from that section's own stream (ADR 0312), over the
look's usual ease, as playing into it would: a new look or its root's brought back. A seek that
lands within the first second keeps the track's look, one into a drop's section keeps the
drop's, and a look that changed in the meantime answers the seek. A seek a frame, as a drag
makes, starts the half second over each time, so it picks no look until the position settles.
Nothing fires on a seek, as before.

## Consequences

- With no map, nothing changes: the wind-down is 0 and no seek is followed.
- A sought section's look can still differ from the one played into, since a look reads the
  look before it (ADR 0312); it draws the same numbers.
- `lastChord` is unmeasured on the corpus, which has none.
