# 0279. The map's voice, drum and bass layers

- **Date:** 2026-12-11
- **Status:** accepted

## Context

ADR 0274 measured two system frameworks in the corpus tool only. SoundAnalysis's classifier
(`.version1`, macOS 12 on) reads a voice where there is one on the hip-hop, pop and sparse
tracks and none on the instrumental ones, but finds only a fifth to a quarter of the voice
under a dense rock mix, at 0.2 to 0.3 s a minute of audio. Music Understanding (macOS 27 on)
gives vocal, drum and bass activity, and finds two to three times SoundAnalysis's voice on the
rock tracks, at about 1.5 s a minute on an M1 Max. Its beats and boundaries disagree with the
deep map's on some tracks, and which is right is not settled. Its amendment put the adopt step
in order: its vocal activity as the map's voice layer, then its drum and bass activity, then
its beats where the deep map has none. Nothing in the deep map gives a voice; its trackers'
kicks, snares and bass notes are onsets on a grid, not whether the drums or the bass play.

## Decision

**The song map carries `layers: SoundLayers?`**, three optional layers, `voice`, `drums` and
`bass`, each with the reader it came from (`SoundLayers.Reader`):

| | macOS 27 and later | macOS 12 to 26 |
|---|---|---|
| voice | Music Understanding, `vocal` | SoundAnalysis, the strongest of its five voice labels |
| drums | Music Understanding, `drum` | absent |
| bass | Music Understanding, `bass` | absent |

A layer is a byte a second of the reader's strength, 0 to 1 (Music Understanding's activity
averaged over the second; SoundAnalysis's score from the window centered nearest the second,
as the corpus tool reads it), and the stretches the reader calls the part present (Music
Understanding's ranges, joined and cut at the track's end; for SoundAnalysis the seconds at or
over 0.3, the gate the corpus measured). A second a value suits the map's frames and the deep
map's dissonance, and the readers give no finer timing that was checked: SoundAnalysis's
windows are a second apart, and Music Understanding's activity at 20 a second was never
compared with a listener. The stretches keep each reader's own idea of presence, which no one
threshold on Music Understanding's activity reproduces (on Teen Spirit its vocal activity
inside its ranges falls to 0.19 and outside them reaches 0.25). About 1.8 kB for ten minutes
of three layers, beside the map's 24 kB and its deep map's.

**Absent is not silent.** A layer no reader on this Mac gives is nil and its key is left out
of the stored map; an instrumental track's voice from SoundAnalysis is a layer of zeros with
no stretches. The deep map's trackers are not turned into a drum or bass layer below macOS 27:
a kick or a bass note on a grid says where hits fall, not whether the part plays, and calling
it the same thing as Music Understanding's activity would be a second meaning under one name.

**Readers by availability.** `LayerReaders` holds one closure for each framework, nil where the
system lacks it; `system` sets Music Understanding's only under `#available(macOS 27, *)`, and
the first present wins. Tests pass written closures, so no test but one, which runs
SoundAnalysis on generated audio, touches a framework. Music Understanding is asked for
`instrumentActivity` alone. It stays weak-linked: its symbols are all `@available(macOS 27,
*)`, so the linker loads it weakly, and the app starts on macOS 12.

**One reading of each framework.** What both the corpus tool and the app read moved down to
`Analysis`: SoundAnalysis's request, its results' collector, the nearest-window rule, the
score's byte and the voice labels with their gate (`SoundLabels`); Music Understanding's run,
its JSON's coders, the decoded shape and its instruments (`MusicUnderstandingJSON`). The app
reads Music Understanding through the same JSON the tool stores, so one decoder, with its
check of each time's flags, reads both; encoding and decoding the activity alone is a small
part of the run. The tool's outputs are byte for byte as before.

**Where it runs.** `SongMapper` starts the reader on a task of its own, at utility priority,
beside the read of the file, so the cost overlaps the map's. When the deep map is made it is
handed to `first`, as the map's first part already is, so a slower reader never delays the
deep map; the whole map, with its layers, is returned when the reader is done.
`SongFollower` already takes a map with a deep map once and the whole later without planning
again, and it keeps a map with layers over the same deep map handed on late without them.

