# 0252. Light that holds: a ceiling on white, dark trails, no stale trails, no strobe

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99m. On a solo piano track ("C U Soon") at 2 to 3 million particles the slow trails
(ADR 0248, 99i3) filled the frame with white; after a change to a dubstep track the old trails
stayed, dim and still, behind the new picture; and dense light pulsed. The owner wanted old
light to leave as new is drawn, dark trails drawn into the lit areas, and no frame mostly white
on any track.

## Decision

**Measured first.** The track harness draws every frame with `VISUALIZER_DRAW` and reads the
frame back twice a second for the share of pixels whose brightest channel is at least 0.9 (near
white). "C U Soon" at 2M, 1920×1080: near-white share p50 0.79, p95 0.95, over 0.5 for 95% of
the track.

**The ceiling on white.** The last pass counts one pixel in 16 (every fourth a side), spread
over 64 atomic counters: the pixels counted, those near white after the tone curve, and those
the slow trails alone light past 0.25. A completion handler reads it, as the occupancy is read
(`WhiteCount`). `LightCeiling` turns the share near white into stops down: past White Ceiling
(0.15) it comes down at 1.5 stops a second at twice the share, under 60% of it it goes back up
at 0.15 stops a second, and between the two it holds, so a steady picture keeps its exposure
and doesn't pump. The trails' light takes the first 2 stops (fewer while the trails light
little of the frame, none with no trails), the whole picture's up to 3 more. "Near white" is
0.9 of SDR white, not of the screen's headroom: on an EDR screen a frame of SDR white already
reads as white. It applies on every track and look, with the director on or off; 1 turns it
off.

**Tails fade as the trails fill.** The trails' fade time is cut by Tails Fade When Full stops
(3) as the share they light rises to half the frame, eased over 2 s.

**Dark trails.** A share of the trailing particles, picked by a hash of each particle's number,
draws its segment as darkness instead of light: one crossing at full weight lays a darkness of
1, and the last pass multiplies the picture by one less the darkness, so a dark line is black
on lit ground and invisible on black: drawing with negative space. The rasterizer keeps the
darkness in a fourth plane of the trail counts, faded with the light; the trails' texture,
where the lines are drawn as lines, keeps it in alpha. A dark segment is drawn by the same
rules as a light one, so it is one crisp pixel wide. The share is Dark Trails (0.35), wandering
as the other calm values do, times how full of trails the frame is (none under a tenth lit,
all at half); 0 turns it off. Rejected: a signed accumulator, which subtracts a fixed light, so
a dark line over a pixel at three times white still clips and doesn't show.

**Stale trails.** Cause: the trails kept fading at the calm track's fade time (4 s, up to 6.5 s
wandering, and the owner's panel allows 12) after a hard track stopped drawing them, from sums
many times white, so they took tens of seconds to go and stood still meanwhile. The trail ramp
never reaches 0 exactly, so the trails were never cleared either. Now the fade time shrinks
with the trails' light, to a tenth of it as they stop being drawn, and a change of track holds
it to 0.3 s for 2 s. A test drew 4 s of calm trails then 1.5 s of fast particles: 55% of the
light was left before, under 5% after, with and without a change of track.

**The strobe.** `StrobeTests` draws a dense, near-still scene (a packed clump, and the calm
haze's banks) at 1, 2 and 4 million at 1920×1080, reads 48 frames back, and measures each
16-pixel block's light off the line through its neighbors in time, against its mean, and the
same for the whole frame. Frame-to-frame noise in the blocks is small and falls with the count
(banks 0.012 at 1M, 0.006 at 4M; clump 0.004 to 0.001): the one-pixel particles' shot noise,
not a strobe. The whole frame's light, though, pulsed about ten times as much with the field
splatted every second or fourth step, as `FeatureScale` (ADR 0251) does when the GPU is busy,
which is at 2 to 3 million: banks 0.0003 to 0.0004 at every step, 0.0025 to 0.0034 every second
or fourth. The particles steer by a field that jumps every few frames, so their light, which
follows their speed and crowding, jumps with it. `FeatureScale` now thins the splat's sample
instead (every second or fourth of the particles splatted, at that weight, every step), which
saves the same splat time: the test holds the thinned field's pulse under 0.001. Not found:
the tile list's thinning (it doesn't overflow in calm frames), a tile's sum overflowing (a
pixel holds 65,536 of white). The beat's brightness pulse, which piano onsets drive, is
unchanged; if the owner still sees a pulse at fewer particles, that is the next suspect.

## Consequences

- "C U Soon" at 2M after: near-white share p50 0.12, p95 0.15, max 0.16, over 0.25 never; the
  frame's mean light 0.78 to 0.21 in the stills. Stills before and after in
  `.build/visualizer-track/c-u-soon-before` and `-after`.
- The GPU's time at 2M, 3456×2234, M1 Max, mean / p95: calm 6.82 / 7.07 to 7.30 / 7.52 ms (the
  fourth plane +0.28 in the trails, the count +0.13 in the last pass), hard 7.20 / 7.40 to 7.32
  / 7.51. Inside 8.33.
- The picture is darker on a calm track than before: the ceiling's 0.15 is a guess the owner
  should tune on the XDR screen.
