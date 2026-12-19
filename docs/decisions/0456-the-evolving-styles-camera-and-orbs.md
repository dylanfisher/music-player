# 0456. The evolving style's camera and orbs

- **Date:** 2026-12-19
- **Status:** accepted; the neighbours, the hold's weight and the home lift are proposals, for
  the owner to overrule
- **Builds on:** [0452](0452-an-evolving-style-over-the-looks-numbers.md),
  [0454](0454-the-evolving-styles-shape-relay.md),
  [0455](0455-the-evolving-style-drifts-while-paused.md)

## Context

Phase 99, item 25. Since ADR 0454 the style relays the formations, but at each of the
director's own changes the look's camera move (orbit, push, above, inside), its orb arrangement
and its orb count are still fresh picks: a section's change redraws the camera half the time
and the orbs four times in ten, to any other move or arrangement and any count in the band.
The plan's first slice kept "palette, camera and orbs on today's picks"; the owner's round 4
asks for one fluid slow camera move.

## Decision

**Which boundaries.** The shape relay's: a section's, a share's or a stay's, a calm drift's
(`LookBlend.reasons`), not from a takeover nor to one asked for, not while paused, not in the
audition. At each the style draws once from its own random (`CameraOrbsRelay`, seeded from the
play's seed) and takes it below Evolving Style: at 0 none, and nothing is drawn.

**Hold or one step.** Where the director's pick changed an axis, the style keeps the one on
screen or steps to a neighbour of it instead: the orbit to push or above, push to the orbit or
inside; the paths to a ring or a solid, a ring to the paths, a line or a solid; the count by
one, never further outside the band the director draws from. Holding weighs as every open step
together, so about half such changes hold. Each step is weighed as the director weighs it (the
kept looks' lift for the camera too), three times where a home near the music has it, or for a
count, is nearer a home's. Where the director's pick kept an axis, the style keeps it: it adds
no change. The camera's rules stay: never inside where the director keeps the camera out, only
the cast's moves with a cast, the panel's fixed axes over all.

**No cut.** The camera move reaches the picture through the look's shape, eased over the
change's length; the style changes when, not how. The camera's cuts, leads, stays and floor
are the director's as before. The orbs don't ease, as before.

**The director's draws.** It makes its whole pick, cast's draws too; the style replaces the
camera and orbs after, so its later draws are unchanged. `ShapeRelay.isOn` turns both relays
off, so `EvolvingStyleTests`' at-0 test compares the numbers alone.

## Alternatives considered

- **Taking the hard music's phrase cuts too.** A cut moves one axis fast; holding it would leave
  a cut that changes nothing, and a step over a cut's length is still a cut. Left to the
  director.
- **Carrying the camera and orbs across tracks.** A new track's look is the director's in the
  shape relay too; the genome carries the numbers.
- **A camera genome of numbers.** The moves are already numbers in `LookShape`, but a point
  between two is neither; one step at a time between named moves keeps each readable.

## Tests

`CameraOrbsRelayTests`: on three mapped minutes at 1, every such change is the style's and
moves the camera, the arrangement and the count at most one step, at 0 none is, and the camera
changes at fewer of them than at 0; a step holds where the pick does, never opens inside where
it is shut, and a home's move is taken more than 1.5 times as often.

## Not done

The Scenes/Evolving switch, the lead voice in the fit.
