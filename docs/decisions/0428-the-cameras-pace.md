# 0428. The camera's pace

- **Date:** 2026-12-16
- **Status:** accepted; amends [0256](0256-360-camera-rhythmic-cuts-and-framing.md),
  [0343](0343-the-cameras-score.md) and [0365](0365-the-build-backbeat-and-riff-rows.md)

## Context

Phase 99, item 23, part 4. On a dubstep track's first seconds (Caspa's remix of "Bushido", at
0:18) the owner wrote: "too many quick camera transitions for the beginning of a song that is
leading to a big drop. it would be better to use a series of smooth short-medium camera
transitions to move". The hard tier (ADR 0256) draws a sequence of jumps on a phrase's
downbeat at half the cut rate, on a section's start at the whole rate, and the camera's score
(ADR 0343) holds an opening back only to the full size, not to fewer cuts. The build before a
planned drop counts back with jumps whose gaps halve (ADR 0365), up to 14 cuts in its last 8
bars. On the corpus's three hard tracks with an early drop the opening cut 27 to 32 times a
minute and made no eased move at all.

On a techno track (Vapourspace, "Steam", at 4:26) the owner wrote: "i like sometimes being able
to spend more time on a interesting moment, like this, without shifting or changing camera
again. this works especially well after the camera did do a big series of jumps. then, on an
interesting shape (interesting here means we see well defined hard edges and unique angles) we
get a chance to dwell on it and observe". After a sequence the camera rests a beat for each
cut it made (ADR 0256), 2 to 4 beats after most, and the look changes as it would.

## Decision

**An opening that leads to a drop is filmed in smooth moves** (`OpeningMoves`, Choreography).
The opening runs from the track's start to the first drop its map plans (a ranked drop, not a
fake), or to the start of the silent stop that drop hits out of; a track with no map, or a map
with no drop, has none, so live direction and calm maps are as before. In it:

- **The hard tier draws a sequence at a quarter of its rate, and the shortest**: 16 beats,
  at most 4 or 5 cuts at a bar's pace.
- **Eased moves take the place of cuts**: where no sequence runs, the camera makes a
  rotation to a view of the shape (`startRotation`), or with none a gentle turn, over one or
  two bars drawn (short or medium), on a bar line once it has held 2 bars since the last.
  They replace a section's quick tween (0.35 to 0.75 s) and the medium tier's jump at a
  section's start. Each ends by the opening's end with a beat to spare, so none turns in a
  stop's silence (`DirectorDropTests.aDropAfterASilentRestWaitsForTheMusic` caught the first
  version, whose two-bar moves ran into it). Their draws come from a stream of their own, so
  the cuts' streams don't depend on how many moves the opening made.
- **The build before the first drop counts back in eased moves**: on the row's jumps a bar
  apart (24, 20 and 16 beats before the drop) the camera eases along the line of sight over a
  bar, in to `buildIn` and back out by turns as the jumps would; its last 3 bars, where the
  jumps come closer, hold while the build's push (ADR 0318) closes in. Later builds count back
  in jumps as before.

