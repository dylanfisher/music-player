# 0445. A kick that travels through the body

- **Date:** 2026-12-18
- **Status:** accepted, built off by default (Hits travel 0) for the owner to try at 1 live;
  at 1 it amends [0438](0438-the-picture-follows-the-music.md) (the kick's throw and thump) and
  the kick's wave

## Context

Phase 99, item 27, slice 1. The owner, 2026-12-17: hits that travel through the body, "making
sure they have appropriate parameters to turn on/off or adjust intensity". And on Alphawave
3:13, the lattice (item 23, round 4): "the big wave that radiates out from the center here
every ~4 or so beats looks too consistent, and not like its affected by the particles in each
part of the form. too much like a lens effect. needs to feel more organic and physical, less
uniform". Before this record the kick answered everywhere at once: a spherical wave from the
centre (`FlockWaveShaders`), every particle thrown at the same instant (`KickThrow`), and the
thump. The owner also finds the kick too soft (ADR 0438), and liked a light that starts white
in the dense centre and "radiates out to each particle naturally" ("Resist" 1:32): a travelling
kick must read at least as strongly as the kick at once, and keep a light that spreads from
the centre.

## Decision

**The front is a field on the grid, not the particles' own velocities.** Measured first
(64,000 particles, Hit Speed 0.25, the wave and thump off, swimmers off): a throw started only
where a slow front had reached was carried by the particles' own forces about 0.25 radii past
it and died out; of the particles 0.5 to 0.75 radii beyond the front at 400 ms, 0.10 had moved,
and beyond 0.75 none. Velocities alone would not cross a body; a field does.

**The field** (`HitFronts`, the visualizer): a 64³ texture of two slots, one a running kick,
each cell the distance in radii the front goes from the kick's entry to reach it. A step into
a cell costs its length times the cell's cost: 1 at the flock's settling density, down to 0.5
in a denser cell, up to 2 in a thinner one, 4 in an empty one. So the front runs ahead along
the dense parts, lags in the thin ones, goes round a hole rather than across it and reaches a
stray particle last. The entry is the occupied cell nearest the run's aim, found on the GPU
(the swarm's atomic-max pattern). The distances relax a cell a pass, 26 neighbours, as many
passes a step as keep ahead of the front (at most 10), and only while a travelling kick runs.
Reflection at the edges is not built: a front that reaches the edge ends there.

**What travels** (`KickTravel`, in the steer pass): each particle's throw starts the field's
distance at its cell over the front's speed after the kick, times Hits Travel, capped at 2.5 radii's
wait. The kick's wave is the same wave, its radius read through the field in place of the straight
distance from its centre (mixed by Hits Travel), and it pushes along the field's own gradient, so
its band bends with the body and is no ring. The gradient is read once for all four waves: read
inside the waves' loop, the steer kernels took over 17 minutes to compile on a cold cache (the first
launch after a build), against 14.5 s with it outside. The particle is lit as the front passes (0.35
at a throw of size 1, over 20 ms), and the wave's lit band is half as wide as its push. Two slots,
so a front still crossing when the next kick comes runs on; a kick that finds both busy starts none,
as `KickThrow` refuses one.

**Where it enters, and how fast** (`HitTravel`, Choreography, held in `HeardSnare`, from the
track's seed `^ 0x04457A4B`, rule 7): for each kick that starts a wave, half at the dense core
where the wave starts, so a light spreads out from the centre through the body, and half at
the edge, from a point well outside the body on a way drawn round the camera's plane (leaning
out of it by up to 0.4), so the front crosses the body. A later slice sets the entry from the
kick's stereo pan by writing `Frame.way` and `Frame.out` in the director's step; the renderer
reads nothing else for it. Each look draws a pace, 0.75 to 1.35 of Hit Speed.

**Levers** (events group): **Hits travel**, 0 to 1, default 0 (see Judged); **Hit speed**, 0.25 to 6
body widths a beat (the beat held to 0.25 to 1.5 s), default 3. At 1.5, the first default, a front
took most of a beat to reach the far side, the throw arrived late and soft and the strips read as a
slow wipe; at 3 a front entering at the edge crosses a body in about a third of a beat at 120 BPM,
so the kick still lands on its beat.

**Strength.** A front moves a share of the body at a time, where the throw at once moves all of it.
The first build threw each particle 1.5 times as hard (`KickTravel.lift`), for the owner finds the
kick too soft; after the blind judge (below) it throws as hard as at once. The thump, which moves
the whole body as one, is scaled by 1 − Hits travel: at 1 there is none, and the rigid share it gave
goes with it (the rule against rigid whole-body motion). The thrown body ([ADR
0334](0334-the-thrown-body.md)) is unchanged. No camera move answers the kick.

**At Hits travel 0** the steer pass takes the old expressions and the field is not made. A
digest of every particle's position over 900 and 1,200 frames (16,000 particles,
kicks and snares, director on) matched the tip.

