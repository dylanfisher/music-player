# 0596. A far view that stays alive

- **Date:** 2026-12-25
- **Status:** accepted, unjudged

## Context

The owner likes the views from far off, but finds them still: on a calm track he wants "a very slow
orbit around the dense or interesting shape", and on a loud one a slow zoom back in, particles coming
at the camera, a shorter stay, or hits that "look impactful when zoomed out, too".

What puts the camera there is a composition (`Ikebana`, ADR 0523). It frames the body's reach at a
drawn share of the frame, 0.4 at the least, wherever the look had the eye, and holds it until the look
changes. The orbit went at 0.02 to 0.04 radians a second about the flock's middle.

## Decision

`FarView` acts by how small the body is on the screen, as the last frame showed it: nothing where the
reach takes 0.85 of the frame's half height, all of it at 0.45.

- **The orbit is faster**, 0.045 to 0.085 radians a second more, about the densest part the count
  finds (`CameraKnot`). That part takes the body's place on the frame, so the composition stays off
  center. The formation's framing lets most of the turn by.
- **It drifts in** after a while, about 9 s on loud and fast music and 42 s on calm, to where the
  reach takes 0.95 to 1.3 of the half height, and stays there until the view would no longer be far.
- **Hits push harder**, up to 1.9 times: the kick's wave and throw, the shocks, the snare's throw, a
  burst and a comet. Never on calm music, and by the size as drawn, so less as the camera comes in.
- **Now and then some of what is out there flies past the camera** (`OpenSpace.Visit`): one of the
  loose masses gets a place past the eye, and its particles make for it each at its own pace.

Each track draws its leanings, and each far view how long it waits; some tracks have no visits. A
drop, a build toward one, a rare move or the look round from inside lets the orbit go. All of it is
under Camera Explore, at 0 the picture is as before.

## Alternatives considered

- **Fewer or larger small bodies** — rejected: the owner likes the scale, and the empty space.
- **Pulling the composition's own size up** — rejected: a view may be far for the floor's reasons
  too, and the rig's distance has one owner.
- **Turning the whole flock** — rejected: it is rigid motion of the body, and the camera's orbit
  shows the same.
- **A lever of its own** — rejected: the camera part belongs to Camera Explore, and the rest only
  answers how far off that camera is.

## Consequences

- The size comes from the GPU's count, as the camera floor's does, a frame or more late.
- A pass by the camera needs Larger World over 0 and a view with something called out.
