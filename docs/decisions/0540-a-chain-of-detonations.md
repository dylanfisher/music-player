# 0540. Dense pockets of the flock go off in a chain

- **Date:** 2026-12-23
- **Status:** accepted; amended twice the same day, after the owner saw it live; what music a chain
  suits is now [0593](0593-what-the-music-has-little-else-of-leads.md)'s, and how it goes on after
  its start [0594](0594-a-chain-follows-the-flock.md)'s

## Context

Item 4u of the plan asks for six impacts beside the comet, each with a place, a way and an
aftermath of its own, where the burst, the kick's wave and the compression act on the whole flock
from its middle. The first is for fills, rolls and breakbeats: a pocket a hit, each blast
squeezing the next. Rule 17 holds: only forces move a particle, each by a
strength of its own. The steer pass is full ([ADR 0505](0505-steer-kernels-without-the-idle-features-code.md)).

## Decision

**The flock's density says where** (`DensePockets`). In the step a pocket is asked for, a kernel
scores each cell of the density grid by how dense it is, and how much denser than what is round
it, times a draw for its block of cells. The first is off the middle, each next a hop of 0.25 to
1.1 body radii from the last and off all before it, and the eye's side of the body is likelier.
The best cell is kept in a small buffer that the next pass reads in the same step, so the CPU
reads nothing back.

**A pass of its own after the steer pushes** (`DetonationShaders`), and runs only during a chain:

- **Gather:** for 0.2 s the pocket's surroundings are drawn in, some faster than others.
- **Blast:** on the hit each particle is thrown out by its own strength, bent by noise and as far
  as a noise of its side lets it, so the front is lobed. About one in eight flies twice as fast.
  Each has its own limit of 0.75 to 1.35 body radii from the middle, or the thrown pile up on the
  flock's bound and show it as an arc.
- **Hollow:** a weaker push keeps the hole open, and lets it close over a second, over 2.3 s for
  the largest. The flock's own forces close it.
- The push eases a speed toward a target, as the cannon's does, since the steer cuts any speed
  over the flock's pace each step. For a flock steered by halves it is the mean of two steps'.

**The drums heat the flock** (`DetonationCue`; amended 2026-12-23). A chain began on five drums in
two beats or a mapped fill, and the owner, on "Love Alive" at 1:23, called it "too scripted ... it
hsould emerge naturally when appropriate, and either be very subtle or not appear": it was a quiet
build, whose drums were only the loudest so far. Now each hit adds heat by its strength, its
loudness against the whole track and how the part suits it (a build 0.35, soft music down to
0.55), which leaks away over two beats. A hit on a hot flock may set it off, by chance, and each
blast may set off another, so one may go alone. A fill only adds heat, and may lend its end. The budget of answers sizes each, and the other drums' answers give way by
up to 0.75 (0.4 since 2026-12-24: the owner missed the drums' own hits). None starts in calm music, in a build, before a drop, within two bars of a burst or a
comet, or while a takeover, a macro-event, a cannon or a split has the flock, and 3 to 16 bars pass
between two. The flock settles for 4 s after the last. A burst ends a chain.

**A phrase's comet is dropped during a chain.** Rule 3 has it on every phrase, but rule 8 allows no
impact on top of another. A snare barrage keeps its comets, and no chain starts in one.

**Each chain draws its own course** (`Course`). The first version always ended on its largest, and
the owner saw one sequence every time. Now where the largest falls, how sharply it stands out and
how small the rest are is drawn, and a hit's strength scales its blast. So a chain may swell, die
away or stay level. The largest leans to the last on a known end.
A drum's loudness against the track's loudest scales it too, since the tracker's strength is only
how sharply it rises; and the chains of a set, under 45 s apart, each hit harder than the last.

The lever is Chain Detonation, default 1. E fires a chain by hand, on the drums heard, or at drawn
parts of the beat where none are.

## Alternatives considered

- **Drawn places** — rejected: a blast in thin space moves nothing, and drawn places look placed.
- **Choosing on the CPU** — rejected: the density read back is a frame or more late.
- **One radial impulse a blast** — rejected: the steer cuts it, and its front is a smooth sphere.

## Consequences

- The first pocket starts to gather on the hit that starts the chain, so it blows on the next one.
- Every range is a guess from stills of generated music.
