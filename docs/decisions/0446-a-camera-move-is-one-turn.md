# 0446. A camera move is one turn

- **Date:** 2026-12-18
- **Status:** accepted; the glide's and the pace's values decided by their builder for the owner
  to overrule
- **Amends:** [0315](0315-the-cameras-one-rig.md) (the rig's view follows a spring),
  [0256](0256-360-camera-rhythmic-cuts-and-framing.md) and
  [0317](0317-the-cameras-tiers.md) (ordinary moves last at least Camera Pace)

## Context

Phase 99, item 15, from item 23's round 4. The owner, twice on Plastikman's remix of System 7's
"Alphawave" (139.5 BPM, medium tier): "sometimes when the camera moves it almost feels like a
jerkiness in between, like its two quick movements instead of one fluid. make sure camera
movements are smooth and natural and intentional. often i prefer a bit of a slower camera move
(2-10 secomds, rather than 1-2)", and at 7:00 "that was the two-step camera stutter thing again
that i dont like. one smooth fluid motion, no in-between jerk".

**What the snapshots say.** Both look lines read `mingle ... 0.86 s`, but at progress 1: the
mingle had ended, 12.9 s (1:38) and 33.1 s (7:00) before the frame (`since`), so it was not the
move the owner saw. Its 0.86 s is two beats: a comeback's cap on every change of look
(`Director.comebackLookBeats`, which `LookDirector.step`'s `fastest` applies after
`LookEase.floored`). A mingle does take ADR 0439's floor; a comeback's change takes neither
the floor nor the mingle's length. Both frames: medium tier, no tween, sequence or stutter
running, the move layer off the orbit by 0.6 and 1.7 rad, so a move had just ended.

**Frame time.** The frame journal's dumps 4 s before 1:38 and 3 s before 7:00 show the GPU at
10 to 12 ms a frame (2 million particles, thinning 4, lattice), so the picture ran at 60 frames
a second on a 120 Hz display (58 of 240 frames "dropped" at 7:00 is that cadence), with a frame
of 22 to 28 ms every half second or so. A long frame in a move is a stop and a jump; it can add
to a step but is not its cause: the director alone, below, makes two-steps on its own clock.
The perf work is not this slice.

**A harness.** `CameraStepsMeasure` (`VISUALIZER_CAMERA_STEPS`, no GPU) steps the director over
a corpus track's cached features at 120 frames a second, and the pose through a rig as
`DirectorTimeline` does (no floor; the form's body followed as the renderer follows it), with a
second rig fed no move layer. Over nine hard tracks, 111 to 140 BPM (01, 06, 10, 17, 25, 34, 36,
37, 43; 62.4 minutes), a scan counts a two-step where the view's turning speed, smoothed over
7 frames, has two peaks within 1.5 s, each 0.08 rad/s over the dip between and the dip under
0.7 of the lower, with no cut between, and names the events from a second before. 79 two-steps,
1.27 a minute; in the medium tier 9.

**The hypotheses, with what the scan found:**

- **The formation's framing (not in the list, the largest).** 40 of 79. `CameraFraming.apply`
  biases the way toward a pole of the shape's axis (columns, rings, the organic forms' planes
  and pillars) with a weight that fades to 0 across the taper band at the equator and at the
  pole, the nearer pole changing at the equator. A move or the orbit carrying the way across
  the band swings the view from one bias through none to the other: on track 25 at 126.1 s a
  tween turning 1.5 rad/s turned the view at 5.1, then 3.1, then 4.3 rad/s within 0.25 s. 11 of
  the 40 had no move running: the orbit alone. Each part is continuous; the sum isn't one move.
- **(c) A move chained to another.** 27 of 79 (8 of them with the framing). The tween already
  starts at the speed of the one it cuts in on (rule 4), so no velocity jumps; but a move that
  starts as the last comes to rest, a sequence's eased steps every two beats (creep, jumpEase)
  or a return after a run of cuts followed by a rotation, stops between them. 14 of them are the
  creep pattern turning back the way it came: a reversal, two moves by nature.
- **(a) A change of look under a move.** 17 of 79 near a change of look; with the framing
  counted apart, 6 had a look's change as their only event. A section's or a share's change
  eases the look's framing over its own length while the camera's move runs over another.
- **(b) The mingle's length.** Not the cause at either snapshot (above). The comeback's two-beat
  cap is recorded here for the look's own slice; it is not changed.
- **(d) A hit.** No camera move answers a hit: nothing in `CameraCuts` reads a kick or a snare
  (ADR 0373); the beat's punch on the field of view is `cameraPunch` × the low orb's beat, 0 at
  the panel's default and so 0 at every orchestrated factor.
- **(e) Dropped frames.** Above: present at both snapshots, GPU-bound, a perf slice's.

## Decision

**The view glides** (`CameraGlide`, Camera Glide 0.3 s, a camera row). The rig's view follows
the way its parts give (orbit, look, move layer, framing, flow) through a critically damped
spring with that time constant, in the closed form, so a long frame neither overshoots nor
diverges. A new way partway through a turn blends from the view's way and speed; a framing's
swing and the move under it become one turn; a move that starts as another ends doesn't stop
the view. A cut takes its view whole, as does a rig that has shown nothing (a test that sets
the orbit). The turn ceiling (ADR 0315) still applies after. At 0 the view takes the way at
once, which is the old path.

**Ordinary moves last at least Camera Pace** (`CameraPace`, 4 s, a camera row the director
directs): a section's gentle turn (0.35 to 0.75 s on music that isn't calm), the return after a
run of cuts (0.55 s) and the medium tier's phrase rotation (8 beats), each still arriving on a
beat, to 10 s at most. The row: calm 1.5 to 2.5 times the panel's (6 to 10 s), hard 0.6 to 1
(2.4 to 4 s), a breakdown +0.5, the character in full; it is appended to the orchestrator's
table so the older rows keep their phases. Kept as they are: cuts, a drop's move
(`DropMoves`), an opening's moves (ADR 0428, which end by the opening's end), a build's eased
count-back, a sequence's beat-locked steps and the riff's turns, and the calm path. At 0 each
move keeps its own length.

