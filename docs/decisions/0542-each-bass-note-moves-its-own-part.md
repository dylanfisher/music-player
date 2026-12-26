# 0542. Each bass note moves its own part of the body

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner, on The Voodoo Curse at 1:28: where a part is mostly drums and bass, both "should be
modeled and reflected in the visualization more obviously and consistently". The bass line only
bent the flow's strength and speed by up to a quarter (`BassWeight`). Rule 17 holds: only forces
move a particle, each by a strength of its own, and no note may move the body as one sheet.

## Decision

**A note is heard live** (`HeardBass`): a bass pitch held for 40 ms that isn't the one sounding, or
the lows rising again on it with no kick. A bass with no harmonics to read a pitch from, as a sine
has, is a rise in the lows that lasts past 70 ms, which a kick's doesn't, at the pitch where the lows
are loudest. The map can't say when a note falls: its course of the bass's pitch has one value a
beat or slower. It gives the line's range and how far the bass leads the part.

**The pitch says where, on the camera's frame** (`BassNotes`): low notes low on the body and high
ones high, along one side. The side, its tilt, its curl and its reach are drawn once for a part,
from the track's seed and the part's root, so the same note moves the same place and a chorus that
comes back moves as it did. The kick's way in from the edge is turned to the other side.

**A pass of its own after the steer pushes** (`BassNoteShaders`), and runs only while a note does. A
lump's particles are driven toward a pace for as long as the note sounds, so its length is how far
they go. A noise tears the lump's edge and bends its way, about one particle in eight holds still,
and what is round it goes a little the other way.

## Alternatives considered

- **The rifts' path** (`RiftPunchShaders`): it opens the body on a hit and lets it close, the same
  for a short note and a long one, and the piano's notes already use it.
- **More of `BassWeight`:** the flow is the whole body's, so more of it moves the whole body.
- **A place in the world, not on the frame:** the camera travels, so a low note would be low on the
  picture in one part and high in the next.

## Consequences

- A note answers about 90 ms after it starts: the analysis's window and the 40 ms hold.
- The place turns with the camera while a note sounds. The camera is slow, so it hardly shows.
- A bass that never pauses on one pitch is one long note, whose push falls to 0.6 of its size.

## Amended 2026-12-25: a quick line is one gesture

Round 23's note on "Love Alive" (1:23.9 and 1:46.7) asked for "going in a particular direction and
gradually change direction" and "only some parts of the shape". Measured, its jerks were the loud
drums' gusts ([ADR 0556](0556-loud-parts-take-the-picture.md)), not the notes; a quick bass line had
the same fault by design, so both follow `Gesture` now. How close pushes follow one another says how
far they are one run, learned over a few. In a run the place goes round the body's front and back,
the way turns by at most a radian a second, and each note is a swell of one lump. The pitch still says how
high. It takes the dense places, some of the particles by identity and a third of the swimmers. Notes
over 0.7 s apart are as before to the bit.