**Stored in two stages.** The map is stored as soon as its deep map is made, its layers not
yet read, and stored again once they are. A track skipped while its layers are read keeps
its stored deep map: the next play uses it at once and runs only the reader. A reader that
fails is logged and the map stored with `layersFailed`, which is neither layers nor "no reader
on this Mac", so the file isn't read again at this revision and the failure is logged once.
`SongMapStore.analysisRevision` is 2, so maps of revision 1 are never found.

**Cancelling stops the reader.** SoundAnalysis's analyzer is kept where the task's cancel
handler reaches it, which calls `cancelAnalysis()`; the analysis then stops within a window
and the reader throws `CancellationError`, not the windows read so far. Music
Understanding's session is cancelled the same way. The readers take turns in the mapper, so
the last track's reader has stopped before the next track's starts, and two never hold a core
each.

**Events from the layers.** `LayerEvents` turns a map's layers into what the director will
answer: the voice entering and leaving, the drums dropping out and coming back, the bass
dropping out and coming back. An event has its time, its kind, how long the new state lasts
(to the part's next change or the track's end) and whether its time moved to a bar line. It
reads each layer's stretches, not its strength:

- A change counts once the new state holds for the part's hold: 6 s for the voice, 2 s for
  the drums and for the bass. A gap shorter than the hold inside a stretch doesn't end it, a
  stretch shorter than it is dropped, and an absence shorter than it at the track's start or
  end joins the stretch beside it, so neither end of the track is a change.
- A layer that is nil gives no events, and neither does one present all through or never.
- The drums drop out only after they have played 8 s, so a few seconds of drums in an intro,
  then none until the beat starts, aren't a dropout. A return is only the end of a dropout:
  the drums' or the bass's first entrance is not one, since the deep map's sections and drops
  already answer it.
- Where the deep map has bars, a change moves to the nearest bar line within half a bar,
  unless that would pass the part's change before or after it; the holds are judged on the
  reader's times, before the move. Without bars, or past the bars' grid, a change keeps its
  time.

It answers the events between two times and each part's presence at a time, and reads no
clock and not the player. `SongFollower`'s `layered` hears the first map with layers of the
track playing, after `mapped` when both arrive at once, as from the store.

One corpus pass (`./scripts/visualizer-corpus layers`, at a voice hold of 4 s) set the
constants. Over the 30 tracks SoundAnalysis's voice gave 54 entrances and 52 exits, about half
on a bar line where the track has bars. Music Understanding's layers, from the results stored
on mbp2021's run, gave 45 and 44 for the voice, 43 drum dropouts and 23 returns, and 73 bass
dropouts and 51 returns; the dropouts without a return are endings, the drums or the bass
going for an outro. On Another Brick in the Wall, Part 2, Music Understanding's voice leaves
between each sung line for 4 to 5 s, which gave 24 voice events in its first two minutes; at
6 s those join into the verse, so the voice's hold is 6 s, and the counts above are at 4 s.
SoundAnalysis on Teen Spirit gives the verses and choruses as 16 voice events, Music
Understanding as 8. The drums' and the bass's 2 s stay: the bass's breaks of 3 to 4 s on
Another Brick fall every 68 s, a part of the song, not noise. On Higher State of
Consciousness the drums go out at 4:19 for 72 s and come back at 5:31, the bass comes back
at the same bar, the kind of change the director is to answer.

**What the director answers.** `layered` posts the map to the frames, and the director builds
the track's `LayerEvents` from it (`Director.useLayers`); `useMap` does the same for a map that
already has layers, so a restart or the director switched on keeps them, and a track change
drops them. What doesn't depend on the position (the dropouts, each return with the dropout
before it, the voice's stretches answered, the plan's events and fakes in order) is worked out
once there and again whenever `useMap` replaces the plan, so a step allocates nothing.
`LayerAnswers`, shaped like `DropLeadIn`, works out each answer from the played position each
step and follows it over a quarter beat, so a seek shows the state there within
a beat and nothing carries over a seek or a track change. Every answer is times how much the
flock is free: it gives way to a takeover, a macro-event, a field, a drop's move or its
lead-in's build and stop, and to nothing at all within 4 beats of a planned event or a fake,
coming back over the next 4, so the plan's own answer wins and a drop after a dropout lands
as large as it would without it.

