# Spike 28.1 and 28.2: populations

Plan item 28's first two spikes as one: particles that belong to a part of the sound, and
asymmetric attraction between those groups, directed by the music. Branch
`spike/populations`, behind **Populations** (0 by default). Nothing here lands.

## What exists already

- **Species Life** (ADR 0259): each particle is one of three species by its own number
  (`fract(n * 3571)`). A second splat counts each species per cell; a kernel turns the three
  densities' slopes into one force per species. The matrix is fixed: each species chases
  the next one around a cycle at 1, flees the one before at 1 and holds to its own at 0.6.
  Each species also takes 45% of its own hue.
- **What the director sets today:** only how much of it there is. `SwarmPhysics` turns it on
  in main parts and drops with drive between 0.4 and 0.75 and distinct band groups, and the
  panel's 0.5 times 0.3 is the weight. **Species Follow Bands** scales each species' force by
  its band group's level (lows, mids, highs). Nothing in the music changes who chases whom,
  or how hard one chases another relative to the rest.
- **Sound layers** (ADR 0279): the map's bass, drums and voice, present or not, from Music
  Understanding (macOS 27; below it the voice alone). `LayerEvents` cleans them into
  entries and exits. `LayerAnswers` already answers them on the whole flock (spread, jitter,
  attraction); nothing answers them per particle.
- **Swimmers** (ADR 0433, 0440): a share of particles released from the body's forces. They
  are a second population, but one defined by being free, not by a part of the sound.

## What the spike added

- Species 0 is the bass's, 1 the voice's and 2 the drums', in the band groups' order, so
  Species Follow Bands still lines up.
- `Populations` (Choreography) eases each layer's presence over 1.5 s from the map's
  `LayerEvents` and sets, each frame, a row for each species: how hard it is drawn to each
  species' density. The drums' population chases the bass's (1.5 × bass × drums) and the bass's
  flees it (1 × drums × bass); with the bass gone, the drums' population scatters (−0.8 on its
  own row). While the voice sings its population pushes from both others (−1) and they leave
  it room (−0.5); while it doesn't, it melts into them (+0.6). A population whose layer is
  gone pushes off its own (−0.4); playing, it gathers (1.2). The renderer blends these rows
  over the old matrix by the lever.
- A population's light: 0.5 with its layer gone, 1.2 playing. Its share of the hits' glow:
  bass 0.5, voice 0.25, drums 1.6, by the drums' presence.
- The species' weight rises to 1.5 × 0.3 while the populations are on, in any section, given
  way to a takeover, macro-event, field form or drop move (`heldShare`).
- The rows run in a kernel of their own (`populationField`), so the old one is untouched.
- **Not built:** each population's share of the hits' pushes. Three placements of that one
  branch in the steer pass (scaling the pushes in place, adding the difference after the
  sum, adding it after the speed clamp) all changed the old path's positions at 0. Only a
  steer-pass variant (a function constant) would keep it bit for bit.

**Bit for bit at 0:** `PopulationsHash` hashes every particle's position and light every
25 frames over 400 (16k particles, Species Life 1, director off and on). The hashes match
the phase tip's exactly (`hash-base.txt`, `hash-spike.txt` in the scratchpad folder below).

## What it gave

Stills: `PopulationStills` (spike only), 500k particles, Formation pinned to Field, a strip
from 2 s before each layer event to 5 s after, and a measure, **apart**: the mean distance
between the three species' centres over their mean spread (0 for one well-mixed cloud).
Folder: `/private/tmp/claude-501/s/685908227486/scratchpad/spike-populations/`.

| Track (layer event) | Apart at 0 | Apart at 1 | Light at 1 (bass, voice, drums) | Strip |
|---|---|---|---|---|
| Billie Jean, voice enters 29.5 s | 0.002 to 0.005 | 0.006 to 0.039 | drums up to 0.60 | `14-mj/on-029.png`, `off-029.png` |
| Billie Jean, voice leaves 205 s | 0.002 to 0.004 | 0.30 at −2 s, 0.17 at +0.5 s, 0.005 by +3 s | even once held | `14-mj/on-205.png`, `off-205.png` |
| Louder, drums out 45 s | 0.002 to 0.005 | 0.003 to 0.015 | drums 0.47, then even | `06-caspa-louder/on-045.png` |
| Louder, drums back 55 s | 0.003 to 0.004 | 0.004 to 0.019 | voice falls to 0.13, drums 0.51 | `06-caspa-louder/on-055.png` |
| Award Tour, voice leaves 205 s | 0.41 to 0.86 | 0.34 to 0.86 | voice rises to 0.51 | `13-atcq-award-tour/on-205.png`, `off-205.png` |
| Incandescent | no layer event after 20 s in its map: nothing to show | | | |

At 0 the director had the species off at the Billie Jean and Louder moments (the three
spreads are equal), so the lever's 1 is also the species' first appearance there. On Award
Tour it had them on already, and the layers' matrix left their separation where the old
matrix had it (0.86 against 0.86 at +5 s): the rows change the tints' brightness, not where
the groups are.

**Honestly: one cloud in three tints, not groups that part and meet.** Where the species do
pull apart it is for a second or two, and by tint, not by place: a mixed cloud with tinted
lobes. Two causes:

1. **The force is a density slope over a 64-cube grid, divided by density + 1.** It moves a
   particle by a few cells at most against the flow, the orbs, the formation's pull and the
   noise, all of which treat every species alike. Three populations of one-third each fill
   the same sphere; nothing gives each a place of its own.
2. **It gives way where the picture is held.** Pinned to Field, the field form's weight
   holds the flock often, and `heldShare` then takes the populations out entirely, as at
   Billie Jean 205 s.

## What it cost

Measured on the stills' own drawn frames (500k, 800x450, M5 Max, every frame from 2.5 s
before each event to 5 s after): Louder, 904 frames, mean 1.27 ms at 0 and 1.31 at 1, p95
5.87 and 5.99, worst 12.23 and 13.02 (where in the run the worst
frames fall is not checked). Award Tour, 452 frames: mean 1.40 and 1.34, p95 5.98 and 5.95,
worst 15.02 and 14.40. Inside the runs' spread at 500k.

The populations' kernel does the species kernel's work, so with the lever at 1 the cost is
the species' cost (ADR 0259: +0.96 ms mean at 2M, `hard`) in every section with layers,
where today it runs only in busy main parts and drops.

## What the director would set, and the evolving style

Per frame, from the map's layer presence (eased): nine numbers, the 3 × 3 rows, plus three
light multipliers and three hit shares. In practice they come from about eight constants
(gather, loosen, chase, flee, scatter, apart, room, melt) times presence products, so the
evolving style (item 25) could carry the **eight constants** as genes, each a small
continuous step, not the nine matrix numbers: the matrix is the music's, the temperament
(how hard the drums chase, how far the voice keeps apart) is the style's. A flip of a sign
(chase into flee) would be a major reroll. That fits item 25's gene model without a new
kind of gene.

## Recommendation

**Change, don't build as is.** The matrix from the layers is cheap and directs cleanly, but
on today's grid force the populations do not separate enough to read as groups. Before a
real build, try: (1) a population's own place, a separate target or bound per species
(each its own orb or part, as `FormBody.parts` already gives the flock), with the chase
matrix moving those places, not the particles' slopes; (2) a steer-pass variant for the
per-population hits; (3) the populations not giving way to a field form. Without (1) this
is a colour effect.
