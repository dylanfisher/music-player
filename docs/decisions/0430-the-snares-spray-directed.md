# 0430. The snare's spray, directed

- **Date:** 2026-12-16
- **Status:** accepted; amends [0370](0370-the-snare-as-a-throw.md) (its throw of each particle,
  its band, strengths, turn aside, allowance and light stand)

## Context

Phase 99, item 23, part 3. Two of the owner's snapshots on Scion's "Emerge" (2026-12-16, at
86 s and 136 s, a drop on a hard track, 123 BPM):

- "when the snare hits and the particles spray, i notice it usually sprays to one side, then
  to the opposite. this is fine sometimes, but it should not always be like that. e.g.
  sometimes it sprays in increments going around 360 degrees, or in various different ways"
- "in the snare hits, it is often a pretty extreme effect compared to others (kick drum is
  hardly noticeable). so - sometimes the snare can spray bigger, and sometimes spray smaller.
  sometimes the snare can spray a little bit in all directions, etc. these should all be
  parameters that the director can manipulate"

The throw (ADR 0370) always went along the camera's right, each snare the other way, at one
size: Snare Twist times the director's kick, times Snare Twist Push.

## Decision

**A spray drawn with each look** (`SnareSpray`, Choreography). With each change of look
(`LookDirector.changes`) the director draws a scheme, a size and a spread from a stream of
its own (the track's seed `^ 0x04305A4E`), so its other draws keep their order. The draw holds
until the next change of look. Before the first change it is the old throw (`Draw.sides`: one
side then the other, size 1, spread 0).

| scheme | share of looks | the way of each snare |
|---|---|---|
| sides | 0.3 | along the camera's right, each snare the other way (the old throw) |
| steps | 0.3 | the last way turned by 45, 60, 90 or 137.5 degrees, one way round |
| drift | 0.2 | the last way turned by 9 to 34 degrees, one way round, ± up to 29 degrees |
| around | 0.2 | every way at once: the spread whole |

The way lies in the camera's plane, a unit along its right and up (`Direction.snareWay`); the
throw fans out across it as it fanned out along the up before.

**Size** is 0.4 to 1 of the old throw, drawn evenly: the old size, which the owner found
extreme, is the top. Within a look the hit's own size scales it as before (Snare Twist times
the director's kick).

**Spread** is 0 to 0.5 for the schemes that throw one way, and 1 for `around`. In the steer
pass (`SnareSpread.sprayWay`) the share of a particle's way along the throw and its fan is
`1 − spread`, and its own turn aside grows from 1 to 2: at the whole spread each particle goes
its own way, and the mean push is nothing. The throw's size falls by half at the whole spread
(`spreadShrink`), so a spray every way is a small one: 0.2 to 0.5 of the old.

**Lanes:** no new uniform. `snareWay.xyz` is the throw's way in the camera's plane, signed;
`snareAxis.xyz` the way across it, and its unused w the spread. At spread 0 the kernel takes the
old expression, and the lanes are the old ones bit for bit (`1 · right + 0 · up` is the right),
so `Draw.sides` at size 1 is the old throw exactly.

## Measured

`HitStills.measureAnAnswersRigidity` (ADR 0370), 300k particles, on this Mac (mbp2021's GPU
lock was held by a stuck run all day), the snare held to each spray by
`VISUALIZER_SNARE_SPRAY`; `sides,1,0,0` is the old throw. Its figures on the generated bar
match ADR 0370's (affine 0.18 to 0.19, translation 0.14 to 0.15), as the bit-for-bit path
says they should. Rms move in radii at 117 ms, and the affine share at its most over 0 to
233 ms (translation at that frame in brackets):

| spray | the bar at 10.5 s | 17-josh-wink at 34.4 s |
|---|---|---|
| sides, size 1 (the old throw) | 0.117, 0.19 (0.15) | 0.052, 0.22 (0.20) |
| steps of 90°, size 1, spread 0.25 | 0.118, 0.15 (0.11) | 0.044, 0.13 (0.12) |
| drift of 20°, size 1, spread 0.25 | 0.086, 0.12 (0.09) | 0.044, 0.13 (0.12) |
| around, size 1 (spread 1, so half size) | 0.078, 0.00 (0.00) | 0.033, 0.00 (0.00) |
| sides, size 0.4 | | 0.021, 0.22 (0.21) |
| steps, size 0.4 | | 0.018, 0.13 (0.12) |
| drift, size 0.4 | | 0.018, 0.13 (0.12) |
| around, size 0.4 | | 0.013, 0.00 (0.00) |

The affine share rises with no scheme: a spread takes it down, and the way and the size leave
it where it was. A scheme with no spread throws as the old throw does, turned, so its share is
the old one's.

**The kick beside the snare.** The kick's answer (Kick Wave and Thump at 0 in the second run)
against the snare's, rms move in radii at 117 and 233 ms:

| track, hit | kick | snare, the old throw | the director's own draw | kick over snare, before and after |
|---|---|---|---|---|
| 17 at 34.1 / 34.4 s | 0.005, 0.019 | 0.052, 0.093 | 0.027, 0.056 (sides, 0.61, spread 0.29) | 0.10 → 0.19 |
| 34-caspa-bushido at 70.1 s | 0.011, 0.015 | 0.186, 0.249 | 0.145, 0.201 (sides, 0.89, spread 0.40) | 0.06 → 0.08 |
| 30-edrush-wormhole at 30.2 s | 0.016, 0.029 | not measured | | |

On 30 neither snare measured (30.2 s, 45.0 s) moved anything: a throw from a snare under
0.45 s before was still running, and one runs at a time, so the snare there started none. The
kick's move is mostly the thump's, a scale of the whole body: affine 0.72 to 0.86 on 34 and
0.89 to 0.96 on 30 over its first 117 ms.

The kick reads at well under half of the snare on all three. **Its existing strengths were
tried and are not the fix:** Kick Wave Push's hard range doubled (0.85–1.55 to 1.7–3.1; 1.74
and 2.00 at the hits on 34 and 17) moved the kick's answer on 17 and 34 by under 5% (0.0049
against 0.0051 on 17, 0.0111 against 0.0110 on 34, at 117 ms) and on 30 by 24 to 34%; the
wave's front moves out at 2 radii a second and has crossed little of the body by 233 ms. The
thump, which carries the kick's move, is a scale of the whole flock, which the owner reads as
a lens; raising Thump Push would raise that. The change was reverted. **The snare's size range
is the fix that lands**: the director's draws put the snare at about 0.56 of the old on
average (sizes 0.4 to 1, less with spread): at these hits the kick's share of the snare goes
from 0.10 to 0.19 on 17 and from 0.06 to 0.08 on 34, with no whole-body move added. What would
make the kick itself read is a question for the owner (below).

