# 0551. What hits leave in the shape

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

One figure over 18 minutes (Untitled59, plan entry 4ac): the form's hold closes every hit within a
second or two, so the tenth pass of it looks like the first. The owner approved a shape that
remembers, under "we never set hard fast rules, we want to allow behaviors to happen".

## Decision

**`ShapeMemory`** (Shape Memory, 1) is a property of the flock. Any hit, a burst, a comet or, seldom, a
kick, may leave a mark on the side it came from: a dent, a tear, or a piece pulled loose. Its size,
place and healing, 7 to 36 s to a third, are drawn. A hit may instead meet a mark that is there and
deepen it, close it, or pull a torn piece free. Four in ten hits the size of a swell do nothing.

- **It is bounded.** At most four marks. The more there is, the less a hit adds and the faster all of
  it heals: under a whole hit every half second the depths sum to under 1.5 on average.
- **It isn't static.** Marks drift round the shape, faster in a flock that spins, and heal in
  patches: each place lets go at a depth of its own. Another look lets what is left go in seconds.

**`ShapeMemoryShaders`** pushes against the form's hold, in the pass of a drop's act. As the push
weakens the form closes the mark. A tenth of the particles take no part, so threads cross a tear.

## Alternatives considered

- **A weaker form's hold by place, in the steer** — rejected: with the hold gone particles stay where
  they are, so nothing opens unless a hit happens to open it there, and it needs a buffer in the steer
  pass, which is full (ADR 0505).
- **Where each particle was left, kept for it** — rejected: 2M more values, moved with the sort, and
  `spike/memory-in-space` showed that what fades in place reads as a smear.
- **A count of swells, or a mark for each** — rejected: a rule, and it would show as one.

## Consequences

- While a mark is there the pass runs, which on music with big hits is most of the time.
- A mark is made on the side of the camera's frame at that moment, then stays with the shape.
