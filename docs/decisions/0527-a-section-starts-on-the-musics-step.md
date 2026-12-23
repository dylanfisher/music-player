# 0527. A section starts on the music's step

- **Date:** 2026-12-23
- **Status:** accepted

## Context

The owner's notes call drops and look changes late, or a few beats off. `SectionFinder` puts a
boundary where the 6 s before and after differ most. A plain step is on it, but a bass that goes
on climbing after the drums, or a level averaged over 3 s, pulls it seconds off. The director
corrected the drop alone (`SongPlan.stepSeconds`), from the averaged intensity; looks, returns
and arrivals kept the late boundary. The notes also miss "another breakdown and mini drop": an
arrival got only a swell, and on a track with drops only one of rank 1 (ADR 0458).

## Decision

`SectionPlace` moves every boundary, the whole track's, a long section's (ADR 0494) and the deep
map's, to the step within 4 s of it, and the finder then snaps it to the nearest beat. It reads
the 16 bands and the level, neither averaged, along the way from the 6 s before to the 6 s after:
the step is where that rises most from about a second before to a second after. It must make at
least 0.4 of the whole change, and 0.75 of the change must lie across it, so a fill beside it
isn't it. With no such place, a slow fade, the boundary stays.

A boundary at a rest's start still moves to its end, but a part that comes in and climbs is no
longer read as a rest. `SongPlan.stepSeconds` is deleted: a drop fires where a rest ends, else on
its section's first beat. The analysis revision goes from 13 to 14, so stored maps are made again.

On generated curves at 128 BPM, the change at 60 s, or a break from 90 to 105 s:

| Change | Before | After |
|---|---|---|
| A step, plain, after an 8 s ramp, after a thin or a loud fill | 60.0 | 60.0 |
| A step to a third of the way, then a 4 s climb | 62.3 | 60.0 |
| A break of the level alone, the bands held | 91.4, 106.4 | 90.0, 105.0 |
| A 12 s fade | 60.0 (its middle) | 60.0 |

**A comeback is a small drop** (`Comeback`, under Entrance Answer). A part 0.15 or more intenser
than the breakdown before it, that no drop opens, is built up to by the director's own build (at
most 0.51, a lesser drop's 0.6). On its beat 0.85 of what the body gathered is let out through
the drums' entrance, with the arrival's swell, a new look over 2 beats and, in an intense part
with a beat, a burst of 0.75 of a drop's. Its size, 0.5 to 0.85, is half the rise, a quarter the
rank and a quarter the breakdown's length. It owns its beat: the drums coming in within a bar are
part of it, a layer's or the bass's return there isn't answered, and no live burst comes within
32 beats, as beside a drop. On calm music it is the slow look change and the swell.

## Alternatives considered

- **More arrivals planned as events** — rejected: they are laid without the levers, so Entrance
  Answer 0 would not give the old picture.
- **Leave the live burst to answer a comeback** — rejected: the owner's notes say these
  moments go unanswered, and where generated music set one off it was larger than a planned drop's.
- **Correct it in the director for looks and arrivals too** — rejected: each reader would correct
  the same boundary, from the averaged intensity, which hides a step under 3 s.
- **Shorter sides for the finder's difference** — rejected: 6 s is what tells a new part from a
  fill; only the place needs to be fine.

## Consequences

The numbers are guesses from generated music. A section's first 3 s of averaged intensity now
hold more of the ramp, so a drop near the least rise may be read as an arrival.
