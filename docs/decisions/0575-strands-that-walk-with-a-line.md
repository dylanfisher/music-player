# 0575. Strands that walk with a line

- **Date:** 2026-12-24
- **Status:** accepted, unseen live; replaces the movement of
  [ADR 0554](0554-strands-that-follow-a-line.md), whose likelier looks stay

## Context

The owner, on Untitled60 at 2:05: a shape with dense columns "kind of walked and shifted to the music
as it morphed into another shape", and he wants that plain to see. ADR 0554 bent the strands' places
by one slow wave that came back to rest with the line, and on strips it hardly showed.

## Decision

Where a synth line leads, its new notes and its swells send whole strands to another place about a
spacing away, where they stay. The strands are in eight groups scattered over the body, three at
most under way at once, and each strand has its own way, start and share. A column or a lattice's
bar pulls the particles nearest to it wherever it stands, and a loop's strand its own particles, with
a stiffer spring while it glides, so forces alone move them. A glide takes 0.3 to 1.2 s, or longer
where the flock is slow: a strand never goes faster than about 0.7 of the flock's top speed, and the
spring takes no particle to it faster than that top speed. A particle belongs to the strand it is
near and moves with. A whole ring moves with its walk too, and its strands are held more firmly
while a line leads. The strands go home over 5 s when a new track starts. The groups' steps belong to no look, so
the walk goes on through a change of one.

It is the only thing that moves the strands' places. The lead's part (ADR 0557) and the bass's lumps
(ADR 0542) push particles and keep their own channels. What plays the line is read from the map's
sound names: a synthesizer, less where a voice or a piano is over it. The lever is ADR 0554's.

## Alternatives considered

- **ADR 0554's wave, further** — rejected: neighbors go together and it always comes back.
- **Sheets too** — rejected: one large mass beside another going the other way is what the owner
  disliked in round 21.
- **Glides of 1 s at most** — rejected for slow music: at Untitled60's top speed of 0.23 a strand
  outran its particles, which strung out behind it in rungs across the columns.

## Consequences

- From above, columns stand on an even grid at the lever's 0 and are rearranged every 2 s at 1.
- On Untitled60 a glide takes about 2 to 3 s. There are fewer rungs, but short ones still show at 2:15.
- On the lattice the bars stand otherwise. On rings the difference on strips is small.
- Scarlatti's piano moves no strand; Voodoo Curse A takes a few steps by 0:40, hard to see there.
- At 2M with every group gliding, which is more than the three allowed, a step takes 14 to 20% longer on
  columns, 8 to 10% on a lattice and 0 to 5% on rings: up to 0.16 ms on an idle GPU. With no strand off its
  place the search isn't run (`SceneStrips.theWalksCost`).
- Rings and lattices with the director off, which no showing draws, don't walk.
