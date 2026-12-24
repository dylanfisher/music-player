# 0549. Softer spheres

- **Date:** 2026-12-23
- **Status:** accepted for the key, unseen live

## Context

Seen live, the unseen spheres (ADR 0544) looked "too obvious" to the owner. Every particle rested
within 1.2% of the radius, a thin line all round, and hiding cut a clean disc. One sphere also held
half the flock in 10 s and left a small picture. The owner asked for "orbs with very small and strong
pushing forces" (plan entry 4v, ideas 1 and 2).

## Decision

**A short push before the contact** (`ballSurface`, `ballPush`). Each particle feels a steep push from
a distance of its own, up to a quarter of the radius, longer on some sides than others and slowly
changing, and the sides stand a little in or out. The push is solved at the step's end, so it doesn't
overshoot however steep. How soft is drawn for each sphere, one in about fifteen near crisp. At 0
only the hard contact is left, for other features.

**Hiding frays as the surface does**, each particle by its own share, or it draws the circle the
particles no longer do.

**Each sphere draws its own share of the flock**, 10 to 30% for the largest, by the particle's number.
The rest only make way.

## Alternatives considered

- **A blurred or drawn edge** — rejected: the edge is the particles, and nothing blurs pixels.
- **A count of what each sphere holds, to stop at a share** — rejected for now: it is read back late,
  so a run would no longer repeat.

## Consequences

- Particles come up to 15% of a radius under the nominal one where a side stands in.
- A large sphere in a dense look still has about half the flock round it: it displaces what it
  doesn't draw.
