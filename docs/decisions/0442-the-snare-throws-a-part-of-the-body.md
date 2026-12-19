# 0442. The snare throws a part of the body

- **Date:** 2026-12-17
- **Status:** accepted; amends [0370](0370-the-snare-as-a-throw.md) and
  [0430](0430-the-snares-spray-directed.md) (the throw, its strengths, its spray stand)

## Context

Phase 99, item 23. The owner, 2026-12-17, on Traversable Wormhole at 1:24.7: the snare's
scatter "could scatter parts, highlights, swimmers away from the scene, little moments and
fragments". The throw (ADR 0370) took every particle, each its own strength; ADR 0440 let it
take the swimmers alone or with the body. This record builds the rest: on some looks the
snare takes only a part of the body.

## Decision

**A part drawn with each look** (`SnareParts`, Choreography, held in `HeardSnare` beside the
spray and the target). With each change of look the director draws one number from a stream
of its own (the track's seed `^ 0x04415A4E`), which picks a kind by these weights:

| kind | weight | what the snare takes |
|---|---|---|
| whole | 0.4 | every particle, as before |
| side | 0.2 | the particles that lie one way from the bound's centre: a side or a lobe |
| pieces | 0.2 | a few pieces of the body, the high places of a smooth noise through it |
| dust | 0.2 | a share of the particles picked by their own numbers, as the tracers pick theirs |

The parts' weights are multiplied by **Snare parts** (the panel's events group, 0 to 1,
default 1), so at 0 every look throws the whole body. The kind is read from the look's number
at the lever's value each frame, so the lever acts at once. A part's share of the body follows
the passage's level, the director's intensity over 0.05 to 0.5 eased: 0.15 on a soft passage
("little moments"), 0.5 on a loud one. Each throw holds the part it started with.

**In the steer pass** (`SnarePartMask`) the throw's acceleration, its speed past the top
speed and its light are each multiplied by the particle's share of the part, 0 to 1. The
particles outside it hold; those in it are thrown as the whole body's are, each its own way and
strength (rule 17). The part's place is new to each snare, picked by the throw's number:

- **Side:** an axis from the bound's centre, mostly in the camera's plane (tilted out of it by
  up to 0.6 against 1), so the side shows. A particle is in it by the cosine of its angle from
  the axis, past `1 − 2 · share`, which takes about the share of an even spread of ways. The
  edge is soft (0.15 of the cosine) and moved by a smooth noise of cells 0.6 radii wide by up
  to ±0.3, so it bends along the form's own particles and reads as no line or plane.
- **Pieces:** two octaves of a value noise of cells 0.35 radii wide; a particle is in a piece
  where the noise is past the value that leaves the share above it (from a table of the
  noise's quantiles, `pieceLevels`), with a soft edge of 0.04 of the noise. Several blobs
  break off at once.
- **Dust:** a particle is in it by a hash of its identity and the throw's number under the
  share: a fine scatter out of a body that holds.

**Highlights, built 2026-12-19 (amended).** In place of a throw, on a soft passage: a look
whose number gives the whole body lights its edges instead when the number is in the top
`0.5 × Snare Parts × soft` of the whole's draws (`SnareParts.highlights`), soft being 1 less
the eased level, so half the whole body's looks light on the softest passage and none on a
loud one, and a look throws where the music is loud and lights where it is soft. The part
carries `edges` (its kind stays `whole`, so the kinds' draw and its tests are as they were);
its share follows the level as a part's does. In the steer pass (`snareEdge`, lane x 4, z the
share) a particle is lit by how far its way from the bound's centre lies across the camera's
line, `|cos| < share` (even over an even spread of ways), the edge soft by 0.08 and moved by a
noise of cells 0.3 radii wide by ±0.25, and only in the outer shell, from 0.5 to 0.8 radii:
the body's outline as seen, in uneven stretches new to each snare. A lit particle takes 0.15
of the throw's speed and 2.5 times its light, unscaled by its own strength: the light is the
answer. The brightest or densest structure as such is still not read: the throw's function
has no density, and the densest part is the core. With the edges' first light, 0.8, the light
rose 1.4 times on a tenth of the flock and read as nothing; without the outer shell, a
cross-section through the body's middle lit, not its edges (the lit particles' mean radius
0.705 against the flock's 0.719). At 16,384 particles (`theHighlightsLightTheOutlineAndBarelyMove`,
share 0.41) 0.21 of the flock is lit past 1.5 times its light with no snare, at a mean radius
of 0.86 against the flock's 0.72, and 0.04 of it moves past the whole throw's floor against
the whole's 0.38. At Snare Parts 0 every particle's position and light after 900 frames of
snares matched the build before (`75d6f3be…`, `b22d0ca3…`), and a side's and the whole's
held runs too. A 500k strip at Caspa's "Louder" 59.3 s, held to the highlights at share 0.49
(`HitStills.measureAnAnswersRigidity`, `VISUALIZER_SNARE_PART=highlights`): the left and
lower outline brightens a little for about 100 ms and nothing is thrown; on that loud, diffuse
body it reads faintly, as a body lit from its edge, not as an answer. It is meant for soft
passages, where the body is darker; the owner's blind pairs there are next.

**Lanes:** one new float4, `snarePart`: x the kind (0 the whole, 1 a side, 2 pieces, 3 dust),
y the share, z the threshold it sets; 4 the highlights (2026-12-19). The uniforms grow to 134 float4s. At x 0 the kernel takes
the old path. The mask scales the throw's result, not its strength: scaling the strength inside
`snareStrength` changed how the compiler fused the throw's arithmetic, and moved the whole
body's throw by an ulp even at 0.

