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

Nothing here answers a hit: the moves fall on bar lines between events, as the rotations of the
medium tier do, and no kick, snare or drop starts one.

## Evidence

The director's survey (`./scripts/visualizer-corpus survey`, cached features, no GPU), before
and after: the opening's length (to the first drop's burst), its cuts and eased moves a minute,
and the most cuts in any 8 bars over the whole track.

| track | opening | cuts a minute | moves a minute | most cuts in 8 bars |
|---|---|---|---|---|
| 06 caspa, louder (dubstep) | 55 s | 0 → 0 | 1.1 → 1.1 | 0 → 0 |
| 17 josh wink (acid techno) | 30 s | 31.7 → 0 | 0 → 5.9 | 16 → 12 |
| 18 goldie (drum and bass) | 75 s | 0 → 0 | 0.8 → 0.8 | 1 → 1 |
| 30 ed rush, wormhole (drum and bass) | 21 s | 28.3 → 0 | 0 → 8.5 | 15 → 15 |
| 34 caspa, bushido (dubstep) | 55 s | 27.2 → 4.4 | 1.1 → 7.6 | 17 → 17 |
| 36 vapourspace, steam (techno) | 208 s | 4.6 → 1.2 | 2.3 → 6.9 | 11 → 10 |
| 05 harry hunt (solo piano) | no drop | – | – | 0 → 0 |
| 15 miles davis (jazz) | no drop | – | – | 0 → 0 |

06 and 18 have maps with no steady beat: their camera is in the medium and calm tiers, which
cut little in an opening already, and their surveys are unchanged, as are the calm tracks'.
Bushido keeps one short sequence (4 cuts at 0:14); its build before the first drop eases
where it cut 14 times.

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

## Alternatives considered

- **An opening without a map, until the first drop heard on a track whose drops matter.** On
  live direction nothing says a drop is coming, and a techno track whose drop is never heard
  would stay in its opening; the owner's note was on a mapped track.
- **The opening's patterns in the camera's score** (only `.everyFourBeats` there already). A
  plan changes the pattern of a sequence once it starts, not how often one starts nor the
  build's count-back.
