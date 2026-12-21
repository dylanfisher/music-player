# 0490. Strands that escape far out

- **Date:** 2026-12-20
- **Status:** accepted; superseded in part by `0493-escape-strands-emerge-from-a-field.md` (the
  drawn strands and their share became an escape field)

## Context

Phase 99, plan entry 4c. The owner, round 8, at Tree Hopping 1:31: "wispy trails of particles
extending far off in various directions ... to make the space we are looking at seem much
bigger ... allow and encourage, not a hardfast rule"; at Gantz Graf 0:51: "strands/tendrils
extend way off in some directions - creating unique asymmetrical forms ... research on
Ikebana". Ikebana's rule: three lines at about 1, 3/4 and 9/16 of each other's length, at
unequal angles from one compact base.

Two tries came before. ADR 0276's dropped try B gave 30 to 50% of the particles a looser
bound. Their tendrils were what the owner described, but they moved the reach the camera floor
frames (the radius holding 80% of the light), so the camera stood back and a soft field became
a ball on black. `EdgeEscape` (round 1, branch `worktree-agent-a96bddef3e0b4c5b1`, never
judged) let up to 40% of the flock through the wall wherever a hit threw it out hard, faded it
past the grid's guard and put it back inside the body unlit: many particles, every way, and a
respawn.

## Decision

**Escape Strands** (`EscapeStrands`, a director lever, default 1). On each change of look a
stream of the track's seed draws whether the showing has strands: 15% where the part is calm
up to 35% where it is loud (half the part's energy, half the music not calm), then two or three.
All leave one side: each 0.2 to 0.95 radians off a drawn side way, at uneven turns round it.
Their far points lie 1, 3/4 and 9/16 of a longest 1.5 to 2 body radii past the edge. Each
waits 0 to 1.5 bars, grows in over 1 to 2, holds 8 to 24, and falls back over 2, each ease at
least 2 s. A strand still out when the look or the track changes falls back before the new
draw takes its slot, so a point never moves while it pulls. The points sway 0.25 radians over
24 to 48 s and each curve bows off the line, so the streams curve. The lever scales the
chance, the length and the weight.

**The force** (`EscapeStrandShaders`, in the steer pass beside the voice's figure). Each strand
holds 2% of the particles by their own number, as the melody path holds 4%, and springs each
toward a place of its own on a curve from 0.8 of the reach, through the bow, to the far point,
plus a ball that narrows toward the tip and swells and thins along the stream. The curve grows
with the weight, and the weight gives back that share of the bound's spring and the grid's
brake. While a strand is out its particles skip the bound's band, the outline's pass and the
grid's guard, so they reach past the grid; as the weight eases away the bound takes them back.

**The camera** frames the body. The splat counts nothing past the grid, so a particle out there
adds nothing to the reach, the lit share or the fog; inside it the strands hold at most 6% of
the light, where try B moved half. `EscapeStrandTests` holds the reach within 5% with one
strand out. No camera move answers a strand.

With no strand out the steer pass skips it all and the kernels' output is as before, bit for
bit (`BoundOutlineHash` with the lever at 0); at 0 the director is as before
(`atPartShareZeroTheDirectorIsAsBefore`).

## Alternatives considered

- **Leaving the strand particles out of the reach count** — not needed: past the grid they
  aren't counted, and inside it a thin share barely moves the 80% radius.
- **Scaling the bound's own lines by the weight** — rejected: it changed the kernel's
  rounding with no strand out, so the output wasn't bit for bit; the pull gives the share back.

## Consequences

- `Direction.escapeStrands` reports the largest weight; its row moves in the drift test.
- The camera frames the body, so a strand toward or away from the camera, or up past the frame's
  height, is mostly out of the picture; across the view it reads as a wisp off the body.
- Left: unjudged on Tree Hopping 1:31, Gantz Graf 0:51 and a calm track; the chance, lengths,
  share and width are first guesses.
