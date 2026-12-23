# 0516. The steer's hits, cheaper in a fuller frame

- **Date:** 2026-12-22
- **Status:** accepted

## Context

After ADRs 0505, 0508 and 0510 the frames with a snare, notes and a kick at once (`sphere+busy`)
were the costliest left: 13.8 ms at 2M on the second Mac against the sphere's 10.9, all of the rise
in the steer. A wide mix and a snare that takes a part of the body, which real tracks have and the
row doesn't, added another 1.2. Taking pieces of the code out one at a time showed where it goes:
the stereo sides 0.6 ms, the snare's part 0.6 more, the travelling kick 0.4. The piano's answers
and the travelling kick's code in the edge patches' pass cost nothing measurable.

## Decision

**Where a particle lies for a hit is read from the grid's cells.** The snare's part (ADR 0442) is
a noise of two octaves and the stereo side (ADR 0444) two sines and a `tanh`, both functions of the
place alone, and the steer worked them out up to four times a particle. The pass of ADR 0510 writes
them once a cell, `hitPlaceOf`, and the steer takes one sample. It holds the value before the
part's threshold, so each particle still makes its own edge and the parts stay as sharp. The hue's
turn is read at the place before the step. The swimmers and the edge patches work both out as they
did.

**The groups of ADR 0505 are drawn by what plays together.** The travelling kick, 0 by default,
moves to the rarer looks' group, so a snare doesn't bring it in. The voice's figure and the stereo
image leave the piano's group for one of their own, since a wide mix is on far longer than a piano
plays. A kernel has 15 lean ones at most, was 7, and 16 over the packed flock, was 8, each still
compiled only when a frame first asks. The lean kernels step as the whole one does, to the bit,
which is now tested with a snare, notes and a wide mix at once too.

## Alternatives considered

- **The snare's throw in a pass of its own** rejected: its push has to reach the steer's speed
  limit, and ADR 0505 found such a pass costs more than it saves.
- **A glint-only kernel for notes** rejected: it saved nothing on the sphere and 0.06 ms in calm.
- **A kernel for each kind of snare part** rejected: every look draws a part, so each would compile.

## Consequences

- Mean / p95 ms at 2M, 3456x2234, before and after in one job, two runs each: sphere+busy 13.80 /
  15.32 to 12.02 / 13.69, calm+busy 9.09 / 9.40 to 8.42 / 8.76. In a wide mix, one run each:
  15.04 / 16.45 to 12.94 / 14.74, and 9.71 / 10.04 to 8.76 / 9.07. The rows without hits stay
  within 0.13.
- Read from the cells, the hits' place is within 0.7% (a side), 0.9% (pieces) and 2.5% (edges) of
  the particle's own (`CellForcesTests`). On stills of the sphere and the cells, under each part,
  the same places of the body are thrown and lit.
- One texture more, 8 bytes a cell: 2 MB.
- `scripts/shader-check` builds 930 lean kernels, was 450: about a quarter of an hour more on the
  2015 Mac. The cells' pass, the edge patches', the swimmers', every whole kernel and the plain,
  sphere and music kernels' lean ones build there.
- What a hit adds is still 1.0 ms on the sphere and in calm.