**Lanes:** three float4s, `kickTravel` (share, speed, count, light), `kickRuns` (each slot's age
and strength) and `kickFront` (which slot each of the four waves rides, −1 for none). The
uniforms grow by three.

## Measured

**The hit** (`HitStills.measureAnAnswersRigidity`, 2,000,000 particles, the positions of every
eighth particle read; each run against the same run with the kick's answer off from the kick's
frame). Thrown: the share of the flock moved more than 0.002 radii by the kick. At Hits travel
0 and at 1 as first built (the throw 1.5 times as hard, its light over 60 ms, the band as wide
as the push), at 17, 100 and 400 ms, on the corpus's Traversable Wormhole (43) at
38.1 s, Bushido (34) at 70.1 s, Aleksi Perala (42) at 30.1 s and Kaikki Hyvin (39) at 32.0 s:

| moment | Hits travel | rms move | thrown | affine share | lit edge p99, fog |
|---|---|---|---|---|---|
| 43, torus | 0 | 0.0023, 0.0105, 0.0457 | 0.59, 1.00, 1.00 | 0.96, 0.83, 0.32 | 0.2492, 0 |
| | 1 | 0.0001, 0.0032, 0.0383 | 0.00, 0.14, 1.00 | 0.19, 0.16, 0.31 | 0.2619, 0 |
| 34, lattice | 0 | 0.0075, 0.0098, 0.0522 | 0.33, 0.43, 0.95 | 0.00, 0.01, 0.04 | 0.2138, 0 |
| | 1 | 0.0013, 0.0136, 0.0566 | 0.04, 0.43, 0.97 | 0.00, 0.00, 0.04 | 0.2174, 0.005 |
| 42, vortex | 0 | 0.0022, 0.0089, 0.0409 | 0.42, 0.99, 1.00 | 0.32, 0.19, 0.06 | 0.2154, 0.094 |
| | 1 | 0.0006, 0.0090, 0.0457 | 0.01, 0.61, 1.00 | 0.00, 0.02, 0.29 | 0.2232, 0.112 |
| 39, its look | 0 | 0.0065, 0.0124, 0.0458 | 0.49, 0.92, 1.00 | 0.02, 0.12, 0.37 | 0.1440, 0.161 |
| | 1 | 0.0001, 0.0047, 0.0491 | 0.00, 0.50, 1.00 | 0.26, 0.13, 0.51 | 0.1493, 0.186 |

The kick at once moves its share of the body in the first frame; the travelling kick moves
almost none at 17 ms and reaches the whole body by 250 to 400 ms, by when it has moved it as far
or further on three of the four (the torus 0.84 of it). On the torus, where the thump and the
thrown body moved it as one (affine 0.96 at 17 ms, a translation of 0.43), the travelling kick
is no sheet (0.19). The lit edge is as sharp or sharper with travel on all four. Where the
affine share is high early with travel (Kaikki Hyvin, 0.26 at 17 ms), the move is a ten
thousandth of a radius; late (0.51 at 400 ms) it is the look's own motion and the throw's way
back, as at 0 (0.37). The front follows the density by construction, and the ring test holds
it to that: on a ring with a dense quadrant, the front reaches the far side of the dense
quadrant sooner than that of a thin one, goes round the hole in about a quarter of the ring's
length, and never crosses it.

**Frame time** (2,000,000 particles, 1920 × 1080, a generated beat with a kick each half second,
frames 600 to 1,199, the GPU's time a frame), as built, the second of two rounds on a quiet Mac (the
first ran while the GPU warmed): Hits travel 0, mean 2.65 ms, p95 2.89, worst 5.70, none over 8.33;
Hits travel 1, a front running most of the time, mean 2.99, p95 3.23, worst 7.47, none over 8.33.
The field's passes take 0.20 ms on average and 0.47 at worst, and the steer pass 1.46 against 1.27
(60 frames timed pass by pass).

