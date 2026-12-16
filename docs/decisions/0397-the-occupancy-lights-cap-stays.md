# 0397. The occupancy light's cap stays at 5

- **Date:** 2026-12-15
- **Status:** accepted (a trial reverted)

## Context

Quality round 1's flat ball (ADR 0396) also seemed not to react to the music although its hits
were detected. Research read the code and inferred that two lights stack on a filled body and
clip it: the director's intensity light, `exp2(intensityLight × intensity + calm)`, up to about
1.5 stops, times the occupancy light `(occupancy / 0.2)^1.5`, capped at
`FlockRenderer.mostOccupancyLight`, 5. On a clipped plateau the beat's pump and the kick's wave
would not show.

## The trial

With ADR 0396 in, `mostOccupancyLight` was lowered from 5 to 3, and the same moments, seed and
cut-down moments files were rendered on the second Mac (`quality-round-1/fix-flat/after-A/` and
`after-B/` in the round's scratchpad, each with its `picture-sheets.txt`). Sheet figures,
after ADR 0396 / with the cap at 3:

| Track | Lit | Fog | White | Dark | Entropy |
|---|---|---|---|---|---|
| 06 | 0.375 / 0.383 | 0.115 / 0.121 | 0.038 / 0.030 | 0.475 / 0.468 | 5.97 / 6.02 |
| 12 | 0.336 / 0.309 | 0 / 0 | 0.053 / 0.038 | 0.533 / 0.558 | 5.30 / 5.17 |
| 14 | 0.469 / 0.458 | 0.080 / 0.067 | 0.044 / 0.033 | 0.409 / 0.424 | 6.12 / 6.09 |
| 20 | 0.418 / 0.407 | 0.146 / 0.135 | 0.045 / 0.040 | 0.411 / 0.424 | 6.32 / 6.27 |
| 21 | 0.439 / 0.408 | 0.036 / 0.001 | 0.075 / 0.040 | 0.419 / 0.467 | 6.33 / 6.20 |
| 24 | 0.374 / 0.340 | 0.168 / 0.154 | 0.039 / 0.031 | 0.494 / 0.523 | 5.29 / 5.18 |

No figure left its band, and the white share on 12 and 21 came back into it. But the stills
were the same pictures a little dimmer: the ribbons' orange ball on 20 at 64 s kept its flat,
saturated top; the shells on 24 and 12 and the cells on 21 kept their shape and their tone,
and the strips' motion curves showed no clearer beat (24's peak 0.016 to 0.018, 12's 0.014 to
0.012). So the plateau the round saw is not the occupancy light's cap, or not it alone: at 3 a
filled body is under the old cap's light and still reads flat.

## Decision

The cap stays at 5. The round's rule is that a fix whose stills are not better is reverted, not
tuned in place. The plateau on 20 is left for a probe of where its light clips (the tone curve,
the light ceiling, the palette's own saturation) before another change.

## Consequences

- Nothing in the code changes; `hardMusicHoldsAFieldFormPresentAndLit`,
  `theOccupancysLightRisesOverTheRibbonsAndStopsAtItsMost`, `theLightKeepsUpWithTheSpread` and
  `theLitShareHoldsOnACalmSignal` passed with the cap at 3 too.
