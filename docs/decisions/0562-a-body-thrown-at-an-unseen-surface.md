# 0562. A body thrown at an unseen surface

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

Entry 4u of the plan asks for impacts beside the comet, each with a place, a way and an aftermath of
its own. The second is a slam, for crashes, single huge hits and stop-start moments: the body hits a
surface, flattens, throws up an uneven crown and peels off. The owner has since rejected unseen
spheres, drawn-looking shapes, a hit that moves the flock as one sheet and effects that look
triggered. Only forces may move a particle (rule 17).

## Decision

**The surface is only where each particle stops** (`SlamShaders`, a pass after the steer, run only
during a slam). Its ground is lumpy, broad and fine, and each particle stops at a depth of its own
up to a third of a radius above it, so the pile is thick and no line or plane shows. It also leans
out of the picture's plane by at least 0.3, since edge on any flat pile is a line. Its side, lean
and depth are drawn; about a third of slams are nearly on a floor.

**Each particle is thrown at its own pace and time,** by patches, so the body arrives over about a
third of a second, front first; 4 to 28% never go. What lands runs out along the ground, and
the pile frays toward its rim. A look's swimmers are thrown with the rest. Up to two in five are
thrown back up in a few uneven tongues, none from the middle, slow, and fall. No tongue is sent up
to the flock's bound: each particle's way out ends at a distance of its own short of it, since
against the bound they lined up as a clean arc. The hold then lets go from one side to the other
along a ragged line, and the look's own forces take the body home. The pass gives a speed for each
particle to ease toward, as the cannon's does, since the steer cuts any speed over the flock's pace.

**When** (`ImpactMoments`, `StopStart`). From the map: a stop's end, the track's hardest hit, and a
loud section opened by a cymbal, thrown 0.16 s early so the body lands on the beat. Live, with or
without a map: the level falling under 0.45 of what it was for 0.2 to 3 s and coming back on a hit.
Each has a chance, its loudness sizes it, and 45 to 120 s pass between two impacts.

2026-12-25: the nearer a hit is to the track's hardest, the less of what follows keeps it out, and the
hardest lands nearly always (ADR 0592).

**One impact at a time** (`Impacts`). None starts within two bars of a burst or a comet, during a
chain, a drop's act, a takeover, a macro-event, a cannon, a split or a barrage, in a build, in calm
music, near a drop, or within 4 s of the last. A phrase's comet is dropped during one, as during a
chain; a burst or a takeover lets it go. The other drums' answers give way by up to 0.4, from 0.75. The camera
doesn't answer.

The lever is Slam, default 1; L throws one by hand. At 0 no pass runs.

## Alternatives considered

- **Reusing a drop's push (ADR 0543)** — rejected: it is a gust with nothing to land on, and its
  flow can't stop, spread or peel. A drop still has its own.
- **A crash heard live** — rejected: a crash is judged 0.35 s after it strikes (ADR 0471), so the
  slam would follow it by as much. Only the map's cymbal is used.
- **A heavy flyby beside it** (4u's third) — tried and left out: the flock's bound stops the tail it
  should draw out (the plan has why).
- **Hard Forms' faces (ADR 0514) as the surface** — rejected: they are made to show an edge.

## Consequences

- With no map only a stop and start slams the body.
- `Impacts` is where the director is to pick among all the impacts, and draw runs of them (4u's
  last slice). It picks by the moment alone now.
