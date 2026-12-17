# 0432. The piano's glints, even

- **Date:** 2026-12-17
- **Status:** accepted; amends [0253](0253-sway-and-a-pianos-notes.md) (a piano's notes)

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