## Consequences

Measured with the harness, same tracks and seeds; the levers apart and together:

| run | two-steps | a minute | medium tier | from the framing | chained |
|---|---|---|---|---|---|
| before (and at Glide 0, Pace 0) | 79 | 1.27 | 9 | 40 | 27 |
| Camera Glide 0.3 only | 24 | 0.38 | 0 | 1 | 17 |
| Camera Pace 4 only | 70 | 1.12 | 9 | 34 | 17 |
| both, the defaults | 17 | 0.27 | 0 | 0 | 14 |

What is left is 14 of the creep pattern's reversals, beat-locked on hard music, and 3 others.
At both levers' old values the nine tracks' rows are byte for byte the ones before.

The ordinary moves' lengths, p10 / median / p90: 0.47 / 2.77 / 4.00 s before, 2.15 / 3.78 /
4.32 s after; a sequence's eased steps 0.86 / 0.96 / 1.91 s before and after. Calm music's path
is not a tween and doesn't count here.

The glide lags a move by about twice its time constant: a move that arrives on a beat comes to
rest about 0.6 s after it. The cuts are unchanged and still land on their beats.

**Cuts a minute** over the nine tracks: 7.16 before, 8.38 after, all of it on two tracks (25:
5.1 to 14.7, 36: 5.5 to 4.5); the glide moves no cut. The cause is older than this slice: an
opening's move (`CameraCuts.openingMove`) draws its bars after swapping the streams, so it
draws them from the cuts' stream, against ADR 0428's "their draws come from a stream of their
own". A longer return delays the opening's next move by its hold, the opening makes another
number of moves, and the cuts' later draws move. With that draw put before the swap, both
tracks cut alike with and without the pace (25: 8.5, 36: 5.5 both ways). It changes the picture
at the levers' old values, so it is not done here: it is its own fix.

