# 0335. The coil family on the helix

- **Date:** 2026-12-13
- **Status:** accepted

## Context

The owner's ninth to eleventh notes ask for a coil family in place of the fixed helix: "i like
the idea that we don't hard code helix shapes, but let them evolve organically", a strand being
an axis curve with levels of winding round it, loops you can see through, strands made of
beads, "big lumpy swellings on the strands at intervals". ADR 0276 drew the family's values per
showing (`ShapeOrganic.Knob` `coilRadius`, `coilTurns`, `loopRadius`, `loops`, `clumping`, in
`organicG` and `organicF.w`) so a seed's draws keep their order, and nothing read them. The
plan's item 11: "the helix's strands wound round a coil and looped round themselves, clumping
into beads along it, from the values `ShapeOrganic` already draws (`organicF.w`, `organicG`),
as forces in `organicField`".

## Decision

**The helix's guide is wound twice** (`FlockOrganicShaders.organicCoilAt`):

- **Round a coil:** the axis the strands twist round is itself a coil of `coilRadius` (0.12 to
  0.45 shape radii) turning `coilTurns` (-3 to 3, the sign its hand) along the length.
- **Looped round itself:** each strand loops `loops` times (3 to 14) along the length round its
  own line at `loopRadius` (0 to 0.14), each strand at a phase of its own, so the loops of
  neighbouring strands interleave: a coil of coils.

The nearest point stays a strand's point at the particle's place along the axis, moved by one
Gauss-Newton step along the strand (at most 0.3 of a radius), the nearest strand kept, with the
strand's slope as the guide's direction. The field's forces are the helix's own.

**Beads by a force:** a wave along the length, 12 nodes, pushes the held flock along the strand
toward its nodes, as strong as the flesh's well times the clumping (0 to 1); the nodes travel
with the cover's travel. The flock gathers into lumps along each strand and the lumps move.

**What in the music drives it:** the bass opens the loops (`loopRadius` aims at 0.6 to 1.4 of its
draw), the intensity clumps the beads (`clumping` at 0.5 to 1.5 of its draw), the tempo twists
the strands as it did, and the coil's radius and turns wander within the showing, as every
drawn value does. A redraw within a long hold travels through the ranges.

**Under the Shape Proportions lever and Coil Family:** the renderer multiplies the coil's radius,
the loops' radius and the clumping by both (Coil Family is amended in below), so at 0 of either
the helix is the old one to the bit; the turns and the
loop count, with no radius, move nothing.

**Framed as the helix is,** close, crossing or among its strands, not whole: the owner's coil
notes ask for "close, crossing the frame, never the whole form centred". A coil reaches about
0.97 of a shape radius from its axis at the widest draw, inside the helix's framing.

## Alternatives considered

- **New formations for each member** (a braid, a collagen bundle, stacked rings): the note asks
  for one family the director moves through continuously, not a list of named shapes.
- **Beads as swellings of the well's width:** a wider well holds the same particles more
  loosely, which reads as fur, not as lumps; the force along the strand gathers them.
- **The proportions' own draw stream (`ShapeProportions`):** the family's values are already
  drawn and wandered per showing by the treatment; a second draw would be a second source.

## Consequences

- `OrganicShapeTests.aCoilsDrawReachesTheKernel` checks the lever's product in the uniforms and
  that the coil and the beads each move the flock.
- Every treated helix showing is now a coil. The helix's tests of places run untreated and are
  unchanged.

## Amendment: Coil Family, default 0

The stills of the first version (round 3) showed the coil on calm and hard tracks as a tangled
mass with no strand to follow, where the old helix shows two clear twisted strands, and the owner
counts the helix among the good shapes. The coil now has a value of its own, **Coil Family**
(`coilFamily`, Look, 0 to 1), a panel row the director drives as `edgeSwing` is driven (ADR 0267:
calm 1 to 1.25 times, hard 0.7 to 1 times, a 150 s wander), apart from Shape Proportions. The
renderer multiplies the coil's radius, the loops' radius and the clumping by it, riding the
uniforms the lever's product rode, so no lane is added; at 0 the helix is the old one to the bit.

Stills at 0, 0.25, 0.5 and 1 (calm and hard, 12 s and 30 s, `.build/item11-12/round4/coil-<value>/`)
show the two strands at 0 on both tracks at 12 s, and at 0.25 already a tangle with no strand to
follow, worse at 0.5 and 1. No value beats 0, so **the default is 0** and the director's factors
multiply 0: the helix keeps its strands until the coil is made to read as strands, with loops or
beads, at a value above 0.

## Consequences of the amendment

`OrganicShapeTests.theCoilFamilyReachesTheUniforms` checks the value's product in the uniforms
and that 0 of either value leaves the old helix's; `aCoilsDrawReachesTheKernel` sets Coil Family
to 1.
