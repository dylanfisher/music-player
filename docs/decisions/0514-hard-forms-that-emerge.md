# 0514. Hard forms that emerge, and no burst into a flat figure

- **Date:** 2026-12-22
- **Status:** accepted

## Context

Plan entry 4, round 7. The owner, on Traversable Wormhole at 1:29: "flat walls/cubes that collect
some particles on them, like grains of sand that just start to make out the hard edges ... mixed
in such a way that they sometimes emerge naturally". And on Shackleton at 1:26, the galaxy cut in
within 0.43 s on a burst: "it doesn't look good when light hits in a way that looks like a 2d
drawing". Only forces may move particles (rule 17) and the steer pass is full (ADR 0505).

## Decision

**The director stands a few unseen faces in the flock** (`HardForms`, Hard Forms, default 1): two
or three faces round one corner, never a whole box, and one or two planes alone. Sizes, tilts,
places and fills are uneven, from the track's seed and the count of tries. It tries every 8 bars,
after 12 bars' rest, at a chance of up to 40% by how hard, sparse and dark the part is and how
long the look has held; calm music takes away up to 85% of that. None starts near a burst or in
a build, or while a takeover, a cannon, a split, a swimmers' showing or a rest has the frame, and
a burst or one of those lets a standing one go in 1.5 s. It rises over 1.5 to 3 bars, stands 6 to
14 and dissolves over 3 to 6.

**A pass of its own moves the particles** (`hardFormParticles`), last after the steer, only during
a showing, its lanes in the split's buffer slot. A particle beside a face takes a velocity onto
it and along it toward a hard edge, where it stops, so the edge piles up. Its reach, its delay
and its turns on and off the face are its own. A noise of place leaves bare parts and tears every
side that isn't hard. A kick lets go 15% of the grains for a moment.

**A burst never brings in the galaxy** (`Formation.flat`). It eased in over a beat, or over Burst
Scatter Time, with the burst's light at its top. A burst that draws it picks again without it,
and every later draw stays as it was. A section, a drift or N still may, over seconds.

At 0 nothing is drawn and no pass runs.

## Alternatives considered

- **A gentle grip (16 a second)** rejected: the steer's kicks and springs won, and the faces held no
  more than they do at 0. It is 70 near a face and 25 at its reach.
- **The burst's light held back until the galaxy has depth** rejected: it is a thin disc whenever it
  shows, and dimming the drop's light costs the drop.
- **Counting the wave terrain as flat** rejected: it is a bent plate with relief, and calm only.

## Consequences

- On the generated hard music 21% of a small flock lies on the faces, against 2% there at 0, and 6%
  once they are gone.
- At 2M on the primary Mac the steer's encoder takes 0.1 ms more at the median during a showing
  (2.82 against 2.71) and 0.3 to 0.8 ms more at p95. Two short runs each on a busy Mac; nothing
  outside a showing. The second Mac wasn't measured.
- A burst while the galaxy already stands, or in the bar after a section brought it in, still
  lights it. (2026-12-22: a fifth as much. The burst's own shock gives 0.2 of its light on the
  galaxy, a guess, and more as the galaxy eases out, `FlockEvents.burstLight`; its push and its
  scatter are whole. The rest of a hit's light, and a drop's shockwave, still light it.)
- Guessed, unjudged live: the chances, the bars, the sizes, the reaches, the grips and the slides.
  Judged on stills over generated hard music, two seeds; the owner's two moments weren't rendered.
