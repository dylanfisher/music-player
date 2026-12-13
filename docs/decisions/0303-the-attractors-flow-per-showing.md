# 0303. The attractor's flow drawn per showing

- **Date:** 2026-12-13
- **Status:** accepted

## Context

The owner's rule of 2026-12-12, force parameters, not presets, and the survey of that day: the
attractor was the textbook Lorenz flow, σ 10, ρ 28, β 8/3, at a fixed scale of 28 coordinates a
radius about a center 25 up its axis, on every showing of every track (Aizawa, its other
variant, is off). The attractor is already a force: its held particles steer along the flow's
direction at a speed the intensity sets, and a soft spring keeps them within 1.15 radii. What
was a preset is the flow itself, so every showing drew the same two wings.

## Decision

**σ and ρ drawn per showing** (`LorenzForm`, owned by `ShapeMusic` as it owns the jets): σ
evenly from 8 to 14, then ρ from 3 to 14 past the flow's chaotic threshold for that σ,
`σ (σ + β + 3) / (σ − β − 1)` (24.7 at σ 10), from a stream of their own (`seed ^
0x0303_10E2`), drawn as the attractor comes into the mix. Below the threshold the flow's outer
fixed points are stable and the particles would settle into two points, so ρ is never let
under 1.5 past it.

**The music moves them:** the intensity's distance from a half adds up to 4 to ρ either way,
which opens or closes the wings; the build adds up to 2 to σ, which hurries the flow from one
wing to the other. Both ease over 2.5 s. The speed along the flow stays the intensity's, as
before.

**The figure keeps its size:** the frame's scale is ρ coordinates a radius and its center ρ − 3
up the axis, the old 28 and 25 at ρ 28.

**β stays 8/3.** The shader takes σ and ρ in `FlockUniforms.shapeForm.zw`, the lane ADR 0302
added, beside the torus knot's proportions in xy; a third value would need another lane. β
mostly sets how far the wings spread across against their height, which ρ already moves.

**The same lever:** Shape Proportions scales these offsets too; at 0, or with the textbook
values, the shader runs the old flow's own line, so it rounds as before.

## Alternatives considered

- **Aizawa's flow as a second showing:** still a pick from a short list; its own parameters
  would want the same treatment, later.
- **Framing the attractor as a field form** (`organicFramed`, the camera in its radii, the
  organic light): its held particles have no cover (`hold.organic`), so `organicLight` would dim
  them as the free flock, and its spring back would need to follow where the treatment stands
  the form. Left for a slice of its own.

## Consequences

- With the director off the resting drive draws the flow too, so a fixed attractor on the panel
  is no longer the textbook one. The tests' mirror of the flow
  (`FlockMusicShapeTests.flow`) reads the step's `shapeForm`, so the figure and flow tests
  measure against the flow the kernel ran.
