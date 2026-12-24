# 0544. Unseen spheres

- **Date:** 2026-12-23
- **Status:** accepted for the key; its hard surface is softened by [0549](0549-softer-spheres.md)

## Context

The owner wants "a sphere that pushes away while the particles get plunged towards it", seen "only
because of the particles hitting it", any number of them, of any size and force (plan entry 4v).
The orbs' push is a spring, so particles gather in a soft band and nothing stops.

## Decision

**One system.** A set is 1 to 12 spheres, each a place, a radius, a pull, a bounce, a hold, a spin
and a hiding (`UnseenSpheres`), drawn from the track's seed and the count of sets. A black hole, a
crowd or a pair that meets is a draw of these values, not a mode with code of its own.

**A contact, not a spring** (`ballContact`). The last pass after the steer works out where a
particle's path meets the sphere and turns its velocity, so it ends the step on the surface. The
step carries that velocity, so nothing is placed by hand (rule 17). It tests the path, since a fast
particle crosses a small sphere in one step.

**By halves the contact looks three steps ahead**, not two: a sort can hand a particle to the other
half of the flock (ADR 0536), which then coasts it twice. At two, up to 8% of a radius was crossed
after a sort.

**Half of each sphere stays bare.** A skin held evenly showed as a thin whole ring, a glass bubble.
Now broad lobes that wander say which sides hold, as much of the sphere against as for. What lands
on a bare side slides toward the others or leaves.

**Hiding is light alone.** What is behind a sphere, as the eye sees it, loses its light in the same
pass. It comes in 3 s after the sphere starts, or a dark disc shows before anything has landed.

**The pull and the contact are functions of a middle, a radius and a velocity**, so a slam's surface
or a passing mass (entry 4u) can use them.

The levers are Spheres, default 1, and Sphere Hiding. O brings in a set and rolls the next.

## Alternatives considered

- **A stiffer spring in the orbs** — rejected: it overshoots at a stiffness that looks hard, and the
  passes after the steer push particles through it.
- **Moving a particle onto the surface** — rejected: a jump at draw time, against rule 17.
- **A drawn rim** — rejected by the owner: the edge is the particles.
- **A buffer of each particle's state on a sphere** — rejected: its hold and release follow from its
  number and the clock, and a buffer would have to survive the sort.

## Consequences

- The pass must stay last in `AfterSteer.passes`: one after it could put particles back inside.
- What falls borrows a hit's light to pass the top speed, so it brightens a little.
- The slow trails keep the light of what a moving sphere has come to cover.
- Every range is a guess from stills of generated music.
