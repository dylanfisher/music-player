# 0425. Filaments in the free looks

- **Date:** 2026-12-16
- **Status:** accepted; amended by [ADR 0520](0520-filaments-that-tear-and-move.md)

## Context

Phase 99, item 23, part 1: a sharp feature in every frame. Fine structure (ADR 0416) and the
focal shell (ADR 0417) sharpened the looks with a surface at 4,000,000 particles, and left the
looks with none as they were: on the owner's snapshots the Nirvana field (16T10-10-42, "too
pixelated and out of focus") read a lit edge p99 (ADR 0400) of 0.049, a vortex (19-35-55)
0.079. A free look (the field, the vortex, the shells, the ribbons) has no shape or formation
to pull its flock into a strand, so its body is an even felt with nothing for fine structure
to thin. The owner: "fine structure looks better in the other examples when the form is more
amorphous".

## Decision

**Filaments** (`filaments`, look group, 0 to 1, default 1, `FreeFilaments`): past
`FlockRenderer.grainCount` (500,000) particles, each particle of a free look is pulled toward
the nearest zero of a gradient noise field (3D Perlin noise with its derivative, in the steer
kernel), so the flock gathers into thin curved sheets, which read edge on as bright threads,
with dark between. The pull is a spring on the distance to the zero (the field's value over its
slope), Gaussian so it gives out 0.05 of the field's unit away, with a damping of the speed
across the sheet; its strength is the lever times `reach` = 1 − √(500,000 / count) (0.65 at
4,000,000, as fine structure's) times the share of the look no shape, formation or cells look
holds (`LookShape.formed`, which the focal shell's depth now reads too). The field has 2.5
features a unit of the flock's space and drifts through it at 0.03 units a second, and the
look's own motion carries and bends the sheets. A force only: no light, no pixel. The director
moves the lever a little (`ParameterOrchestrator`, 0.75 to 0.9 of it on calm music, 0.9 to 1
on hard).

**The cells look is left out.** Its cells are its structure (ADR 0275); with the filaments on,
its render's lit share rose from 0.54 to 0.69 and its fog from 0.02 to 0.26.

**At 500,000 or fewer, or on a look all shape, the step is the old one bit for bit**: `fine.z`
is 0 and the call is under a branch on it (`FreeFilamentsTests` steps and draws a free look at
500,000 with the lever at 1 and at 0 and finds the positions and pixels equal; a sheets look at
1,000,000 gets no pull). The corpus sheets at 500,000 are unchanged.

## Trials

At 4,000,000, ADR 0406's snapshot render, the camera free, the six soft moments the brief
named: lit edge p99 / lit share / fog. The levers apart, each from the same tree.

| moment | look | owner | before | slime 1 | gain 1 | gain 3, 0.06 | sheets only | gain 6, 0.04, 3.5, two fields |
|---|---|---|---|---|---|---|---|---|
| 16T10-10-42 | field | 0.048 | 0.049 / 0.538 / 0.055 | 0.049 / 0.519 / 0.033 | 0.052 / 0.533 / 0.052 | 0.097 / 0.528 / 0.057 | 0.096 / 0.526 / 0.058 | 0.163 / 0.555 / 0.105 |
| 20-14-41 | field | 0.106 | 0.124 / 0.744 / 0.349 | 0.125 / 0.739 / 0.344 | 0.128 / 0.727 / 0.332 | 0.140 / 0.716 / 0.322 | 0.138 / 0.705 / 0.300 | 0.209 / 0.704 / 0.340 |
| 19-39-05 | cells | 0.072 | 0.113 / 0.538 / 0.023 | 0.111 / 0.508 / 0.000 | 0.127 / 0.628 / 0.145 | 0.143 / 0.718 / 0.327 | 0.148 / 0.685 / 0.257 | 0.183 / 0.705 / 0.302 |
| 19-39-55 | galaxy | 0.148 | 0.170 / 0.285 / 0 | 0.168 / 0.279 / 0 | 0.170 / 0.284 / 0 | 0.171 / 0.283 / 0 | 0.173 / 0.284 / 0 | 0.172 / 0.283 / 0 |
| 19-35-55 | vortex | 0.036 | 0.079 / 0.333 / 0 | 0.079 / 0.351 / 0 | 0.086 / 0.365 / 0 | 0.187 / 0.336 / 0 | 0.205 / 0.286 / 0 | 0.228 / 0.335 / 0 |
| 19-28-36 | vortex | 0.070 | 0.131 / 0.341 / 0 | 0.133 / 0.339 / 0 | 0.119 / 0.384 / 0 | 0.109 / 0.426 / 0 | 0.109 / 0.396 / 0 | 0.124 / 0.397 / 0 |

- **The slime trail (a), at its whole.** Slime Trails at 1, against about a tenth that the
  main mood's 0.3 and the panel's 0.3 give, changes nothing: the slime is the density averaged
  over its memory on the 64-cell grid, and its slope sends particles where they already are.
  At grid resolution it can't draw anything thinner than a cell. Dropped.
- **The noise field's zero (b)**: from a gain of 3 and a capture of 0.06 the soft moments
  read 0.10 or near it and the stills turn from felt to smoke-like sheets and threads. Two
  fields (the sheets and the threads where they cross) read no better than one, at twice the
  noise. Four times the scale's density (3.5, two fields, gain 6) is the sharpest but busy, a
  web over the whole body, and the Nirvana field's fog doubles. Kept: one field, scale 2.5,
  capture 0.05, spring 32, damping 12 (gain 4).
- **Cells' walls (c)** were not tried as a lever: the cells render reads 0.113 already, over
  the brief's 0.10, and the filaments only fogged it.
- **The density term reversed (d)** was not tried: it acts on the same 64-cell grid as the
  slime.

## Evidence

The eight moments, the same render before and after (the lever at its default, the director
on): lit edge p99 / lit share / fog. Stills, sheets (owner, before, after) and blind pairs in
`/private/tmp/claude-501/s/685908227486/scratchpad/shapeless/`, not checked in.

| moment | look | owner p99 | before | after |
|---|---|---|---|---|
| soft 16T10-10-42 | field | 0.048 | 0.049 / 0.538 / 0.055 | 0.146 / 0.518 / 0.056 |
| soft 20-14-41 | field | 0.106 | 0.124 / 0.744 / 0.349 | 0.158 / 0.707 / 0.314 |
| soft 19-39-05 | cells | 0.072 | 0.113 / 0.538 / 0.023 | 0.113 / 0.537 / 0.019 |
| soft 19-39-55 | galaxy | 0.148 | 0.170 / 0.285 / 0 | 0.172 / 0.281 / 0 |
| soft 19-35-55 | vortex | 0.036 | 0.079 / 0.333 / 0 | 0.250 / 0.247 / 0 |
| soft 19-28-36 | vortex | 0.070 | 0.131 / 0.341 / 0 | 0.117 / 0.418 / 0 |
| liked 20-12-28 | torus knot | 0.283 | 0.284 / 0.197 / 0 | 0.283 / 0.197 / 0 |
| liked 19-37-17 | sphere | 0.120 | 0.195 / 0.298 / 0 | 0.200 / 0.298 / 0 |

The fields and the slow vortex triple their sharpness or more, with the lit share within 0.09
and no fog rise. The fast vortex on Bushido (19-28-36) loses its clean hole: the sheets fill
the ring's middle, its lit share rises by 0.08 and its edge falls by 0.014, still over 0.10.
The cells (left out), the galaxy (a shape) and the two liked controls are as they were, within
the render's spread.

### Amendment: the vortex is left out

In a blind review the stills with the filaments won on the two fields and the slow vortex
(19-35-55), and lost on the fast one (19-28-36): its crisp ring round a clean dark hole became
a muddier, filled swirl. The pull was to give way where the look already has that structure.

- **Trial: give way on a fast flock.** The pull scaled by 1 minus a smoothstep of the directed
  top speed over 0.7 to 0.95, since the owner's snapshots held the slow vortex at 0.60 and the
  fast one at 1.02. But the slow vortex's 0.60 was its mingle in from the sheets; the render
  replays the look whole, at 0.91 against 1.01, and the vortex's spin is 2.2 in both. The pull
  gave way on both (19-35-55 0.074 / 0.340 / 0, 19-28-36 0.132 / 0.342 / 0). No directed value
  separates them with room: dropped, untuned.
- **Kept: the vortex is left out**, as the cells are. `LookShape.vortex` is its share of the
  look, mixed through a change like the cells', and the free share the pull reads is
  1 − formed − cells − vortex. The slow vortex loses its gain with the fast one's loss.

| moment | before | with the vortex | the top speed's give | the vortex left out |
|---|---|---|---|---|
| 19-35-55 slow vortex | 0.079 / 0.333 / 0 | 0.250 / 0.247 / 0 | 0.074 / 0.340 / 0 | 0.080 / 0.330 / 0 |
| 19-28-36 fast vortex | 0.131 / 0.341 / 0 | 0.117 / 0.418 / 0 | 0.132 / 0.342 / 0 | 0.129 / 0.342 / 0 |

The fields' pull is unchanged, and so are their figures.

## Alternatives considered

- **Light on the noise field's zero.** A drawn pattern over the body, not a gathering of it.
- **Curl noise alone.** Divergence free: it stirs a felt and never thins it.
- **A pull that holds everywhere** (no capture). Every particle ends on a sheet, the dark
  between grows, and the body shrinks as fine structure's settling density did (ADR 0416).