**After a run of cuts, a stay** (`CameraStay`, Choreography). A sequence that ends with 10
cuts or more in its last 8 bars, more than one a bar, starts a stay of 8 bars: nothing cuts,
no sequence or move starts (the stay is waited out as rule 8's moments are), and the
look holds against the changes that come on a phrase or a bar (`onBeat`: the free flock's
band, a soft visit's end, a change within a section); a mapped section's start, a burst and a
takeover's end still change it. The stay is on a
shape with a hard edge (`CameraStay.hasEdge`: `LookShape.formed` over 0, not soft as
`SoftVisits` defines it, not seen from inside, not the tunnel): on a look without one it
waits up to 2 bars, and on the first bar's downbeat the director changes to one of the cast's
formations that has one, seen from outside (`Director.changeForStay`), then counts its 8 bars
from it; with none to give it holds the camera the rest of its bars. A look still new or
mingling can't change yet (`holdsLook`, ADR 0275's mingle), so while one shows the wait
counts nothing: after a drop's burst the stay runs about 10 bars in all. A build ends a stay,
as it is the exception to rule 8's hold: it counts back to a planned drop (ADR 0365's tests in
`CameraLeadTests`, whose hard music runs a sequence before the build, caught the first
version, in which the stay held the build's jumps back).

With the formation fixed from the panel, a stay holds the camera only, not the look. The
formation stays anyway, so the hold only skipped the changes of the look's other axes, and
every later draw turned with them. The `.soak` test `hardTechnoStaysTightWithoutCollapsing`
caught it (`--changed` skips soak tests): with the sphere fixed, a stay at 61 s skipped two
changes. The run then drew a ring of 7 orbs, where it had drawn a solid 8, and the ring's pull
held the flock under the clump line late in three sections. A sixth of its samples were
collapsed (0.147 on mbp2021, against under a tenth). With the hold off under a fixed formation,
all 22 cases pass again. The stay adds no pull of its own; it changed which look the test's
seed reached.

The count and the window come from the corpus's sequences (the survey's director logs of 17,
30, 34 and 36): a creep or a 16-beat sequence makes 2 to 4 cuts in 8 bars, a 32-beat sequence
at a bar's pace and the fills 7 or 8, and the builds, the nudge-and-flips and the busiest fills
10 to 17. Ten takes the last group only, the "big series of jumps"; eight would stay after
nearly every long sequence. A stay begins where the sequence ends, so it follows the run
rather than cutting it short. Most runs are builds, so most stays follow a drop's burst: the
camera holds while the bass pushes the flock harder (ADR 0413).

Nothing here answers a hit: the moves fall on bar lines between events, as the rotations of the
medium tier do, no kick, snare or drop starts one, and a stay only takes moves away. A drop's
own move (`DropMoves`) is not the camera's cuts and keeps its course.

## Evidence

The director's survey (`./scripts/visualizer-corpus survey`, cached features, no GPU), before
and after both rules: the opening's length (to the first drop's burst), its cuts and eased
moves a minute, the most cuts in any 8 bars over the whole track, the track's cuts, and the
stays, their count and mean length. A stay's length counts its wait.

| track | opening | cuts a minute | moves a minute | most cuts in 8 bars | cuts | stays |
|---|---|---|---|---|---|---|
| 06 caspa, louder (dubstep) | 55 s | 0 → 0 | 1.1 → 1.1 | 0 → 0 | 0 → 0 | 0 → 0 |
| 17 josh wink (acid techno) | 30 s | 31.7 → 0 | 0 → 5.9 | 16 → 12 | 97 → 101 | 0 → 2, 21.4 s |
| 18 goldie (drum and bass) | 75 s | 0 → 0 | 0.8 → 0.8 | 1 → 1 | 1 → 1 | 0 → 0 |
| 30 ed rush, wormhole (drum and bass) | 21 s | 28.3 → 0 | 0 → 8.5 | 15 → 14 | 83 → 69 | 0 → 2, 17.6 s |
| 34 caspa, bushido (dubstep) | 55 s | 27.2 → 4.4 | 1.1 → 7.6 | 17 → 17 | 93 → 76 | 0 → 3, 17.6 s |
| 36 vapourspace, steam (techno) | 208 s | 4.6 → 1.2 | 2.3 → 6.9 | 11 → 10 | 55 → 32 | 0 → 1, 22.2 s |
| 05 harry hunt (solo piano) | no drop | – | – | 0 → 0 | 0 → 0 | 0 → 0 |
| 15 miles davis (jazz) | no drop | – | – | 0 → 0 | 0 → 0 | 0 → 0 |

06 and 18 have maps with no steady beat: their camera is in the medium and calm tiers, which
cut little in an opening already, and their surveys are unchanged, as are the calm tracks'.
Bushido keeps one short sequence (4 cuts at 0:14); its build before the first drop eases
where it cut 14 times. Its three stays follow the runs into drops #1 and #3 and a busy
jumpEase; each waits out the look the burst brought in, then holds 8 bars. The most cuts in 8
bars is the run itself, which a stay follows, so it barely moves; the stays show in the
track's cuts. Josh Wink's cuts rise by 4: its sequences after the opening draw differently.

