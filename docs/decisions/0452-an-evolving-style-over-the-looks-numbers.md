# 0452. An evolving style over the look's numbers

- **Date:** 2026-12-18
- **Status:** accepted; the step sizes, the floor, the ease and the default are proposals, for
  the owner to overrule. Homes and returns: [0453](0453-the-evolving-styles-homes-and-returns.md)
- **Builds on:** [0447](0447-auditioning-looks.md) (the genes),
  [0426](0426-soft-looks-are-short-visits-on-sharp-music.md) (the music's sharpness),
  [0451](0451-the-director-reads-kept-looks.md) (the numbers laid over the panel's)

## Context

Phase 99, item 25. The owner, 2026-12-16: "instead of choosing new scenes each phase, it
slowly and organically evolves of time ... a visual journey constantly creating new versions
of itself", and "the same track should not give same picture". The plan's first slice is a
Scenes or Evolving switch, a genome over the free looks with the shape relay (two formations
in and out through weight 0), and the four rules against mush. That is several changes to the
picks, the shape mix and the palettes at once. This slice is the part that changes the
picture with none of them: the look's numbers evolve, and the director's picks stay.

## Decision

**The genome** is the look's number genes, `Tune.genes` but the six axes (`EvolvingStyle`):
the free looks' conditions, the forms' measures, the filaments, the focal shell, the fine
structure, the trails, the colour that isn't the hue and the mingle. A value a driver leads
isn't among them (rule 13). The first phrase's downbeat with Evolving Style over 0 starts it
from the numbers on screen.

**Mutation and selection.** On each phrase's downbeat (`Director.evolveStyle`, from `onBeat`)
it draws four candidates, each moving one gene, chosen at random, by 6 to 18% of its band as
the intensity rises, the way the audition's R moves a gene (`LookAudition.moved`). On a drop's
first phrase each candidate moves three genes by 35%: the drop's one large mutation. It takes
the candidate furthest from the last eight genomes taken, less its distance from a sharpness
aim, and eases there over four bars (`LookEase`'s slow curve, from the genome on screen, so a
new step mid-ease doesn't jump).

**Against mush, rules 3 and 4.** Every step moves a look's own genes (rule 3; no second
formation comes in, as the relay isn't built). The genome's sharpness is the mean place, in
their bands, of the formed share, the formation's light, the filaments, the focal shell, the
edge band and the fine structure. The floor is 0.5 on music that isn't sharp, up to 0.75 on
the sharpest (`FocalShell.sharpness`, as ADR 0426 reads it). A candidate under the floor is
taken only if it is no looser than the genome now: when one gene loosens, another must have
tightened. The aim sits above the floor, 60% of the way to 1 in a build, 30% in other parts,
at the floor in a breakdown: a build tightens, a breakdown loosens. Rules 1 and 2 concern two
formations up at once, which this slice never has.

**Where it acts.** `Director.evolvedNumbers(over:)` lays the genome over the panel's numbers,
after the kept looks' (ADR 0451), Evolving Style of the way, in `makeUniforms`, as the base the
director moves its values around (rule 7). Not in the audition, whose genes win.

**A new picture each play.** The style's random is its own, seeded from `Director.trackSeed`
when that changes, and the renderer draws a new one for each play from the track and the time.
`startTrack` leaves the genome alone, so the next track goes on from where the last left it,
within a run of the director; the genome is in memory only, and a director switched off and on
starts over. One seed gives one evolution, so a test pins it.

**Homes** (rule 7 of the plan's list) aren't built: the promoted looks are where the genome
would rest after some bars away; `PromotedLook.read` is there for it.

**Evolving Style is 0.5.** At 0.5 the numbers move halfway to the genome's. At 0 nothing is
drawn or laid over, and the director's directions and values are the old ones, bit for bit.

## Alternatives considered

- **The Scenes or Evolving choice first.** The plan's switch makes the evolving style pick no
  formation; with no relay to replace the picks, Evolving would be a still look with moving
  numbers. A weight lets the owner see the numbers evolve over today's picks now.
- **Drawing from the director's random.** Every pick after the first mutation would change,
  and Evolving Style at 0 would no longer be the old run.
- **Keeping the genome between runs of the app.** The plan asks only that it carry from one
  track to the next; a file on disk would need a place in AGENTS.md's Boundaries.

## Tests

`EvolvingStyleTests`: at 0 the directions and values over two minutes equal a run where the
style evolves and nothing reads it; one seed gives one evolution, and over five seeds at least
80% of pairs end apart; over three minutes no value moves more than its resolution and 1% of
its band in a frame, the genome is always more than 0.2 from where it was two minutes before,
and every mutation taken is over the floor or no looser; a looser candidate under the floor
is never picked; a new track keeps the genome.

## Not done

The switch, the genome over the formations and palettes, the shape relay, rules 1 and 2,
homes, a returning section's pull toward its genome, the lead voice in the fit, and the clips
of long tracks in both styles that the plan judges the slice on.
