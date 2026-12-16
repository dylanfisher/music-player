# 0325. The build that rises

- **Date:** 2026-12-13
- **Status:** accepted; its release's throw of every particle alike superseded by ADR 0387's
  throw of each particle

## Context

Phase 99, item 10, slice 3. A build toward a drop gathered, dimmed and slowed the flock
(`Director.build`: spread −0.5, top speed ×(1 − 0.3 b), light ×(1 − 0.5 b)), and where a drop
reading had a build, ordered it and lengthened its trails (`DropLeadIn`). None of it reads as
rising tension: a still can't show a top speed, and a dimmer, smaller flock reads as a part
winding down. The owner wants a build seen coming, and the drop to let it go.

## Decision

**The rise** (`Director.stepRise`, into `Direction.rise`) is Build Rise times how far into a
build the flock is, the director's own build (the plan's preparation for the next drop, or the
time since a breakdown on drop-led music) or the lead-in's from a drop reading, whichever is
more, so it grows bar by bar. The research's square kept the first two thirds of 06's 12 s build
under a tenth and showed only its last two bars (stills, round 2). It is times one less the
calm (rule 6: a long "build" on a calm track does next to nothing) and given way to a takeover, a macro-event, a field or a drop's move (the share `heldShare` reads,
now shared with the kick's wave and the lead-in), so the drop's move lets it go at the hit. It
eases in over a beat and out over the lead-in's release (0.1 beat), so a build or a hold that
jumps moves it smoothly (rule 4): on 06-caspa-louder a hold that let go at 55 s first took the
rise from 0 to 0.35 in a frame.

**It is a force** (`BuildRise`, `risePull` in the steer pass; rule 17): a pull toward the
flock's center in proportion to each particle's distance (`gather` 24 a second squared at a rise
of 1), and a turn about the line of sight (`swirl` 18 radians a second squared), which the top
speed holds to a steady pace. Over the build's bars the body draws in and winds faster; at the
drop both stop within the release and the flock's own forces spread it out again, into the
drop's burst. One lane at the end of `FlockUniforms`, `pulse` (x the pull, y the turn; z and w
for the pulse's breath, ADR 0327); the view's way is `noteShape`, which the steer pass already
reads. At Build Rise 0, or with no build, the lane is 0 and the steer pass skips it.

**A climb the eye reads** (round 2): in the first round the first third of 06's build looked
the same with Build Rise on and off, and the climb was too gradual to see at a glance; the rise,
linear in the build, was under 0.2 for that third. It now follows the square root of the
build, over half its end a third of the way in. And the center the pull gathers to climbs
along the camera's up with the rise (`lift`, 0.6 units at a rise of 1, lane `lift`), so the
body rises in the frame bar by bar: still a force, a pull toward a moving point (rule 17). On
the test's map the flock's mean climbs about 0.4 of the center's height against the spring
that keeps the flock centered. The turn's streaks and a brightness climb were the other options;
the lead-in already lengthens the streaks over a build whatever Build Rise is.

**The release** (round 2, `BuildRelease`, into `Direction.release`): in the first round the
drop's frames matched with Build Rise on and off, so the tension had no release of its own. A
drop's burst now starts a throw out from the flock's center with the rise at the burst's frame,
so a build that gathered the flock further throws it harder. It comes in over the tenth of a
beat the rise lets go over, so the pull hands over to the throw, and eases out by 2 beats
(rule 4). It is the drop's own event (rule 8): it starts on the burst's frame and never on its
own, and none on a drop whose burst starts no shock (a shockwave's front or a morph's form,
which a throw would break). It gives way to a shape or a field holding the flock but not to a
macro-event: most drop moves hold the flock with one from the hit (on the test's map its weight
is 1 half a second after it), and giving way to it cut the throw to nothing within a beat. In
the steer pass (lane `release`) it is an acceleration out from the center, `throwing` 10 units
a second squared at 1, out from the climbed center, which holds where the build left it while
the throw is larger than the rise, and adds up to `throwSpeed` 1.5 units a second past the top
speed, so the gathered flock flies out across the sphere within a beat.

The director's own build terms (gather, slow, dim) and the lead-in's stay: the rise is on top
of them, and Build Rise 0 is the old picture exactly.

**Value** (rule 7), its panel row, help and ADR 0267 row:

| value | range | default | driven by |
|---|---|---|---|
| Build Rise | 0–1 | 1 | the build, times one less the calm, given way, as above |
| Build Release | 0–2 | 1 | the rise at a drop's burst, eased out over 2 beats, as above |

The pull, the turn and the throw are constants in `BuildRise`: the rise directs them.

## Consequences

- At Build Rise 0 the flock moves bit for bit as before.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- On a map with no planned drop and no breakdown there is no build, so no rise.
- Measured figures and stills are in plan item 10's Result for slices 3 to 5.