| | how far | what moves |
|---|---|---|
| drums out | in over a bar from the dropout, whole until the return | the kick, the shocks, the pump's most and the beat's pulse × 0.1; the spread + 0.4; the noise × 2 |
| drums back | whole at the bar they return on, falling as a square over 2 beats; smaller after a dropout shorter than a bar | the spread − 0.6; the orbs' pull × 4 |
| bass out, 8 s or more | in over a bar, out over a bar from the return | the spread + 0.3; the orbs' pull × 0.4 |
| voice in, after 8 s without one | in over 2 bars, on over gaps under 8 s, out over 2 bars | the orbs' pull × 2; the spread − 0.2 |

The figures are each answer's whole. No answer lowers a speed: the build's stop that cut the
speeds left the drop's compression landing as a small ball, so the drums' absence opens and
loosens the flock instead, and the kick and the pulse go, not the motion. The drums' return
raises no light, no kick and no camera punch, so it is the flock gathering, not a flash or a
zoom. Bass dropouts under 8 s aren't answered:
the corpus has 73 bass dropouts over 30 tracks at the 2 s hold, most of them a riff's gaps,
and answering them would make the picture twitch; the 8 s is the lever's, not
`LayerEvents`'. The constants are the lever's, not panel values, as the lead-in's are: they
scale values the director already moves, which keep their markers.

**Which values read.** A first round moved the alignment, the current, the streaks, the
planets' gravity and the saturation, and its stills with and without the answers looked the
same. A sweep (`LayerStills.renderTheSweep`) then pushed one value at a time to an extreme for
3 s, on Higher State at 5:00 with the drums out and on Gangsta's Paradise at 0:30 with the
voice in, with nothing holding the flock. What changed the frame, most first: the spread
(taken off, the open fan on Higher State closed to a bright core; added, the figure on
Gangsta's Paradise opened into a soft field), the orbs' pull (× 4 closed that figure into a
ball, so the voice takes × 2), and the swarm's noise (× 0.1 ragged, × 3 smoother). Pushing a
shape's weight and prominence to 1 dimmed the frame rather than gathering it. What didn't read
at either moment: the beat's pulse, kick and shocks off; the alignment × 10; the shape's
weight to 0; the body's edge hard or soft; its parts apart; the streaks × 4; the saturation ×
0.4; the current × 3 changed the figure's outline a little on Gangsta's Paradise only. The
answers use the three that read. The spread is often already at its most on hard music, where
adding to it shows nothing; there the drums' absence shows only through the noise, and their
return through the spread taken off.

On the stills only the voice reads: with it, Gangsta's Paradise at 0:30 is clearly more
gathered than without. The drums' answers on Higher State and the bass's on Archangel look
nearly the same with and without, and are weak: only the spread, the orbs' pull and the noise
were found to change the frame, and the spread there is often already at its most.

Left alone: the voice leaving has no gesture of its own, only the gather easing out; a
dropout's state has no music signal past its layer (a drums-out stretch in calm music and in
hard music get the same answer); below macOS 27 only the voice exists, and the drums and the
bass give nothing. Stills of the answers at moments the slice named: `LayerStills`.

**Not taken in this step:** Music Understanding's beats, bars, tempo, key and sections. Its
beats agree with the deep map's on some tracks, sit half a beat off on 08 and 17, and its bars
start on another beat of the deep map's bar on 01, 10, 23 and 26; its boundaries reach more of
the owner's marks only by placing more of them. Until the sheets settle which is right, taking
them would change the director's plan on evidence that cuts both ways.

## Consequences

- Every stored map is made again once.
- On a first play the mapper reads the file and runs a framework at once: on this Mac
  SoundAnalysis costs about 0.2 s a minute of audio beside the map. On macOS 27 Music
  Understanding runs about 1.5 s a minute (measured with every analysis on an M1 Max; the
  activity alone is not measured), on the Neural Engine and CPU, longer than the map, so the
  whole map arrives after the deep map there. Neither runs on the audio thread or the main
  thread.
