# 0291. A calm lattice's and calm columns' structure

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

**A structure per showing.** `FormationMeasures` gains `structure`, 0 to 1, and `drag`, 2 to 4
per second, drawn with the other measures but from a stream of their own, seeded by the
showing's number (`structureSeed`), so drawing them moves none of the other measures. The
structure is the square root of an even draw: half the showings are past 0.71, a twentieth
under 0.22. The haze the owner sometimes liked is the low end; most showings hold their lines.
The panel's formation, which no showing drew, has 0.

**What it does, by the calm's gate times the structure** (`firm`, 0 to 1), to the lattice and
the columns only:

- **The pull** (`Ambience.Frame.formationPull(structure:)`): the calm's give is taken back by
  `firm` and the pull stiffens by up to two octaves (`Ambience.structureOctaves`). At the full
  calm and structure the lattice pulls four times as hard as the panel's value, sixteen times
  the calm frame's pull at the full push. The frame keeps the give, the wander's factor and the
  track's factor apart for it.
- **Damping across an element** (`oneBodyElementDrag`): a particle's motion across its line or
  column eases at the drag, moved by the music's level (×(0.7 + 0.6 level)), by its nearness
  to the element and by the look's weight of the lattice or the columns.
- **Evenness**: the shown unevenness loses up to 0.6 of itself by `firm` times the look's share
  of the lattice and the columns, and the far side's loss of pull up to 0.7.

The rings and the sheets keep their pull, unevenness and far side: the rings "look great", and
the sheets are not in the note. The camera's framing still reads the plain
`ambience.formationPull`.

**One lever, Calm Structure** (`Tune.calmStructure`, the Look group, 0 to 1, default 1),
multiplies the drawn structure. At 0, and on music whose calm gate is 0, the picture is the
old one bit for bit.

## Alternatives considered

- **Only taking back the give**, the note's first form: where the give is whole it restores at
  most the panel's pull, which the still showed is not enough to draw a line.
- **Gating by something wider than the calm**, so 02 and 08 get it: anything short of the
  calm's gate is above 0 somewhere on hard music, and the hard figures are to stay exact. Left
  to the owner.
- **Raising the Formation Pull for everyone**: it moves the hard music's figures, which the
  tightness bounds (`hardTechnoStaysTightWithoutCollapsing`) hold.
- **Easing the unevenness in the kernel**: worked out there apart from the `uneven` the sheets
  share, it moved the sheets' rounding at a structure of 0 (their 10-second digest changed),
  because the compiler had shared one value between their code and the lattice's. It is eased
  on the CPU, in `formMeasures.y`, by the look's share of the lattice and the columns, so a look
  of neither keeps its value exactly.

## Consequences

- `FlockUniforms` grows by 16 B (`formFirm`: the firmness and the two drags).
- At the lever's 0, ten seconds (600 frames, 20,000 particles, the director on) of the
  lattice and the columns on the synthetic hard and ambient music, and of the rings and the
  sheets on the ambient, digest the same positions and lights as the tree before.
- On hard music the lever at 0 and at 1 step the same particles (`structureLeavesHardMusicAsItWas`).
- `FormationMeasures.Eased.heldStructure` holds every showing's structure, for stills
  (`Note17Stills`, `VISUALIZER_NOTE17_STRUCTURES`).
