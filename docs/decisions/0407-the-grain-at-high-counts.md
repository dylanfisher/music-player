# 0407. The grain at high counts

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 1. The owner calls many of their frames "too soft and fuzzy", and
the research for this item found the particle count to be the main cause: at the 4,000,000
the app draws on an M5 Max, the same look, second and seed reads about half the sharpness
(ADR 0400's lit edge p99) it reads at the 500,000 the corpus sheets draw. The light per
particle falls with the count so the total stays (ADR 0247), so at eight times the count
each particle is an eighth as bright and the strands and grain that read at 500,000 merge
into felt.

Two levers were to be tried in order: the sprite's radius shrinking with the count, then
the light concentrated on a share of the particles.

## Decision

**The sprite's radius was not tried: it draws nothing in these frames.** With the default
streaks (`joined`), every particle is a one-pixel line (`streakOf`, the tiles' lines); a
soft sprite of `spriteWidth` is drawn only in a field takeover's morph, under
`takeoverSprites`, or with the streaks set to sprites. None of the owner's twelve moments
judged here was in a takeover, so a radius that shrinks with the count would leave every one
of them bit for bit as it was. A one-pixel line can't be drawn thinner.

**Grain at High Counts** (`denseGrain`, 0 to 1, default 0, in the panel's particles
group beside the sprite radius): past `FlockRenderer.grainCount` (500,000) particles, a share
of them `grainCount` over the count, picked by their own number (`fract(w · 4099)`, apart
from the brightness law's and the accents' picks), takes the light the rest give up; the
rest keep `1 − denseGrain` of theirs, and the share's gain is set so the total light is
kept. It is applied to the brightness law in `particleLight`, in the steer kernel, so every
pass that draws a particle's light (the lines, the sprites, the trails, the accents) draws
the same. At 500,000 or fewer the share is every particle and the branch isn't taken: the
draw is today's bit for bit (`DenseGrainTests`). At 4,000,000 and 0.75, half a million
particles are each 6.25 times as bright as an even share and 25 times the rest.

## Evidence

The twelve moments of the owner's snapshots (ADR 0406's render, 4,000,000 particles, 1728 by
1056, 120 fps), the render's lit edge p99 / lit share / fog, and the owner's frame's p99:

| Snapshot | Look | Owner p99 | Before | 0.5 | 0.75 |
|---|---|---|---|---|---|
| soft 19-39-05 | cells | 0.072 | 0.109 / 0.533 / 0.015 | 0.170 / 0.520 / 0.020 | 0.208 / 0.493 / 0.015 |
| soft 19-41-49 | galaxy | 0.075 | 0.216 / 0.160 / 0 | 0.228 / 0.154 / 0 | 0.238 / 0.144 / 0 |
| soft 19-46-08 | sheets | 0.041 | 0.074 / 0.552 / 0.025 | 0.111 / 0.540 / 0.025 | 0.139 / 0.523 / 0.023 |
| soft 19-35-16 | sheets | 0.082 | 0.153 / 0.427 / 0 | 0.209 / 0.402 / 0 | 0.240 / 0.380 / 0 |
| soft 19-35-55 | vortex | 0.036 | 0.048 / 0.402 / 0 | 0.075 / 0.394 / 0 | 0.096 / 0.396 / 0 |
| soft 19-28-36 | vortex | 0.070 | 0.096 / 0.336 / 0 | 0.132 / 0.327 / 0 | 0.166 / 0.315 / 0 |
| soft 19-39-55 | galaxy | 0.148 | 0.171 / 0.388 / 0.029 | 0.197 / 0.334 / 0 | 0.230 / 0.299 / 0 |
| soft 20-14-41 | field | 0.106 | 0.124 / 0.797 / 0.435 | 0.185 / 0.742 / 0.409 | 0.231 / 0.675 / 0.421 |
| liked 20-12-28 | torus knot | 0.283 | 0.210 / 0.210 / 0 | 0.224 / 0.200 / 0 | 0.244 / 0.187 / 0 |
| liked 20-04-22 | cymatics | 0.213 | 0.166 / 0.357 / 0 | 0.194 / 0.342 / 0 | 0.221 / 0.308 / 0 |
| liked 19-45-33 | torus | 0.166 | 0.095 / 0.255 / 0 | 0.146 / 0.258 / 0 | 0.176 / 0.245 / 0 |
| liked 19-37-17 | sphere | 0.120 | 0.197 / 0.295 / 0 | 0.214 / 0.290 / 0 | 0.229 / 0.284 / 0 |

At 0.75 every soft moment reads 0.096 or more (from 0.048 to 0.216 before), no lit share
rises, the fog doesn't rise, and the liked moments read sharper too. 0.5 leaves the vortex at
0.075. The stills (`/private/tmp/claude-501/s/685908227486/scratchpad/snapshots-round-1/as-seen/`,
`before/`, `after-grain50/`, `after-grain75/`) show the felt turned to distinct hairs; a
shape keeps its body, and the dark round it gains a sparse scatter of brighter streaks.

The figure rises partly because it reads grain: a felt and a field of distinct hairs of the
same form differ in the lightness's change a pixel even with no new edge. The renders read
sharper than the owner's own frames before the change too, because the render's camera and
the director's history differ from the owner's play (ADR 0406); several of the owner's soft
frames are the camera inside a field that fills the frame.

## Alternatives considered

- **A smaller sprite at high counts.** Draws nothing different in these frames (above).
- **Fewer particles on fast Macs.** Gives the 500,000 grain back and the GPU time with it,
  but the cap is the owner's to choose, not this item's.
- **A sharpening pass.** Ruled out: a pixel filter, not the particles.

## Consequences

At 4,000,000 the picture is a brighter half million over a dim felt: finer than the 500,000
render, coarser than the 4,000,000 felt. The corpus sheets at 500,000 are unchanged.

The cost is a few instructions in the steer kernel. Timed at 4,000,000 and 1728 by 1056
(`FlockPerfTests`, hard, calm and burst, a run each way and then each way again in the other
order, at load 3 to 12 from other worktrees), the particles pass's mean read 2.5 and 3.5 ms
on hard with the grain at 0.75 against 3.9 and 4.0 ms at 0, 3.9 and 3.2 ms on burst against
4.2 and 4.4 ms, and 1.0 and 1.6 ms on calm against 1.3 and 1.6 ms. The spread between runs
is as large as the difference, so the read is no cost, not a saving.

## The default is 0

A blind judge saw six of the moments at 0 and at 0.75, the order drawn per pair, and chose
the grain in three and the smooth draw in three. The grain gave the soft mid-frames an edge
(sheets, a vortex, the torus knot's ribbons) and cost the others their smooth body and clean
dark (confetti on the cells seen close, specks in a ring's hole). By the quality round's rule a
change the judge does not prefer does not become the picture, so the value ships at 0, which
is today's draw bit for bit at every count. It stays in the panel for the owner to try on
their own screen: 0.75 is the setting the figures above were taken at.

