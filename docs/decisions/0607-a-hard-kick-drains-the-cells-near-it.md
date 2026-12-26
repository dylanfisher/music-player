# 0607. A hard kick drains the cells near it of their light

- **Date:** 2026-12-25, amended 2026-12-26 with a drop's strobe
- **Status:** accepted; not yet seen live

## Context

The owner, on "Windowlicker" at 2:14: "the flashing to black the main pixels isn't working well here. i
could see a similar technique being used for some really hard sharp techno, but even then i'd rather it
look more organic - like you de-energize the cells very quickly and it radiates to close cells, like the
chain lighting does".

## Decision

**A cell near the kick loses its light at once and passes the loss to the dense cells beside it**
(`LightDrain`, `LightDrainField`). A grid of 32 cells a side holds each cell's loss, the seconds since
it came and the kick it came of. A cell takes the most of what its neighbors pass on, each after a wait
of its own, and passes on less: most of it where the body is dense, half where it is thin, so the dark
runs along the body's masses and dies in the gaps. It takes from a kick once: letting a rested cell take
again kept the dark circling the body for good. It is lit again in a few tenths of a second. Particles
read the grid at a place moved by a smooth noise, so no cell shows its edges.

A kick often lands in a gap of the body, where nothing is dense enough to pass it on, so a few of the
dense cells round it, each by its own chance, go dark with it.

Only hard, driven music has it: its depth is the hardness, 0.6 to 0.85, by the size of the kick or how
far it leads the music (ADR 0601), by how little calm there is. A lean that wanders over 5 to 12 bars makes some kicks deep and leaves others
without. It keeps the strobe's rate, `DropVerbs.strobeRate`, at the most.

It is light alone, no force. It runs before the hit's flash, which so keeps its peak in the dark.

**A drop's strobe (`DropVerbs`) goes dark the same way.** It dimmed the whole body to 0.3 of its light
between its three flashes, the look the owner disliked. Now each flash keeps its height and rate, and as it
falls a dark starts round a place on another side than the last, and at a few dense cells, one of the three
as deep as it goes. It starts with more loss than a kick's and passes more on, so it crosses more of the
body, and it holds and then lets go at once, so the body is lit again for the next flash. While the strobe
runs no kick drains, and a dark of its own within a flash of a kick's is left out: one owner for the grid.

Lever Light Drain, default 1. At 0 no pass runs and the picture is as before, the strobe's too; between, the
body's dimming gives way to the spreading dark by the lever.

## Alternatives considered

- **The whole body's light down on a kick** — built with ADR 0601 and rejected by the note above.
- **A negative flash in `FlashField`** — rejected: a cell there has one front at a time, so the dark
  would put out the flash it is meant to set off.

## Consequences

One more pass over the flock's lights for about a second after such a kick, and none on other music.
