# 0647. Light the flocks carry

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0629](0629-tempers-the-particles-hand-on.md),
  [ADR 0460](0460-a-flash-that-travels.md) and [ADR 0602](0602-the-background-follows-a-part.md)

## Context

Up to a third of the particles may be out of the body in flocks of their own, and the camera keeps them in the frame
(ADR 0643). Their light went by their density and color alone, so all glowed alike, and a flash died at the body's
edge. The space round the body didn't show what the music did (plan entry 33 A).

## Decision

**The light is a quantity on the tempers' grid, 1 where a place glows as the body mostly does**
(`CarriedLightField`). Nothing names a flock, times one or puts them in an order.

- **Fed by the body.** A sixteenth of the flock at a time gives its cells the body's light, against its own mean over
  8 s. The grid goes along with the flocks' velocity, so what leaves takes the light it had, more on a hit.
- **Fed by a flash.** Where the light of `FlashField` comes to a flock it runs on from cell to cell at 3 body radii a
  second, once a flash, losing little where it is dense. A thin stream passes it on for a few cells, and a gap ends it.
- **Drained** over 5 s, the brighter the faster, and by what lies beside it, the more of that the more.
- **Read by each particle out there.** It has half its light where its cell is dark, about 1.3 of it where the cell
  glows as the body does, and at most 3.3. Thin dust gets none. All channels go up together, so the hue stays.
- **Soft music** has the same, slower: up to 0.6 s to take the light on and 14 s to lose it, so no shocks.
- **The body's light is untouched**, and so is what a hit gives a flock directly, but for the factor.

The lever is Carried Light, default 1. At 0, and with Many Flocks at 0, nothing runs and nothing is made.

**What others may read:** on the steer's encoder the texture `CarriedLightField.beforeIndex`, x.

| Seed 3, 1M | Mean light at 0, at 1 | Near-black pixels at 0, at 1 |
|---|---|---|
| Hardcore Raver, 1:10 to 1:50 | 0.054, 0.056 | 71%, 72% |
| Scarlatti, 0:40 to 1:10 | 0.0089, 0.0086 | 87%, 87% |

## Alternatives considered

- **The flash's or the drain's own grid** — rejected: both end at the old edge, where the flocks go past it, and
  neither moves with what it holds.
- **A mark each particle keeps** — rejected: the temper's has no free bits, and a grid also hands the light on.
- **Taking up light only where a flock touches the body** — tried: most flocks stand clear of it, so nearly all of
  them only went dim.
- **Only more light, none taken** — rejected: with nothing dimmed there is no dark flock beside a lit one.

## Consequences

- Flocks nothing has reached are dimmer than before, down to half.
- The masses of the larger world (ADR 0573, ADR 0603) aren't on this grid and keep their light.
- A flash lights few flocks: in most seconds under a fifth of the cells they fill.
- Two grids of 48 cells a side and the votes, 2.7 MB, made with the first flocks. The grid steps at every other step
  at 60 Hz: one pass over a sixteenth of the flock, one over the cells and one over the flocks' own list each step. Not
  timed on `mbp2021`.
