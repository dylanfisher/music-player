# 0621. Loud music never stays dark

- **Date:** 2026-12-26
- **Status:** accepted

## Context

Whole songs drawn as sheets, a still every 5 s, showed loud parts nearly black: Bios-Fear 1:35 to 2:05
(seed 12), Voodoo Curse 1:47 to 1:56 (seed 61) and Don't Laugh 1:12 to 1:17 (seed 73), at a mean light
of 0.001 to 0.008 where the parts round them are at 0.03 to 0.15. Each had another cause: a small body
dimmed twice (mended by itself, [ADR 0523](0523-ikebana-as-a-composition.md)), a dark blue look, and a
tracer showing whose lines hardly showed over the body it dims. A dozen things turn the light down, each
with its reason, and none knows of the others.

## Decision

`LoudLight` reads the light the last frames drew, which the renderer already counts, and raises
`Direction.light`, last of all that sets it.

- It starts where the picture has been under a mean of 0.016 for 0.7 s, longer than a hit or a strobe
  darkens it, in a part whose level and energy are both loud.
- It rises by up to 1.3 stops a second and by at most 1.4 in all, slower as it nears. It lets go over a
  mean of 0.032, by how much there is to spare. Between the two it holds. With one rate for all it went
  from full to none and back within 4 s.
- It only raises, so a kick keeps its size against the picture. It lets go in the hush before a drop, in
  a build and at rest.
- It is under Intensity to light; at 0 there is none of it.

A tracer showing's dim of the body (up to 60%, [ADR 0500](0500-tracers-as-the-look.md)) goes by the
share of the 1.4 in use, all of it at the top: at the top the lift only paid back the dims, and Don't
Laugh 1:12 (seed 73) stayed at 0.01.

## Consequences

Those stretches show at two to four times the light. Hardcore Raver and Wake Me, bright throughout, never
start it. Windowlicker from 1:57 holds it at its top: at 1.8 stops its small body began to go flat, so
the top is 1.4. A quiet song stays as dark as it was. A new thing that dims the picture on purpose in
loud music for over a second is undone in part, unless it says so in `rests`. Unjudged live.

Kicks at 1.4 stops at most, in 12 s runs of Windowlicker, Bios-Fear and One More Time: speed and relative
light within about 2% with it and without. Those runs raised the mean light by at most 7%, so a kick
under the whole rise isn't measured.

Left as they are: Voodoo Curse at 1:47 (seed 61) is still dark for 3 s, the flock gathered to a ball
before a drop, slow, and all of it in duotone's packed hue, a deep blue; and Scarlatti at 2:22 (seed 88),
a quiet part's rest ([ADR 0555](0555-loud-parts-that-read-quiet.md)).
