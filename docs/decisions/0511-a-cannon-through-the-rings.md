# 0511. A cannon: a stream through the rings' hoops

- **Date:** 2026-12-22
- **Status:** accepted

## Context

Plan entry 4i, round 8. The owner, on Traversable Wormhole at 5:35, a frame of the rings look:
"spherical cannon shape that then funnels particles through its central shaft, or swimmers
congregate and swim through it". The steer pass is at its limit (ADR 0505), and only forces may
move particles (rule 17).

## Decision

**The director draws it** (`Cannon`, Cannon, default 1) as the rings come in, from the track's
seed and the count of changes: 10% of showings on the softest parts to 60% on the hardest and
most driving. Each draws its shaft, wall, breech, mouth, stream, way and voice. A third are the
swimmers', whose share rises through `SwimmerShowing`, its one owner. The bass or the lead sets
the stream's pace and girth, eased; a kick starts a slug; a drop throws the plume further. It
eases with the rings' share, and out under a takeover, a macro-event or a rest.

**A pass of its own moves the particles** (`cannonParticles`), after the steer and only during a
cannon, its lanes in the split's buffer slot (ADR 0509). It eases each velocity toward a flow in
the rings' own frame: in at the breech, down the shaft, out as a plume, back round the outside;
the rest are held in uneven hoops. Each particle goes round the axis at a speed of its own, so
what arrives on one side spreads.

**While it shows, what fights it gives way by its amount:** the rings' own pull, whose springs
hold every particle to a plane and stopped the way back; the orbs' push, which left round holes
in the hoops, and most of their pull and spin; the body's parts.

**The framing keeps one end** (`CameraFraming.end`): the mouth's, 0.9 rad off the axis. The
existing alignment picks the nearer end and lets go side-on. A view from above and one down the
axis give way, as each lets the framing go. The camera follows the rings' share, not the forces'
slower ease, under which the eye rose over the top and turned back. No hit moves it.

At 0 nothing is drawn and no pass runs.

## Alternatives considered

- **Keep the rings' pull and add the flow** rejected: the stream stopped at the planes.
- **A term in the steer kernel** rejected: every frame would pay for it.
- **Stronger eddies on the way back** rejected: the wave has divergence, so it clumped the flow;
  the spread round the axis does the job.

## Consequences

- At 2M on the primary Mac a step takes 2.73 ms at the median during a cannon, against 3.11 for
  the same seed's plain rings, whose own passes stop. One short run on a busy Mac; the pass alone
  wasn't timed, and the second Mac wasn't measured.
- The flow's `exp` arguments are clamped, and the finite test asserts no particle was ever lost,
  since `FiniteFlock` would hide one.
- Guessed, unjudged live: the chances, the sizes, the paces and grips, and the plume's reach.
- Judged on stills over generated hard music, two seeds. Some hoops beaded into bright knots.
- **Amendment, 2026-12-22: no beads.** The steer gathers the flock a grid cell at a time, and on
  a thin hoop the particles that hardly moved round it packed into the cells, a bead in each.
  Every hoop's particle now runs off the hoop's turn by 0.45 to 0.9 radii a second, one way or the
  other, and the thinnest hoops are wider. A wave of paces along the hoop was tried and left out:
  strong, it heaped the hoops into lumps; weak, it changed nothing.
