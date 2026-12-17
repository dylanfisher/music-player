# 0435. The sphere's hold gives near the clump line

- **Date:** 2026-12-17
- **Status:** accepted

## Context

ADR 0428 recorded that with the formation fixed to the sphere, a ring of 7 orbs "held the flock
under the clump line late in three sections" of `hardTechnoStaysTightWithoutCollapsing`: 0.147
of its samples under 0.05 occupancy on mbp2021, against a bound of under 0.1. A change of the
camera's pace moved the test's seed to a draw that missed it, and the defect stayed.

## What it was

Not the ring. `HardTechnoRun.holdingSphere` forces the sphere and a fixed orb arrangement and
count on the test's 150 s of hard techno; the share of samples under 0.05 (mbp2021, 250k
particles, before the change):

| Sphere with | Collapsed |
|---|---|
| the director's own orbs | 0.054 |
| a ring of 7 | 0.131 |
| a ring of 3, 5, 6, 8 | 0.12 to 0.15 |
| paths of 7 | 0.174 |
| a solid of 7 | 0.127 |
| a line of 7 | 0.108 |
| other formations with a ring of 7 (ribbons, rings, shells, lattice, galaxy) | 0.0 |

With the sphere's pull at 0 (Formation Pull 0) it was 0.0 with a mean occupancy of 0.234; with
the orbs' attraction and repulsion at 0 it was still 0.116, and with their spin at 0, which
stirs the shell, it was 0.27. The orbs only add to the hold or take from it a little. The hold
wins: at a full sphere its weight is the formation pull times the ambience's, 41 to 50
(`shapeWeights`, `FlockRendererUniforms.swift:373`), a spring to the particle's place on a
shell (`FlockFormationShaders.swift:379`, summed at `FlockShaders.swift:785`), and over the
10 to 16 s between a drop's burst and the next the flock settled onto the shell until the
occupancy sat at 0.02 to 0.05. Nothing spreads it back. A shape is no clump to the director:
its clump line is the Clumped Below value times the share the shapes leave free
(`Director.swift:645`), 0 under a full sphere, so the unclump rule never fires. The rings'
formation has a give for this (ADR 0247's `ringsGive`); the shapes had none. The test's draw of
a solid 8 was only below the bound by luck: 0.054 against 0.1.

## Decision

The shapes' pull is multiplied by the same give as the rings', by the sphere's share of the
mix (`FlockRenderer.sphereGive`, `SphereGive.swift`): whole above 1.5 times the clump line,
falling to 0.3 of it at the line. Both slots' weights scale alike, because their ratio splits
the particles between the two shapes. Only the pull changes: no other force, no hit and no
motion is touched, so a hit's affine share is not changed. It is the sphere alone: the other
shapes sit well over the line in the hard test, and a helix is thin by design.

The director's draw is unchanged, so the ring of 7 stays drawable, and the test's bound is the
same.

After, on mbp2021: ring of 7 0.046, paths of 7 0.069, solid of 7 0.004, line of 7 0.089,
rings of 3, 5, 6, 8 0.027 to 0.058, and the director's own orbs 0.0. The line of 7 is the
nearest the bound; the give leaves the sphere whole above 0.15 and takes a few seconds to
spread a packed shell, so a lower least or a wider room is the next lever if it moves.

## Test

`SphereGiveTests.aSphereWithFixedOrbsStaysOffTheClumpLine` (`.soak`): the sphere with a ring of
7 and with paths of 7 under 0.1 collapsed; 0.131 and 0.174 before. Reverting the multiplication
by `sphereGive` in `makeUniforms` fails both. `theSpheresHoldGivesNearTheClumpLine` checks the
give's figures without the GPU. `SphereGiveStills` draws the sphere with the ring at chosen
seconds (opt-in).
