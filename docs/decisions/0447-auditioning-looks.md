# 0447. Auditioning looks: roll and keep

- **Date:** 2026-12-18
- **Status:** accepted; the keeps' folder and the keys are the plan's proposals, taken without
  waiting for the owner, for him to overrule
- **Amends:** [0377](0377-snapshots-from-the-tuning-panel.md) (the snapshots' writer also
  writes keeps, beside the snapshots)

## Context

Phase 99, item 26, slice 1. The owner, 2026-12-17: "quickly testing out different
combinations of paramaeters to create looks that we like, and can be saved to inform
agents/director that these are particularly nice combinations ... simple to control without a
bunch of sliders". The plan's slice 1: the genes defined once on `Tune`, a mode of a
development build's window that holds the director's pick of a look, R and G to roll, Left and
Right to step through the rolls, Y and X to keep and reject, and a folder for the keeps. A
liked snapshot seeds a keep.

## Decision

**The genes are a property of `Tune`** (`Tune.gene`, `Tune.genes`, in `LookGenes.swift`):
the look's six axes and 46 values that give a look its character: the free looks' conditions
(alignment, cohesion, separation, settling density, the flow, speed spread, the swarm's
physics, self-stirring), the forms' levers (shape share, form and field, edge band and swing,
lattice bend, calm structure, coil family, shape proportions, formation light), the
filaments, the focal shell and the fine structure, the particles and their trails (sprite
radius, streak length, white-hot threshold and amount, trail length, slow trails, tracers,
dark trails), the colour that isn't the hue (saturation, heat to colour, trails cool, depth
hue, density ramp), the mingle's four values, and strand length and ring spread (bands
0.2 to 0.9 of the panel's 0 to 1, around the 0.5 default; added last in `Tune.genes` so
seeded rolls keep their draws). A keep, promoted look or snapshot that lacks a gene reads it at
its panel default, the value on screen when the look was made; a name that isn't a gene, or a
value the panel doesn't take, still throws. Each has a band a roll keeps it in, narrower
than the panel's range where that range holds values no look is made of (alignment's 0 to
30 becomes 0 to 0.6), and each axis the options a roll gives: the formations the director
picks but the takeover, an event, and those waiting for the owner; the palettes but the
melody's, which only the melody brings; two to eight orbs. Not genes (rule 13 and the plan):
the diagnostics, the tone curve, the camera's ceilings, the director's own levers, the hue
and every driver of it, and the values a lead takes (the formation's pull, the orbs' radius
at rest and their paths, `LeadChannels`). Item 25's genome reads the same set.

**A roll is panel values, so the director still drives them** (rule 7). `LookAudition`, held
by the frames, lays the look rolled over the panel's values each frame: the axes as the
panel's fixed look, with the director's pick of the orbs' count off, so the director's pick
is held and its own hold of a fixed look eases the axes in (`Director.holdFixedLook`); the
numbers as the base the director moves its values around, eased by the audition over the
same time, a bar or Look Ease's floor, on Look Ease's curve (ADR 0439). Hits, bursts, comets,
the camera's cuts and every directed value run as they do; a value the director drives is
driven around the rolled base. A roll never moves anything but genes, so nothing a driver
leads, the diagnostics, the tone curve or the camera's ceilings.

**R** moves three genes, of the numbers and the lesser axes (brightness law, orb arrangement,
orb count), each by half to all of Roll Step (0.15) of its band, either way, the other way
off an end. **G** gives a new formation three times in four and a new palette about two in
three, always at least one, a new camera move 30% of the time, and moves eight more by Far
Roll Step (0.4). The steps are
panel values, in the Look section, as the plan asks; the director leaves them, since they
shape no picture until a key is pressed. The rolls draw from a `SeededRandom` seeded with
the play's seed when the mode starts, so one seed gives one sequence (rule 5).

**The keys**, all free in the window (I, T, P, period, D, S, B, C, N, M, U and K are taken):
**R** and **G** roll, the first starting the mode; **Left** and **Right** step back and
forward through this session's rolls, each eased in as a roll is; **Y** keeps the look on
screen and **X** rejects it; **L** leaves. The plan named no key to leave; L ("look") is
free and leaves slots A and B's keys (1 to 9) for slice 2. The arrow keys come with Function
set, which the window takes as a chord for letters; for them it doesn't. With the director
off there is no pick to hold, and a key says so in the director's log. Outside a development
build, or under `--home`, a key says the audition isn't there.

