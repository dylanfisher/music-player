# 0330. The edge as a range the music moves

- **Date:** 2026-12-13
- **Status:** accepted; the push is scaled by the music's calm and the default is 1 again
  ([0374](0374-the-edge-swing-as-far-as-the-music-isnt-calm.md))

## Context

The owner's fourteenth note: "i do like the more soft and organic edged spheres, but want to
enable both soft and hard edged". ADR 0276's body amendment draws the flock's bound's softness
evenly from 0 to 1 once a showing, eased over 4 s, and on music that isn't calm the bound takes
0.4 of it (more softness there turned the frame to fog). Within a showing the edge then stays
where it was drawn, whatever the music does, and no panel value moves it, against rule 7.

## Decision

**Edge Swing** (Look, 0 to 1, default 0 since the amendment below, 1 since ADR 0374; ADR 0267 row): the music moves the edge about the
showing's drawn softness. `FormBody` eases a push from the director's intensity, which runs 0
to 1 within the track, over 2 s: `1 - 2 × intensity`, so a quiet stretch pushes the edge softer
(up to +1) and a loud one harder (down to -1). The renderer's follow eases it over a second
more. The renderer adds Edge Swing times half the push to the showing's softness, held to 0 to
1, before the calm share is taken (`FormBody.swung`), so on music that isn't calm the bound
still takes 0.4 of the result and the fog limit of the body amendment holds. The orchestrator
moves the value: 1 to 1.25 times on calm music, whose soft edges the owner likes, 0.6 to 1
times on hard music, wandering over 140 s. At 0 the bound's softness is the drawn one to the
bit.

## Alternatives considered

- **Widening the share music that isn't calm takes of the softness:** that share is what kept
  the soft edge's halo from turning loud music's frame to fog (ADR 0276: frames over 0.2, 86
  before, 124 with the whole softness, 96 with 0.4).
- **The kick moving the edge:** a beat's change of the bound's spring reads as a pump of the
  ball's size, which the sphere's pump already is.

## Consequences

- `FormBodyTests.theEdgeSwingsWithTheMusic` holds the push's sign and ease (mutation: the push
  `2 × intensity - 1` fails it), and `OrganicShapeTests.theEdgeSwingReachesTheBound` that the
  directed value reaches `u.body.x` through the director, the follow and the calm share, and
  that at 0 it is the drawn softness exactly (mutation: the uniform taking the unswung
  softness fails it).
- Stills (`.build/item11-12/edge-after/sheet.png`, before at Edge Swing 0): on 02 and 06 at 12
  and 30 s the picture barely changes (lit share up 0.001 to 0.009, fog on 02 up 0.004 and
  0.007). At these moments the intensity sits near the track's middle, and on 06 the bound
  takes 0.4 of any softness, so the swing does not read on a still. It is a slow change, for a
  quiet stretch against a loud one, and would show over a whole track.
- The swing adds no GPU work: it moves an existing uniform.

## Amendment, 2026-12-13: default 0

At 0.8 the swing softened every calm look's edge all the time: the push is absolute, and on a
steady calm track the director's intensity sits low, so the push stays near +1. That thinned the
cells look's clumps against the shells' (`CellsClumpTests`, medians on the primary Mac cells
0.2675 and shells 0.1568 without the swing, 0.2378 and 0.1867 with it; on mbp2021 0.2256 and
0.1988, under the test's ratio of 1.25), and the stills showed the swing barely. Its default is
now 0, so the director's factors multiply 0; the lever, its panel row, help and orchestrator
spec stay. A swing measured against the music's own level is a later slice (the plan, item 11).