The owner's two snapshots could not be rendered: "Emerge" is not in the corpus, and its file
is on the share, which nothing here reads. Their directed values: the director's kick 0.67 and
0.63, so a snare's size (Snare Twist 0.8 times it) of 0.54 and 0.51 and a kick wave's the same;
Snare Twist Push 1.04 and 1.28, Kick Wave Push 1.08 and 1.45, Thump Push 1.19 and 1.07. The
light column of the tables (each pixel's change, over the frame's mean) grows with any move,
since a particle a pixel away changes it, so it does not tell the answers' light apart and is
left out above.

## Consequences

- `SnareSprayTests`: the draws' shares over 4,000 seeds within 0.03 of their weights and none
  over 0.34, the sizes spanning 0.4 to 1; each scheme's successive ways; on a director over
  150 s of hard music with snares, the spray moving only on a change of look; the sweep's size
  times the spray's share. `SnareSprayWiringTests`: the renderer throws along a step's way,
  spreads at the whole spread with no higher affine share, and halves at size 0.5.
- `HitStills.measureAnAnswersRigidity` holds a spray with `VISUALIZER_SNARE_SPRAY` and reads
  the frame's light change beside the move.
- The steer kernel changed: the soak runs before landing.
- Open for the owner: the kick still reads at a fifth or less of the snare on hard music. Its
  own read needs either a larger thump (a whole-body scale) or a kick answer that throws each
  particle its own way, as the snare's does; neither is in this change.