## Judged

Four blind pairs of strips, each from the kick to 400 ms at 2,000,000 particles, the first
build at 1 against 0, the sides drawn at random. The judge preferred 0 on three and saw no
difference on the fourth (Kaikki Hyvin): on the torus a weak pick, the travelling strip with "a
larger persistent haze mass, foggier"; on the lattice 65 %, the travelling one "softer bigger
glow with milky fog, swelling", 0 crisper; on the vortex 60 %, 0 reading more as a local event
starting at a point and the travelling strip "smoother, uniformly hazy, breathes as a whole".
In no pair did the travelling strip read as a front crossing the body. The lit edge p99 did not
show it, as it reads the body's edge and not the haze off it. **So Hits travel is 0 by
default, the tip's picture bit for bit, until the owner tries it at 1 live; the snare and the
piano wait on that.**

The fog in the table is each run's own, and a run at 1 has had its kicks travel since the
track's start: on the vortex, with this kick's answer off in both, the run at 1 was already
foggier (0.112 against 0.086), so the haze is the travelling kicks' sum over the
track, not this kick's alone. One bounded attempt at it: the throw as hard as at once (from
1.5), its light over 20 ms (from 60) and the wave's lit band half as wide. On the same
moments, at 17, 100 and 400 ms:

| moment | rms move | thrown | affine share | lit edge p99, fog, off |
|---|---|---|---|---|
| 42, vortex | 0.0004, 0.0066, 0.0377 | 0.01, 0.60, 1.00 | 0.00, 0.03, 0.33 | .2149, .094, .095 |
| 34, lattice | 0.0013, 0.0094, 0.0485 | 0.04, 0.39, 0.97 | 0.00, 0.00, 0.06 | .2226, 0, 0 |

The vortex's fog falls to that at 0 (0.094), the lattice's to 0 as at 0 (from 0.005), its lit edge
is the sharpest of the three (0.2226, against 0.2138 at 0), and the kick moves the body 0.92 and
0.93 as far as at once by 400 ms. Redrawn as blind pairs on those two moments. It is kept, as it is
closer to the judge's preference by the fog; the strips of this round are for the owner beside his
own try.

**The tests:** `HitTravelTests` (the runs and their lanes; the ring; the wiring, the third of
the body nearest the entry thrown at least twice as often as the far third in the first six
frames, an affine share under 0.2, no thump) and `HitTravelDirectionTests` (the speed and the
ways). They add about 2.7 s to the GPU tests, over the 1.5 s asked for: the wiring test runs
four renderers of 16,384 particles for 600 frames each to reach a kick from the director.

## Consequences

- At its default nothing changes: the kick's wave is the sphere it was. At 1 the band follows the
  density, and two kicks on two looks, or on two sides of one, cross differently; whether that
  answers round 4's lens note is the owner's call.
- The field costs a texture of 64³ half-float pairs and its passes while a kick runs.
- **Snare and piano, after the owner's try.** The snare's throw (`SnareThrow`) could travel the same
  way, with two more channels in the field (b and a) and an entry of its own; its part masks (ADR
  0442) already pick where it lands, so the front should start inside the part. Piano answers would
  read the field's distance in place of the straight distance from their place. Neither is built
  here.
- Reflection at the edge, a front that comes back, is open.

## Where the edge is (2026-12-22)

The entry was the occupied cell nearest the aim, and for an edge kick, whose aim lies 2.5 radii
out, that is a stray particle's. Its front then crossed the gap to the body at an empty cell's
cost, 4 times its length. On the generated beat (16,384 particles, Hit Speed 1) the four edge
kicks of eight moved nearly nothing by 100 ms, and the three of them followed to 400 ms under 0.1%
of the flock, where two core ones moved 52 and 81%.

A kick now enters at the nearest cell with a mean density, over it and its 26 neighbours, of a
quarter of the settling density (`HitFronts.bodyShare`, guessed), or at the nearest occupied
cell where none has it. The edge kicks measured move 64 to 69% by 400 ms, and the core ones 62 and
84%. The 27 reads are made for occupied cells in the one pass that starts a front. At Hits
Travel 0 nothing changes. Twice the relaxing passes made no difference at Hit Speed 3.
