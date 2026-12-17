# 0426. Soft looks are short visits on sharp music

- **Date:** 2026-12-16
- **Status:** accepted; amends [0275](0275-the-cells-look-and-the-free-flocks-band.md)

## Context

Phase 99, item 23, part 1. On a sharp minimal techno track (Studio 1, "Green", sheets) the
owner wrote: "too long out of focus. the shapes are intereseting, but on a sharp minimal techno
song like this the shape needs to come back into focus more often". The soft looks (the free
ones: the field, the cells, the vortex, the shells, the ribbons; and the sheets seen from
inside) draw no hard edge, and the free flock's band (ADR 0275) gave them 15 to 35% of every
track in stretches up to 60 s, whatever the music. The focal shell (ADR 0417) brought the
band into focus on any look, but at 0.6 of its strength on a free one.

## Decision

**`SoftVisits`** (Choreography) reads the music's sharpness, the focal shell's own reading
(`FocalShell.sharpness`: the hardness out of calm, the more the sparser the onsets), read once
a step in `Director.focused` and eased over 4 s. Its reach is 0 under a sharpness of 0.4 and 1
from 0.7. With a reach over 0:

- **A soft look holds a few bars**: at most 16 bars where the rule starts, down to 4 at its
  whole. The visit ends on the bar's downbeat within half a bar of its cap
  (`DirectorBeats`), or on a phrase's downbeat past it (`FreeTime.isDue`). Time a
  macro-event or a field takeover hides counts toward no visit, as for the band. No visit
  ends while the music rests (a breakdown or a quiet part) nor in the 2 bars after: a soft
  look there is the chosen moment before the music comes back, and the first version, which
  ended one 2 beats into a return, held back that return's burst (`SongPlanTests
  .aCalmMapBurstsNothing`, whose live burst a look's hold suppresses).
- **The picks weigh a free look less**: by down to a quarter (`FreeTime.weight`), in a cast
  and out of one.
- **The band aims lower**: the free looks' and the cells' aims (18 to 32%, 7 to 12%) are
  multiplied by down to 0.3, so a short free share no longer brings a free look back.
- **A soft look's focal shell is whole**: `FocalShell.depth` takes the reach as a formation's
  weight, so the "come into focus" move lands as fully on the field as on the torus knot.

The cast's members stay as drawn: the cast keeps its one free look and the cells, which the
short visits still use as contrast. Under a sharpness of 0.4 the reach is exactly 0 and every
factor exactly 1: calm and mid-tempo music are as before.

## Evidence

The director's timelines (`./scripts/visualizer-corpus timeline`, cached features), before
(the reach held at 0) and after: the share of the shown time in a free look, the longest free
visit and the count of visits, with the time a field takeover or a macro-event hides left out.
The corpus has no Studio 1 track; the two hardest techno tracks by the readings stand in for
it: 01 (Chris Liebing's remix of "Where 2D Meets 3D", hardness out of calm 0.87) and 17 (Josh
Wink, "Higher State of Consciousness", 0.86). Two calm tracks are the control.

| track | hardness × (1 − calm) | before | after |
|---|---|---|---|
| 01 wormhole (hard techno) | 0.87 | 0.21, 36 s, 3 | 0.10, 15 s, 3 |
| 17 josh wink (acid techno) | 0.86 | 0.29, 38 s, 4 | 0.14, 16 s, 4 |
| 10 pcb (dub techno) | 0.52 | 0.30, 40 s, 4 | 0.29, 34 s, 4 |
| 36 steam (techno) | 0.65 | 0.24, 26 s, 3 | 0.21, 26 s, 3 |
| 26 basic channel (dub techno) | 0.42 | 0.28, 38 s, 6 | 0.28, 38 s, 6 |
| 05 harry hunt (solo piano) | 0.01 | 0.27, 46 s, 2 | 0.27, 46 s, 2 |
| 15 miles davis (jazz) | 0.11 | 0.29, 36 s, 5 | 0.29, 36 s, 5 |

On the hard tracks the soft time halves and the longest visit falls from over 35 s to about
8 bars; the calm tracks and the three mid-hard ones (10, 26, 36, whose sharpness reads 0.3 to
0.55 with their onsets) are unchanged or nearly. A longest visit over the cap is a showing
whose reach was still rising, or one a takeover split. On generated hard music
(`DirectorTests.hard`, reach 0.78) over 300 s, two seeds: soft share 0.24 and 0.28 before;
the longest visit 17.9 s before, 13.9 s after. Over 360 s in `FreeTimeTests` the free share
of that music is 0.148 and 0.112 after.

**What moved.** `FreeTimeTests.theFreeLooksAndTheCellsKeepToTheirBands` held every
generated track's free share to 15 to 35%; its hard track now reads sharp and takes the
lowered band, so the test holds each run to the band times the factor its aims ended at
(`FreeTime.visits.aimScale`): exactly the old band where the rule doesn't hold (the ambient
and the pattern tracks), a little under it on the drops track (aims × 0.92). The bound itself
is unchanged.

## Tests

`SoftVisitsTests` (Choreography): the cap falls with the sharpness and nothing changes under
its start (mutation: the cap not read from the reach fails); a free look and the sheets seen
from inside count toward a visit, which is over half a bar before its cap (mutation: the
sheets' camera not read fails); sharp music aims lower and weighs a free look less (mutation:
the aims not scaled fails); a free look's focal shell is whole on sharp music (mutation: the
sharpness not read in the depth fails); a visit waits out a rest and 2 bars after it
(mutation: the rest not read fails); over three minutes of generated hard music the
director keeps soft visits within a bar of their cap on 8 of 10 seeds, and ambient music
never takes the rule (mutation: the bar's end of a visit in `DirectorBeats` taken out fails).

## Alternatives considered

- **Taking the free looks out of a sharp track's cast.** The short visits are the contrast
  the owner keeps the soft looks for; the cast's draw stays one per track.
- **A rule of its own for sparseness.** The focal shell's sharpness already weighs the
  onsets; a second reading would be a second copy of the same fact.

## Amended 2026-12-17: the cap covers every look the director can pick

A cast for each track went off by default (ADR 0271). With it off the director picks from every
formation, and on three-minute hard music only 4 of 10 seeds kept every soft visit within a bar
of the cap (8 with the cast). Three gaps, each closed:

- A pick made after a soft visit held half its cap (`SoftVisits.isSpent`) weighs every free look
  0, so a cut's or a section's change leaves the soft looks instead of going to another.
- A visit over (`SoftVisits.isOver`) ends a running mingle as a free look's cap does, and passes
  the nine-beat hold of a look (`Director.holdsLook`), which an axis change an instant before had
  restarted: the visit waited up to two bars past its cap.
- While the character is unmeasured a free look weighs `pickWeight` in a pick
  (`LookDirector.unmeasured`), as a hard one weighs 0: a soft look that opens a track holds until
  the music's sharpness is read, 26 s on this music, longer than any cap after it.

`SoftVisitsTests` runs the share test with the cast off and on (at least 8 of 10 seeds asked,
8 off). Mutations seen failing, cast off: the mingle line left out (5 of 10), the hold
line left out (5), the unmeasured weight left out (7), `isSpent` always false (7). Seeds 4
and 8 of the generated music still run past: a soft opening, held until the music is read, and a
cells look a bar late.