**Leaving eases back to the director's look** (rule 4): the numbers ease back to the
panel's over the same time while the axes hold the look the director had when the mode
began, which its hold eases back to; then the panel's values pass untouched. Off, and once
left, the audition hands the frames the panel's values as they are (rule 2).

**A keep** (`LookKeep`, `keep.json` beside the frame's `frame.png`) holds the verdict, kept
or rejected; every gene's value as the tuning text writes it; and a snapshot (ADR 0377) of
the next frame drawn, whose tuning is the values that frame was drawn with and whose reading
says what the music was. Y and X never pause the song or ask for a note; the note waits for a
later slice. The look kept is the roll on screen, even while it still eases in. A keep changes
nothing in the director until an agent promotes it (slice 4).

**Keeps live in `visualizer-keeps/`** in the development folder, beside
`visualizer-snapshots/` (`VisualizerSnapshots.keeps`), written by the snapshots' own writer:
a new folder for each, named by the time, made with `mkdir` so none is ever reused, and
removed if its files didn't both write. The App hands the visualizer the snapshots' folder
only in a debug build not under `--home`, and the keeps' folder comes from it, so the same
builds keep looks. This is the plan's proposal, taken without the owner's confirmation.

**Seeding from the owner's snapshots.** A snapshot holds every value a keep needs when it
records every gene: its tuning gives the numbers and its look the axes the director held.
`VisualizerKeeps <snapshot folder>... [--keeps <folder>]`, a tool, reads each snapshot's JSON
and PNG and writes a keep, verdict kept, holding the snapshot and its owner's note, into a
new folder in the keeps' folder only; it never changes a snapshot, skips one already kept,
and names what a snapshot lacks and writes nothing for it. Run on the liked snapshots the plan
names: the eleven of rounds 3 and 4 (2026-12-17 07:51 to 21:22: "Kotilainen" 1:34, Perälä
0:36 and 1:28, "Where 2D Meets 3D" 4:17, "Eddie Who?" 3:16, "Alphawave" 4:18, 5:11 and
7:24, "Resist" 1:32 and 7:10, "Mainframe" 2:43) were kept. Those of rounds 1 and 2 were not:
round 2's lack Tracers (ADR 0434), and round 1's the fine structure, the focal shell and the
filaments too (ADR 0416, 0417, 0425). Their defaults aren't what was drawn then, since each
lever's 0, not its default, was the picture before it, so they seed nothing. The Shackleton
snapshot of 2026-12-17 21:40, liked but not yet reviewed, was left for its review.

## Alternatives considered

- **The audition on main, through the panel's values.** Main doesn't know the director's look
  on screen without the panel open, nor the beat for the ease, and a new set of values posted
  every frame of an ease costs main a copy each frame.
- **Rolling the director's own picks** (`LookDirector.change`). A roll would then be one of
  the director's looks, never the numbers that make a look's character, and item 25 needs
  genes the panel reads.
- **Easing the axes in the audition too.** The director already eases a fixed look in, and
  a second ease would fight it.
- **The whole panel range as each gene's band.** Most of the far ends of the flock's values
  break the flock, so a roll would mostly give looks not worth keeping.

## Consequences

The panel's rows show the panel's values, not the audition's; the director's markers show
what it drives. A keep's JSON is about 60 KB. Two new panel values, Roll Step and Far Roll
Step, change no picture.

## Tests

`LookAuditionTests`, each with the mutation it was seen to fail on: off and after leaving the
values pass untouched (the off path holding the orbs' pick; leaving never letting go); a roll
moves only genes, each in its band (a step that ignores the band; a roll that sets the tone
curve's knee); a roll and leaving ease, never stepping a number further in a frame than the
ease's steepest share, and the director takes a far roll's axes over at least a bar (a roll
that lands at once; the director's hold landing at once); one seed gives one sequence (a seed
drawn from the system); a keep read back is the look kept, and a seeded one takes the axes from
the look on screen and names a missing gene (a seed that skips the axes; genes written to
three figures). `VisualizerWindowTests.theAuditionsKeys` (arrows taken as chords) and
`TuningSnapshotTests.rThenYKeepsTheLookRolledWithoutPausing`, R then Y through the window to
the keeps' folder (frames that ignore the audition). The window's shortcut test named X as a
key the window doesn't take; X is now reject, so it names Q.

## Not done

Slices 2 to 4: two slots and the middle between them (1 to 9, scrolling, W), breeding (H),
and what reads the keeps. The note on a keep, asked for with a second key press. A snapshot
(K) taken during an audition records the panel's values, not the audition's.
