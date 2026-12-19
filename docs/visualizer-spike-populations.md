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

# Second step: a place per population

Branch `spike/populations-2` (the first step's two commits brought onto the phase tip
dcc23839), behind the same **Populations** lever, 0 by default. Nothing here lands.

## What it adds

- **A centre per population** (`Populations.Places`, Choreography). The director moves three
  points in the flock's space (world units; the bound's radius is 1, the flock's spread about
  0.8), stepped each frame from the layers' eased presence:
  - The arrangement turns once in 50 s. The bass's centre sits 0.5 from the body's centre on
    that turn.
  - **Pursuit:** while the bass plays, the drums' centre trails the bass's round the same
    turn, 1.9 rad behind (a chord of about 0.8: two bodies that touch). With the bass gone it
    swings wide, 0.65 out on the far side of the turn.
  - **Apart:** while the voice sings, its centre stands 0.5 out on the side away from the
    others' (weighted by their presence), lifted 0.5 out of their plane.
  - **One layer, one body:** the centres stand apart only with two or more layers playing
    (`part` = presence sum − 1, clamped); with one, its centre comes to the body's centre.
    A silent layer's centre returns there too, so an entering population gathers out of the
    body and travels to its place.
  - A centre follows its aim over 2.5 s and never faster than 0.25 a second: groups travel,
    they don't jump.
