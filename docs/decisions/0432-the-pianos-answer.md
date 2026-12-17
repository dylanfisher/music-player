# 0432. The piano's glints, even

- **Date:** 2026-12-17
- **Status:** accepted; amends [0253](0253-sway-and-a-pianos-notes.md) (a piano's notes);
  amended 2026-12-17 (the size follows the passage's level)

## Context

Phase 99, item 23, part 3. The owner's snapshot of Beethoven's Sonata op. 22, III (Menuetto),
2026-12-16 at 54 s (`visualizer-snapshots/2026-12-16T21-12-59`): "i dont like the inconsistent
piano splashes in a song that is pretty much all piano. it should be more consistent.
additionally, the splashes shouldn't always draw in a line, like they were here. maybe that was
just this scene, but the piano hits should move around the scene. additionally, i want to make
sure the piano keys aren't always just splashes of particles, but can be represented in a
variety of ways in any given scene".

### What drew the splashes

Two things answer a piano's note, and neither answers every note the same way:

- **The glints** (ADR 0253, `PianoKeys.step`, `PianoKeys.swift:73-86` before this change):
  each of the analysis's last four struck notes lights the particles near the line of sight
  through a place on the frame and pushes them away from it (the steer pass's note loop,
  `FlockShaders.swift:876-886` before), a lit parting of the flock: the splash. Its place is
  `PitchMap.place(of:)` (`PitchMap.swift:17-20`): `(0.85 × side, 0.45 × side)`, the key's side
  from -1 to 1, so every note lands on one straight diagonal across the frame, unprojected onto
  the plane facing the camera (`FlockRendererNotes.swift:22-39`), the same place on the screen
  whatever the camera or the body does. That is the line.
  - They are gated by the analysis's piano confidence held over 0.5 for 2 s and let go under
    0.3 for 2 s (`PianoKeys.swift:14-17, 48-51`). The confidence (`StruckNotes`, ADR 0253)
    falls when notes come faster than 6 to 10 a second (`StruckNotes.rate.fall`). In the
    owner's snapshot it was 0.0002, with the melody's confidence 0.36: the glints were off at
    that moment on a solo piano sonata, and came and went over the movement.
  - Their light is `amount × weight × lift × strength²` (`PianoKeys.swift:83`), the lift 1 to
    1.8 on loud or sparse passages, so a note at strength 0.3 lights 2.2 against a loud one's
    24 to 43, and notes of like strength differ by the lift.
- **The mid onsets' shells at the orbs** (ADR 0246, `FlockEvents.follow`,
  `FlockEvents.swift:257-283`): a rise of the mid band's onset pulse over 0.5 starts a shell
  at the mid orb, no sooner than 0.25 s after the last (`minorGapSeconds`, ADR 0403, set for
  hats), sized by the rise × Minor Shocks × the shock scale. On piano they fire on a few notes
  in twenty, always at the orb's place: a splash now and then, at one spot.

### Inconsistent, measured

`PianoGlintsMeasure` (VisualizerCorpusTests, opt-in by `VISUALIZER_PIANO`) runs the director
over a generated piano piece and the corpus's piano tracks with no GPU and counts each note the
analysis heard (the newest lane's key changed or its strength rose), what answered it within
80 ms, and how big. A note is clear at strength 0.3 or more; the glint answers it when the
newest note's light is 2 or more (a particle three times as bright).

Before this change, of the clear notes the analysis heard after 10 s, and the size of the
answer at the notes of strength 0.5 to 0.7 (p10, p50, p90, and the coefficient of variation):

| track | glint answered | glint size at 0.5–0.7 | cv | mid shell answered |
|---|---|---|---|---|
| fixture, 7 notes a second | 100% | 13.8, 25.5, 35.5 | 0.35 | 4% |
| dense fixture, 14 a second | 93% | 10.3, 18.8, 36.7 | 0.49 | 6% |
| 05 Harry Hunt, "C U Soon" | 99% | 8.7, 13.6, 25.3 | 0.40 | 4% |
| 35 Emahoy, "Homeless Wanderer" | 100% | 11.2, 18.2, 30.2 | 0.36 | 8% |

So on the corpus's piano tracks every note does light, but one note of a like strength lights
three times another (p90 over p10), and on dense playing, where the piano's confidence falls
(78% of the dense fixture over 0.5), notes go unanswered. On the owner's sonata the confidence
was near 0 at the snapshot, so the glints were off and the splashes seen were the shells: a
few notes in twenty. Beethoven's op. 22 is not in the corpus, and its file is on the share,
which nothing here reads, so it was not rendered.

The analysis hears 86% of the fixture's struck notes (chord notes 10 ms apart merge); that is
the analysis's, not this change's.

## Decision

**Keep the glints as they are and make them even.** Their kernel code, their places on the
frame (`PitchMap`), their push and the hollow it parts in the flock, and the orbs' shells, are
unchanged. Two things change in `PianoKeys`:

- **The gate: a carried track keeps them on** (`PianoKeys.hear`, `PianoKeys.swift:67`, the
  target at `:84`). The track is carried while its lead is sure: the highest of the piano's
  held confidence, the melody's (`MelodyTracker`) and the reading's share of a solo
  instrument, over 0.5 to come in, under 0.3 to leave, and never while a kick is heard
  (`heardKick.hearing`). The glints are on while the piano's own confidence holds, as before,
  or while the track is carried, so a fast run that drops the piano's confidence no longer
  switches them off. The director passes the lead in `DirectorPiano.swift`, out of line so
  `step`'s frame stays small. A track with drums is gated as before.
- **The size: a narrow range** (`sizes`, 0.7 to 1, `:26`; the light at `:119`). A glint's
  size is 0.7 to 1 by the strength its note was struck at, not the strength squared, so notes
  of like strength glint alike and a soft one still shows. It still fades as its note decays,
  as the square of its share of that strength. The strength a note was struck at is kept as
  the note moves down the four lanes (`hearLanes`, `:128`): a note is struck when the first
  lane's key changes, its strength rises by 0.05, or the second lane takes the first's key from
  another; a note struck under 0.1 is a ringing note's partial and doesn't glint. The lift on
  loud or solo passages (1 to 1.8) stays.

### After

| track | glint answered (clear notes) | size at 0.5–0.7 (p10, p50, p90) | cv |
|---|---|---|---|
| fixture, 7 notes a second | 100% → 100% | 33.1, 35.4, 38.2 | 0.35 → 0.05 |
| dense fixture, 14 a second | 93% → 100% | 34.0, 35.9, 38.2 | 0.49 → 0.05 |
| 05 "C U Soon" | 99% → 100% | 22.9, 25.6, 28.4 | 0.40 → 0.11 |
| 35 "Homeless Wanderer" | 100% → 100% | 26.5, 30.5, 34.6 | 0.36 → 0.11 |

The cv left on the corpus tracks is the lift, which follows the passage's loudness, not the
note. A typical note now glints larger than before (its median 1.4 to 1.9 times), since a
note at 0.6 is 0.88 of a full one, not 0.36. The mid shells answer 4 to 8% of notes, as
before.

The picture, from `PianoStills` on 35 with the torus held, 2M particles, the mean over the 2 s
after the first note at or after 20, 45 and 70 s, a frame in 6 (where the glints were on in
both builds):

| build | lit edge p99 (20, 45, 70 s) | mean | fog (20, 45, 70 s) | mean |
|---|---|---|---|---|
| before | 0.287, 0.279, 0.330 | 0.298 | 0.136, 0.213, 0.000 | 0.116 |
| after | 0.285, 0.277, 0.329 | 0.297 | 0.109, 0.182, 0.000 | 0.097 |

The lit edge is the same within 0.002; the fog falls, as the larger glints part a deeper
hollow. At 70 s the frame is a form on black, fog 0.

## Alternatives considered

Two builds answered the owner's three asks at once, the line and the variety as well as the
evenness, and both failed a blind judge against the glints as they were (`PianoStills`, 35 at
20 s, the torus, 2M particles):

- **Answers in the body, of four kinds** (round one). With each change of look the director
  drew, from a stream of its own, a scheme for the places in the body (a curve or ring by
  pitch, a wander, a scatter) and one or two kinds (a splash, a glow, a ripple, a gather);
  every note on a carried track got one, the glints and the orbs' shells giving way. The judge
  preferred the glints in 8 of 8 torus pairs (vortex mixed: 4 to 1, 3 ties): the answers added
  up faster than the form recovered, so the ring's edge went hazy, loose particles filled the
  dark, and the shells' void was gone; the glow read as no answer.
- **Smaller answers, and a hollow that moves** (round two). The four kinds cut to a third of
  the reach and push, the shells kept, and a fifth kind, a part: the glint's own push at the
  answer's place, one hollow that each note renews and that glides to its place. Measured over
  the 2 s after a note at 20, 45 and 70 s, lit edge p99 held in every run (0.300 to 0.308,
  against 0.298), but the fog did not: the glints 0.115, Piano Notes at 0 0.165, the four
  kinds 0.161 to 0.172, the hollow 0.126 to 0.156 by scheme. The judge preferred the glints in
  10 of 10 pairs, the hollow's included: a weaker void, a hazier body.

What the two rounds found: the dark void the judges liked is the glints' own. A glint pushes
the flock off the line of sight through its place, and a piano keeps coming back to the same
keys, so the glints hold one deep hollow, "a small hard shape that piano notes hit" as the
owner liked it in round one. An answer that moves to new places each note spreads that push
thin. So this change keeps the glints and their places, and leaves the line and the variety
open.

## Consequences

- `PianoKeysTests` (Choreography): over 60 s of notes seven a second with the piano's own
  confidence at 0 and the lead at 0.6, every note from 5 s glints the frame it is struck, and
  the notes struck at 0.5 to 0.7 glint within 0.1 of each other; a carried track's glints stay
  off at a kick or an unsure lead; a note keeps its struck size as it fades and moves down the
  lanes. Mutations seen failing: the glints on only while the piano holds, sizes by strength
  squared, `faintest` at 0.3, the kick's line left out of `hear`, the struck strength not kept.
  `glintsComeInWhileThePianoHoldsAndSitByPitch` now reads the soft note at 0.85 of the hard
  one's size, where it read under half.
- `PianoGlintsMeasure` (`VISUALIZER_PIANO`) writes the figures above to
  `.build/visualizer-corpus/piano-glints.txt`, with the glints as they were (`Before`) beside
  the director's. `PianoStills` (`VISUALIZER_PIANO_STILLS`) draws a build's glints at three
  moments of 35, with their lit edge p99 and fog, so a build before a change and one after it
  can be paired.
- Open for the owner: the line (the glints' places stay on `PitchMap`'s diagonal, now
  answering more notes); other ways to show a note, which both rounds tried and the judges
  turned down; whether a string quartet carried by its melody (07, 69% of the time) should
  glint; the analysis hears 72 to 86% of the fixtures' notes (chord notes 10 ms apart merge).

## Amended 2026-12-17: the size follows the passage's level

The owner, the morning after, on Vladislav Delay's "Kotilainen" at 1:34.5: "this looks good, but the
intensity of the piano/synth style hits seems too much for how soft and washed out this part of the
song is". The even glints (above) lit a typical note 1.4 to 1.9 times as large as before, and at a
fixed 0.7 to 1 of full size whatever the passage.

### What changes

A glint's light is scaled by the passage's share (`PianoKeys.passage`, `PianoKeys.step`): the
director's intensity (`Director.intensity.value`, passed by `stepPiano` in `DirectorPiano.swift`),
the 3 s mix of the level, the low bands and the onset density, read between the track's lowest and
highest and capped by its absolute loudness (ADR 0247, ADR 0249). The share is `passageFloor` (0.35)
where the intensity is under 0.05, 1 over 0.5, a smoothstep between, eased over 2 s, so it follows
the passage and not the note: notes of like strength in one passage still glint alike (the two gains
of this ADR stay). A held piano, where the analysis's own confidence holds (`confidence`, eased),
lifts the share to 1: there the notes' strengths carry the dynamics, as before ADR 0432. No lever:
nothing in the tuning panel scaled the glints but Piano Notes' amount.

### Why this level, and the part that is not the owner's ask

I measured four candidates over the corpus (`PianoGlintsMeasure` with `VISUALIZER_PIANO_WINDOW`):

| value | Kotilainen 1:30–1:40 | 35 Emahoy, 20–100 s | Kotilainen, whole track |
|---|---|---|---|
| intensity (3 s) | 0.04 (p10 0.01, p90 0.06) | 0.04 to 0.08 | p10 0.03, p50 0.27, p90 0.84 |
| fast intensity | 0.05 | 0.05 to 0.11 | p50 0.32, p90 0.88 |
| the analysis's level | 0.87 | 0.66 to 0.71 | p10 0.82, p90 0.89 |
| traits (calm, hardness) | 0.10, 0.17 | 0.48, 0.06 | |

The level does not tell the passage: "Kotilainen" is mastered loud (0.87 all through) and Emahoy is
quieter (0.69), so a level on the analysis's scale would give the washed-out passage the larger
glints, as the lift (1 to 1.8 by that level, unchanged) already does. The intensity does: this
passage sits at 0.04, the quietest sixth of a track whose loud parts are 0.8 (p75 0.79), so its
glints shrink to the floor and come back with the music. But a solo piano reads as low on it too, by
design (its cap on quiet mixes, ADR 0247): Emahoy is 0.04 to 0.08 throughout, 05's 0.04 to 0.14.
Scaled by the intensity alone, a strong solo piano would fall to the floor with the washed-out
passage, which is not what the ask wants ("a strong passage the full size"; Emahoy near its current
size). The existing value that tells them apart is the one the glints already have, the piano's held
confidence (Emahoy and 05 hold it, "Kotilainen" is carried by its melody lead with the piano's at
0). So the share is the passage's for a track a lead carries, and 1 for a piano. If the owner wants
a soft real piano's glints smaller too, the held confidence's lift is the one line to take out
(`share` in `step`); the notes' own strengths then carry it, as 0.7 to 1.

### Measured

The light of the notes struck at 0.4 or more (the median and the 90th percentile, light 24 for a
particle three times as bright as at rest), `Before` the even glints (ADR 0432, reproduced in
`PianoGlintsMeasure.Before`, the glints at 421d9544, since the commit itself was not built), at the
tip before this change, and after it:

| moment | before | tip | after |
|---|---|---|---|
| Kotilainen 1:30–1:40 (184 notes) | 0.0, 0.0 | 1.4, 31.4 | 0.5, 11.1 |
| Kotilainen 0:20–0:30 | 0.0, 0.0 | 24.0, 38.1 | 8.9, 13.6 |
| Kotilainen 0:45–0:55 | 0.0, 0.0 | 0.0, 0.1 | 0.0, 0.0 |
| Kotilainen 1:10–1:20 | 0.0, 0.0 | 15.4, 35.1 | 6.2, 14.2 |
| 35 Emahoy 0:20–0:30 | 20.7, 28.5 | 30.7, 33.3 | 30.7, 33.3 |
| 35 Emahoy 0:45–0:55 | 23.9, 34.6 | 33.3, 36.0 | 33.3, 36.0 |
| 35 Emahoy 1:10–1:20 | 19.0, 25.4 | 28.4, 31.4 | 28.4, 31.4 |
| 35 Emahoy 1:30–1:40 | 27.5, 32.8 | 31.3, 33.9 | 31.3, 33.9 |

At the owner's passage a note that glints is 0.35 of the size it was (31.4 to 11.1), where before
ADR 0432 there was no glint at all, the piano's confidence not holding there; the median is 0.5
because the glints come and go with the carried gate (a light of 2 or more answers 45% of the
track's clear notes, 49% at the tip: the others are now under the 2, a glint too small to show). On
35 the size does not move. The size's spread at the notes struck at 0.5 to 0.7 (cv), as the glints
are lit across a track:

| track | size at 0.5–0.7 (p10, p50, p90) | cv before this change | cv after |
|---|---|---|---|
| 05 "C U Soon" | 22.9, 25.5, 28.4 | 0.11 | 0.13 |
| 35 "Homeless Wanderer" | 26.4, 30.5, 34.6 | 0.11 | 0.11 |

05's moves by 0.02: where its piano confidence is not held the share is the passage's and eases
between passages.

The picture, `PianoStills` (the 125 ms frame after the first note at or after 94.5 s on
"Kotilainen", the sheets the owner's snapshot held, and at 45 s on 35, the torus; 2M particles), lit
edge p99 (ADR 0400) and fog over the 2 s from the note, a frame in 6:

| moment | lit edge p99 before, after | fog before, after |
|---|---|---|
| Kotilainen 94.65 s | 0.2030, 0.1988 | 0.0000, 0.0000 |
| 35 45.08 s | 0.3353, 0.3368 | 0.1888, 0.1899 |

The pairs were drawn blind, the sides by a random draw, with the key in a separate file
(`piano-level/` in the scratchpad, not kept in the repository). On 35 the glints are the same, so
the second pair is the noise floor of a render: 0.0015 on the lit edge, 0.001 on the fog.

## Consequences of the amendment

- `PianoKeysTests`: a soft passage's glints are `passageFloor` of a loud one's at the same struck
  strength, and a passage between them between; in one passage notes struck at 0.5 and 0.7 stay in
  the ratio of their sizes; the size eases over seconds (a quarter second after a drop from loud to
  soft it is within 10% of loud, ten seconds on at the floor); a held piano keeps its size at a soft
  level. Mutations seen failing: `passageFloor` at 1, the confidence left out of the share, no
  easing.
- `PianoGlintsMeasure` reads `VISUALIZER_PIANO_WINDOW`, and with it the whole track's and each
  window's level candidates.
- Open: whether a soft real piano's glints should shrink too (above); the line and the kinds of
  answer (the owner's other note that morning, item 23 part 3's leftovers).
