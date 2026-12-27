# 0630. A loop's hits draw again what they drew

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

In a loop the news is the small change (plan entry 29, slice A). Most answers draw something for each
hit, such as the way a snare throws the flock, so a loop's hits moved it another way each round. ADR
0627's `LoopDraw` says which earlier bar a bar takes its draws from. Its only reader was the camera.

## Decision

A hit is known by its bar and its place in the bar (`LoopHit`). `LoopHits` keeps what an answer's last
96 hits drew. A hit within three quarters of a 16th of one in the bar its own repeats takes that one's
draw. Any other draws from the answer's old running stream, and later rounds take it from there. So two
kicks of one bar each keep their own, and a hit new to the loop is new once.

Three answers use it, under Loop Hits (default 1):

- the way a snare throws the flock, and so where its flash starts; forgotten with the look, whose
  scheme it is
- what a kick that leads the music does outside the body, and which particles take it (ADR 0601); how
  likely each answer is still drifts over bars
- where a kick enters and from which way (ADR 0445), which shows only with Hits Travel up, 0 by default

No hit's size is changed. The stream goes on under a repeated draw, so nothing drawn after it moves. At 0,
or with no bars read, the director is as before to the bit.

**It reads** the loop reading and the plan's position. **It writes** nothing new: only the draws
themselves, which `FlashTravel`, `ShapeMemory` and the renderer read as they did.

`wear` is 0.004 a return, so in the strongest loop a hit keeps its draw for about 20 rounds.

The share of hits that did as the same hit a round before, where the strength is 0.88 or more (three seeds at 1):

| Track | Snares at 0 | Snares at 1 | Kicks' entries at 0 | At 1 |
|---|---|---|---|---|
| PCB, "Delay Offset" | 0.19 | 0.86, 0.75, 0.89 | 0 | 0.56, 0.62, 0.50 |
| Josh Wink, "Higher State" | 0.25 | 0.94, 0.97, 0.92 | 0 | 0.69, 0.74, 0.76 |
| Michael Jackson, "Billie Jean" | 0.22 | 0.86, 0.84, 0.78 | 0 | 0.69, 0.62, 0.69 |

Under strength 0.7 the snares read as at 0. The bass's notes turn a kick's entry to the mirror side as they
go round the body; counting those, 0.96 and 0.97 of the two loop tracks' kicks repeat. "Otan Osaa", with no
bars, is the same run at 0 and at 1.

## Alternatives considered

- **Each draw made from its bar and place alone** — rejected: it takes a snare off its look's scheme, and
  changes music that doesn't repeat.
- **The place as a 16th alone** — rejected: a late hit falls on either side of an edge, and a fifth of
  "Higher State"'s kicks drew anew for it.

## Consequences

- A figure comes back over at most 8 bars, the longest lag the map reads. After a longer break the loop
  draws a new one. [0641](0641-chords-ahead-and-riffs-that-return.md) brings a riff back from further.
- A single odd bar in a strong loop still reads about 0.78, so some of its hits repeat.
- Not taken up: whether a hit shoots swimmers, the depth of a kick's dark, which particles a kick or a
  snare's throw takes (numbered in the renderer), and the places of the piano's notes.
