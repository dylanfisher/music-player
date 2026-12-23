# 0491. A hit's edge push in patches

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Round 7 (plan item 99, entry 4), Shackleton 1:55, with the edge band at 0.85, Edge Swing 0.64
and Kick Hardness 2.37: "it might make sense in quick bursts on a fast song, like a techno
track, but here it would look better if only some parts of the form was responding that way,
and the jagged explosions could have varying degrees of intensity".

What drew the spray, read from the steer kernel: every hit acts the same in every direction
from the form's centre. A particle a hit's light reaches has its top speed raised by Hit
Speed times how hard it was struck (`u.hits.y`, near 7 on the generated hard music), and the
low onset's shock shell (`ShockPush`, sized by the kick's weight times Kick Hardness), the
kick's wave and thump (`wavePush`, `u.kick`) and its throw (`KickThrow`) push it and add to
that top. Once the top is past what the bound's spring holds, the bound's band (`boundBand`,
`u.body.w`, ADR 0346) stops each particle at a turn-back radius of its own, drawn from its
number, from 0.55 of the reach to the reach. So the whole outline flew out on each kick and
was stopped at a ragged, particle-by-particle radius. Nothing chose which part answered. On
the generated hard music the lift, not the pushes, carries most of the speed.

## Decision

A pass after the steer (`EdgePatchShaders`) takes back, outside seeded patches of the
boundary, the share of a hit the particle doesn't keep: of the pushes above, read at its place
before the step as the steer read them, and of the top speed's lift, a particle past the top
it keeps slowed to it. The share kept is a mask over the directions from the bound's centre:
four soft caps, each with its own strength from 0.3 to 1, their edges bent by a slow warp of
the direction so none reads as a circle, and 0.1 outside them. The caps cover a share of the
directions the director sets (`EdgePatches`): a third by default, eased to the whole outline
for one bar now and then (three bars in ten, never two in a row) where the part is hard, as
the camera's tier reads it, and the beat is 0.48 s or shorter (125 BPM and up). The caps are
drawn again on each kick heard, or each beat with none, from a stream of the track's seed.
The share eases up over 0.4 s and down over 1.5 s. The light on a hit stays whole. Behind
Edge Patches, default 1; at 0 the director steps nothing and the pass doesn't run.

## Alternatives considered

- **Mask the edge band** — rejected: the band only stops what the hit threw; masking it lets
  the unmasked directions fly to the grid's guard and pile there as a hard disc.
- **Scale the pushes inside the steer** — tried: even multiplied by exactly 1 at the lever's
  0, the steer's rounding moved and `BoundOutlineHash` changed (ADR 0378), so it's a pass.
- **3D value noise thresholded by the share** — rejected: the share of a noise field over a
  threshold isn't the threshold, so the director's share wouldn't be the share covered, and
  per-patch strengths need a second field.
- **Reseed in the renderer on its own shock** — rejected: the seed is a director value
  (rule 7), and the tests read it there.

## Consequences

On most music a kick now throws out a few soft patches of the boundary at their own strengths
and the rest of the edge barely speeds up. On the generated hard music at Kick Hardness 2.37
the pass takes back 8 to 26% of the outer half's speed by direction four frames after a kick.
The pass's top speed is the steer's but for a shape's hold, a mingle and the build's rise, so
under those it may slow a struck particle a little more than its own lift. The snare's throw
and scatter are not masked: they already take a part of the body. Acid Rise's edge roughening
(entry 4a) can drive the same mask. Unjudged on Shackleton 1:55.

## Amendment, 2026-12-22: an acid line roughens the edge (plan entry 4a)

While an acid line leads, the share rises with Acid Rise's own rise (its resonance heard, times
how open its filter is) from a third to 0.6, and falls back as the line closes. Kicks still time
the edge: the line only sets how much of it a kick throws. A hard bar's whole outline is the
larger and leads, and a synth swell takes the edge from the line as it takes its flow (rule 12).
The share is the only value that grows; the patches' strengths and seeds are drawn as before, and
no light is added. At Acid Rise 0 the share is as before, bit for bit. The 0.6 is a guess.
