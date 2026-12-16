# 0400. A measure of a sharp feature in the frame

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Phase 99, item 23, part 1 (the owner's snapshots, round 1). Of the owner's 38 snapshot notes,
the most common wish is a sharp feature in every frame: a dense thin edge, filament or shell
against dark, the more surely the faster the song. The frames they dislike are soft, grainy,
out-of-focus clouds. The plan asks for a measure of it on the scorecard.

The scorecard's figures did not tell the two apart. The edge share (`edges`) counts every
pixel with a change of lightness over 0.05, so grain on a lit cloud counts as much as a
filament; the focus figure reads where the light is, not how hard its edges are.

## Decision

**The sharpness is the 99th percentile of the lightness's change a pixel over the pixels not
dark** (`PictureDescriptors.sharpness`, the scorecard's `lit edge p99`). The frame is reduced
to 480 by 270, lightness is CIE L* of Display P3 luminance, of 1, the change is the central
difference's length as `edges` takes it, and a pixel is lit at a lightness of 0.1 or more
(`darkLightness`). Taken over the lit pixels only, the dark round a shape doesn't dilute it,
and a thin edge that covers a hundredth of the frame still sets it. It is a descriptor, so it
is read on every frame of a full run and on every still of a sheets run, joins the mean and
the nearest-track distance, and is written per still in the sheets' `stills.tsv` beside the
fog and the lit share.

**Its band, 0.02 to 0.6, is against collapse only**, as the other descriptors' are: a frame
blurred to haze, or black, reads under it. It is not a gate on how sharp a frame must be: the
owner keeps a soft field as a chosen moment, before a drop.

## Evidence

Read from the owner's snapshots at 480 by 270 (the research's scripts, outside the repo):

| Group | Frames | Sharpness, sorted |
|---|---|---|
| Liked, sharp | 12 | 0.058, 0.098, 0.098, 0.14, 0.144, 0.144, 0.152, 0.153, 0.186, 0.226, 0.228, 0.30 |
| Disliked, soft | 8 | 0.035, 0.038, 0.068, 0.069, 0.07, 0.075, 0.094, 0.126 |

A split at about 0.1 puts 18 of the 20 on their side. On the same frames the best split of the
edge share puts 16 on their side, of the edge share over the lit pixels 17, of the 95th
percentile 17, and the focus figure did worse too. All 38 snapshots read 0.035 to 0.32.

The cause found beside it: every sharp frame has a shape in its look, and 6 of the 8 soft
frames have none (the free looks and the sheets). ADR 0401 tried a thin form inside
those looks and was reverted.

## Alternatives considered

- **The edge share over the lit pixels.** It still counts grain: 17 of 20.
- **The 95th percentile.** 17 of 20: on a frame whose filament is a small part of its light,
  the 95th falls in the cloud round it.
- **The share of lit pixels past a hard step (0.15).** 18 of 20 as well, but it is near 0 on
  most frames, liked or not (a median of 0.01 on the liked), so it reads noise.
- **A bound on it.** The owner's soft field before a drop would fail it; the figure guides,
  as the snapshots' notes do.
