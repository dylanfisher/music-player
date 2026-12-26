# 0473. Answering the map's moments

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

The deep map's `MomentFinder` finds the track's largest hit, its quietest point, fills (a burst
of hits in a phrase's last bar) and fake drops (a jump into full energy that falls back within
a few bars). Before this, nothing answered them: a riser, roll or filter sweep only timed a
build's start, and a fake drop's section fired nothing (`noteFake`). The owner, 2026-12-19: "we
need to make sure director is taking advantage of information available" (plan entry 5,
sub-item 4).

## Decision

`MomentAnswer`, behind Moment Answer (0 to 1, default 0), answers each moment from the map's
position, with values the director already drives, forces and light only (rule 17), after
every other answer in `stepAnswers`:

- **The largest hit:** the kick's throw and the hit's light moved to the tops of their ranges
  over half a beat each side, and a kick wave on the hit. No range is widened.
- **The quietest point:** the top speed and the swarm's noise halved, the kick's share cut by
  0.7 and the light by half, for 2 s each side, easing in and out over a bar.
- **A fill:** a snare throw on each of its beats, half a heard snare's size growing to a whole
  one, always a part of the body: the look's own part where it takes one, else pieces, a share
  growing within `SnareParts.shares`. A kick wave on the next bar's first beat resolves it.
- **A fake drop:** the lead-in's build order, as it stood when the fake began, held over the
  fake and slackening to none by its end, less what the lead-in still gives; the kick cut by
  half and the light by 0.3, easing back. Where the real drop's build runs on through the
  fake, the lead-in already holds, and only the kick and light are held back.

No wave or throw fires within `CameraCuts.afterBurstBeats` of a burst or comet (rule 8). At 0
the director is as before: the marker is left out of `PartTraitsTests.text(of:)` while 0.

**The stillness ends with the quiet** (2026-12-26). Held 2 s and a bar whatever came next, it
halved the light and the speed as the music came back: the largest lasting rise in "Love Alive"
past its opening, 0:58, went darker in all of 4 plays, and the drop of "Bios Fear", 1.8 s after its
quietest point, lost a third of its light. In 13 of some 30 songs' maps the level is back by 0.2
within 4 s. The stillness now lets go as the level climbs from its lowest since the point, by 0.1 to
0.35 on the map's scale. With no drop within 4 s and no burst lately, a shift (ADR 0553) answers,
one or two of its ways drawn by the seed, sized by the rise, the music's power (`BigHits.power`)
and its level against the track's loudest. No impact: a quiet part coming back is no drop. Before a
drop the stillness stays whole until the hit.

## Alternatives considered

- **A fill following its own hits** — the map stores the fill's bar, not its hits, and a snare
  throw runs 0.45 s, so a stutter on 8ths would drop every other one at 128 BPM. One a beat
  reads as a stutter and lands each throw.
- **The camera on the largest hit** — rejected: no camera move answers a hit.
- **Weighting by each moment's confidence** — left: the largest hit's confidence is often
  near 0 (it is measured against the 95th percentile), which would hide the one answer meant
  to be the track's biggest.

## Consequences

Toms are not read; the fill follows its beats. Of all this only the return is checked on real maps.
