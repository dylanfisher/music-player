# 0334. The thrown body

- **Date:** 2026-12-13
- **Status:** accepted

## Context

The owner's fourteenth note: "the sphere could move around like a ball itself, moving, maybe
bouncing, maybing having its own soft body physics like it gets compressed or squished". The
plan's item 11 takes it as the first soft-body exploration: "a body that is thrown by a kick and
springs back, squashing along the throw with its volume kept (a force on the bound's centre,
not a draw offset, rule 17)". The flock's bound was a sphere about the world's origin, or a
part's centre when the flock is split; nothing moved it with the music.

## Decision

**The bound's centre is a damped spring the kick throws** (`ThrownBody`): a period of 0.9 s and
a damping ratio of 0.3, so the body passes its rest once or twice and settles inside a bar. A
new kick, the low orb's eased onset rising past 0.2 after falling under 0.08, throws it across
the view (the camera's right and up, turned by the golden angle each throw), as far as 0.15 of
the bound's reach at a hardness of 1, never past 0.25.

**Squashed along the throw, its volume kept:** while the centre is out the bound is an
ellipsoid, flattened along the way to the centre by up to 0.35 at the throw's reach and
stretched across it by the square root, so the ball flattens at the far end and rounds as it
springs back (`thrownBound` in the steer pass).

**The flock goes with it, by forces:** every particle takes the centre's acceleration over the
step, beside the kick's thump, and the kick's speed allowance lets the centre's speed pass the
top speed, so the flock moves as one body with its bound instead of being squeezed by a wall
that moves past it. The field forms' guides stand from the thrown centre, so a form and the
flock round it move together (the note's one motion).

**What in the music drives it:** the kick's onset throws, its hardness (the panel's Kick
Hardness times the director's) sets how far.

**Body Throw** (Look, 0 to 1, default 0, a fixed panel lever in ADR 0267's table) scales the
throw. At 0 the centre rests, the uniforms are (0, 0, 0, 1) and 0 and the bound is the old one
to the bit. It stays at 0 until the owner has seen it in a clip, as the plan asks of each
exploration.

## Alternatives considered

- **The bound's centre alone moved:** the wall passes through the flock, which only the
  particles past it feel; on a GPU run the stored flock's mean did not move at all.
- **An offset of the drawn positions:** rule 17.
- **A squash with the speed, as a ball stretches in flight:** the note asks for a body that is
  compressed; flattened at the far end reads as a ball meeting the end of its throw.

## Consequences

- `FlockUniforms` grows by two float4s, `thrown` and `thrownPull`, to `114 * 16 + 64` bytes.
- `FlockEventsTests.aKickThrowsTheBodyAndItSpringsBack` (logic) and
  `aThrownBodyMovesTheStoredFlock` (wiring) cover it.
- The camera keeps looking at the flock's centre, so a throw shows as the ball moving off
  centre and back. The measured reach that the camera floor follows takes the throw in.
