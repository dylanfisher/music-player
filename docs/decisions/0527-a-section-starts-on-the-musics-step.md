# 0527. A section starts on the music's step

- **Date:** 2026-12-23
- **Status:** accepted

## Context

The owner's notes call drops and look changes late, or a few beats off. `SectionFinder` puts a
boundary where the 6 s before and after differ most. A plain step is on it, but a bass that goes
on climbing after the drums, or a level averaged over 3 s, pulls it seconds off. The director
corrected the drop alone (`SongPlan.stepSeconds`), from the averaged intensity; looks, returns
and arrivals kept the late boundary.

## Decision

`SectionPlace` moves every boundary, the whole track's, a long section's (ADR 0494) and the deep
map's, to the step within 4 s of it, and the finder then snaps it to the nearest beat. It reads
the 16 bands and the level, neither averaged, along the way from the 6 s before to the 6 s after:
the step is where that rises most from about a second before to a second after (an even number of
beats). It must make at least 0.4 of the whole change, and 0.75 of the change must lie across it,
so a fill beside it isn't it. With no such place, a slow fade, the boundary stays.

A boundary at the start of a rest still moves to the rest's end, but only where the music
doesn't step up into it: a part that came in and climbed was read as a rest and moved to the top
of its climb.

`SongPlan.stepSeconds` is deleted: a drop fires where a rest ends, else on its section's first
beat. The analysis revision goes from 13 to 14, so stored maps are made again; until then an older
map's drops are as late as its boundaries.

On generated curves at 128 BPM, the change at 60 s, or a break from 90 to 105 s:

| Change | Before | After |
|---|---|---|
| A step, plain, after an 8 s ramp, after a thin or a loud fill | 60.0 | 60.0 |
| A step to a third of the way, then a 4 s climb | 62.3 | 60.0 |
| A break of the level alone, the bands held | 91.4, 106.4 | 90.0, 105.0 |
| A 12 s fade | 60.0 (its middle) | 60.0 |

## Alternatives considered

- **Correct it in the director for looks and arrivals too** — rejected: each reader would correct
  the same boundary, from the averaged intensity, which hides a step under 3 s.
- **Shorter sides for the finder's difference** — rejected: 6 s is what tells a new part from a
  fill; only the place needs to be fine.

## Consequences

The 4 s, 0.4 and 0.75 are guesses from generated curves. A section's first 3 s of averaged
intensity now hold more of the ramp, so a drop near the least rise may be read as an arrival.
