# 0637. A hit is taken against its figure

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

In a loop the news is the small change (plan entry 29 B), and the map now holds every drum hit
([0632](0632-the-map-keeps-hits-and-figures.md)). Nothing compared a hit with the bars before it, so a new hat and
the thousandth kick were answered alike.

## Decision

All of it is worked out once, when the plan is laid, so a seek finds the same and a frame only looks it up.

**A hit's surprise** (`HitFigures`) is how seldom the bars its bar repeats have that drum at that 16th. It is held
against those 1, 2, 4 and 8 bars back and the same again before them, each round counting for half of the next, and
it repeats by the lag that has it most often, so a fill of every fourth bar belongs. Another drum there counts half,
as the tracker takes one for another. Only what is past the drum's usual strangeness over the 8 bars before counts,
as no tracker hears every hit. The whole is times the loop's strength
([0627](0627-a-loop-reading-and-cuts-that-come-back.md)) and grows over how long it has held: a third after 4 bars,
three quarters after 16.

**The answer** (`FigureAnswer`, Hits by Figure, default 1): a hit found among the kept ones as it sounds is answered
up to 1.8 times as large. What its size has no room for goes to how hard it pushes. It counts as a hit that stands
out for the budget too (`BigHits`), so a quiet part doesn't hold it back. One in its figure and in no run is
answered as before to the bit, and none is ever answered smaller.

**A run** (`HitRuns`) is a roll or a fill as one quantity: how much thicker the hits near one come, ahead of it and
just past, than over the six bars on either side, from 1.25 to 1.9 times, and more where they also climb over the
bar before. A steady part is none, however fast. What sounds now has the last heard hit's value, so nothing answers
a roll before its first hit. It makes the hits in it up to 1.4 times as large, and joins three readings that
counted: `MicroCuts` takes the larger of its own and this, `TomClapAnswer` the larger of toms counted and this, and
`MomentAnswer` throws on a fill's own hits where the map has them, not on its beats.

Left as they were, since each says something else: `BreakIntensity`, `LoudLead`, `SteadySnare`, `SnareBarrage`,
`DropRunUp`, and the map's `fill` and `roll` moments, which still time the resolve and the builds.

**A rest** (`HitRests`, Rest Before a Hit, default 1) comes before a heavy hit that nothing leads into, as deep as
its gap is long against those within six bars and as it is heavy against the hits there. `DropLeadIn` holds the
flock by the deeper of it and a drop's stop, so one owner stills it: the noise and the streaks fall, the top speed
doesn't. It takes at most 0.4 s and half the gap, lets go as the hit is heard, and is less by the music's power, so
a piano has none.

Loop Hits' draws ([0630](0630-a-loops-hits-draw-again-what-they-drew.md)) stay as they are: kept by the 16th, so a
new hit in a bar draws anew already.

## Alternatives considered

- **The bar's likeness alone** — rejected: it is the same for every hit of the bar, and falls for a bar with a new
  hit in it, which is where the surprise should be.
- **Hits that repeat made smaller** — rejected: the owner wants hits to keep their snap.
- **The rest as part of `DropLeadIn.stop`** — rejected: the focus, the layers and the catches read a stop as a drop
  on its way.
- **Only the lag the loop has** (`Loops.lengths`) — rejected: it takes the shortest one nearly as alike, so a hit of
  every fourth bar surprised each time.

## Consequences

- A song whose bars read under 0.7 alike, as most of "Billie Jean" does, has next to no surprises.
