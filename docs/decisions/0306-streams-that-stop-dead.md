# 0306. Streams that stop dead

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 7, part 2 (rule 4, everything eases): particles in a stream or a jet
went from fast to still in one frame. Measured on the GPU at 16,384 particles (docs/plan.md,
item 7, the table), each particle's largest change of speed between two frames over the top
speed, three causes made a step: a shape's speed past the top (`hold.top`) held whole until
its weight reached 0 (the jet's stream share, 1.93 times the top in that frame); rain's cloud
branch taking a re-entered drop's top to the flock's in one frame (1.14); and the steer
kernel's guard at 0.98 of the grid, which took a thrown particle's outward speed in one step
(2.11 on hard music, 2.63 after a burst). With Soft Speed Limits off the hard clamp turned each
fall of the top into a fall of the speed in the same frame.

## Decision

**A stream's top follows the weight**, as its pull does through `perPull`: in
`shapeMusicDelta` the jet's, rain's and the attractor's stream tops are multiplied by the
shapes' weight (`u.shapeLook.w`), and in `shapeHold` the fields' too, and each slot's top by
the particle's share of it. On a steady shape both are whole, so its picture is unchanged.

**A re-entered drop carries its speed into the cloud.** In rain's cloud branch the top is the
particle's own speed times `exp(-ceilingRate · dt)`, up to its stream's: it loses what it has
past the top at the soft limits' rate past their ceiling (`FlockSpeedShaders.ceilingRate`, 16
a second), so both settings ease alike. It is not multiplied by the weight, which would cut
what already eases. A cloud particle under the top is unchanged.

**Rejected: easing the hard clamp itself.** Letting every speed over the top fall at the
ceiling rate fixes every fall of the top at once, but the hard clamp is the comparison setting
ADR 0294 keeps, and `softLimitsChangeTheSpeedGradually` pins it rescaling every velocity in one
step when the top is lowered. Each cause is eased where its top is set instead.

**The grid's edge is a force** (`gridEdgeBrake`): past 0.75 of the grid's half width a particle
moving out is slowed at the rate that stops it at the guard, its outward speed squared over
twice the distance left, at most that speed in a step, eased in over 0.05 of the grid. It acts
whole under the soft limits, as the bound's wall does: it is a limit of the space, not a steering
force. The flock inside its bound never reaches 0.75 of the grid (1.2 radii). The guard stays for
anything still past 0.98, and the two share `FlockSpeedShaders.gridEdge`.

## Not done

- The attractor's free particles beside its dense strands are thrown between the top and the
  lowest speed in one frame by separation (0.67 of the top for 3% of the flock, steady). It is
  the flock's own answer to a dense shape, not a fall of a top; easing it means weakening
  separation near any dense form, which moves every formation's tightness.
- With Soft Speed Limits on, hard music still steps by several tops a frame through the whole
  flock: the turn-and-speed split scales a struck particle's push along its velocity by its top
  over the panel's, up to about 20. Another branch caps that scale at 1.

## Consequences

- With the toggle off, a fading jet's largest one-frame drop of a held particle's speed falls
  from 1.93 to 0.67 of the top (on, 3.16 to 0.90); driven rain's from 1.14 to 0.50 (on, 0.22);
  a burst's at the grid's edge from 2.63 to 0.49 (on, 4.53 to 2.31).
- The steer kernel changed: the `.soak` suites that read it run on `mbp2021` before landing.
