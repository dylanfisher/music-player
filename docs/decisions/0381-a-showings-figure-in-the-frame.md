# 0381. A showing's figure in the frame

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Item 12 of the plan asked for the legibility measures of rule 16 first, as logic. Read against
99u's Legibility section and its amendment, the measures are: the light on the silhouette and
the silhouette filled, the holes dark, near half over far half for depth, a crossfade reading
as one shape or the other, the white share under the ceiling (`ShapeLegibilityTests`,
`MusicLegibilityTests`, ADR 0260), time on shape held without a cut (`TimelineRecorder`,
`FlockTrackTests`' showings summary), the views that read (`Formation.views`), and the figure
in the frame (`FigureInFrame`, ADR 0331). All of them existed but one part of the last:
`Note17Stills` wrote `FigureInFrame` a frame, but `FlockTrackTests`' showings summary did not
give its median a showing, as item 12.1 asked. The plan didn't say how to take the median of a
reading that has a nil offset, which a figure behind the camera gives.

## Decision

**`FigureInFrame.median(of:)`** (Choreography) takes each value's own median over a showing's
readings, the upper middle of an even count, as the summary's `off` already does. The share
inside and the span count every reading, so a figure behind the camera counts as out of the
frame; the offset counts only the readings in front, and is nil, printed `behind`, when none
was. A rendered track run reads `FigureInFrame(step:)` twice a second, with `offShape`, and the
summary adds `figure inside … span … offset …` to each showing. It reports and bounds nothing.

## Alternatives considered

- **The median of whole readings, ordered by the share inside:** the three values would come
  from one frame, but a span or an offset far off would be the showing's whenever its frame's
  share was the middle one.
- **An offset of 0, or of the frame's edge, for a reading behind the camera:** either says the
  figure sat somewhere in the frame's plane, which it didn't.

## Consequences

- `FlockCameraTests.aShowingsFigureIsTheMedianOfItsReadings`: a reading far off moves no
  median, a reading behind counts as out but gives no offset, a showing only behind has none.
  Mutations: the mean in place of the median fails it; an offset of 0 behind the camera fails
  it.
- The field forms' own silhouette, holes and depth, measured against each guide rather than
  places, stay open as ADR 0331 left them (`Note17Stills.framed` covers the knot and the strip,
  `Note17Stills.nearGuide` the tightness of five).
