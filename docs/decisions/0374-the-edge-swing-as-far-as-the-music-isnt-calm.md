# 0374. The edge swing as far as the music isn't calm

- **Date:** 2026-12-15
- **Status:** accepted; amends [0330](0330-the-edge-as-a-range-the-music-moves.md)

## Context

Edge Swing (ADR 0330) moves the bound's softness about each showing's drawn softness by the
director's intensity, `1 - 2 × intensity`. Its default went to 0 because the push is absolute:
on a steady calm track the intensity sits low, the push stays near +1, and every calm look's
edge was softened all the time, which thinned the cells look's clumps (`CellsClumpTests`). The
plan left a relative swing open. A first try took the push against the intensity's own level over
30 s, with a dead band (`.build/item11-12/edge-relative-swing.patch`): cells 0.2721 and shells
0.1980, since the intensity settles from where it was shown over the first seconds of a track
and the 30 s level lags behind it for most of the test's window.

## Decision

The push is scaled by how far the music isn't calm: `FormBody.swing` multiplies it by one less
the ambience's calm gate (`TrackCharacter.smooth(calm, Ambience.calmRange)`, 0 under 0.45 of
the director's calm, 1 over 0.7), from the director's calm as the shape drive hears it. Calm
music keeps each showing's drawn edge; music between gets part of the swing; hard music, whose
quiet stretches and drops move the intensity across the track, takes the whole of it. The
swing still eases over 2 s and the renderer's follow over a second more: it is a stretch, not a
beat, so it moves no particle on a hit and the rigidity measure doesn't apply.

Edge Swing's default is 1 again. The orchestrator's factors are unchanged (calm 1 to 1.25,
hard 0.6 to 1, wandering over 140 s); on calm music they now multiply a push of 0.

## Alternatives considered

- **The push against the intensity's 30 s level** (above): the director's intensity moves on
  steady features while it settles, so a steady track still swung.
- **The push scaled by the intensity's span over the track:** a steady track's span is 0, so
  its push would be too, but the span exists only after the intensity's 6 s warm-up, and a
  track with a wide range that the director reads as calm would swing its soft edges.

## Consequences

- `FormBodyTests.calmMusicKeepsItsEdge`: at calm 0.8 a quiet stretch pushes the edge not at
  all, at 0.6 less than at 0.1, at 0.1 over 0.6 (mutation: the push ignoring the calm fails
  it). `OrganicShapeTests.theEdgeSwingReachesTheBound` still holds the wiring on hard music.
- `CellsClumpTests` medians on the primary Mac at load about 25: cells 0.2682 and shells 0.1753
  with the swing at 1, 0.2505 and 0.1589 at 0 (ratios 1.53 and 1.58, bound 1.25). Not the same
  to the bit: the director's calm rises from neutral over the first seconds, and the swing acts
  while it does.
- `FlockRendererTests.hardTechnoStaysTightWithoutCollapsing` holds: the tunnel 0.1226 (floor
  0.12), the director 0.1718.
- Stills (`.build/item11/swing/sheet.png`, the swing at 0 above 1, the director's looks at 2
  million particles), track 02 at 30 to 180 s and track 06 at 20 to 90 s: the pictures barely
  change. Lit share moves by 0.006 or less on 02 and up to 0.042 on 06 (at 90 s, 0.332 to
  0.374, the flock's edge a little wider), fog by 0.01 or less. The swing is a slow change of a
  showing's edge over a stretch, and on music that isn't calm the bound takes 0.4 of it, so a
  still shows it little.
