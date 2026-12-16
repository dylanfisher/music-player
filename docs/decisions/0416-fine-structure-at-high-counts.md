# 0416. Fine structure at high counts

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 1: a sharp feature in every frame. At the 4,000,000 particles the
app draws on an M5 Max, the same look reads about half the sharpness (ADR 0400's lit edge
p99) it reads at the corpus sheets' 500,000 (ADR 0407): the strands and sheets keep the width
they have at 500,000, each particle an eighth as bright, so they merge into felt.

A spike tried three levers at 4,000,000. The owner, on its sheets: "fine structure and focal
shell look best. fine structure in all cases looks better, and focal shell looks good on
`2026-12-15T20-12-28 (control, liked)`. fine structure looks better in the other examples
when the form is more amorphous." Light by place showed nothing and is dropped. The spike's
fine structure at full strength shrank the bodies and darkened the frames: the lit share of
the sheets fell from 0.55 to 0.24, the cells' from 0.54 to 0.35.

## Decision

**Fine Structure** (`fineStructure`, look group, 0 to 1, default 1, `FineStructure`): past
`FlockRenderer.grainCount` (500,000) particles, with `reach` = 1 − √(500,000 / count) (0.65 at
4,000,000):

- each particle's jitter (`jitterOf`, the swarm's wander) is multiplied by 1 − lever · reach;
- the formations' pull (`u.form`: sheets, lattice, rings, columns) is divided by
  1 − 0.5 · lever · reach, so it stiffens by up to 1.48 at 4,000,000.

The settling density, which sets the size of the body, is left alone, and so is the field
forms' girth. The director moves the lever a little (`ParameterOrchestrator`, 0.8 to 0.95 of
it on calm music, 0.9 to 1 on hard).

**At 500,000 or fewer the step is the old one bit for bit.** `reach` is 0 there, the
uniform is (1, 1, 0, 0), the jitter's scale sits under a branch on it and the pull is
multiplied by exactly 1. Confirmed three ways: `FineStructureTests` steps and draws 500,000
particles with the lever at 1 and at 0 and finds the positions and pixels equal; the lane's
digests (`FlockPerfPicture`, 2,000,000 particles, every state) with the lever's default set to
0 match the tip's (5945f1b3) line for line, and the tip's run twice match each other; and the
exact tests pass. With the default at 1 those 2,000,000-particle digests move, by design.

## Split, from the renders

Each part was rendered alone and together on six of the owner's moments (ADR 0406's
snapshot render, 4,000,000 particles, the camera free, `VISUALIZER_CORPUS_TUNE` setting the
lever): lit edge p99 / lit share.

| moment | before | jitter, girth, pull | + settling ½ | all at 0.6 | jitter, girth | jitter, girth, ½ pull |
|---|---|---|---|---|---|---|
| sheets 19-46-08 | 0.073 / 0.547 | 0.183 / 0.317 | 0.181 / 0.269 | 0.108 / 0.452 | 0.105 / 0.400 | 0.134 / 0.373 |
| vortex 19-35-55 | 0.056 / 0.358 | 0.077 / 0.381 | 0.083 / 0.343 | 0.067 / 0.370 | 0.078 / 0.373 | 0.077 / 0.379 |
| cells 19-39-05 | 0.117 / 0.540 | 0.119 / 0.551 | 0.105 / 0.465 | 0.102 / 0.444 | 0.113 / 0.548 | |
| galaxy 19-41-49 | 0.230 / 0.166 | 0.293 / 0.151 | 0.306 / 0.141 | 0.274 / 0.138 | 0.298 / 0.150 | 0.300 / 0.151 |
| torus knot 20-12-28 | 0.251 / 0.208 | 0.272 / 0.206 | 0.284 / 0.185 | 0.290 / 0.181 | 0.271 / 0.206 | 0.266 / 0.206 |

The settling density adds no sharpness and takes light: it is what shrank the spike's
bodies. The formations' whole pull gives the sheets their sharpest edges but darkens the gaps
between them to a lit share of 0.32; half of it keeps 0.37 with most of the edge. The girth
was dropped after these renders: its scale, even under a branch, changed how the compiler
rounded the shape kernels, so at 1 the torus knot's and the sphere's digests moved.

## Evidence

The thirteen moments of the brief, before (lever 0) and after (the default, the director
on), the same render: lit edge p99 / lit share / fog. Stills and sheets in
`/private/tmp/claude-501/s/685908227486/scratchpad/sharp-build/` (`before/`, `after/`,
`sheets1/`), not checked in.

| moment | look | owner p99 | before | after |
|---|---|---|---|---|
| soft 19-39-05 | cells | 0.072 | 0.117 / 0.540 / 0.027 | 0.113 / 0.546 / 0.031 |
| soft 19-41-49 | galaxy | 0.075 | 0.230 / 0.166 / 0 | 0.285 / 0.151 / 0 |
| soft 19-46-08 | sheets | 0.041 | 0.073 / 0.547 / 0.017 | 0.119 / 0.397 / 0 |
| soft 19-35-16 | sheets | 0.082 | 0.150 / 0.422 / 0 | 0.167 / 0.357 / 0 |
| soft 19-35-55 | vortex | 0.036 | 0.056 / 0.358 / 0 | 0.084 / 0.343 / 0 |
| soft 19-28-36 | vortex | 0.070 | 0.116 / 0.331 / 0 | 0.130 / 0.330 / 0 |
| soft 19-39-55 | galaxy | 0.148 | 0.174 / 0.352 / 0 | 0.171 / 0.309 / 0 |
| soft 20-14-41 | field | 0.106 | 0.123 / 0.785 / 0.413 | 0.124 / 0.746 / 0.353 |
| soft 10-10-42 | field | 0.048 | 0.049 / 0.622 / 0.181 | 0.050 / 0.550 / 0.072 |
| liked 20-12-28 | torus knot | 0.283 | 0.251 / 0.208 / 0 | 0.246 / 0.209 / 0 |
| liked 20-04-22 | cymatics | 0.213 | 0.173 / 0.352 / 0 | 0.172 / 0.352 / 0 |
| liked 19-45-33 | torus | 0.166 | 0.090 / 0.240 / 0 | 0.125 / 0.142 / 0 |
| liked 19-37-17 | sphere | 0.120 | 0.188 / 0.301 / 0 | 0.186 / 0.302 / 0 |

The sheets and the vortices gain the most, the galaxy a third; the torus knot, the cymatics
and the sphere are as they were, within the render's spread (0.001 to 0.004 between runs of
the same tree). Two moments miss the brief's lit share: the calm sheets (0.55 to 0.40), whose
body keeps its reach with dark between its sheets, and the torus (0.24 to 0.14), where the
director's free camera stands farther off in the after render. The free looks do not reach
0.10: the vortex 0.084, the Nirvana field 0.050. Their bodies are clouds with no strand to
thin; the focal shell (ADR 0417) is for them.

**What the director reads.** The flock it steers at high counts is a different one, so the
lit share, the fog, the reach and the focus figure the GPU counts for the director move with
it: across these moments the lit share falls by up to 0.15 where a body opens gaps, and the
fog falls where it was counted (the fields 0.41 to 0.35 and 0.18 to 0.07). The director's
own tests run at small counts and are unchanged.

## Alternatives considered

- **The settling density divided by the share** (the spike). Shrinks the body; no edge
  gained (above).
- **The girth of the field forms' strands thinned.** Moved the shape kernels' rounding at 1.
- **A smaller sprite or a sharpening pass.** ADR 0407: draws nothing different, or a pixel
  filter.