## Measured

**The hit** (`HitStills.measureAnAnswersRigidity`, 2,000,000 particles, the snare held to
the body and to the whole up to the hit's frame, then to the whole or to a part; each against
the same run with the snare's answer off). Thrown: the share of the flock moved more than
0.002 radii by the snare; its affine share is that of the thrown particles' moves alone. At
17 and 67 ms:

| moment | snare | part | rms move | thrown | affine, all | affine, thrown |
|---|---|---|---|---|---|---|
| Wormhole (43) 84.2 s | 0.25 | whole | 0.0086, 0.0261 | 0.30, 0.44 | 0.07, 0.07 | 0.16, 0.13 |
| | | side, 0.5 | 0.0065, 0.0197 | 0.13, 0.20 | 0.06, 0.06 | 0.15, 0.12 |
| Wormhole (43) 20.65 s | 0.20 | whole | 0.0153, 0.0472 | 0.46, 0.63 | 0.18, 0.18 | 0.34, 0.25 |
| | | pieces, 0.5 | 0.0048, 0.0138 | 0.06, 0.10 | 0.02, 0.02 | 0.32, 0.20 |
| Bushido (34) 179.9 s | 0.45 | whole | 0.0418, 0.1238 | 0.58, 0.73 | 0.07, 0.08 | 0.11, 0.10 |
| | | dust, 0.5 | 0.0295, 0.0873 | 0.29, 0.37 | 0.04, 0.04 | 0.11, 0.10 |

A part throws a half to a sixth as much of the flock as the whole does at 17 ms, and its thrown
particles' affine share is no higher than the whole throw's: they go each their own way. The
thrown share grows over the next 400 ms for every kind, the whole too, as the thrown particles
push their neighbours through the density. The pieces take less than their share of the
particles: the body at 20 s is a dense shell a few of the noise's cells cover, so the share
above the threshold moves with where its blobs fall. At 16,384 particles on generated music
(`SnarePartsWiringTests`, share 0.41) the thrown shares are 0.38 for the whole, 0.20 a side,
0.15 pieces and 0.15 dust; affine on the thrown 0.39, 0.35 and 0.36 at 83 ms.

**Sharpness and fog**, lit edge p99 and fog, the mean over the 400 ms after the hit; the snare
off at that moment in brackets:

| moment | whole | part | the snare off |
|---|---|---|---|
| Wormhole 84.2 s, side | 0.103, 0.096 | 0.103, 0.078 | (0.101, 0.076) |
| Wormhole 20.65 s, pieces | 0.142, 0.350 | 0.144, 0.320 | (0.145, 0.316) |
| Bushido 179.9 s, dust | 0.124, 0.005 | 0.126, 0.000 | (0.133, 0.000) |

The edge holds; the fog a part leaves is near the fog with no snare, where the whole throw
adds 0.02 to 0.03: the part leaves the rest of the body crisp.

**How often** (`SnarePartsSurvey`, every corpus track through the director at its cached
features, the defaults; track 01 is 43 again and is counted once): of 5,811 snares that threw
the body, 2,583 took the whole (0.44), 938 a side (0.16), 1,410 pieces (0.24) and 880 dust
(0.15). The parts' mean share is 0.41 to 0.50 on most tracks, and 0.15 to 0.24 on the soft
ones (Harry Hunt, Beethoven, Emahoy). On the owner's tracks 39 to 42 the snare is rare (1 to
31 snares a track); 43 has 680, 135 whole, 131 side, 314 pieces, 100 dust.

**Blind pairs** for the owner, in
`/private/tmp/claude-501/s/685908227486/scratchpad/snare-parts/pair-N/` (`A-strip.png`,
`B-strip.png`, the frames from the hit to 400 ms, sides drawn at random, `key.txt` beside
them), one a kind, at the three moments above, not checked in.

**Frame time** (2,000,000 particles, 1920 by 1080, the director on, a snare every quarter
second so a throw runs in 455 of the 600 frames measured, each kind held, two rounds; GPU ms
mean, p95, worst; none over budget; the Mac's load 21 to 41):

| part | round 1 | round 2 |
|---|---|---|
| whole (the throw before) | 5.98, 6.65, 7.23 | 5.87, 6.76, 7.29 |
| side | 5.51, 7.04, 8.08 | 5.77, 7.05, 8.15 |
| pieces | 5.61, 7.11, 7.94 | 5.47, 7.08, 7.78 |
| dust | 5.90, 6.87, 7.41 | 6.05, 6.81, 7.23 |

The mean holds; a side's and the pieces' noise adds about 0.3 to 0.4 ms at p95 and 0.5 to 0.9
ms at the worst frame while a throw runs. Dust, a hash, costs nothing seen.

## Consequences

- One new lever, Snare parts, in the events group; at 0 the picture is the one before, to the
  bit: a probe digest of every particle's position after 900 and 1,200 frames of snares at
  16,384 particles matched the tip without this change (`c44cf6f3…`, `a5687719…`), and
  `SnarePartsWiringTests` checks that Snare Parts 0 is the run held to the whole body.
- `FlockUniforms` grows by one float4 (`snarePart`); `theUniformsHaveNoPadding` counts 134.
- `HitStills.measureAnAnswersRigidity` takes `VISUALIZER_SNARE_PART` and gives the thrown share
  and the thrown particles' affine share, and each run's lit edge p99 and fog.
- `SnarePartsSurvey` (`VISUALIZER_SNARE_PARTS`) counts the kinds over the corpus.
- Open for the owner: the weights (0.4 whole, 0.2 each part), the shares (0.15 to 0.5), and
  whether a part should be drawn per phrase rather than per look.
