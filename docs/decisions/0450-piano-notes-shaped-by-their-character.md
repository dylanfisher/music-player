# 0450. Piano notes shaped by their character; a bass return that crosses a field

- **Date:** 2026-12-18
- **Status:** accepted; amends [0441](0441-the-pianos-answers-on-the-form.md) and
  [0437](0437-a-bass-return.md)

## Context

The owner, 2026-12-17, late, live: the piano "still seems like it is a consistent linear line
of punches", and the bass return "wasn't super obvious".

## The piano

### Why it read as a row of punches

Read by stepping the director over the cached features, 30 s each at the default: Emahoy
(35) from 20 s, Onttola (41) from 20 s, Perälä (42) from 50 s and Kotilainen (40) from 80 s.

- **The places were a line.** Each note's answer sat at its key's place on `PitchMap`'s
  diagonal. The second principal axis held 0.000 to 0.012 of the places' variance: a phrase
  marched along one line.
- **Most notes were one kind.** ADR 0441 left the free looks the press and the glint, and the
  director's looks there are common: Emahoy's notes were 240 presses of 287, Kotilainen's 406
  of 406, Perälä's 235 of 278. The kind came from the look's turn, whatever the note.
- **Every answer was about one size.** The size took 0.7 to 1 of the glint's by the note's
  strength, and each kind's push is the same out and back on every note.

### Decision

With Piano Answers above 0, the director shapes each note (`PianoFormNotes.swift`):

- **Its place:** its place on the diagonal with x and y each drawn on its own, from the
  whole of it to 0.3 of it the other way, from a stream of its own (the track's seed
  `^ 0x045051A3`), inside the box the diagonal place spans from the frame's middle (at least
  0.12 by 0.08 of the half width and height). Low keys still lean lower and to the left. A
  free draw of 0.4 of the half width around half the diagonal place, built first, put a high
  key's answer off a small body into the dark (`SwimmersFeelTests`: no particle within the
  glint's reach); the box keeps each place where the body was reached before. A chord's
  notes sit within 0.05 of its first, so their answers merge into one larger shape. The
  second axis now holds 0.16 to 0.25 of the places' variance on the four passages.
- **Its kind, by its character:** a chord (two or more new keys at once, or notes within
  35 ms) swells; a soft note (struck under 0.25) swells; a loud note (0.7 or more) with no
  note in the 0.35 s before it punches, runs on the helix, or glints on a free look; any
  other takes the look's turn as before. The swell is allowed on every formation for this,
  where ADR 0441 drew it only on surfaces: the owner's live note outranks that stills
  measure. A held draw (`pinned`, the measures' and the wiring tests') keeps the look's turn
  for every note, at its diagonal place and its glint's size, as ADR 0441 measured each kind.
  On the four passages two to four kinds now come, and a note takes the
  last note's kind about half the time, where nearly every note was a press.
- **On the cells, the pulse** (2026-12-19): the owner's note on Perälä's cells, "the
  branches of this cellurlar shape could get pulsed or pushed or light up". There a chord, a
  soft note and a loud note on its own each pulse the branches (`PianoForm.branching`,
  ADR 0441's table); any other note takes the look's press and glint in turn. The look's own
  kinds on the cells stay the press and the glint, so its draw, and every other formation's
  answers, are as before. Piano Answers 0, and a held press on the cells, give every particle's
  position and light the build before gave. `aPulseRunsOutOverTheCellsBranches` (32k): the
  ring moves the branches near the place 0.012 at 0.1 s and those 0.22 to 0.32 out 0.010 at
  0.4 s, the far flock 0.0001, affine 0.001. The 500k strips on Beethoven's Op. 74 at 59 s
  and 199 s, the cells pinned, Piano Answers 0 against 1 (`PianoFormStrips`,
  `VISUALIZER_PIANO_FORM_AT`): before, the glints bore dark holes through the web at the
  notes' places; after, there are none, and small lit lumps swell along the branches' edge
  at each note and settle. The ring itself is barely seen at that size; the owner judges it
  live.
- **Its size:** 0.4 to 1.05 of the glint's by its strength, in place of 0.7 to 1. Wider
  downward only: at 1.5 a punch threw its plume past where its widening pull reaches, and
  the plume stayed out (`aSwellOrAPunchMovesTheSurfaceOutAndBack`).

The places and sizes go to the renderer in `PianoForm.Lanes` (`offsets`, `scales`), applied
to the glints where it places the notes, so `Direction.glints` is the same with the lever at
0 or 1. At Piano Answers 0 the lanes are the glints' and the renderer leaves the glints as
they are. No change to the steer kernel.

## The bass return

### Why it was faint

At Chubrub's return (49.4 s) the director changes the look at the section boundary 0.2 s
before, to the ribbons, a field form. The kick's throw gives way to a field's stream by the
field's share (ADR 0438), 1 there, so the return's lifted kick came to almost nothing but the
wave's ring: the throw's lane on the return's beat was 0.02 against 6.7 on a kick two seconds
later. The floor of 0.39 sat under kicks already near it, and the force lift was 1.2 times.

### Decision

After a return the kick's throw, each particle its own way, is multiplied by 1 plus 5 times
the return's share (2.95 at Chubrub's size, falling over its 8 beats), and gives way to a
field that much less (`Direction.kickThrowLift`, `KickThrow.uniform`). The kick's wave, the
ring that swells the whole cloud, is not lifted further. At Bass Return 0 the lift is 1 and
the throw is as before.

The 500k strips of Chubrub show the strands grained out from 67 ms after the return, against
the same picture as before at the tip; lit edge p99 0.400 before, 0.387 after. A modest
change: the owner judges it live.
