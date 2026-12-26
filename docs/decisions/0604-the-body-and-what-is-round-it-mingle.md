# 0604. The body and what is round it mingle

- **Date:** 2026-12-25
- **Status:** accepted, unjudged; builds on [ADR 0603](0603-flocks-of-their-own.md)

## Context

The owner, on a ring seen from far off (round 26): "i don't like the fuzz of particles that stick around
the dense ringed shape and make it look set apart from the background. at this scale, i'd like to see more
particles escaping the dense shape and intereact with the background sometimes". A view from far off is
one where the body is small on the screen (`FarView`, ADR 0596).

## Decision

**By how small the body is on the screen, the even fuzz round a dense shape goes home or lifts off, and what
goes between the body and the flocks out there runs in streams, both ways.**

- **The fuzz** (`FuzzHome`) is what is sparse with something dense within 0.3 body radii of it. A slow
  field in patches decides where it goes back into the shape and where it lifts off along a flow, so the
  edge is clean in most places and frayed in a few that move. It is a small pass over the flock's list
  after the steer, which reads three more points of the grid for the sparse particles alone.
- **The streams** (`streamPull`): a particle on its way to a flock of its own is drawn in toward one bent,
  slow line between the two, narrower in the middle than at its ends, and frayed by slow folds.
- **Back again.** Up to three in ten of those called out are on their way back to the body at any time, each
  by a lot drawn anew every 16 to 38 s, and leave again after.
- **The flocks are a little likelier** the smaller the body is.

It runs under Flocks of their own (ADR 0603), none of it at 0, and none close to the body. All of it is slow
forces; no hit starts any.

## Alternatives considered

- **Dimming the fuzz** — rejected: what is there would still not move, and rule 17 keeps the drawing out of it.
- **A stronger pull of the form on every particle** — rejected: it packs the form itself, and the steer is
  full (ADR 0505).
- **Letting the fuzz leave the body for good** — rejected: only those picked by their own numbers may, or a
  long part would empty the body (ADR 0573).

## Consequences

- With no flock out there no stream runs, and the fuzz still goes home.
- A look that is sparse all through has little fuzz by this measure and keeps its haze.
