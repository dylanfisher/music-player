# 0554. Strands that follow a line

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner, live, on Untitled60 at 2:05, liked strands and columns "that are easy to see moving and
rearranging. the way they pulse in time as the synth swells is perfect".

What moved them there, read from the code and tried on strips of the rings with each part off: the
swell's answer (ADR 0468), which tightens and loosens the whole look at once, on top of the slow
wander every ring has of its own (`oneBodyElement`). The strips with the swell off and on differ by a little
gathering of the rows and no more, so most of what the owner saw as following was the swell's light
and hue laid over that wander. Neither the note's height nor the swell moved one strand apart from
another.

## Decision

Where one line leads the shape (ADR 0440) and the drums don't lead the part, each strand's resting
place in its cell moves with the line: most by its swell, then by the note's height in its own
range, the two together bent over so that an ordinary swell alone goes most of the way.
Which way and how far is a slow wave over the strands and not along them (`oneBodyLined`), so a
column, a ring or a sheet moves whole, its neighbors nearly with it and the far side the other way,
each at its own time behind the line, up to about a second. The strands' own springs carry the flock
there, so only forces move it, and never as one body. The wave is taken from the formations' frame,
which the ring and cell passes after the steer read too.

Who leads eases over 4 s, and rings, columns, lattices, sheets and ribbons are up to 2.5 times as
likely to be drawn meanwhile. The lever is Strands Follow a Line, 1; at 0 the steer takes the
branch out and the picture is the old one.

## Alternatives considered

- **A stronger swell answer** — rejected: it moves every strand together, the breath the look has now.
- **A sway of its own, timed to the line** — rejected: it would go on where the line rests.
- **A way of its own drawn for each strand** — tried and dropped: strips with it and without could
  hardly be told apart. No bundle moves far enough to see, and the ring passes, whose rings are
  spaced wider, read it as noise.
- **Each strand its own note** — rejected: at most one line is told apart (ADR 0440).

## Consequences

- Strands bunch and open where the wave turns; its height is kept under where two would meet.
- On strips at 2:05 the difference from the lever at 0 is slight, on rings and on columns, which come
  apart into dots there with it or without. Whether it reads in motion is for the owner to say.
- A look with no strands of its own shows nothing of it but the likelier draw of one that has.
- While a line leads on such a look a step costs about 0.3 ms more at 2M on `mbp2021`, 5.44 to 5.76.
