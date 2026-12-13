# 0331. The figure in the frame

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Rule 16: a shape must read, not only form, checked from its framing camera as the viewer sees
it. 99u's Legibility measures (ADR 0260) read the shapes of places with the organic treatment
off: their lit pixels against the silhouette drawn from each shape's places. The field forms
have no places, and the fix round of ADR 0302 found the knot and the strip failing for a reason
those measures don't see: the camera stood inside the figure. A shape of the second wave rebuilt
as forces needs a measure of where its figure is in the frame that doesn't need places.

## Decision

**`FigureInFrame`** (Choreography): a ball of the figure's reach about where it stands, 256
points evenly over it, projected through the frame's own matrix, the aim's shift included. It
gives the share of the outline inside the frame (0 behind the camera), the share of the frame's
height the outline spans where it is in front, and how far the figure's middle sits from the
frame's in frame halves. From a step's uniforms (`FigureInFrame(step:)`, Visualizer) the figure
is a form framed as a field form, of the shape's radius where it stands
(`organicF.xyz` radii off the flock's center), or else the flock's reach about its center.
`Note17Stills` writes it a frame to `figure.tsv`. A figure framed from outside and held whole
reads inside near 1 with a span of about half to all of the frame's height; a camera inside it
reads a span past 1 and an inside share under 1.

## Alternatives considered

- **The lit pixels against the figure's projected disc:** the knot branch's per-pixel reading
  (`Note17Stills.framed`) does this on the drawn frame; this one needs no frame and runs from
  the uniforms, so a director test can use it.
- **A measure of the held particles' distance from each field form's guide:** it needs a Swift
  mirror of every guide; left for when a shape needs it.

## Consequences

- `FlockCameraTests.aFigureIsReadInTheFrameAsSeen`: a centred figure whole, one past the side
  mostly out, one behind the camera out, a nearer one spanning more (mutation: counting the
  points behind the camera fails it). `OrganicShapeTests.theFigureInTheFrameIsTheForm`: a step's
  figure is the form, not the flock's ball (mutation: never reading the form fails it).
