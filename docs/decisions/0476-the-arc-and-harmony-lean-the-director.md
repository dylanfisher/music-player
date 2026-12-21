# 0476. The track's arc and harmony lean the director's own decisions

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

The deep map reads, once per track, its arc (ramp, arch, terraces, plateau, drone), the peak's
time, the roughness of its harmony a second at a time, its chord changes a bar and its
loudness range (ADR 0274). Nothing outside `Analysis` read them. The owner, 2026-12-19: "we
need to make sure director is taking advantage of information available" (plan entry 5,
sub-item 6).

## Decision

`ArcAnswer`, behind Arc Answer (0 to 1, default 0), leans decisions the director already
makes and adds no mechanism. Each reading is weighed by its confidence and the lever and
eased over about a bar; with no map it eases back to none.

- **The arc** sets how much of each drifted value's wander toward the top of its range is
  open (`ParameterOrchestrator.Moment.top`, down to 0.35), and under 0.75 a takeover waits,
  as the plan's hold for the strongest section does. A ramp opens it from a fifth to 70% of the
  track; an arch toward the peak's time and closed again after; terraces by the section's
  intensity among the track's, so it steps at each terrace. A plateau or a drone keeps the top
  open, slows the wanderers to 0.6 and dwells 1.6 times longer between looks, inside a
  section and in the calm drift.
- **Dissonance**, the track's mean roughness over its heard seconds, leans the cast's draw
  (`TrackCast`): rough members (the hard formations; tracer, ember, mono) up to twice their
  weight, smooth ones (the calm formations, ribbons, field; hues, duotone, shadows) down to half,
  and the reverse for consonant music; and the swarm's noise up to 30% more or less.
- **Chord changes a bar** scale the contrast palette's share of a change (from 0.125 to 0.5)
  and the chord's bend of the hue (0.7 to 1.4 times), so moving harmony steps the color more
  and static harmony holds it.
- **The loudness range** scales the dynamic rows (intensity to light and white, the dynamic
  spread, speed, distance, streaks and shocks) by 0.7 to 1.4, clamped to their ranges.

The per-play seed still draws the cast and the wanderers' phases; the readings only weigh
them. `DeepMap`'s fields become `package`; stored maps keep their shape. At 0 the director is
as before: the marker is left out of `PartTraitsTests.text(of:)` while 0.

## Alternatives considered

- **A planned schedule of looks per arc** — a new mechanism; the drift's top and the takeover
  hold already carry the long plan.
- **Dissonance per second, leaning each look change** — the cast is the track's identity
  (rule 15, ADR 0461), so the track's mean leans it once.
- **Redrawing the cast when the lever moves** — a cast drawn from the deep map stays for the
  track; the lever's value at that draw counts.

## Consequences

Left: the refrain, the grain and the peak stretches are unread; the chroma of the beats too.
Terraces read the map's sections, not the deep map's; the readings' middles (roughness 0.3,
a chord a bar, 8 dB) are guesses, unchecked on real maps.
