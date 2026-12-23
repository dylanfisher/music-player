# 0460. A flash that travels

- **Date:** 2026-12-19
- **Status:** accepted, built off by default (Flash travel 0) for the owner to try live
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.
- **Amended 2026-12-22** by [ADR 0519](0519-particles-fire-in-the-flashs-chain.md): each particle
  fires on its own, and a hit's chain is dimmer and shorter.
- **Amended 2026-12-23** by [ADR 0537](0537-the-flash-as-threads.md): its arms are lines drawn
  from particle to particle, and mostly run straight on.

## Context

Round 5, Dutchwallpaper 1:00: "one point in the particles is excited, and that excitement
(brightness, hue, etc) flows through connected particles organically ... each flash has a
unique emergent lighting that trails off". Round 4 liked a colour pulse on Resist 1:32 that
"starts white in the dense centre and radiates out to each particle naturally". Hits Travel
(ADR 0445) moves the kick's push through the body, not its light, and stays at 0.

## Decision

On each kick and snare the director answers, a light starts at the densest cell near the hit
and passes from cell to cell of the 64³ grid, at 48 cells a second, losing a share at each:
97% in a cell at the occupancy density, less in a thinner one (the density's fourth root), none
in a cell under a tenth of it. A dense, connected body carries it across; thin matter lets it
die, so each flash's shape is the body's. A cell's light fades over 0.25 s once the front has
passed, and a cell holds the flash it had for 0.6 s, so a front never runs back. The kick's
flash starts where its wave does; the snare's half a radius out along its sweep's way. The seed
is found as the chain lightning's is (ADR 0266): an atomic max over the cells near the hit, lit
the next step.

It changes light only: a pass after the steer takes each particle's light toward white (up to
0.8, through Heat to Color as a hit's whitening is) and up to 5 times brighter, from at least
a dim level, so a dark particle the flash reaches shows. Its place, velocity and hit alpha are
untouched; the wiring test holds every position equal at 1 and 0.

**The director** (rule 7): the level is the lever times the music's share, whole on hard music
(hardness past 0.75), 0.6 on medium music, falling to none as the calm rises from 0.35 to
0.85, wandering by a fifth over 47 s from the track's seed. The panel row shows it as a marker.

**Levers:** Flash travel, 0 to 1, events group, default 0.

## Alternatives considered

- **The excitation waves' channel** (ADR 0259): its four channels (wave, rest, slime, bolt)
  are all used, and a front there pushes particles. A light-only flash needs its own state.
- **Light in the steer kernel**: even a branch that never runs there moved the compiler's
  rounding (ADR 0378). A pass of its own after the steer, like Ring Spread's, leaves the steer
  kernel as it was.
- **The travelling kick's field** (ADR 0445): it holds distances, made only while Hits Travel
  runs, and has no decay by density; a flash on every hit would keep it running.

## Consequences

- At 0 neither pass runs and the steer kernel is unchanged: a GPU hash of every particle's
  position and light over 400 frames, director on and off (`PopulationsHash`), matched the
  tip's bit for bit.
- Cost while a flash is lit (up to 2 s after a hit, so most of the time on hard music): two
  512² half-float state atlases and a 64³ grid, 6 MB, made the first time; a kernel over the
  grid's 262,144 cells and one over the particles that reads a position and a light and writes
  a light, about 24 bytes a particle.
- Judged once, on `HitStills`' generated kick track at 300,000 particles (the corpus is out
  of a builder's reach): the flash reads as a faint whitening of the dense strands for about
  100 ms after the kick, subtle against the kick's own light. In the 16,384-particle wiring
  test it lights 837 particles more and raises the flock's summed light by 9%, 12 frames on.
- Open: a stronger or longer flash once the owner has seen it live; a hue shift with the
  flash (only brightness and white are built); whether the piano's notes should start one.

## Amended 2026-12-20: a chain, not a diamond

Round 7, Shackleton 0:22: "energize one block of particles and the light has a chance of
continue to excite adjacent particles, creating a chain effect". Passing to the six axis
neighbors at a cell a step lit a whole octahedron, a diamond on screen. Now a lit cell passes
its flash to each of its 26 neighbors by a chance: 0.2 to start, times 0.97 for each step the
chain has come, times the square root of the neighbor's density over the occupancy, none under
a tenth of it, over the distance squared (1, 2 or 3), and it arrives the distance's crossings
later, so the front has no axis or diagonal bias. The roll hashes the flash's seed, the cell,
the way and the sender's step, integers only, so it is the same on every GPU and in every
frame, and a way that failed stays failed. The seed (one of 1024, which the half-float states
hold exactly) is drawn per flash from a count of flashes and rides in the states with the
step, so two chains that overlap keep their own. The carry, the speed, the fade and the life
are as above; they still set the reach.

Measured on the `flashField` kernel alone over an even body 22 frames after the seed
(`FlashChainTests`): the old spread filled 0.98 of the octahedron out to its farthest cell,
the chain 0.27, 14.4 cells out against 18.1. A step over an all-dense 64³ grid takes 0.39 ms
of GPU time against 0.12 ms for six reads, alone in its command buffer; an empty cell reads
nothing, so a flock costs less. At 0 nothing is encoded and `BoundOutlineHash` matched the
tip bit for bit. Rejected: a fresh roll each frame, which lets every neighbor catch in the
end and fills the ball again. Open: in an even body the chain reads as a ragged blob, not
strands (a lower chance, 0.15, failed `FlashTravelWiringTests`' 200 lit particles); in a
flock it follows the dense strands, unjudged live.

## Amended 2026-12-22: branches, not a blob

Round 9, peakgabber 4:01: "when the cells light up i still wish there was more unique chaining
and branching of color/light, so it really felt organic and less rounded/circular. if there was
unique emergent behavior within just the particles chain-lighting that would be cool". The
chain above passed each lit cell's flash to about three others, so it filled in behind its
front. In that frame the flash was nearly out
(level 0.0016) and two piano glints were lit, round by their own shape, so this change alone
may not answer the note.

Now **a cell that touches two or more cells of a chain lit in the last 0.25 s doesn't catch**.
A chain can't fill in beside itself, so its arms keep apart; where they fork, how far they run
and where they die is the chance's alone, and no path or count of arms is set. With it:

- The chance is 0.55 at every step, times the fourth root of the density, over the distance
  (distance squared drew straight lines along the grid's axes), and 0.3 of that from the seed,
  so few arms set out. The seed is 1.5 cells in radius, not 2.5, which stayed a round core.
- A cell gets one roll from each neighbor, on the step the flash arrives.
- An arm keeps its light in thin matter (97% a cell at any density), so it ends by chance, not
  by dimming. This replaces the density's fourth root in the carry.
- The particles' sample is scaled by 3 and capped at 1: an arm is a cell wide and the sample
  averages it with the dark cells beside it. The brightest a particle gets is as before.
- **Color along the chain**: the wash is toward white at the seed and turns to the particle's
  own hue, more saturated, along the arm (half by 6 steps), through `washed`'s color share.

Measured on four seeds in an even body, 22 frames in (`FlashChainTests`): the light fills 0.07
to 0.09 of its ball against 0.35 to 0.39, with about 4.7 of a cell's 6 faces open against 1.1.
In `FlashTravelWiringTests`' thin flock, over six flash seeds, the light added averages 239
against the old rule's 235, and it lights 77 to 331 particles against 158 to 240, so flashes
differ more in size. No pass, texture or sample is added; the field's
step over an all-dense grid takes 0.13 ms against 0.33, as a cell stops reading at its second
lit neighbor and rolls once a way.

Rejected: a lower chance alone, which dies at the seed before it looks branched; lighting the
cells beside an arm too, which closed the gaps (1.1 to 0.6 open); hops of two cells, which
looked speckled. All the constants are guesses from the kernel's stills; none was judged live.

## Amended 2026-12-22: a piano note's light is a chain too

In the frame of the owner's note above, two piano glints were lit. A glint lights every particle
near the line of sight through its note's place, a round pool, so the "rounded/circular" light
was likelier theirs.

With Flash Travel over 0, **a struck note seeds a small chain in the same field**, by the same
rule, and the steer gives no note any light (`riftPunch.z`): not the glint's pool, nor the
swell's, punch's and press's discs or the run's and pulse's rings (ADR 0441). Their pushes stay.

- **Where**: at the edge of the rift the note opened (ADR 0499), so light and hole belong
  together; without one, at the note's own place. The seed takes the densest cell near it.
- **How bright**: the glint's light as the director gave it, times its kind's share and the
  lever. It doesn't read the flash's level, which is near 0 on the calm music pianos play.
- **How many**: a note within 0.12 s of the last chain starts none, and the chance falls by 0.9
  a step, so a chain is small and a fast run doesn't fill the body.
- **Apart from the drums**: a note's seeds are numbered from 1024 up, which tells its cells from a
  hit's. A note never takes or starts from a cell a hit lit in the last 0.25 s, a hit's chain
  passes over a note's, and neither counts against the other's arms. The seed's buffer holds
  one flash, for two steps, so a hit goes first and a note waits.

At 32,768 particles, 12 frames after a note (`NoteChainWiringTests`), the lit particles fill
about 0.07 of their disc on the frame against the pool's 0.86 to 0.98, with less than half its
light. No pass, texture, sample or uniform is added, but the flash's two passes now also run
while notes play, up to 2 s after each. At 0 every particle's position and light matched the tip
bit for bit over 420 frames with notes played, Piano Answers at 0 and at 1.

The tests of the glint's own pool (`PianoKeysTests`, `SwimmersFeelTests`) now hold Flash Travel
at 0, where the pool is.

Rejected: a level of its own for each note's cells in a second field, which is another pass; and
the pool dimmed under the chain, which keeps the round light. The constants are guesses, unseen
live.

## Amended 2026-12-22: a hit's chain holds a least reach

A chain that lost its arms early stayed too small to see: in `FlashTravelWiringTests`' thin
flock, over 24 flash seeds, a kick's flash lit 27 to 258 of 16,384 particles, under 80 on 10 of
them. That test passed on its one seed's luck, and a small change to the flock failed it. **For
the first 7 steps from the seed an arm's chance is now twice as high** (`flashReachSteps`,
`flashReachGain`). Over the same seeds it lights 135 to 371, mean 218 against 120, and adds
242 of light against 128, about the 239 above. The rule on touching cells still holds, so the
arms stay apart (`FlashChainTests`). A note's chain is as it was. The test now judges 32
seeds, their mean over 200 and each over 80: over 96 they light 115 to 435, mean 236, standard
deviation 71. Unjudged live.