**Position.** The eye's two-steps by position (260 before, 170 after) are mostly the directed
camera distance's swell, a smooth in and out of 0.2 in a second or two (06 at 64 s), not a
move; not changed here.

## Tests

`CameraGlideTests` (Choreography, about 1.5 s): at Glide 0 and Pace 0 the cuts and a rig over
three seeds of 2 minutes each of medium, hard and calm music give, bit for bit, the prints the
tip before this slice gave (a print of every frame's move and every pose's matrix); a move
across the columns' equator turns the view in two steps at Glide 0, each about ten times the
move's speed, and in one at 0.3 s at under half the peak (mutation: the rig takes the way at
once, fails); two one-second moves in a row are two peaks at 0 and one at 0.3 s (same
mutation, fails); a way that steps without a cut is followed from rest, the first frame under a
tenth of the turn's fastest, and settles (mutation: the spring forgets its speed, fails); a cut
takes its view whole (mutation: the glide follows on a cut, fails); the renderer's inputs read
the lever.

`CameraPaceTests` (Choreography, about 2 s): on medium music, shapes with views and the older
looks, every move outside a sequence lasts the pace less half a beat, where at 0 some last
under 4 s (mutations: the medium tier's rotation not paced, the gentle turn not lengthened,
each fails); no move lasts over 10 s and a beat; on hard music the moves of the first sequence
are the same at a pace of 8 as at 0 (mutation: a pattern's steps paced, fails); the director's
pace on calm music stays above its pace on hard music, and the panel's 0 is 0 (mutation: the
row's factors swapped, fails).

`OrganicShapeTests.aPinnedKernelStepsLoudMusicAsTheRebuiltOne` sets Camera Glide to 0: its
one-unit bound was measured on the view before the glide, and with the glide the pinned and
rebuilt kernels' float difference lands on loud-lit particles, 2 to 4 half-float units on the
mirror and tunnel (a few frames later 1 to 3 with spikes to tens, as at Glide 0).

Otherwise no existing test changed. `DirectorTests.theRigsViewMovesOnlyByACut` names the mutation
"`CameraRig.held` returns `target`", and it passes under that mutation at the tip before this
slice as after (checked at Glide 0, the old path): the 72 s tween its comment describes no
longer crosses the band. Its other checks still hold.

## Not done

- The creep pattern's back-and-forth steps: a reversal is two moves; whether hard music's
  patterns should ease through their views is a question for the owner.
- The GPU time at 2 million particles on the lattice, 10 to 12 ms on this Mac: the perf lane.

## Done after

- **The opening's stream leak** (78eaee7d): an opening's move draws its bars before the swap,
  from its own stream; `OpeningMovesTests.anOpeningsMoveLeavesTheCutsStreamAlone` holds the
  cuts' next draws to those of a run with no move, over 8 seeds.
- **The comeback's change of look**: the cap was two beats on every change while the comeback
  stood over 0.5, applied each frame, so a change already easing sped up when the comeback came
  and a floored change ran under ADR 0439's floor. With Look Ease over 0, a floored change that
  starts in a comeback lasts the floor, set as it starts (`LookEase.comebackLength`), and no
  frame's cap retimes it (`LookEase.comebackCap`); a burst, a drop's move and N keep the two
  beats. At Look Ease 0 every change keeps the old cap.
  `LookEaseTests.aComebacksChangeKeepsTheFloor`.
- **The glide with the director off**: the rig's inputs take Camera Glide 0 with no direction,
  so the panel's camera is the old one (rule 2). `CameraGlideTests.theDirectorOffHasNoGlide`.
- **A paced move and a drop's preparation** (2026-12-22, plan entry 20): a gentle turn, a
  return or a phrase's rotation that would run past where the next drop's preparation starts
  ends on the last beat before it, or doesn't start where that leaves less than the pace
  (`CameraPace.fitted`). A phrase's downbeat on the preparation's first beat, which the eased
  preparation let through, starts none. At Camera Pace 0 as before.
  `CameraPaceTests.aPacedMoveEndsBeforeADropsPreparation`.
