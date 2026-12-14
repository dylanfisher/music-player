# 0345. Where the hard-edged ball comes from

- **Date:** 2026-12-13
- **Status:** accepted
- **Amends:** [0276](0276-the-shapes-organic-treatment.md) (the body amendment's edge)

## Context

The owner, on 2026-12-13, with a screenshot: "we too often get the hard edged circle", the whole
flock as one ball with a sharp circular rim filling the frame. The fourteenth note had asked to
find where hard-edged spheres come from, measure how often one is on screen over the corpus,
and bound it: wanted sometimes, not often. ADR 0276's body amendment draws each showing's bound
softness evenly from 0 to 1, calls a showing hard under 0.3, and on music that isn't calm gives
the bound only 0.4 of the drawn softness, so on such music the bound's spring starts within a
seventh of the reach and keeps at least 72% of its pull in every showing. The reading was that
this second number made nearly every showing on hard music a hard wall.

## The measure

The prevalence run (`./scripts/visualizer-corpus prevalence`, `Ball`, 131,072 particles, a 480
by 270 frame a second) now keeps, beside the picture's ball figure, what the renderer told the
bound: its softness (`uniforms.body.x`), how far the look keeps the camera outside the flock
(`CameraFloor.outside`) and the camera's tier for the music (`CameraTier`). The state reading
is "the bound under softness 0.5, a look that shows it (no field form, no macro-event) framed
from outside (0.5 or more)"; the picture's is ADR 0276's hard ball, whole or cut (edge width
under 0.25 radii). Eleven corpus tracks from the render lane's cached features, no music file
read: 01 to 07 and 24 to 27, 8,167 samples.

| % of time | calm (4,519) | medium (2,493) | hard (1,155) | all |
|---|---|---|---|---|
| bound under 0.5, in view from outside | 13.1 | 57.6 | 40.8 | 30.6 |
| the picture's hard ball | 7.4 | 16.2 | 7.0 | 10.0 |
| frame fog over 0.2 | 8.4 | 6.5 | 1.6 | 6.9 |

By track the picture's hard ball ran from 5.0% (01) to 20.0% (24); 06, 07, 24 and 26 were 16 to
20%. The two readings agree poorly: 64% of the picture's hard balls fall in the state's frames,
but only 21% of the state's frames show one.

**Where the picture's hard balls come from**, by what the renderer showed: the older formations
26% of them (24% of their own time; the rings and the mirror most), the free flock 23% (15%),
the cells look 21% (27%), the sphere field form 9% (4%) and cymatics as a shape of places 6%
(25%). On the stills at 2 million particles and 1920 by 1080
(`.build/item11-edge/before/` in the main checkout, `Note17Stills`' edge shots) track 06 at 20 and 30 s is the
owner's picture: a ball of concentric rings with a crisp rim, the ball figure's edge 0.16 and
0.12 radii, the bound at 0.31 and 0.32.

**The bound's softness does not make the rim.** Over the same samples the picture's edge width
does not follow the bound's softness: the free flock's balls had a median edge of 0.48 radii
with the bound under 0.1, 0.25 at 0.2 to 0.3, 0.46 at 0.6 to 0.8. A probe of the flock's own
radial density (4,096 particles, the director off) shows why: every setting already thins over
the outer third of the reach; the rim in the picture is the silhouette of a filled ball under
the light, and of the rings' outermost ring, not the spring's last few percent.

## What was tried, and why none of it landed

On branch `item11-edge-shell-experiment` (1fc5e0d8, not merged):

- **Edge Shell**, a director-driven `Tune` (default 1, calm 0.2 to 0.5 times, hard 1 to 1.25
  times): each particle its own wall at the bound's whole pull, spread through a shell up to
  half the reach deep by its number, so the light fades toward the reach without the halo
  past it that ADR 0276 found to be fog. A wiring test showed it reaches the kernel (in its first
  version, walls spread evenly, the fifth of the particles with the deepest walls sat more than
  15% nearer the center than the fifth at the reach).
- **A rare hard edge**: each showing drew a hard edge (under 0.5) one time in ten, the rest
  evenly from 0.5 to 1, and the bound took the whole softness on any music.

| % of time | before | both | the old spring with the whole softness, no shell |
|---|---|---|---|
| bound under 0.5, in view (all eleven tracks) | 30.6 | 3.9 | |
| the picture's hard ball (all eleven) | 10.0 | 11.4 | |
| the picture's hard ball, 06 / 07 / 24 | 17.9 / 18.4 / 20.0 | 16.8 / 22.9 / 19.1 | 20.1 / 22.9 / 20.9 |
| frame fog over 0.2, all eleven | 6.9 | 7.5 | |

The walls weighted toward the shell's depth (17.2 / 24.4 / 19.1) did no better. The stills
(`.build/item11-edge/after/sheet.png`, before beside after) show the same rims on 06 at 20 and
30 s (edge 0.21 and 0.11), the same soft glow on 02, and on the calm track the shell made the
edge harder than the spring's halo (03 at 100 s 0.46 before, 0.37 after, on the scan of every
10 s). A director run on the generated hard signal put the state reading at 0.17 of the frames
with the change and 0.72 without, every frame with the bound in view; the picture did not follow, so the state reading is not a
measure of the fault and the change is not kept.

## Decision

Keep the measurement, not a bound on the bound: the prevalence samples carry the bound's state
and the camera's tier, and `Note17Stills` has the edge shots, which print the bound's softness,
the camera's outside share and the ball figure's edge for each frame. The bound's softness,
its draw and its calm share stay as ADR 0276 left them. The hard ball is bounded where it is
made: the looks that fill the bound densely and show it whole from outside, the older
formations (rings and mirror first, the plan's item 11 step 4), the cells look and cymatics,
and the light's saturation of a filled ball's silhouette.

## Consequences

- The picture's hard ball is 10.0% of the time over these eleven tracks and 16 to 20% on four
  of them; the owner's "too often" stands until those looks change.
- A later edge slice measures with the picture (`Ball` at 2 million particles on the edge
  shots, or the prevalence run), not with the bound's softness.
- The render lane in a worktree's `.build/visualizer-corpus/lane/` held these eleven tracks;
  their caches were remade for the current feature hash (6a44c385) from the corpus copies.
