# 0437. A bass return

- **Date:** 2026-12-17
- **Status:** accepted; the design decided by its builder for the owner to overrule
- **Amends:** [0274](0274-understanding-a-track.md) (a moment of the deep map's),
  [0413](0413-harder-kicks-after-a-drop.md) (the kick's lift after a drop)

## Context

The owner, 2026-12-17, on Ed Rush & Optical's "Chubrub" at 0:50.9: "didn't properly detect
this first drop". The map has a section boundary at 49.2 s and classes the section main, so
the director changed the look there and fired nothing; its one drop is at 71.3 s. What is
heard at 49.4 s is the bass and the beat coming back after about 11 s with a thinned-out low
end: the low band steps 0.23 of full scale within 0.1 s, the level 0.07, while the onsets fall,
so the intensity mix `SectionFinder`'s drop test reads stays flat. Changing how sections are
classed or how drops are scored would move the corpus's drops, so the moment is read on its
own and answered with a lighter move than a drop's.

## Decision

**A bass return is a moment of the deep map's** (`DeepMap.Moment.Kind.bassReturn`, read by
`BassReturns` in `Analysis` from the map's frames, 10 a second). At a frame, with the low end
the mean of the 2 s after it:

- **Thinned before it:** going back a second at a time, each second's low end is at least
  0.08 under the one after, for 4 s or more. The step is measured from the last 8 s of that
  stretch at most.
- **The step:** the low end rises at least 0.15 (about 4 dB) and the level at least 0.05
  (1.5 dB), and the level of the stretch is heard, not a rest.
- **Within a second, and held:** the second before the frame holds no more than a quarter of
  the step, the half second after it and the second second after it each at least three
  quarters. A swell over bars, or one loud low note that rings away, is none.
- **A return:** within 30 s before the stretch, some 2 s had a low end as full as after the
  step. The bass entering for the first time is the music starting.
- **To the track's usual bass:** the low end after the step reaches the median of the track's
  heard 2 s stretches, less 0.05. A kick pattern changing in an outro over a thin low end
  isn't one.
- **On a beat grid only,** as a riser and a fake drop are: without a steady beat the same
  step is a forte after a soft passage, which Beethoven's quartet plays every minute.
- **Not a drop's:** none within a bar of a drop of the map's own sections (its reading's hit
  or its start), and none with a drop's hit inside its thinned stretch.
- Steps within a second are one, the largest; and one per 4 s. It is placed on the grid's beat
  nearest the step, sure from a step of 0.15 to one of 0.30.

The onsets don't enter: they fall at Chubrub's return, where the beat comes back simpler, and
rise at others. The values come from the corpus (below), with no change to the sections or
the drops. The analysis revision goes to 5; the stored shape gains only the moment's kind, so
the maps of revision 4 still decode and stand in until the new ones are made (ADR 0436).

**The director answers it on its beat with the kick's own forces** (`BassReturnAnswer.swift`).
The score plans each return of the deep map, none within a bar of a planned event or a fake
drop, sized 0.35 to 0.7 by how sure it is, so it is answered on its beat, not a heard moment
late. No build leads into it. On its beat: the kick's wave fires, and the kick's floor and its
forces are lifted as after a drop's burst (`AfterDrop`, ADR 0413) by the return's size times
Bass Return (a new lever, 1 by default) and one less the calm, falling to nothing over 8 beats;
the light is lifted by a quarter of that share, eased in over half a beat. No burst, no release,
no camera move: no camera move answers a hit, and the kick's push is the answer that moves each
particle its own way (rule 17). A return within `CameraCuts.afterBurstBeats` of a burst or comet
answers nothing (rule 8). A drop's floor starts at its size where drops matter, up to 1; a
return's at most 0.7, for half as long. The return's wave is a kick's, so Kick Throw throws the
flock by it (ADR 0438), and Lone Kick's floor stands under it as under any kick; with its floor
under the drop's, it is thrown no harder than the drop's first kicks.

Rejected: classing the section a drop (moves the corpus's drops and fires a burst, the move the
owner reads as a drop's, at every such return); a burst of its own at a smaller size (a burst is
a scatter of the whole flock, the rigid move the owner rejected); a camera push (no camera move
answers a hit); a build into it over its last 4 beats, to half its size, as into a drop. Built
first, that build gathered Chubrub's open strands into a fogged ball and pushed the camera in
before the bass came back: at 2 million particles the lit edge p99 fell from 0.204 to 0.171 and
fog rose from 0 to 0.052, and it held the camera's cuts, which moved Chubrub's and Josh Wink's
cuts a minute.

## The corpus

Read from the 42 tracks' cached maps (CPU only), then confirmed by the analysis itself in the
corpus timeline after the change. Every step the tests above pass before the last three filters,
on the 23 tracks with a grid; the verdict is from the reading sheets' spectrogram (the sub band
under 50 Hz), the sections and the drops nearby.

| Track | Time | Step | Thinned | Kept | Verdict |
|---|---|---|---|---|---|
| 06 Caspa, Louder | 192.4 | 0.36 | 4 s | no: a drop within a bar | the drop's |
| 17 Josh Wink | 167.7 | 0.22 | 46 s | no: a drop within a bar | the drop's |
| 17 Josh Wink | 198.2 | 0.26 | 4 s | no: a drop within a bar | the drop's |
| 17 Josh Wink | 407.9 | 0.17 | 4 s | yes | true: kick and bass out two bars inside drop 3 |
| 17 Josh Wink | 430.7 | 0.18 | 4 s | yes | true: the same, a bar later in the phrase |
| 18 Goldie | 74.5 | 0.15 | 8 s | no: a drop within a bar | the drop's |
| 18 Goldie | 181.1 | 0.16 | 5 s | yes | true: the sub back after the breakdown |
| 18 Goldie | 201.0 | 0.16 | 4 s | no: under the usual bass | the beat back after a gap, its bass thin; a miss at worst |
| 18 Goldie | 314.5 | 0.16 | 9 s | no: a drop within a bar | the drop's |
| 22 Burial | 112.1 | 0.22 | 14 s | no: a drop within a bar | the drop's |
| 23 Mystery Machine | 317.3 | 0.17 | 22 s | no: a drop within a bar | the drop's |
| 23 Mystery Machine | 435.8 | 0.20 | 5 s | no: under the usual bass | false: the outro's breakbeat, no bass |
| 24 Daft Punk | 63.4 | 0.27 | 4 s | yes | true: the bass back after the 1:00 cut |
| 24 Daft Punk | 94.6 | 0.51 | 4 s | yes | true: after the 1:29 gap |
| 24 Daft Punk | 258.7 | 0.25 | 117 s | yes | true: the bass back after the long breakdown |
| 24 Daft Punk | 289.9 | 0.54 | 4 s | yes; the director defers to arrival #1 | true: after the 4:44 gap |
| 27 Chubrub | 49.4 | 0.17 | 10 s | yes | true: the owner's note |
| 30 Ed Rush, Wormhole | 90.5, 246.3 | 0.48, 0.41 | 28 s, 9 s | no: a drop within a bar | the drops' |
| 32 Genos Pimp Suite | 22.9 | 0.18 | 4 s | yes | true: the sub back after a 4 s dip, 8 s into the drop |
| 33 Love Hurts | 57.5 | 0.22 | 5 s | no: under the usual bass | not judged; its low end after is 0.40 against a usual 0.61 |
| 34 Bushido | 137.4, 219.7 | 0.76, 0.49 | 28 s, 27 s | no: a drop within a bar | the drops' |
| 34 Bushido | 224.4 | 0.38 | 32 s | no: a drop inside its stretch | the drop's bass filling in |
| 34 Bushido | 231.3 | 0.28 | 4 s | yes | true: the sub back after the dip inside drop 3 |
| 36 Vapourspace, Steam | 329.3 | 0.22 | 17 s | no: a drop within a bar | the drop's |

Ten kept on six tracks, every one a return by the sheets; Daft Punk's 4:49 is within a bar of a
planned arrival, so the director answers nine. None on 39 to 43. Without the grid the same
tests keep 16 on tracks with no grid: Beethoven op. 74 eight, the presto two, Miles Davis two,
Harry Hunt two, Black Dog one, Nirvana unplugged one (Vapourspace "Breathe" fails the usual
bass): their fortes and entries are the same step in the low band, so only the grid separates
them, as it does a riser from a crescendo. The rule finds the corpus's drops' own steps too
(06, 17, 18, 22, 23, 30, 34, 36), which the drops keep.

The drops: every map section of kind drop, every drop's reading (its hit, its fake) and every
burst the director fires for a drop are the same before and after on all 42 tracks (timeline at
the phase branch and at this change). The scorecard moved
only in pumps a second, where a return's wave is one more kick's: Goldie 1.565 to 1.570, Daft
Punk 0.954 to 0.960.

The picture, on mbp2021 at 2 million particles, Chubrub from 1 s before the return to 2 s
after: lit edge p99 0.204 without the answer and 0.204 with it (0.2044, 0.2036), fog 0 in
both; the frames before the return are the same. The answer is small at Chubrub's size, 0.39.
In the rigidity measure at 300,000 particles the answer's own motion against Bass Return 0 is
affine 0.00 for its first 67 ms (the kick's wave and throw), up to 0.18 at 400 ms, when the
next kicks are pushed harder; Chubrub's own kicks of the same size (director kick 0.41 at
86.3 s and 0.32 at 100 s) reach 0.23 and 0.48, so the answer is no more rigid than a kick.

## Consequences

- The owner judges Chubrub at 0:49 and the other returns in motion; Bass Return 0 switches
  the answer off for the comparison.
- Most returns the corpus has are inside drum and bass and house tracks with drops already;
  a track with none (Daft Punk) gets its returns where its arrivals aren't.
