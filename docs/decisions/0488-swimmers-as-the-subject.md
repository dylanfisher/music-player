# 0488. Swimmers as the subject

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Phase 99, plan entry 4e. The owner, round 8, at Tree Hopping 0:30: "i like how this scene
looked before the softer particle cloud was overlaid on the swimmers ... big fields or emergent
flocking swimmers/boids/other shapes"; round 2 asked for swimmers as a look. The swimmers
(ADR 0433) are drawn per look, 0.1 to 0.4 of the flock, a whole flock of them only on quiet
music one look in five; Swimmers Join (ADR 0464) draws them onto the cloud's dense parts and
Swimmer Shapes (ADR 0478) shapes their cells. The only value the swimmers trade against the
cloud is their share: a swimmer is a particle the cloud no longer holds, lit as the paused
flock is. The camera floor frames the flock's reach at 0.9 of the frame's half height at the
widest, the whole ball; each showing's `nearer` and edge hardness only bring it closer.

## Decision

**Swimmer Showings** (`SwimmerShowing`, a director lever, default 1). On each change of look a
stream of the track's seed draws whether the showing is a swimmer showing: a chance of 0.1
where the part suits it least up to 0.4 where it suits most, the suit half the swimmers' own
quiet (`Swimmers.quiet`, calm and slow) and half how soft the part is played (`PartReading`'s
share of the track's hardness), and a depth of 0.6 to 1. The lever, times the panel's Swimmers,
scales the chance and the depth, so Swimmers at 0 leaves no swimmers and no swimmer showing.
In a swimmer showing, at its eased depth `s`:

- the swimmers' share goes `s` of the way from the look's draw to the whole flock, so the
  cloud keeps `1 - s` of what it held, none at depth 1;
- the floor's `nearer` and edge hardness are multiplied by `1 - s`, and a new value,
  `FormBody.Frame.wider`, takes the floor's fill `s` of the way to 0.6
  (`SwimmerShowing.wideFill`), so the reach has room round it.

`s` eases from where it is to the draw's depth, or to 0, by a smoothstep over two bars, at
least 3 s; the renderer's body eases `wider` as it does `nearer`, over 4 s. A new track's seed
only restarts the stream, so the director's first frame and a track change ease like any
change of look. No force, kernel or uniform is added: the renderer already releases the share
by each particle's number (ADR 0433), so a larger share releases more particles a few at a
time. At 0 the director's output is as before (`atPartShareZeroTheDirectorIsAsBefore`).

## Alternatives considered

- **A look kind of its own** — rejected: the swimmers' draw, Join and Shapes already make the
  school; what the owner's frame lacked was room and a thinner cloud.
- **Dimming the cloud's light** — rejected: there is no lever for the cloud's light apart from
  the swimmers', and the swimmers' light is the paused flock's, set against the same light.
- **Raising the camera's distance** — rejected: the floor sets the distance outside the flock
  from the measured reach, so the fill is the value that frames the reach wider.

## Consequences

- `Direction.swimmerShowing` reports the share; its row moves in the drift test (54 rows).
- A look whose own draw had no swimmers has no shoot-offs in a swimmer showing: the shoot-off
  follows the look's draw, before the showing raises the share.
- On calm music the floor engages only while the measured fog is over what it allows
  (`CameraFloor.heed`), so the wider fill reads there only once the school spreads.
- Left: unjudged on Tree Hopping 0:30; the chance, the depth and the fill are first guesses.

2026-12-21: at the new defaults `pausesAcrossSeedsDoNotCollapseIntoClumps` counted 8 of 20 seeds
clumped (the bound is 6), and 6 or fewer with Swimmer Showings at 0: a showing's swimmers are
drawn onto the body's dense parts (ADR 0464), which in a rest gather the clumps its spread keeps
open. The showing now gives way by the rest's depth (`Director.stepSwimmerShowing`).

Amended 2026-12-21 (plan entry 4q, leaning 1): the chance's low end is 0.2, so the range is 0.2
to 0.4 by the suit. Round 9's praised swimmers were on hard and medium music at 0.6 to 1, where
the suit is least; at 0.1 those showed one look in ten. Swimmer Showings 0 still shows none.
