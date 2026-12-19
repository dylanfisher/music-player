# 0454. The evolving style's shape relay

- **Date:** 2026-12-18
- **Status:** accepted; the home lift, the nearness scale and the hand-over's length are
  proposals, for the owner to overrule
- **Builds on:** [0452](0452-an-evolving-style-over-the-looks-numbers.md),
  [0453](0453-the-evolving-styles-homes-and-returns.md),
  [0281](0281-mingling-two-looks-in-one-flock.md) (the mingle), item 23's `LookBlend`

## Context

Phase 99, item 25. Since ADR 0452 the look's numbers evolve, but the formation is still the
scene director's pick. The plan's "through zero" asks that a formation come in and leave at
weight 0, one leader at a time, a second form only as a mingle that ends (rules 1 and 2).

## Decision

**Which boundaries.** A change the director makes on its own (a section's, a share's or a
camera stay's, a calm drift's: `LookBlend.reasons`) to a formed look. A free look it picks
there, as the free flock's band asks, stays its own; so do a drop's change (a burst), a
takeover, a recall, a new track's look, N and the audition. At each one the relay
(`ShapeRelay`) draws once from its own random and takes it below Evolving Style: at 0 none.

**Which formation.** Of the formations with a hard edge (`CameraStay.hasEdge`) the director
may pick there (with a cast, only the cast's; with none left, the director's pick stands),
never the one on screen nor the last, each weighed by the director's weight
for the track and the band, times `exp(-d / 0.5)` for `d` its distance in character from the
formation on screen (its shape's spread, pace, pull, spin, flow, formed share, mirror, view
from within, cells), times 3 where a promoted look near the music has it.

**The hand-over** is a mingle over the director's length or 4 bars, at least 10 s, whichever
is longer: the old formation falls to weight 0 as the new one rises. **The palette:** a near
home's comes with the formation (the home's of that formation first); else the director's.

**The director's draws.** It still makes its whole pick; the relay replaces the formation and
palette afterward, so its later draws are unchanged. A cells look the relay brings in, where
the pick wasn't one, draws its conditions from the relay.

**Why edges only.** The first version chose among every formation. On track 24 (20 to 80 s,
500k) at 1 it ended on a formless ball where the run at 0 has an arch, rings and a torus.
Logged, the relay turned a share's change, which the band limits to free looks, from the
director's cells to the field's cloud, the nearest free look in character. Strips with the
numbers' evolution off, or the hand-over at the director's length, were the same picture: the
cause was the pick. With edges only, the window shows a mirror's folds, then the director's
cells and torus. On track 22 (Burial) the relay's torus is as soft as the director's helix:
there the softness is the track's.

## Alternatives considered

- **Waiting for a crossing to end.** `ShapeMix` keeps the two strongest shapes and a change
  eases from the shapes on screen; waiting would only hand boundaries back to the director.
- **A plain blend.** It pulls each particle to a point between the forms: rule 2's mush.

## Tests

`ShapeRelayTests`: at 1 over three mapped minutes every such change but to a takeover or a free
look is the relay's, to a formation with an edge, never the last two; one seed gives one relay,
four seeds four; the shapes' weights never pass 1 and the old one is at 0 once a hand-over
ends; a home's formation is chosen over 1.5 times as often; a near home's palette comes in.
`EvolvingStyleTests`' at-0 test turns the relay off in its bypassed run.

## Not done

The camera, the orbs and the Scenes/Evolving switch.
