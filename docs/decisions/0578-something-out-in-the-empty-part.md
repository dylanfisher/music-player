# 0578. Something out in the empty part of a view

- **Date:** 2026-12-24
- **Status:** accepted, unseen live; builds on [ADR 0573](0573-a-world-past-the-old-edge.md)

## Context

Plan entry 4w. The owner wants "one dense shape on a bigger infinite canvas", with particles, offshoots or
a hint of another shape in the empty part, and a shape alone on black only sometimes. The larger world
(ADR 0573) sent particles out on hits alone, so calm music and quiet looks left it black: over four song
maps of 95 s each, more than 40% of the frame was dark in 53 to 70% of the samples. A quarter of all samples
were that dark in a view the camera counts as not from outside, such as one of a ring or along a field form.

## Decision

**Some of the 6% that may leave are called out one by one, on any music, to where the view is empty**
(`OpenSpace`). They are those with the highest numbers; hits take the lowest. A called particle leaves the
body's kernels for the larger world's, and a soft pull that only sets a slow pace takes it to a loose place
of its own. Nothing is thrown, shocked or moved where it is drawn.

- **One family, no kinds.** Each look draws up to three masses from wide ranges: how far out, how long, how
  wide, how slanted, how many. By those a mass is an offshoot, a small far body, loose dust or a stream off the
  edge. About one look in seven has next to nothing. The track leans the number.
- **A mass is wisps**, uneven in size, along one slow flow, with loose particles about them.
- **The view decides how many and where** (`OpenSpaceView`): from the room between the body and the frame's
  edges, or the share of the frame counted dark, with the eye outside the body. It isn't `Pose.outside`,
  which is 0 on many views that leave black. As the view turns the masses follow it slowly round the body, never through it.
- **In a loud part** a hit's wave throws a share of them outward several times as hard, a new share every few
  seconds. The pull lets go of a fast one, so it coasts off the screen and drifts back.
- **The camera doesn't see them**, as ADR 0573's: its reach is counted on the first grid.
- **No lever of its own:** Larger World at 0 closes it.

## Alternatives considered

- **Throws on calm music** — rejected by rule 6.
- **The outer flock's own gathering and parting for them** — tried: the parting evened each mass out into a
  ball or a sheet with an outline.
- **Places on a smooth folded cloud** — tried: it drew either thin contour lines or flat dust.
- **A list of kinds to pick from** — rejected: a menu.
- **More particles than the 6%** — not needed.

## Consequences

- They weigh nothing measurable: at 2M, 3456x2234 and 120 Hz on the M5 Max the frame's mean went from 2.55 to
  2.45 ms on hard music and from 2.75 to 2.62 on calm, against the larger world without them.
- A kick keeps its snap (the fast particles' speed at its peak over its trough 1.46 to 1.47) and the
  picture its light (3 to 6% more, not less). The camera's mean distance moved by 0.1%.
- In a loud part the kicks smear the wisps, so what is out there is more dust than form.
- Beside a colored body on calm music they are white, as every sparse part is there.
