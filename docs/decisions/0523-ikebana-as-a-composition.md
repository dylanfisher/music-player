# 0523. Ikebana as a composition any look can take on

- **Date:** 2026-12-23
- **Status:** accepted; the body's growth amended by [ADR 0525](0525-a-compositions-body-grows.md)

## Context

Phase 99, plan entry 4t. The owner asked for ikebana's design ideas "as one more possible
emergent behavior (e.g. a way for any given scene to portray ideas of ikebana)": "our main goal
is unique and asymettrical compositions", growth "in any direction", not "to look like a flower
composition, but instead the design and aesthetic philosphy". A mostly black frame is allowed. An
earlier try with drawn strands read as "2 or 3 random lines" (ADR 0493): no count, ratio or path.

Four parts kept a frame from it: the ambience's push for a lit share, which also draws the aim
back to the center; the camera floor's fill, which leaves no room round the body; the body's
drift, at most 0.4 by 0.2 frame halves and through the center; and the lead's place.

## Decision

**Ikebana** (`Ikebana`, a director lever, default 1). On each change of look a stream of the
track's seed draws whether the look is a composition: 15% where the music suits it least up to
30% where it is calm and sparse, in a breakdown or in a slow build's hold. A composition draws,
each over a wide range and none following from another:

- **the way** from the frame's center the body lies, evenly all round;
- **its size**, the reach at 0.4 to 1.7 of the frame's half height, even in its logarithm;
- **how far out** it lies, between a place that leaves half of the frame's side across from it
  empty and one near the edge (`Placement.aim`);
- **its form**: the bound's stretch and lobes on any music, and its parts, uneven in number and
  held apart, since a calm flock gathers inside its bound and stays a ball without them;
- **what pares back**: four in ten nothing, the rest 0.3 to 1 of the tracers and swimmers.

It eases in and out over 4 bars, at least 6 s, holds one place through the look, and is gone a bar
before a mapped drop. With no map it goes as the build rises.

**One owner a value.** `CameraRig` takes the aim from the drift and the lead to the place, and the
distance from the look, the floor and the cuts to the drawn size (`CameraFloor.framed`), both by
the same share, so they are one move. A body larger than the frame gives back what the counted
fog asks, as the nearer framing does. A swimmer showing in the same look holds the size to at most
its own fill (`CameraFloor.placed`). `Ambience.emptied` lowers the lit share asked for. The look
round from inside doesn't start. A drop's compression still frames over all of it.

**Inside views** have no aim, so a composition waits up to 10 s for one from outside, and leaves if
the view goes in or the music pauses. A field form seen from its own radii counts as outside down
to the view along it (`CameraFloor.placeable`), so the galaxies and rings take part. The cells'
half-inside framing only fills the frame, so it lets go.

At 0 the director's pinned hash holds.

## Alternatives considered

- **Widen `FormBody`'s drift** — rejected: it still passes the center, and every look would move.
- **Stop the ambience's haze while a composition shows** — tried: the calm flock closed into a flat
  disc of one color. Only its light and the lit share give way.
- **The outline alone for the form** — tried on a free form in calm music: still a ball.

## Consequences

- A small body holds its particles on few pixels, so its light falls with its size, by the camera's
  distance alone and never under 0.3 (`CameraFloor.light`). Until 2026-12-26 the showing dimmed it by
  its fill too: Bios-Fear's drop stood at a tenth of its light for 35 s (1:35 to 2:05).
- Every range above is a guess from stills on generated music.

## Amendment, 2026-12-26: the place gives where the frame is empty

An uneven body's densest part may lie further out than the place drawn for it: on two songs it stood
cut off at the edge for 25 s in loud music with nothing else in the picture. `PlaceEase` in the rig
reads the last count: with that part past 0.4 of the half frame, over 1% of the flock off the frame
and under a third of the frame lit, the place comes in as one move of at most 0.06 frame halves a
second. It keeps its side, and a body whole in the frame keeps its place. Drawing every place nearer
was rejected: it would move the compositions that work. It is under Camera Explore.

## Amendment, 2026-12-26: a large body's middle stays in the frame

The place was worked out from the body's reach, and a flock is dense well inside it. A body drawn over
1.25 of the frame's half height stood with its middle on the edge or past it, about one composition in
five: Glob at 2:24 (seed 114), loud, showed next to nothing for 20 s. `PlaceEase` can't help there, since
it reads the densest part in the frame. The middle now stands at most 0.95 of the way to the edge
(`Ikebana.outermost`).
