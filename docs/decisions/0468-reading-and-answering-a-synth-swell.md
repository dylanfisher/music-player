# 0468. Reading and answering a synth swell

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

The owner, round 5 (Gravitational Arch 3:14): "big swelling synthesizer that rises and falls
... swell brightness, color, intensity, hard edge ... and then loosen on the down swell".
Round 1 asked the same of a quiet synth swell. Plan entry 17's brightness over a section was
to be the reading; only `MomentFinder` computes a centroid, for the map, and stored maps keep
one shape. A build's riser (ADR 0325) reads fast climbs; nothing read a slow rise and fall of
the sustained sound.

## Decision

`SynthSwell` reads the swell from the live features alone. The tone is half the mid and high
bands' mean level (213 Hz up) and half the bands' centroid, followed over a second so the
drums' hits average out. The swell climbs by 6 times each rise of the followed tone, falls
with each fall, and eases back to 0 over 10 s while the tone holds; a swell under 0.1 counts
as none. A rise of a quarter-second follower faster than 0.3 a second (an entrance, a kick, a
riser) adds nothing for the next 3 s. It needs no map and stores nothing in one; it gives the
swell, 0 to 1, and whether it is rising.

`SwellAnswer`, behind **Swell Answer** (default 0), scales the swell by the lever and answers
on directed values (rule 7) the director steps in `stepAnswers`: saturation up to +0.15, the
orbs' attraction up to 1.3 times (the body draws in a little, a force), and the focal band up
to 1.3 times as strong and half way to its sharp width. The light (up to 1.4 times) and the
white-hot threshold (down 0.15) are the acid rise's channels too: `AcidRise.apply` takes the
larger of the two, never their sum (rule 12). No camera move (rule 17). The marker is
`Direction.swell`, through `Direction.value(of:)`. At 0 the output is as before: the pinned
hash of `atPartShareZeroTheDirectorIsAsBefore` holds with the marker left out of its text
while it is 0.

## Alternatives considered

- **A fast follower over a slow baseline** (as `VocalDetector`'s swell) — rejected: a step to
  a loud passage reads as a swell for as long as the baseline lags, so a steady loud chorus
  would brighten for seconds after it starts.
- **Store a centroid track in the map** — rejected: the live bands give the reading with no
  new field, and the map's shape stays as it is.
- **Tighten the body through Spread** — rejected: Spread is 0 most of the time, so pulling it
  down does nothing; the orbs' attraction is a force the director already moves.
- **Add the swell's light to the acid rise's** — rejected by rule 12.

## Consequences

- A filter opening through a build reads as a swell when it rises slower than 0.3 a second;
  a faster one is the riser's.
- A swell slower than about 10 s leaks away as it climbs and reads weaker.
- The constants are set on generated features only; unchecked on Gravitational Arch 3:14.

## Amendment, 2026-12-22: the rise gathers, the fall loosens (plan entry 4a)

The owner: "is there more we can be doing ... so that its not just making it brighter/whiter?"
The rise and the fall now differ, by one signed order, 1 gathered to -1 loose, that passes
through 0 at the peak, so nothing steps there:

- **Rising**, by the swell's level: alignment up to 2.5 times, noise down to 0.6, the flow's
  scale 0.6 octaves broader, the orbs' pull 1.3 times, the bound's softness down by 0.7 of
  itself, the focal band sharper, and the hue pulled up to 0.6 toward the timbre's wheel, cool
  at the swell's start to hot at its top.
- **Falling**, by how far the level has come down from its peak while the tone falls
  (`SynthSwell.climb`; a held tone isn't a fall): alignment down to 0.5, noise up to 1.5, the
  orbs' pull down to 0.6, spread +0.12, the edge half way to soft; back to rest over 4 s.
- **Light** gains 1.2 times at most, not 1.4, the white-hot fall in the level's top third, as
  Acid Rise's.

With an acid rise the larger leads each shared channel. The two move the flow's scale and the
hue opposite ways, so those change hands at rest over a second. A build or a takeover holds
the swell's motion back. The noise is scaled in `swarm.noise` too, since under Flock Order the
steer pass reads that and not `swarmJitter`. The constants are guesses on a generated pad.
