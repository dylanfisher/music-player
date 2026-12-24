# 0548. Calm comes from the quiet

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner: "the swelling explosive moments are more exciting when paired with a moment of calm",
and that this is no rule: "we never set hard fast rules, we want to allow behaviors to happen"
(plan entry 4ac, D).

## Decision

**It follows the quiet, not what comes next.** `QuietRest` reads how loud the music is on the
track's own range, from its map or as heard, and nothing ahead of now. No swell reads it either: a
settled flock only has more room to move.

**Each calm draws its own depth**, a third of it the look's own lean, less for a fast look, so some
settle deep, some barely and some keep drifting. It draws how fast it settles, 1.6 to 7 s, how far
it dims and draws in, and in a long calm draws again after 24 to 70 s and eases in slow waves.

**Settling is ADR 0547's local time.** Patches settle one after another down to 8 to 25% of their
speed, and 7 to 22% of the flock goes on, so it is never a still picture. The form keeps its shape:
slowing everything's time collapses nothing, where cutting speeds would let the forces win.

**It stays lit and large.** The light keeps at least 35% and the body's reach 86%, and a look the
director already has dark dims less or not at all. The dimming is that deep because slowing alone
brightened untitled59's calm at 124 s by half: threads that would have drawn into knots stayed out
and lit more of the picture. With the light halved the knots no longer reach white, but the
picture's mean is still above the one without the rest, 13 against 9 of 255.

**Drums still playing take three quarters of it away**, since their hits need a body that moves.
It wakes within a third of a second on loud music, slower on calm music (rule 6).

The lever is Settle in Quiet, default 1; at 0 nothing changes.

## Alternatives considered

- **A calm before each swell, read from the map.** The owner ruled it out as staging.
- **The level as the measure of quiet.** Untitled59's level stays near 0.8 through its calms; the
  intensity, which also counts the onsets and the lows, falls to nothing.
- **A lower top speed.** Lowered for a drop's stop, it left the flock a small ball (`DropLeadIn`).
