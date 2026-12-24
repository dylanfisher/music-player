# 0566. Impacts that gather first: the collision and the snap

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

The comet, the slam and the chain (ADR 0563) all start on the hit. A track's largest drop and the
end of a riser are known from the map bars before, and nothing used that time but the macro-events.
Plan entry 4u asks for a collision there, two halves falling into each other, and for a body drawn
out until it tears. A sheet that sprays far, or a body drawn out long, meets the flock's bound, which
stops particles in a clean arc like a ball's edge: the heavy flyby was left out for that.

## Decision

**One value stages both** (`StagedImpact`): it starts before a beat, follows the map's position to
it, lands, and lets go within 1.7 s. It lets go too when the music was sought or something else takes
the flock.

**The collision** parts the body along a ragged gap through the build. Each half draws in a little
as it goes, so the sheet starts near the middle and has room to fly before the bound. They fall over
0.42 s, each particle at its own pace, and what meets sprays out sideways in uneven tongues, bowed
and thick, over a line that leans out of the picture.

**The snap** draws the body in across a bent line and out along it, toward the crests of a field of
waves, so nothing counts the strands. Drums tear parts of it early; on the beat all of it gives, and
each piece recoils to its own thick part.

**When** (`StagedMoments`). The largest drop may have a collision, a riser, a roll or a build a snap,
each by a chance, the track's leaning and how lately it was used; so a track has one in some plays
and not in others. The drop a collision lands on keeps its look, as the drop's acts do (ADR 0543), and
has no burst's shock over it. A collision is a pick among the impacts too (ADR 0563), for a part near
the track's most intense: it parts on one bar's first beat and meets on the next's. No macro-event
starts while one is staged, and none is staged on a calm or a gentle track.

Each has a lever, Collision and Tension and Snap, 1 by default; at 0 its pass doesn't run. O and Z fire
them by hand, landing two seconds later.

## Alternatives considered

- **The Cell Split's parting for the collision** (ADR 0509) — rejected: it makes round daughters, and
  two balls meeting is a diagram.
- **Anchors or a count of strands for the snap** — rejected: they read as drawn lines.
- **The halves parted only, not drawn in** — tried: the sheet started at the body's edge, had nowhere
  to go and the hit didn't show.

## Consequences

- On a smooth ball the snap's tear is weaker than on strands, and one long edge is rather straight.
- Without a map neither is staged, but a collision may still be picked in a run.
- A drop with a build under two seconds gets a short split.