- **The pull** (in `populationField`, the first step's own kernel): each species' force grid
  gains a pull toward its centre, 6 × presence world units/s² beyond 0.45 of it, falling off
  linearly inside, so a population keeps its own flocking about the centre. The steer pass
  scales the species' force by the species' weight and divides it by density + 1; the kernel
  writes the pull undone by both. **The steer kernel is untouched**: the pull is a force on
  the grid the steer pass already samples (rule 17: only forces move a particle).
- **The density chase is the centres' now:** the drums' density chase of the bass drops from
  1.5 to 0.3. The rest of the first step's rows stand.
- **Not given way to a field form** any more (spike recommendation 3): the populations give
  way to a takeover, a macro-event and a drop's move only.

**Bit for bit at 0:** `PopulationsHash` at this branch matches a build of dcc23839 with only
the hash test added, both director off and on (`populations2/hash-base.txt`,
`hash-spike.txt`). The kernel runs only at a share above 0; the uniforms gain one array.

## What it gave

`PopulationStills` now measures every half second from −2 s to +6 s, each pair's apart
(bv, bd, vd), fog and lit share, and the director's centres and pulls. 500k particles,
Formation pinned to Field. Folder:
`/private/tmp/claude-501/s/685908227486/scratchpad/populations2/<track>/` (`on-*.png`,
`off-*.png`, `measures.txt`); `rerun-<track>/` is the same run again.

| Moment | Apart at 0 | Apart at 1 | How long |
|---|---|---|---|
| Billie Jean 29.5 s, voice enters (bass and drums before) | 0.002 to 0.005 | 0.50 to 0.60 before (bass–drums pair 0.74 to 0.89); 1.04 by +2.5 s, 1.2 to 1.4 to +5.5 s | from +2.5 s to the strip's end |
| Billie Jean 205 s, voice leaves (three before) | 0.002 to 0.005 | 2.3 to 2.4 for the 2.5 s before; then the bass–drums pair 1.9 to 2.2, dipping to 1.0 at the track's own bursts (206.9 s, 210.9 s) and back within 1.5 s | the whole 8 s, but for the dips |
| Award Tour 205 s, bass and drums leave, voice stays | 0.42 to 0.97 (the old species) | 1.3 to 1.9 while three play; 1.0 to 1.6 for 6 s after, as the silent two let go | the whole 8 s |
| Louder 45 s, drums out | 0.003 to 0.005 | drums alone before: one body (0.17 falling to 0); 45 to 55 s held out (share 0) | none |
| Louder 55 s, drums back with the bass | 0.002 to 0.004 | bass–drums 1.03 by +3.5 s, 1.4 to 1.65 to +6 s | from +3.5 s on |

**In the stills (looked at, honestly):** at 0, one cloud everywhere. At 1, two or three
bodies wherever two or more layers play and nothing holds the flock: Billie Jean 205 s three
touching bodies before the voice leaves, two after (green and pink at +3 s, merging by +6 s);
29.5 s a cloud with tinted lobes before the voice, three bodies (yellow, white, a purple
trail) by +3 s; Louder +6 s two touching bodies; Award Tour two bodies at +3 and +6 s.
Entrances and exits do change who is where. But:

- **Bass and drums alone part weakly.** Billie Jean before the voice: 0.74 to 0.89 for the
  pair, a cloud with lobes, not two groups. The flock is held broad there (spreads 0.57
  against 0.33 at 205 s); stronger pulls packed the other moments into balls before they
  parted these.
- **Some bodies read as neat balls.** Billie Jean 205 s at −2 s: round, hard-edged, ball-like.
  The owner's "organic, not drawn" is at risk wherever all three gather hard.
- **Merging is slow.** Award Tour after bass and drums leave: the voice alone should be one
  body, and apart is still 1.0 at +6 s.
- **Held moments show nothing.** Louder 45 to 55 s is a takeover or macro-event; the
  populations give way, as designed.

**Fog and lit share** (means over the measured frames, run and rerun): Billie Jean fog 0.038,
0.040 at 1 against 0.059, 0.060 at 0 (less fog); lit 0.531 against 0.564 (−6%). Award Tour fog
0.086 against 0.024 (worse: one frame of 0.20 as the silent groups thin, over 17 frames); lit
0.498 against 0.484 (+3%). Louder fog 0.000 against 0.009; lit 0.392 against 0.411 (−5%). So the
lit share is 5 to 6% lower on two tracks, a little past "a few percent", and Award Tour's fog
is worse.

## What it cost

GPU time on the stills' own drawn frames (the Mac was loaded, about 20 on 18 cores, so all
figures run about twice the first step's): Billie Jean, 1024 frames, mean 3.10 and 3.12 at 1
against 3.43 and 3.45 at 0, p95 11.5 to 11.6 against 12.3, worst 19.8 against 21.9. Award
Tour, 512 frames: mean 2.67 against 2.82, p95 9.9 against 11.3, worst 13.2 against 15.4.
Louder, 1024 frames: mean 2.67 against 2.61 to 2.65, p95 10.1 against 10.0, worst 13.4 against
13.0 to 13.4. No cost the runs can see: the pull adds three texture reads and a few flops a
cell to the first step's kernel, 262k cells, nothing per particle. The species' own cost
(ADR 0259) applies wherever layers play, as in the first step.

## What the director sets, and the evolving style

Per frame: three centres and three pulls on top of the first step's rows and light. The
centres come from nine constants (reach 0.5, lag 1.9, wide 0.65, lift 0.5, follow 2.5 s, travel
0.25/s, turn 50 s, pull 6, core 0.45). As genes for item 25, the temperament ones: **lag** (how
close the drums run behind the bass; small is a chase, π is opposition), **wide**, **lift**,
**turn** (and its sense), **pull** and **core** (tight bodies or loose ones), each a small
continuous step. A major reroll: which population pursues which, or the voice standing between
the others instead of apart. The rules (pursuit, apart, one layer one body) are the music's.

## Recommendation

**Build, after one more tuning pass with the owner's eyes on it.** For the first time the
layers show as places: three bodies that part when a layer enters, travel, and merge when it
leaves, at apart 1.0 to 2.4 against 0.30 at best in the first step, holding as long as the
layers do, for nothing measurable on the GPU, with the old path bit for bit at 0. It clears
the bar at three moments of five and fails it at one (bass and drums alone on Billie Jean,
0.74 to 0.89); Louder's drums exit is held and shows nothing. Before a build: soften the
bodies (a larger core, or a per-particle share of the pull) so all three gathering doesn't read
as balls; make the silent populations let go faster (Award Tour); and look at why the lit share
falls 5 to 6%. If the owner finds the bodies too drawn even softened, drop it: the colour-only
first step isn't worth keeping without the places.
