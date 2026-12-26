# 0609. Syllables let puffs go

- **Date:** 2026-12-26
- **Status:** accepted; not yet seen live

## Context

A sung line reaches out of the body (ADR 0599), but its syllables only swelled a soft cloud inside it.
The owner asked for syllables as soft puffs that leave a trail, so a line hangs in the air behind itself.
The first strips showed nothing, for three reasons the code doesn't show:

- The steer brings every particle back under its top speed each step. A force that takes hold at a rate a
  second wins some of a puff's speed and loses it again.
- The grid's guard stops everything 0.98 of the grid out, about where the voice's part ends. The puffs
  piled up there on a round face.
- The light dims away from the part to 0.75 of itself, so a puff went dark as it left.

## Decision

**A syllable may let one puff go** (`VoicePuffs`), up to 8 at once. Its chance, size, way, pace, share and
life are drawn; loudness raises the chance and the size, and a held note fills its puff for half a second.
It leaves from the end of the strands as far as they have grown out, no more than 1.2 body radii out, where
there are particles to feed it, or from the body's edge with the part home. Its way leans to the open
side of the frame, the more the further off the middle it starts.

**Only 35% of the flock, by number, may ever go** (`VoicePuffShaders.loose`), and a puff takes a share of
those near its start. The rest keep the part's strands as they are.

**It is a clump of moving air in the lead part's pass**, not a kernel of its own. It moves in lumps, each at
a pace of its own, and what is inside a lump goes alike, so it keeps its texture and draws out into a trail.
The air is only round the clump, so nothing behind feeds it and a gap opens. Its hold is a share of
each step, not a rate.

**The guard opens for those few** by 1.2 body radii while puffs are out and closes over 3 s
(`voiceLit[0].w`). The steer leaves them out of the guard and the puffs' pass stops them at the wider
edge: with that edge in the guard itself, the lean and whole steer kernels rounded apart. None is one the
larger world may have. What no puff holds out there drifts home at a pace of its own, so it hangs a while.

**Its light lifts to twice only once it is off the part**, and falls as it thins.

It is under Voice Figure, by as much as a voice leads: none for a voice that only speaks, none while a
burst or a comet holds the flock, none at 0.

## Alternatives considered

- **A lever of its own**, rejected: it is part of the voice's figure and the picture shows no need of one.
- **A stronger rate for the hold**, rejected: at 34 a second the particles still moved at a fraction of the
  puff's speed, and it would change with the frame rate.
- **Opening the guard for everything**, and air all the way from the part to the puff, rejected: the
  part streamed out as one flat, bright wedge and lost its strands.

## Consequences

While puffs are out, a hit can throw the same few past the grid's edge too; they drift home the same way.
The syllables are pulses in the voice's band where the map says someone sings, so another instrument in
that band can let a puff go.