- A track skipped before its layers are read keeps its deep map; only its layers are read
  again on its next play.
- A file a reader fails on has no layers until the next revision.
- The old Mac's SoundAnalysis cost is not measured.
- The benchmark rows of the song's map use no readers, so they measure the map as before.

## Amendment: Music Understanding's beats as a candidate grid, measured and not stored (2026-12-12)

The plan's next step was to store Music Understanding's beats as a candidate grid on the 13
corpus tracks where the deep map has no bars (02, 03, 04, 05, 07, 11, 12, 15, 16, 19, 20, 21,
31), with the deep map keeping its own beats wherever it has a grid. The framework gives a list
of beat times, not a grid, and no confidence. So the corpus tool measures first
(`BeatCandidate`, the "Their beats as a candidate grid" table in `understanding.md`'s Music
Understanding section). It reads only the recorded JSON and the cached maps:

- **Spans.** The beats are cut where one least-squares line through a span no longer fits
  every beat within 50 ms. Spans under 32 beats, or at a tempo `BeatGrid` doesn't store, are
  dropped. A span list is the right shape, not one tempo: one line fits at most 31% of the
  beats on any of the 13.
- **Confidence.** Steadiness (the share of beats inside a span) times tempo agreement (of
  the spans' seconds inside one of the deep map's tempo spans, the share where the tempos
  match at half, one or double, within 5%). It is 0 at a calm of 0.4 or more, since the deep
  map reads calm music as having no pulse on purpose. The gate is 0.5.
- **Phase**, only where the deep map has a grid to check against: of the spans' beats, the
  share within 70 ms of the grid's beats, and the share within 70 ms of the points halfway
  between them.

At commit 4c2f41df, 5 of the 13 pass: 12 (0.89), 15 (0.84), 19 (0.52), 20 (0.70) and 21
(0.89). 11 misses at 0.46. 02 and 16 fail on tempo. 03, 04, 05 and 07 fail on calm, and 31 on
steadiness. On the 17 tracks with a deep grid the same gate would pass 16. It rejects 08,
whose tempo disagrees. **But on 3 of the 16 it passes, the spans sit half a beat off the deep
grid for long stretches**: 17 for 80% of its beats, 01 for 43% and 26 for 32%. Each span is
steady at the right tempo, and the spans switch between on the beat and half a beat off. 10
(20%) and 14 (21% neither on nor off) are partly off as well. Steadiness and tempo can't see
phase, and the stored map has nothing that can: its 10 Hz frames can't place a beat. On the 13
there is no reference to check phase against. So a candidate that passes the gate is
off-beat on some of them about as often as it is on the dance tracks, where the error is a
pulse visibly on the offbeat.

**Not stored.** `SongMap` gets no candidate field, and `SongMapStore.analysisRevision` stays
at 3, so no cached map is discarded. `LayerReaders` still asks Music Understanding for
`instrumentActivity` alone. Nothing in the app reads the framework's rhythm.
The "Not taken in this step" paragraph above still holds for the app. For the next attempt,
the open questions of the research note (`mu-grid-candidate`) are answered this way:

1. The shape is a list of steady spans, with the live clock between them, as measured above.
2. The six tracks with deep bars and no felt grid (06, 13, 14, 18, 22, 30) are a separate
   item, not this one.
3. The map should keep a compact list of low-peak times, so that a candidate's phase is
   judged against the track's own onsets in the way `BeatGrid.find` scores a grid. Phase is
   the failure measured here, and tempo agreement can't catch it. That needs its own revision
   bump. The candidate is stored only once that check runs, in the same revision.
4. Beats only, no bars or downbeats from Music Understanding: nothing checks them on the 13.
5. The calm tracks (03, 04, 05, 07) keep no grid on purpose, even where the framework finds a
   steady pulse (03 is 83% steady).

The tool's `DeepMap.tempoSpans` became `package` so the tool can read it. That changes the
corpus's feature cache hash once, not the stored maps.
