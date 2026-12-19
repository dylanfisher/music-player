# 0441. The piano's answers on the form

- **Date:** 2026-12-17
- **Status:** accepted; amends [0253](0253-sway-and-a-pianos-notes.md) and
  [0432](0432-the-pianos-answer.md) (the glints' places, light, size and gate stand)

## Context

Phase 99, item 23. The owner's notes of 2026-12-17 on Vladislav Delay's "Onttola" at 0:33 and
Aleksi Perälä's "FI3AC2381010" at 1:00 and 1:28: the piano's glints all look the same, "this
sharp punching tunnel sort of effect", "a series of punch outs drawn across a linear line".
Asked for: "more rounded sphere push, moving around the shape, punching in a 3 dimensional
sphere outward in different directions and angles"; "the branches of this cellurlar shape
could get pulsed or pushed or light up"; "pushing and forcing in different directions" on
"the sides of a shape".

### What a glint did

- `PianoKeys.step` (`PianoKeys.swift:96-150` before this change) gives each of the analysis's
  last four notes a place on the frame, `PitchMap.place(of:)` (`PitchMap.swift:17-20`, the
  diagonal), and a light: Piano Notes × the weight × the lift × 0.7 to 1 by the struck
  strength × the passage's share (ADR 0432) × the note's fade squared.
- `FlockRenderer.notes` (`FlockRendererNotes.swift:25-39`) puts the place on the plane through
  the flock's centre facing the camera, its light × 24 (`noteLight`).
- The steer pass (`FlockShaders.swift:883-893` before) lights every particle near the line of
  sight through that place, `1 + 24 × strength` times, and pushes it away from that line at
  0.9 u/s² × the light (up to about 40 u/s² near the line), for as long as the note sounds:
  a lit cylinder bored through the whole body, front and back, the same on every formation.
  That is the punch-out and the tunnel.

### The rejected attempt

Two rounds of "kinds and places" (branch `worktree-agent-a7a623e3cfc86bf9f`, its ADR draft
0432) were turned down by a blind stills judge 8/8 and 10/10: the frame went hazier and lost
its dark void. They moved each note's place into the body (a helix, a wander, a scatter, a
ring), each answer a ball of force at a depth in the body: splashes, ripples and gathers
pushed particles out of the form into the dark, a glow lit volume, and spreading the places
thinned the hollow the glints hold.

## Decision

**Each note keeps its glint's place and light curve, but what it does there is a force along
the form's own structure, one of four kinds, drawn with each look from those that suit its
formation.** Piano Answers (the panel, 0 to 1, default 1) at 0 gives every note the glint, bit
for bit.

What differs from the rejected attempt:

- **Places stay where they were** (`PitchMap`, rule 14): no new scheme of places, so a phrase
  that comes back to the same keys comes back to the same part of the form.
- **Only the near side of the form, never a bore through it**: a kind acts on the particles
  near the line of sight through the place whose surface faces the eye (`facing`), so the far
  side and the inside stay as they are.
- **Along the form, not out of it**: every push is along the surface's own normal (the shape's
  `hold.normal`, or where the flock thins, `-gradient`), along its strands' way (the particle's
  velocity off the normal), or in from the side; and each pushes out and back over its period
  (`outAndBack`, a cosine, so the speed given comes back to 0), so what moves comes back to
  the form, and nothing is left in the dark between.
- **Light is a share of the glint's**, a quarter to the whole on a thin moving front, with
  the move, not in place of it.
- **Measured on the owner's moments in motion, kind by kind, against the noise**, and a kind
  that lost lit edge on a formation is not drawn there (below).

### The kinds (`PianoFormShaders`)

| kind | force | reach, period | light | formations |
|---|---|---|---|---|
| swell | 5 u/s² × size along the surface's normal, out and back | 0.16, 0.6 s | 0.25 | surfaces |
| punch | 16 u/s² × size along the normal, each particle's way turned by up to 0.8 of its own: a plume; its reach widens to 2.6 times as it goes, so it brings back what it threw | 0.07, 0.35 s | 0.35 | surfaces |
| run | a front out from the place at 0.6 u/s, 0.04 wide, to 0.4; 10 u/s² × size along the surface away from the place ahead of the front and back behind it | to 0.67 s | 1 at the front | the helix |
| press | 4 u/s² × size in from the side of the frame the key sits on, out and back | 0.2, 0.5 s | 0.6 | every formation |
| pulse (2026-12-19) | a ring out from the place at 0.7 u/s, 0.06 wide, to 0.5; 6 u/s² × size along the normal by the bump's second slope, `2b² − 1`, so a branch swells as the ring passes and settles | to 0.71 s | 1 at the ring | the cells, by the note's character (ADR 0450) |

