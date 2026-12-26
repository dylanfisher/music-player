# 0592. A big hit lands, whatever the part holds back

- **Date:** 2026-12-25
- **Status:** accepted, unseen live; amended 2026-12-26 (below)

## Context

The hardest hit of "Love Alive", at 1:14, slammed in none of 16 plays: its section opens on a burst
1.5 s before it and is a slow build, whose hold (ADR 0482) keeps every impact out. The owner: "let it
hit anyway", "we should still have impact on big hits", "lean a bit more towards reactive behaviors
and we can tune back down if necessary". And of a solo piano piece: a part a little louder than the
rest is no dubstep drop.

## Decision

**A hit is weighed twice** (`BigHits`): how far it stands over the hits around it, and how loud,
hard and drummed the music is in itself (`power`: its loudest tenth on the scale of all music, times
its hardness or its drums layer's usual strength, less in calm). A piano's loudest note has no power.

**It keeps its answers.** A drum from 1.3 to 2 times as strong as those lately heard keeps up to 0.9
of its whole share, its light and its flash for 0.1 s, and the hold is back over 0.12 s more. Its
throw waits less of the 8 beats after a burst, and a slow build doesn't lower the kick's floor
(`DrumPresence`) for it. Steady hits set what is around them, so they stay held. None is lifted in
the two bars before a drop.

**It slams** (`Impacts.isFree`). A moment of the map has a nearness to the track's hardest hit: the
hardest by how far it stands out over the other hard ones, a stop's end or a crash up to 0.6 by its
size. The spacing after a burst or a comet, the slow build's hold, the rest and the settling after
another impact count by what is left of 1, so not at all for the hardest, whose chance goes to 0.97.
In the 2 s before it nothing else starts, and a lesser impact, by size, lets go over its own ease;
one that lands on a drop doesn't.

**One owner at a time stays** (rule 12). A slam waits 0.6 s after a burst, which is still throwing
the body, and up to 0.35 s for the rest; a takeover, a macro-event, a cannon, a split, a barrage, a
drop's act or a drop within 4 s keeps it out.

**The budget's floors open** where the music has power: 0.3 to 0.45, the light's 0.1 to 0.2, from an
energy 0.05 lower. A harpsichord sonata's and a solo piano's are unchanged. To tune it down, lower
`BigHits.lightFloor`, `sooner`, `floor`, then `whole`.

**Every play answers it** (2026-12-26). Two of 12 seeds still missed 1:14: one lost the draw at
0.97, one had a split body (ADR 0509), and a macro-event could hold the flock too. The chance is now
1. A split gives way in the 2 s before and goes on after. A macro-event of its own lets go on the hit,
a field shakes and a cannon fires its plume, in the slam's place (`Impacts.struck`). A build counts
less by the nearness too. The hit leans to a slam and no longer always gets one: the comet and the
chain keep half their weight (`ImpactPicks.leansToSlam`), so plays differ. A drop's own acts, a
takeover's look and a drop within 4 s still keep an impact out.

**The hardest hit is past the opening** (2026-12-26). In four of eight songs the map named one in the
first 6 s, where the first sound out of silence measures hardest, and no impact answers the first 10 s:
"Chubrub" had it at 0:00. It is now looked for after them (`MomentFinder.largestHit`).

## Alternatives considered

- **Keep impacts and bursts off the bars before the hardest hit** — rejected by the owner: the burst
  is wanted too.
- **A threshold over which a hit counts** — rejected: hits near it would flip between plays.
- **Higher floors alone, 0.16 and 0.4** — tried: the light's mean share moved by 0.03 at most, too
  little to notice.

## Consequences

- A crash opening a loud part may follow another impact sooner than before.
- With no map the hardest hit isn't known, so only the lift of a hit over
  those around it acts, by the live hardness.
