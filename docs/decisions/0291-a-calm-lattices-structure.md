# 0291. The lattice's and the columns' structure

- **Date:** 2026-12-12
- **Status:** accepted

## Context

The owner's seventeenth note (2026-12-12): "lattice isn't pronounced enough, and looks too 2d,
although sometimes depending on camera angle the amount of pixel haze now can look
interesting. i do think it can go more structured, in ambient music, too. rings look great.
columns looks very similar to lattice and usffers same problem, too much of a washout, not
enough strucutre." Note 17's diagnosis (C1): on calm music `Ambience.formationPull` gives up
to three quarters of the formations' pull (`formationGive` 0.75 at the full push); the gap
waves and the unevenness loosen the lines further; nothing damps motion across a line.

The note asked for one still before building: the lattice and the columns on
02-vapourspace-breathe at 12 s with `formationGive` at 0. The give at 0 left both a uniform
haze, as before. A second still with the panel's Formation Pull at 160 instead of 40, the give
still 0, drew the lattice: a block of lines in perspective, lumpy where the waves gather it,
bars along its top edge; the columns as their cross-sections, seen down the axis. With motion
across a line damped at 3 per second too, the lines were crisper again. So the washout is the
pull's strength against the flock's own motion, not only the calm's give.

The director does not hear 02 as calm: its calm gate there was 0 at 12 and 40 s, so the give
was already 0 and the first still tested nothing. The same held on 08 (60 s), 15 (12, 40 s) and
26 (30 s). Of the corpus tracks probed only 03-tma3-incandescent reads calm (gate 1, give 0.39
at 12 s and 0.71 at 40 s). A change gated by the calm reaches the lattice on 03, not on 02.

## Decision

**A structure per showing.** `FormationMeasures` gains `structure`, 0.6 to 1
(`FormationMeasures.structures`), and `drag`, 2 to 4 per second, drawn with the other
measures but from a stream of their own, seeded by the showing's number (`structureSeed`), so
drawing them moves none of the other measures. The structure is drawn evenly across its
range. The panel's formation, which no showing drew, has 0.

The first two rounds drew it from 0 to 1, the square root of an even draw, so the haze the
owner sometimes liked came round. 02 drew 0.12 and was the old haze, which is the owner's
complaint, so a showing must not come out as haze. Stills of 02 at 12 s held at 0.4, 0.5 and
0.6: at 0.4 the lattice is streaks, at 0.5 its lines begin to part and the columns are still
streaks, at 0.6 both show lines. So the floor is 0.6.

**What it does, by the structure** (`firm`, 0 to 1, on any music; on hard music half of it,
below), to the lattice and the columns only:

- **The pull** (`Ambience.Frame.formationPull(firm:)`): it stiffens by up to two octaves
  (`Ambience.structureOctaves`), and a calm frame's give is taken back by the square of what
  is left of the firmness. At the full structure the lattice pulls four times the panel's value
  on any track, so a calm frame ends where 02, which has no give, does at the same structure.
  The frame keeps the give, the wander's factor and the track's factor apart for it.
- **Damping across an element** (`oneBodyElementDrag`): a particle's motion across its line or
  column eases at the drag, moved by the music's level (×(0.7 + 0.6 level)), by its nearness
  to the element and by the look's weight of the lattice or the columns.
- **The far side**'s loss of pull eases by up to 0.7 of itself.
- **The flock's own density pull** (the steer kernel's cohesion and separation, `formFirm.w`)
  is given up, all of it from a third of the full firmness (`firmAlone` 3), by the look's
  share of the lattice and the columns.

**Hard music gets half** (`FormationMeasures.Eased.hardGive`): the structure is given back by
half of the director's hard cut of the track's shown hardness (`LookDirector.hardCuts`).

The rings and the sheets keep their pull, unevenness and far side: the rings "look great", and
the sheets are not in the note. The camera's framing still reads the plain
`ambience.formationPull`.

**One lever, Calm Structure** (`Tune.calmStructure`, the Look group, 0 to 1, default 1),
multiplies the drawn structure. At 0 the picture is the old one bit for bit. The name is the
first round's; the lever now reaches every track.

### Round 2: the calm gate dropped, and the beads

The first round gated `firm` by the calm. It reached only 03, and there, at a structure of 1,
the lines broke into bright beads: dense ovals on black, the dense light burning them white.
The coordinator dropped the gate, so 02 gets the structure too, and asked for the beads' cause.

Stills on 03 at a structure of 1, one change at a time: one stream direction a line, no drag,
a drag along the line toward its stream, no unevenness at all, the haze's drift left on firm
lines: beads in every one. The pull at the panel's value, the rest kept, left the haze with no
beads, so the beads come with the strong pull. Dropping the steer kernel's density term,
`pull × crowding × gradient`, drew continuous lines. Held to a line, the flock's pull toward
its own density works along it with nothing to oppose it, and gathers the line into beads; in
the haze the third dimension spreads it. A third of the term left, at the drawn 0.84 or at
0.67, still beaded, so it goes whole from a third of the firmness.

The first round's eased unevenness was not the cause and is dropped. A drag along the line
toward its stream, tried with it, moved the lattice's rounding at a firmness of 0, and is not
kept.

With the whole structure on hard music the lattice's order fell to 0.27 and the columns' to
0.29, under the soak's 0.3, and the columns unclumped more than twice; the hard still at a
structure of 1 read as a drawn grid. At half, the soak passes: lattice occupancy 0.278, order
0.37; columns occupancy 0.233, order 0.41 (the tip: lattice 0.259, columns 0.233).

## Alternatives considered

- **Only taking back the give**, the note's first form: where the give is whole it restores at
  most the panel's pull, which the still showed is not enough to draw a line.
- **Gating by the calm** (the first round): it reached only 03; 02 and 08, which the owner
  hears as calm, read as not calm to the director.
- **Raising the Formation Pull for everyone**: it moves the hard music's figures, which the
  tightness bounds (`hardTechnoStaysTightWithoutCollapsing`) hold.
- **Easing the unevenness** (the first round): in the kernel it moved the sheets' rounding at a
  structure of 0; on the CPU it did nothing for the beads. Dropped.
- **Hard music at none of the structure**: its lattice and columns would never firm up; at half
  they pass the soak and read as lines, not a grid.

## Consequences

- `FlockUniforms` grows by 16 B (`formFirm`: the firmness, the two drags and the density pull
  given up).
- At the lever's 0, ten seconds (600 frames, 20,000 particles, the director on) of the
  lattice and the columns on the synthetic hard and ambient music, and of the rings and the
  sheets on the ambient, digest the same positions and lights as the tree before.
- On hard music the lever at 0 steps the same particles as a structure of 0
  (`theLeverAtZeroLeavesHardMusicAsItWas`).
- On hard music the structure now moves the lattice's and the columns' figures, within the
  soak's bounds.
- `FormationMeasures.Eased.heldStructure` holds every showing's structure, for stills
  (`Note17Stills`, `VISUALIZER_NOTE17_STRUCTURES`).
