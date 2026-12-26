# 0603. Flocks of their own beside the body

- **Date:** 2026-12-25
- **Status:** accepted, unjudged; builds on [ADR 0573](0573-a-world-past-the-old-edge.md) and
  [ADR 0578](0578-something-out-in-the-empty-part.md)

## Context

The owner asked twice in one evening (round 26) for "multiple flocks [...] controlled/directed like the
main flock, but each one has different particle counts, and slightly different parameters/forces, so that
as a view you can understand they are part of the same system", as many as "emerge naturally based on the
overall forces". What was out past the old edge only gathered and drifted, about at most three places the
view gave.

## Decision

**A flock is a few numbers on the GPU: a place that moves, a size, a mass, a hold and a turn**
(`SmallFlockShaders`, `SmallFlocks`). Up to 24 may live, kept after the larger world's coarse grid in its
own buffers, so nothing more is bound.

- **It gathers in a crowd.** Each step one free place looks at 48 cells of the coarse grid and takes the
  densest that is dense enough and no other's. A hit's throw, a flyby's tail and what drifts to the empty
  part of a view (ADR 0578) all make such crowds. One that holds too little, or drifts into a larger one,
  lets go, and what it held goes to another or home.
- **A particle goes with the one that holds it most**, by each flock's mass, its distance and a liking of
  the particle's own that is drawn anew every 16 to 38 s. So they trade, and streams run between them. A
  fifth keep to none.
- **Each has a temper** the track's seed draws: how tight, how long, how fast it turns and goes round the
  body and how far off, whether it seeks the others, and how strongly and how late, 0.02 to 0.34 s, it
  answers the kick, the bass and the line. A kick throws a third of what it holds, the bass swells it
  and the line turns it. Never the flock whole, and nothing is thrown on calm music.
- **Its wisps are fine and unlike.** Each has a length, a bend, a thickness and a direction of its own, in
  four threads that part. The first strips drew thick strokes in rows.
- **Its light stays under the body's.** A crowded wisp dims, and by how quiet the music is, from the
  live intensity, a flock keeps down to 0.3 of its light, since the body is dim there. The mood's calm
  alone missed it: it read 0 in a quiet part whose flocks outshone the body.
- **Each has a color of the scheme's by chance**, and what roams free takes them in slow patches. In
  the body only the pigments (ADR 0588) undo what the wash toward white and the layers' opposite hues
  gray, and they leave the outside alone. The gray palettes stay so.
- **How likely they are is a leaning** of the track, the look and the part: it sets how dense a crowd must
  be, and lets up to 8% more of the flock out. Under about half of all looks have none.
- **The throws are no strike's** (`HitStrike`). They rise over 0.03 s and come late, and each part of the
  flock takes their mean over its own seconds, so it misses none.
- **A leading kick's burst** (ADR 0601) reaches the flocks at an eighth, in the strike between the turns
  too: whole, on top of a flock's own throw, it left only haze.

The lever is Flocks of their own, default 1. At 0 the larger world's old kernel runs and nothing more of the
flock may leave. A flocked step is a kernel apart.

## Alternatives considered

- **The spikes on the three species** (ADR 0457) — a species is a third of the flock, so there were always
  three, of one size, over the whole body.
- **A list of places and counts from the director** — rejected: a menu, and nothing would tie them to a
  crowd.
- **A grid of labels, or grouping by neighbours** — rejected: a pass over the flock, and names that change
  from frame to frame.

## Consequences

- With Larger world at 0 there are none.
- The camera doesn't see them: its reach is counted on the first grid.
