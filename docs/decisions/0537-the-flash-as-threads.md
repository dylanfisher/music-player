# 0537. The flash as threads

- **Date:** 2026-12-23
- **Status:** superseded by [ADR 0539](0539-the-flash-as-soft-patches.md): the owner didn't want
  the "thin lightning-like look"

## Context

Rounds 10 and 11 saw the travelling flash (ADR 0460, 0519) as "equal-sized square patches, rather
than individual particles lit up ... like brain synapses firing", going on too long, its light not
moving with the particles. Catching only near a line between cells (`flash-arms-trial`) gave narrow
arms of scattered dots: at 2M a cell holds tens of particles, too few to draw a line by themselves.

## Decision

**Each arm of the chain is drawn as a thin line from particle to particle** (`FlashThreads`).

- **Joints.** A cell the flash reaches picks up to 3 particles, the nearest to places along the way
  from the cell it came from. An atomic minimum of distance and identity picks them, in the
  particles' own pass. From then on each writes its place into the joint every step, found by its
  identity in the flash's buffer, so a sort loses none and no particle is moved.
- **The line** is bent through the joints with the same way on both sides of each, so forks leave
  along their thread. It fades where the flow pulls two joints over a cell apart.
- **Light.** A piece fires as the front comes by and falls to 1/e in 0.11 s; one in four fires
  again, at 0.4, some 0.25 s on. White as it fires, then the particle's own hue. A fork is a twig at
  half the strength more often than not, and the third in a row isn't drawn.
- **A hit's arms run on.** A cell keeps the way its flash came, and the chance favors going straight
  on, or the threads curl into a knot.
- **The rest of a cell's particles** light at 0.4 of what they did, which hid the threads in the
  cells' own shapes; a note's keep all of it. The joints keep a bright spark.
- **Drawn last**, in the last pass's encoder, over the finished picture, a pixel keeping the
  brighter of the two: no whitening, no blur, no texture or pass more, and the same on every
  display and on Intel. The white count doesn't see the threads.

A note's chain is drawn the same way, turning evenly and weakening faster, so it is smaller. All its
first strokes meet at its middle; a hit has a third of them do so, since all made a knot.

## Alternatives considered

- **Lines in the particles' tiles** (ADR 0251): added to the body's light they whiten it, they'd
  need the drawn lines on Intel as well, and the tiles' lists would grow with a hit.
- **A pass into the scene**: loads and stores the whole frame for a few hundred lines.
- **Joints found through the sort's slots**: a frame drawn in tiles doesn't write them (ADR 0251),
  so each would need a pass over every particle.

## Consequences

- At Flash Travel 0 nothing is made, run or drawn (`FlashThreadsTests`). If the threads can't be
  built, the flash runs without them.
- 1.4 MB, whatever the particle count. On mbp2021 at 2M and 3456x2234, a flash always lit: the
  particles' pass 5.77 to 5.91 ms (p95 6.06 to 6.23), the last pass 0.40 to 0.41, medians of 240.
- A particle holds one joint: where two chains cross, the older loses it.
- On a body already as bright as an SDR screen goes, a thread shows only while it is white, and
  from far off it is small.
- The constants are guesses from stills, unseen live.
