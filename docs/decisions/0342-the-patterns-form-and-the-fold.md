# 0342. The patterns' form, three rows and the fold

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 15, 99v2c's second part. ADR 0319 made the camera's patterns rows of
one bar each and left creep, the stutter and snap, the fill and tempo folding for next: creep
needs a form over bars, the fill needs the phrase's last bar counted, the stutter needs its steps
on the clock's 8ths, and every row counted the clock's beats however fast the clock counted.

## Decision

**A row's form is laid over the phrase.** `CameraPattern.bars` is a list of bars; the phrase is
cut into as many equal parts as the form has bars, its first bar is the form's first and its last
bar the form's last, whatever the phrase's length (`CameraPattern.Count.formBar`). The director
passes the clock's beat count and the phrase's length (`Moment.beats`, `phraseBeats`); a sequence
keeps where in the phrase it started. A one-bar row repeats on every bar, so the three rows that
existed reproduce their frames: `CameraCutsTests` and `CameraPatternTests` pass unchanged. Which
beat of a bar a step falls on still counts from the sequence's start (ADR 0319): only the form
reads the phrase.

**Three rows.**

- **Creep:** `[jump] [jump, ease on 3] [ease on 1, ease on 3] [ease on 1]`: over the phrase the
  rotations take over from the jumps, the last a 4-beat rotation into the next phrase's jump. The
  eases chain with their speed carried (ADR 0316).
- **Stutter and snap:** `[jump] [jump, stutter, rest, snap]`: in the phrase's second half the
  stutter closes the distance by 0.2 in the stutter move's three steps (`ShotMove.Kind.stutter`,
  1.5 beats) on the 8ths after its beat, each in one frame and none a cut, so the trails smear
  the zoom; each step stays under a tenth of the distance, the most a frame that doesn't cut
  moves the eye by (`DirectorTests.theRigsViewMovesOnlyByACut`). The snap on the fourth beat
  jumps back to the distance it started from, a cut. A step is placed from the beat it started on,
  a frame early at worst, as a jump is (ADR 0316).
- **The fill:** three bars of a jump on the bar and a last that jumps on each beat: 4 jumps on a
  phrase of 4 bars, 8 on one of 8, where the form's last part is the last two bars.

The draws: nudge and flip 0.55, every four beats 0.2, jump and ease 0.1, creep, stutter and snap
and the fill 0.05 each. A draw under 0.75 takes the row it took before.

**A clock that counts fast is folded by twos.** A pattern's beat is at least 0.4 s
(`CameraPattern.shortestBeat`, 150 beats a minute): a clock that counts faster, as one hearing
open hats' 8ths at 76 to 90 does, steps a pattern once every 2, 4 or 8 of its beats, and a
sequence starts only on a bar line of the folded beats. Drum and bass at 174 read on the felt
87 grid isn't folded; read on its tempo grid it is, back to the felt bar. Under 150 nothing
changes, so every track the tests and the corpus stills use keeps its frames.

**Constants, not tuning values.** The fold's 0.4 s is a fact about the clock's misreads, and the
stutter's 0.2 a shape of the move, like the nudge's range; neither is directed, so neither is a
`Tune` value.

## Not done

- Fills of 8ths (more than one jump a beat): a run of jumps without trails is the light question
  99v2b left open.
- A fill on a map's `fill` moment: one in the corpus; the phrase's last bar is the path.
- The build, backbeat and riff rows and the audition keys: as ADR 0319 says.