## Tests

`OpeningMovesTests` (Choreography, under a tenth of a second): over 16 seeds of hard music at
the rate of 1, every seed's first section starts a sequence on its first beat and in an opening
at most half do, each cutting within 16 beats, and where none starts the camera eases on bar
lines, at least one move every four bars (mutations: the rate not scaled, the length not held
to the shortest, the move not made, each fails); an opening's build eases on the beats 24, 20
and 16 before the drop, cuts nothing and moves nothing in its last bars (mutation: the build's
jumps not eased in an opening fails); a move ends by the opening's end, a beat to spare
(mutation: the opening's end not read fails); the opening ends at the map's first planned
drop, or at the start of the stop it hits out of, and a map with no drop, no map or no
position has none (mutations: the drop not read, the stop not read, each fails). No existing
test changed: the director's generated tracks have no map, and the mapped ones that reach a
drop keep their outcomes.

`CameraStayTests` (Choreography, about a second): ten cuts in 8 bars make a run and nine don't,
and a stay holds 8 bars, waiting up to 2 for an edge and counting from it (mutations: the run's
count not read, the edge not waited for, each fails); a shape from outside has an edge, a free
look, any look from inside and the tunnel don't; over 256 beats of hard music on 8 seeds no
cut and no new move comes in a stay, of which there are at least 4 (mutation: the stay not
waited out as rule 8's moments are fails); the director on the test pattern, a stay begun on
a look without an edge 40 s in, changes to a look with one on a bar's downbeat within three
bars on most of 6 seeds, and no change for the share comes while a stay holds (mutation: the
look not changed for the stay fails); with the sphere fixed, hard music shows the same looks at
the same times whether or not a stay begins 58 s in (mutation: the look held under a fixed
formation fails); and `CameraLeadTests`' build tests fail with the build not ending a stay. One test changed: `LookMingleTests.aHardPhraseMinglesAlikeAfterASeek`
plays a hard map through from 6 s and from a seek to 56 s and asks that the phrase at 58.4 s
change alike; played through, the cuts before it make a run, and the stay holds that change.
The test already pins the look's age on each step to keep what was played out of it; it now
clears the stay on each step too. What it checks, the change's place on the map's grid,
is as before.

The corpus runs (`CorpusRun.eachTrack`) put each track on an operation queue's thread, 512
KB, where a debug build's director overflowed its stack on the survey's 8 tracks once the stay
was in (SIGBUS, as in ADR 0288). Each track now runs on a thread of its own with 8 MB, as the
app's frames do.

## Alternatives considered

- **An opening without a map, until the first drop heard on a track whose drops matter.** On
  live direction nothing says a drop is coming, and a techno track whose drop is never heard
  would stay in its opening; the owner's note was on a mapped track.
- **A stay that cuts a run short**, starting at its tenth cut. The run is the sequence the
  score drew; its end is where the camera would rest anyway.
- **A stay on the look the run ended on, whatever it is.** The owner asked for a shape with
  hard edges; a soft look's stay is the haze item 23's first part took time away from.
- **The opening's patterns in the camera's score** (only `.everyFourBeats` there already). A
  plan changes the pattern of a sequence once it starts, not how often one starts nor the
  build's count-back.

## Amendment, 2026-12-22: an opening's moves and the drop's preparation (plan entry 20)

An opening's move ended by the opening's end, the drop itself, so it could turn through the bars
that prepare it. It goes through `CameraPace.fitted` now, as the paced moves do (ADR 0446): it
ends on the last beat before the preparation, no shorter than the bar that is the shortest an
opening draws (Camera Pace, 4 s, would leave most of them out), or doesn't start. The moves
aren't lengthened to the pace. The build's own eased count-back, which belongs in those bars, is
as it was, and at Camera Pace 0 so are the moves.
