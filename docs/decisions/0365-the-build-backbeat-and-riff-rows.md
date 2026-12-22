# 0365. The build, backbeat and riff rows

- **Date:** 2026-12-14
- **Status:** accepted

## Context

Phase 99, build-order item 15, 99v2c's last rows. ADRs 0319 and 0342 made the camera's patterns
rows of data, drawn by their odds, and left three that need more than the clock's count: the
build (a drop to count back from, and the drop's exception to rule 8), the backbeat (a sure
downbeat's parity) and the riff (a confidence from its driver). The plan: what a pattern locks to
is a lead (rule 12), the kick, the backbeat, the riff or the phrase, the most confident one, never
summed with another. The riff's driver now reports a confidence (`RiffReading.figureConfidence`,
ADR 0261), and the deep map's bars say where a bar starts where they are sure (`SongPlan.Phrases`).

## Decision

**Three rows a lead picks, never drawn.** `CameraPattern` gains a lock (`kick`, `backbeat`, `riff`,
`drop`); the three new rows have odds 0, so every draw takes the row it took before and a track
whose music offers none of the three leads keeps its frames. The director tells the cuts what it
heard of each lead (`CameraCuts.Leads`), and a sequence starting takes the row of the most
confident lead over the kick's (`CameraCuts.lock`):

- **The kick**: four on the floor's confidence, scaled to 0 to 1 (`DrumTracker.kickTrust`). Its
  rows are the drawn ones, and the plan's.
- **The backbeat**: the deep map's downbeat confidence where its bars are sure, from
  `Phrases.leastDownbeat` (0.3), times one less the bars' half-time feel, since a half-time snare
  falls on the bar's third beat, not on 2 and 4. Offered only where a bar is four of the
  pattern's beats (a clock folded by two counts eight) or two (below), on a beat the fold lands on, and only with
  a map: "a sure downbeat only", the plan's answer to the research's question 3. Its row,
  `[rest, jump, rest, jump]`, counts from the sure bar's beat the sequence starts on
  (`Count.barStart`), the one bar-position claim a row makes.
- **The riff**: its figure's confidence, the lead voice's measure, from `TrackerRun.leading`
  (0.5). Its row moves on a beat after each change of the figure (the tracker
  hears it within the beat), an arrival to a view over the beats to the next change less that
  beat, so it arrives as the next change sounds: on a riff changing every 4 beats the camera turns
  with the cycle. On medium music, where the riff leads, the same turns replace the rotations on
  the phrase's downbeats, so the medium tier follows it too; it still never jumps there.

A plan that holds still holds, and a plan's fill still takes a section's last phrase: the lead
replaces only the pattern a sequence would take.

**The build counts back from the drop.** While the score prepares for a planned drop
(`SongPlan.Step.toDrop`), hard music's camera runs the build's sequence: it starts on the first
step of the preparation, drawing nothing, and on each pattern's beat plays the row's step that
many beats before the drop. The form `[jump] [jump, jump on 3] [a jump a beat] [8ths, 8ths, 8ths,
hold]` ends on the beat before the drop, and a longer build repeats its first bar: the gaps halve,
4 beats, 2, 1 and a half, and the last beat holds. The 8ths are a second jump half a pattern's beat
after the first, placed in the frame that contains it.

**The build's jumps cut along the line of sight**, in to 0.8 of the distance the build started
from and back out by turns (`CameraCuts.buildIn`), the last before the hold out, so the cuts
pump the frame toward the drop while the camera keeps its way. The first version landed them on
shots, as the other rows do: the build's rise (ADR 0325) lifts the gathered flock along the
camera's up, and with the up turning on every cut it climbed 0.059 where
`FlockEventsTests.aBuildsRiseGathersTheStoredFlock` asks over 0.107. Along the line of sight the
up stays.

**It holds on the rest.** While the music is silent (the level heard this frame, not
the director's eased one, under `SongCues.silentLevel`) it moves nothing: the plan's "a hold on the rest", and
`DirectorDropTests.aDropAfterASilentRestWaitsForTheMusic`, where the camera must not move in the
silence before a drop.

This sequence is the one exception to rule 8's hold while the flock gathers
(`CameraCuts.preparing`); a burst, the 8 beats after one, a showing that holds and the tiers still
stop it. It starts without easing back from a sequence it ends and ends on the drop without the
ease back to the front view, so its last shot holds into the drop. A fast clock is folded as the
other rows are.

**Not built from the plan's build row.**

- **The one jump to a far shot with the punch at the drop.** Every planned drop already has its
  move (`DropMove`, 99v-a), and the zoom, the compression, the shatter, the bands and the
  shockwave close the camera in on the flock's mass: a jump out to far on the same frame fights
  them, and `DirectorSurveyTests.theLargestDropIsAnsweredByItsMove` holds the camera under 0.6 of
  the bar before. The drop's own move is the answer; the build hands it the frame.
- **A push that quickens with the riser.** The push across a build is ADR 0344's, linear in the
  preparation; the owner found it too weak to read already, and easing it in would make its first
  half weaker still. The quickening is the jumps' halving gaps.

**A bar of two.** On drum and bass the deep map's bars are counted on the tempo grid (175)
while the director follows the felt one (87.5), so a sure bar is two of the clock's beats. The
first survey offered the backbeat only on bars of four and it fired nowhere: the only hard
tracks with a sure downbeat are Ed Rush's 27 and 28. A bar of two is half the felt bar, its
second beat the felt 2 or 4, so the row's alternate beats still land on the backbeat; its
half-time feel, the snare on the tempo grid's third beat, is that same backbeat, so it doesn't
lower the confidence there.

**Measured** on the corpus survey (`./scripts/visualizer-corpus survey`, the camera's patterns
table, sequences started per track): the build on 01 (2), 17 (5), 23 (2), 25 (1), 27 (1) and 30
(4); the backbeat on 27 (5) and 28 (3); the riff on none. With its figure's confidence the lead
voice's measure, no track's riff reaches 0.5 where the camera moves, as the trackers' corpus
run found (a figure on under 1% of hops): the row is built, tested on generated changes, and
waits on the riff tracker.

## Not done

- The audition keys and their marks file (ADR 0319): they wait on the owner.
- A live backbeat from a snare-confirmed parity without a map.
- The build without a map: the live build (the breakdown's length) has no drop to count back from.

Amended 2026-12-22 (plan entry 20), two of the build row's parts left out above:

- **The far jump at the drop**, for a drop whose move is a cut (`DropMove.cut`), the one move
  that holds no mass for a far camera to fight. On half of them (`DropMoves.farShare`), drawn
  from a stream of its own, on a track that is hard as a whole, the camera jumps out to far
  along the line of sight on the drop's frame, holds there through rule 8's 8 beats, then
  glides back at Camera Pace. The track's hardness, not the tier: out of a breakdown the tier
  is still soft on the drop. The torus knot, read whole, never jumps.
- **The push quickens**: over a build's last 8 beats it closes in by up to 0.1 more of the
  distance (`CameraCuts.quickenPush`), as the square of the way through them times the
  preparation, on top of the linear 0.2, so its first part is no weaker. On a generated
  8-beat build the last bar closes 1.9 times what the bar before does. None on calm music.

Both are off at Camera Cuts 0. The share, the 0.1 and the 8 beats are guesses.