Each particle takes 0.85 to 1.15 of the push by its own number (a wider spread, 0.6 to 1.4 in
the first build, scattered the pushed part into grain), and a hit of 0.15 to 0.6 while the kind
pushes, which lifts its top speed the same out and back. Size is the glint's light over 24, so
the struck strength and the passage's level (ADR 0432 and its amendment) carry on.

| formations | kinds (`PianoForm.kinds(for:)`) |
|---|---|
| sphere, torus, nova, Möbius, tunnel, sheets, mirror, wave terrain, landscape, cymatics, fountain, shells, takeover | swell, punch, press |
| helix | run, press |
| torus knot, galaxy, attractor, lattice, columns, rings, sub-flocks, cells, field, ribbons, vortex | press, glint |

The second and third rows are what the measures left (below): the run, the swell and the punch
each lost lit edge past the noise on the field, and the run on the galaxy, so where no second
kind kept the frame's edges the glint is a look's other kind.

### The draw (`PianoForm`)

With each change of look (`LookDirector.changes`) the director draws two different kinds from
those of the look's formation, and how its notes take them: every note the other (0.4), every
second note (0.3), or the first only (0.3), from a stream of its own, the track's seed
`^ 0x04419A0F`, so none of its other draws moves. The kinds go down the four lanes with their
notes, each with its age (`Direction.pianoLanes`); the renderer packs each lane as its kind × 4
plus its age (`FlockUniforms.noteAnswers`, one float4 added, 132 to 133 on the phase branch). A
lane of kind 0 runs the glint's code as it was. The director reads Piano Answers and directs the
kinds within it; the lever itself it leaves where the panel has it, with no marker on its row: it is
a choice between two behaviours for the owner to compare, not a value to wander (rule 7's
reason).

No camera move answers a note.

## Measured

`PianoFormStrips` (`VISUALIZER_PIANO_FORM`) renders four of the owner's moments from his
snapshots, each from its seed with the look pinned, 2M particles at 960 by 540 and 120 frames a
second, from the first note at or after a second before the snapshot's moment: with Piano
Answers at 0 (before) and at 1 (after), and a third run of the glints with Piano Notes 2% lower
(noise), which parts from the first as any change does. Lit edge p99 (ADR 0400) and fog (ADR
0273) are the means over the 2 s from the note, a frame in 6.

The noise: the lit edge moves 0.0001 to 0.0023 between before and noise; the fog moves up to
0.007, and by as much between two runs of the same build (GPU order), so only the lit edge
tells a kind apart here.

How the kinds were cut, on the lit edge, after less before:

| build | Onttola 0:32, ribbons | Perälä 1:00, field | Perälä 1:28, cymatics | Kotilainen 1:33, sheets |
|---|---|---|---|---|
| first (press; swell and run; swell; punch and swell) | −0.0041 | −0.0051 | +0.0167 | −0.0009 |
| each particle 0.85 to 1.15 of the push, the run along the surface | −0.0042 | −0.0042 | +0.0165 | −0.0008 |
| the press's light 0.6, the run's 1 | +0.0061 | −0.0050 | | |
| on the field alone: swell / run / press / punch | | −0.0048 / −0.0030 / +0.0029 / −0.0030 | | |
| the run held on the helix / the galaxy (Perälä 1:00) | | −0.0012 / −0.0041 | | |

So the swell, the punch and the run went from the field and the free looks, the run from all
but the helix (−0.0012, at the noise), and those looks' other kind is the glint.

The final build, the director's own draws (pair 1 held to press and glint every other note,
since the director drew the glint alone for that look):

| moment, formation, kinds | lit edge p99 before, after, noise | fog before, after, noise | GPU ms mean, p95, worst, before / after |
|---|---|---|---|
| Onttola 32.27 s, ribbons, press and glint | 0.1609, 0.1649, 0.1610 | 0.0685, 0.0677, 0.0681 | 7.72, 14.47, 67.2 / 8.14, 14.78, 68.7 |
| Perälä 59.82 s, field, glint and press | 0.2092, 0.2129, 0.2086 | 0.0186, 0.0153, 0.0259 | 8.12, 14.76, 69.9 / 8.25, 14.96, 85.0 |
| Perälä 87.70 s, cymatics, swell | 0.2125, 0.2301, 0.2128 | 0, 0, 0 | 15.84, 27.23, 167.4 / 16.24, 27.70, 169.6 |
| Kotilainen 93.48 s, sheets, punch and swell by twos | 0.2658, 0.2645, 0.2635 | 0.0048, 0.0053, 0.0040 | 6.47, 12.73, 15.7 / 6.98, 14.32, 49.4 |

