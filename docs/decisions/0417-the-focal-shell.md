# 0417. The focal shell, directed

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 1: a sharp feature in every frame. A spike's focal shell weighted
each particle's light by a Gaussian about a depth that swept through the flock over 12
seconds. The owner: "focal shell looks good on `2026-12-15T20-12-28 (control, liked)`". The
same day, on a sharp minimal techno track (Studio 1, "Green"): "too long out of focus. the
shapes are intereseting, but on a sharp minimal techno song like this the shape needs to come
back into focus more often". The spike's sweep ignored the flock, used a fixed width that a
small body sat wholly inside and a large one missed, and nothing decided how much of it to
use or when to bring it back.

Fine structure (ADR 0416) left the free looks soft: the vortex at 0.084 and a field at 0.050
of ADR 0400's lit edge p99.

## Decision

**The band.** A particle's light in the steer kernel (`particleLight`) is multiplied by
`mix(1, (0.12 + 0.88 · g) · gain, strength)`, where g is a Gaussian of its depth from the eye
about the band's middle (`FlockFocalShaders`, `u.focal`). Light only: no force, no camera move.
The gain makes the flock's total light what it was: the occupancy count, twice a second, now
also adds each grid cell's particles into 128 slabs across the view, 3.2 units either side of
the flock's centre (`OccupancyCount.depths`), and `FocalShell.band` weighs those slabs by the
band. No pixel is blurred.

**It follows the body as the camera sees it.** From the slabs, `FocalShell.body` takes the
depths a tenth, half and nine tenths of the light lie nearer than: the near surface, the
centre of light and the far surface, as offsets from the centre's depth, eased over 0.3 s in
the renderer. The band's place runs from -1 (the near surface) through 0 (the centre of
light) to 1 (the far one), and its width, the Gaussian's deviation, is a share of the near to
far depth: 0.15 in focus, 0.45 out of it, never under one slab. So a body is never wholly
inside the band nor missed by it, whatever its size or distance.

**The director sets how much** (`FocalShell.strength`): Focal Shell (look group, default 1)
times 0.25 + 0.75 of the music's sharpness, its hardness out of calm, times 0.7 + 0.3 of how
sparse its onsets are (1 a beat and under sparse, 3 and over dense), times 1 − 0.75 of its
calm, times the look's depth: whole with a shape or a formation, 0.6 on a free look. It eases
over 2 s. Hard, sparse music on a torus knot takes all of the lever; the calmest music a
sixteenth of it. With the director off there is no band.

**Coming into focus is a move** (`FocalShell.step`). On a phrase's downbeat, or on music
sharper than 0.4 any bar's, once the band is at least half out of focus, its place eases from
where it drifted to the centre of light over a beat and a half while its width narrows to the
sharp one: the frame lands sharp. It holds for 1 bar on the sharpest music, up to 4 on music
with none, then drifts out over 2 to 8 bars, widening and sliding toward one surface, the
other each time. On sharp minimal techno it comes back about every three bars; on music that
isn't sharp, on the next phrase after it has drifted out.

## Evidence

At 4,000,000, `VISUALIZER_CORPUS_POSE=free`, the owner's 13 moments with fine structure on,
lit edge p99 (ADR 0400) / lit share, before the shell and with it at its default:

| moment | look | fine structure | + focal shell |
|---|---|---|---|
| 19-39-05 | cells | 0.113 / 0.546 | 0.110 / 0.541 |
| 19-41-49 | galaxy | 0.285 / 0.151 | 0.293 / 0.151 |
| 19-46-08 | sheets | 0.119 / 0.397 | 0.124 / 0.391 |
| 19-35-16 | sheets | 0.167 / 0.357 | 0.193 / 0.357 |
| 19-35-55 | vortex | 0.084 / 0.343 | 0.079 / 0.378 |
| 19-28-36 | vortex | 0.130 / 0.330 | 0.135 / 0.321 |
| 19-39-55 | galaxy | 0.171 / 0.309 | 0.169 / 0.278 |
| 20-14-41 | field | 0.124 / 0.746 | 0.124 / 0.745 |
| 16T10-10-42 | field | 0.050 / 0.550 | 0.049 / 0.539 |
| 20-12-28 | torus knot | 0.246 / 0.209 | 0.253 / 0.201 |
| 20-04-22 | cymatics | 0.172 / 0.352 | 0.177 / 0.350 |
| 19-45-33 | torus | 0.125 / 0.142 | 0.128 / 0.140 |
| 19-37-17 | sphere | 0.186 / 0.302 | 0.191 / 0.302 |

The render's spread from run to run is 0.001 to 0.004. The shell is a small, steady gain on
the shaped looks and the sheets (19-35-16 the most, +0.026) and nothing on the free ones: the
vortex and the field stay under 0.10. At the default 0.5 and an in-focus width of 0.08 the
gain was half this and the band was hard to see: the strength on these tracks is 0.3 to 0.55
of the lever, and the tone curve takes much of the rest. A still catches the band where the
music has put it; on the vortex's track it held in focus for about 40 s at a time.

## Tests

`FocalShellTests` (Choreography): the strength by the music and the look (mutation: the
calm's cut taken out fails); a phrase brings the band into focus, through the body and
narrowing, and it lands sharp, while bars alone don't on music that isn't sharp (mutation:
the phrase not read fails); on sharp music a bar brings it back within a few bars (mutation:
the bar's move given only to a phrase fails). `FocalBandTests` (Visualizer): the director's
band reaches the uniform and the light (mutation: the renderer leaving the uniform at zero
fails). `theUniformsHaveNoPadding` counts the new uniform.

## Alternatives considered

- **A fixed sweep and width** (the spike). Misses a small body or covers it whole, and
  comes into focus when the clock says, not the music.
- **The near surface as the landing.** A slice at the near surface of a filled body lights a
  small cap; the centre of light draws a body's outline.
- **A depth-of-field blur.** A pixel filter, ruled out for this item.
