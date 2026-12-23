# 0539. The flash as soft patches

- **Date:** 2026-12-23
- **Status:** accepted, judged on stills only; supersedes [ADR 0537](0537-the-flash-as-threads.md),
  amends [ADR 0460](0460-a-flash-that-travels.md)

## Context

The flash lit whole cells of the grid and looked like a checkerboard; drawn as thin threads it was a
"thin lightning-like look" the owner didn't want. From a sheet of sketches they picked soft
patches, "allowing emergent potentially stream-like behaviors as it chains away. we want to make
sure that the initial hit point is most obvious (brightness, hue, saturation, etc.) and then trails
off in tendrils emerging based on the chance chaining".

## Decision

**A hit lights a wide uneven patch, and arms chain out of it by chance and narrow into tendrils**
(`FlashField`). Only the particles are lit; nothing is drawn.

- **The chain** is still a chance from cell to cell. A few cells beside the patch set out, each
  after a wait of its own. An arm goes on mostly the way it came, turned by the flock's flow and a
  smooth noise, likelier in dense cells, and dies by chance. Arms that touch an older one stop. In
  smooth patches of some ten cells arms run far, and in the rest they die near the hit.
- **The field holds distance, not cells.** An arm passes each cell at a place of its own, and a
  cell's light is its distance from the lines through those places, which narrow with the steps.
  The patch's falls smoothly from its middle.
- **The particles read it off their place**, by a smooth noise of about a cell and by their own
  number along their way, so neither the cells nor the lines show.
- **A particle's light** rises to the field's over 10 to 40 ms and falls on its own clock, 0.32 s at
  the hit and 0.22 at an arm's end. It goes where the particle goes, and is the same with the flock
  steered by halves (ADR 0536), since both the rise and the fall go by the seconds stepped.
- **The hit** is 31 times as bright, twice that and near white in its middle, round which the
  particles take their own hue as saturated as it goes, turned by 0.02 to 0.06 of the wheel. Along
  an arm the gain, the hue and the saturation fall toward the particle's own.
- **In a palette whose neighbors are gray or add up to white** (mono, melody, complement, triad)
  the hit takes the palette's hue instead: of its two or three, the farthest from green.
- A note's chain is the same, with a smaller patch and shorter arms.
- Only the blocks of 8 cells a side near a lit cell run the chain.

## Alternatives considered

- **Lighting the cells and blurring them**: a blur wide enough to hide a cell loses the tendrils.
- **A share of a cell's particles, by number** (ADR 0519): the cell's faces still show at 2M.
- **A hue of the hit's own**, a tenth of the wheel or more from the palette's: a green light on a
  pink or a white body looked laid on.
- **The particles' own hue in every palette**: over gray or mixed hues the hit was hard to find.
- **A white hit**: a bright body is near white already, so the hit was lost in it.

## Consequences

- At Flash Travel 0 nothing runs, as before.
- At 2M on mbp2021, a flash every 24 frames: 0.44 ms a frame by halves and 0.76 with whole steps,
  0.08 of it the field's. The threads took 0.51 by halves.
- Two flashes that overlap on a particle share one light, in the later one's hue.
- In the wide canvas the grid's cells are longer along the width, so arms are too; the patch is round.
- The constants are guesses from stills, unseen live.