No lit edge is lower than before by more than the noise; three are higher, and no fog is
higher past the noise. The GPU times are of every frame drawn from a second before the note to
2 s after, on a Mac with other builders' GPU runs on it (load 20 to 70 on 18 cores): they do not
gate, and differ between before and noise as much as between before and after.

The blind pairs, each a strip of every second frame over two or three notes and more, a window of
480 by 270 around the first note's place, the sides by a random draw, are in the scratchpad's
`piano-form/` (`pair-N/A-strip.png`, `B-strip.png`, `what.txt`; the sides in `key.txt`), not
kept in the repository.

### No rigid whole-body motion

`PianoFormWiringTests`, 32k particles, the director over 4 s of piano and one note held, against
the same run with Piano Notes at 0 from the note; the affine share (`HitStills.rigidity`) of
the moves over the whole flock at the kind's peak:

| kind, formation | near the place: moved (mean), left 2.5 s on (median) | affine share | rms move, radii |
|---|---|---|---|
| swell, sphere | 0.044 out along the normal, 0.0045 | 0.06 | 0.0085 |
| punch, sphere | 0.060 out, 0.040 across (the plume), −0.0050 | 0.004 | 0.0058 |
| press, sphere | 0.036 in from the key's side, 0.0014 | 0.12 | 0.0099 |
| run, field | the inner ring 0.016 at 0.1 s, the outer 0.017 at 0.28 s | 0.001 | 0.0131 |

On mbp2021 (MacBookPro18,2): swell 0.043 and 0.0047, punch 0.056 and −0.0038, press 0.033 and
0.0015. The far flock moves 0.0000 in each. The press's 0.12 is the largest: a patch 0.2 across
pushed one way, within the 0.2 the test allows.

What is left 2.5 s on is the median, not the mean. By then the flock's own flow has carried a
third of the particles near the place 0.05 to 0.6 apart between the two runs, either way, and as
far after a swell a hundredth the size: its mean left was −0.008, its median −0.001. Which way
those particles go is chaos, and the GPU's rounding decides it, so the mean left of the same
swell was 0.0008 on this Mac and 0.019 on mbp2021, where it failed the test's 0.4 of the move.
The median moves 0.0002 between the two Macs. Just after the swell's 0.6 s the mean left was
0.005 here and 0.009 there, so the force does bring its move back.

## Consequences

- `PianoFormTests` (Choreography): with Piano Answers at 1 a director's every frame over 60 s
  of piano is the one at 0 but for the lanes, and at 0 the lanes are the glints'; over 200
  seeds of each formation a draw takes two different kinds, both of its own; the draw repeats
  from a seed, changes with the look and holds between changes; a look's notes take its two
  kinds in turn and the lanes move down with their notes. Mutations seen failing: listed in
  the tests' comments.
- `PianoFormWiringTests` (GPU, 32k particles, the director over 4 s of piano and one note,
  against the same run with Piano Notes at 0 from the note): a swell and a punch move the
  sphere's near side out along its normal and back, the punch more each its own way; a press
  moves the side in and back; a run's front moves out over the field's filaments. Each kind's
  affine share is under 0.2. The figures go to `.build/piano-form-wiring.txt`.
- `PianoFormStrips` (`VISUALIZER_PIANO_FORM`) draws the blind pairs above.
- `FlockRendererTests.theUniformsHaveNoPadding` counts 133 float4s, not 132.
- The Choreography suites that step a director on Swift Testing's 512 KB pool stack
  (`BeatPumpTests`, `BuildReleaseTests`, `HeardKickTests`, `HeardSnareTests`, `LookEaseTests`,
  `PianoFormTests`) run with `.largeStack` (ADR 0288): with this lane, the swimmers' and the
  bass return's, a debug `Director.step` frame of 232,208 bytes and the chain under `onBeat` to
  `Tune.spec` (27,824) passed the stack's end in `BeatPumpTests` (SIGBUS). `SnareSprayTests`
  stays as it is: its one-minute time limits count the wait for a place at the trait's gate.
- Open for the owner: the places stay on `PitchMap`'s diagonal (the line); whether the kinds'
  reach, push and light suit him in motion; whether a held real piano should draw from the
  same kinds; and the free looks' answers, a press and the glint, since a run, a swell or a
  punch there lost the lit edge this build kept to.
