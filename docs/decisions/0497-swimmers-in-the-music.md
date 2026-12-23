# 0497. Swimmers in the music

- **Date:** 2026-12-21
- **Status:** accepted

## Context

Phase 99, plan entry 4e, round 9. The owner, at Easy 0:28: "i don't see the swimmers affected
by the kick or excited by the music like the other particles are"; at Easy 1:16, "more affected
by the spin of the rest of the particles, so it looks like they are moving around the spheres";
at (Equation) 0:37, "small strands off the main form, swim off, create asymmetical forms that
push way off the canvas".

A swimmer leaves the steer kernel at its top and steps in `swimParticles` under the paused
flock's balance (ADR 0433): its own slow flow (the spread's scale and speed), a top speed a
quarter of the panel's, no alignment. Swimmers feel the body (ADR 0440) adds a share of the
orbs (0.3, spin and pull together) and of the kick's throw (0.4), the snare's, a glint's, the
shocks' and the release's, but none of the body's flow field, the circulation round it, the
kick's waves and thump, the breath or the hat; and the formation's springs were left out on
purpose, since a spring would make a swimmer part of the shape. The swimmers' low top then cuts
what reaches them, and the director scales the body's drum answers down while swimmers hold.

## Decision

**Swimmers in music** (`SwimmerMusic`, the look group, 0 to 1, default 1). In the swimmers'
kernel, behind a branch on `FlockUniforms.swimMusic` (`SwimmerMusicShaders`), so at 0 their step
is ADR 0464's to the bit:

- **The body's flow and spin**, by the lever times a strength the director draws per track and
  per change of look, 0.3 to 1, from a stream of its own (the track's seed `^ 0x04975D1C`),
  eased at most one span a second as Swimmers Join is: the body's flow field in place of the swimmers' slow one; a pull at 4 a
  second (2 until 2026-12-23) toward the mean velocity a fifth of the radius round the swimmer, by how much of the
  body is there (whole at half its settling density); and the orbs' spin, the part of each orb's
  force across the way out, whole. Each lifts the swimmer's top by the speed it asks for past
  it, the flow and carry only where the body is, so cells in the open keep their slow pace.
- **The drums' pushes**, by the lever: the kick's waves and thump, the breath, the shocks, the
  drop's release, the snare's throw and the hat's jolt, as the body gets them, and the kick's
  throw as a burst at 0.6 along the swimmer's own heading; each times a number of the swimmer's
  own, 0.3 to 1.7, and the edge patches' share where it sits (ADR 0491). The shares Swimmers
  feel the body gives already are taken off, so both together give the body's whole push.
- **Escape strands**: while the field is out (ADR 0493), a swimmer it lets go takes the
  strands' push by the lever, skips the guard and swims at the body's top, so swimmers on a
  strand's way swim off with it.

## Alternatives considered

- **The formation's springs** — rejected as in ADR 0440: they end the cells.
- **The same response for every swimmer** — rejected: the thump scales the body about its
  centre, a sheet the owner reads as a lens (rule 17); a number of each swimmer's own breaks it.
- **The strength from the swimmers' draw** — rejected: one more number there moves every later
  look's draw at the lever's 0.

## Consequences

- `FlockUniforms` grows by one float4 (`swimMusic`), 170 in `theUniformsHaveNoPadding`.
- The swimmer tests of ADRs 0433, 0440, 0464 and 0478 run at Swimmers in music 0, which they
  state; `SwimmerMusicWiringTests` tests this one.
- The orbs' spin is read back from `orbAcceleration` by projection, so the steer kernel's
  arithmetic doesn't move.
- Left for the owner: every strength is a guess, unjudged live (carry 4, spin 1, burst 0.6, the
  own range, the flow strength range); whether the flow's lift should also reach cells in the
  open; peakgabber 2:57's cell splitting into swimmers is not built.
- Amended 2026-12-23: at a carry of 2, whole at the settling density, swimmers inside a turning
  body went round it only 1.3 times as fast as at 0; at 4 and half that density, 1.8 times.
