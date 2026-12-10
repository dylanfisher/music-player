# 0273. The visualizer's corpus, its cached features, the timeline run and the scorecard

- **Date:** 2026-12-10
- **Status:** accepted (the first half: no GPU; the sheets, strips, clips and the picture's
  figures follow in the second)

## Context

Phase 99t5. The quality rounds in [plan.md](../plan.md) need a fixed set of real tracks, renders
of them and figures to read a change against. Until now one track at a time went through
`FlockTrackTests` (`VISUALIZER_TRACK`, [ADR 0248](0248-the-tracks-character-and-the-looks.md)),
which decodes the file on every run, and nothing said what the director meant at a moment, so
a flash in a render couldn't be told from a fault. This half builds what needs no GPU: the
corpus, its cached features, the director's timeline over each track, the causes and moments
the second half matches and draws, and the director's side of the scorecard.

## Decision

### The corpus

**21 tracks, the owner's confirmed list**, in
`Tests/VisualizerCorpusTests/Fixtures/corpus-manifest.json`: each with its source under
`/Volumes/music/library`, why it is in, its world (calm, hard or mixed, which picks its bands,
rule 6), the windows worth drawing, and for the two tracks that run into each other which one.
The manifest is in the repository, not beside the copies as the plan put it, so it has a
history and a test reads it; the copies' folder holds only the copies and their features.

**The copies are in `~/Library/Application Support/MusicPlayerDev/visualizer-corpus/`**, named
`<id>.<extension>`. `./scripts/visualizer-corpus copy` first proves the folder is outside every
watched folder, the sync folder, Caches and this repository, then copies each missing track with
`cp -p` and makes it read only. The proof reads the app's config through JSON5 parsing, takes
the watched folders and the sync folder only, and decodes each with Settings' own types; a
folder on a share counts as all of `/Volumes`, and the corpus folder must also be on a local
volume, since a share can be mounted elsewhere. The config also holds the two secrets, so
nothing else of it is kept, and a parse error names the file, not its text. On 2026-12-10 every
watched folder and the sync folder were on shares, and the folder is on the local disk.

**A missing track fails the run** with its id and path. Nothing is skipped with a note.

AGENTS.md's boundary names the copy: it reads the library, as the Discogs survey's runs do, and
writes only in its own folder.

### Cached features

**Each track's live features at 120 frames a second and its song map are written once, beside
the copies**, in `features/`, named by the track, the file's size and modification time, and
a hash of the sources that make features: `Sources/Core/Analysis`, the decoder, the tap's
decimator and the corpus module's decoding and file format. A retag or a change to any of them
makes a new cache, and the stale one is deleted. The features file is a JSON header, then each
frame's `LiveFeatures` as it lies in memory, so a replay gives the decoded frames bit for bit;
the header records the struct's stride, and the hash covers its definition. About 36 KB a
second of music, 400 MB for the corpus.

**The replay gives the decode's timeline.** A test runs the director over a generated track
decoded frame by frame and over its cache, at 44.1 and 96 kHz, and compares the causes, the
moments, the timeline, the director's log and the scorecard's row.

The decoding moved out of `FlockTrackTests` into the new Tools module `VisualizerCorpus`, which
the corpus tests and the real-track runs share. From 88.2 kHz up it now decimates as the tap
does instead of refusing the file, since one corpus track is 24/96. `LiveAnalyzer`, `mapFile`,
`clientFormat` and `fileStamp` became `package` for it.

### The timeline run

**The director alone, over a whole track, from its cache**: the map handed over at the first
frame, the panel's defaults, the track's own seed. The tracks run side by side, one a core.
Results go in `.build/visualizer-corpus/<id>/`:

- `causes.tsv`: `start end cause detail`, in seconds. An instant has `start == end`; a state
  runs from on to off. The causes: `strobe` (the look asks for the beat strobe), `hit` (a low
  onset the flock follows, with the kick's weight), `shock` (a mid or high onset, with the
  shocks' scale), `accent` (a bar's downbeat), `light` (the director's light moved by more
  than a quarter stop in an eighth of a second), `burst`, `comet`, `camera` (a cut),
  `planned` (a drop, surge or entrance the cues found or the plan placed, or a calm swell),
  `phrase` (a hue jump, a flip, a spread, an unclump), `macro`, `takeover`, and `look` (from a
  look's start until it has eased in). What a flash may follow, and for how long after a
  burst, is the matcher's to decide.
- `moments.tsv`: `seconds kind label look section leads`: each look's start, each shape's
  showing with how long it held, each burst, the middles of the quietest and loudest 8 s, and
  the manifest's windows. `leads` names each channel's driver as `channel:driver`, `-` for a
  channel nothing leads yet.
- `director-log.txt`, the director's own log; `timeline.tsv`, the look, the intensity, the
  character, the tempo, the strobe, the light and the hue's lead twice a second; and
  `scorecard.json`, the track's row.

**What the director meant is read through `DirectorTrace`**, a new file in `Choreography`: the
look and how far it has eased in, the intensity, the character, the tempo, the mids, the shapes'
spin rate, and the key's pull, as plain `package` values. A render steps the same director
inside the renderer, which hears the GPU's counts, so its causes can differ from a timeline
run's; the second half records them with the same `CauseRecorder` from its own director.

### The scorecard, the director's side

One row a track; each figure has a band by the track's world, and the bands are first guesses
for the rounds to move:

| Figure | Band (calm / other) |
|---|---|
| looks a minute | 0.3–6 |
| longest without a look | ≤ 300 s / ≤ 180 s |
| bursts a minute | ≤ 0.1 / ≤ 1.5 |
| comets a minute | ≤ 0.5 / ≤ 2 |
| strobe share | ≤ 1% / ≤ 60% |
| cuts a minute | ≤ 3 / ≤ 30 |
| on shape share | 15–90% |
| showings counted share | ≥ 60% |
| rule 13: spin against mids, r | ≥ 0.5 |

Reported with no band: planned events a minute, showings, the hue's lead by share (the melody's
palette, the key's pull, the look's own palette), formations and palettes shown.

**A showing** is a look whose formation has a place (every one but the flock, the ribbons, a
field and a takeover), held from its start until a burst, a comet, a cut, or a macro-event or
takeover past half weight breaks it, or the next look starts. It counts from 8 beats, at the
locked tempo or 120 BPM. The director can't see whether the flock has formed: the seconds to
form are the picture's, a gap until the second half and 99u's Legibility.

**Gaps are named, not scored**: the shape's, the orbs' and the place's leads and the cast wait
for 99u2. Before 99u2 only the hue has drivers that take it over, so its lead is all the rule-12
figure there is. Rule 13's figure is the shapes' spin rate against the mids over the stretches a
shape of the library shows; it is near 1 by construction today, and stands in until 99u2 gives
a lead that a wander could blur.

**The baseline** is `Tests/VisualizerCorpusTests/Fixtures/corpus-baseline.json`: each track's
figures, and the noise floor beside each: the spread with the same build run twice, and with a
second seed. `./scripts/visualizer-corpus baseline` records it in one command, so a change to
the director re-records it. A timeline run prints each figure outside its band, and each that
moved by more than its noise, appeared or vanished.

### Results

On 2026-12-10, on a Mac17,6, in a debug build:

- **Copy:** 21 tracks, 1.0 GB, 3 h 2 min of music.
- **Features, once:** 7,130 s of one core's time (a track decodes at about 1.5 times its
  length on a loaded core), 14.5–15.5 min of wall time side by side; 400 MB on disk.
- **The timeline over the corpus, features cached:** 75 s of wall time and 525 s of cores'
  time, about 48 ms of a core per second of music (6 s for the 1:40 track, 74 s for the
  48-minute one), plus about 8 s to build and start. A baseline is three of these.
- **The noise floor:** the same build twice moved no figure on any track; a run is
  deterministic. With a second seed, across the tracks, the largest spreads were 0.34 looks a
  minute, 39 s on the longest stretch without a look, 0.2 bursts and comets a minute, 8 cuts a
  minute (on the hard tracks), 43% of the time on shape, 6 showings, 25% of showings counted,
  1.27 on rule 13's r, 3 formations and 4 palettes shown; the medians were 0 for all but time
  on shape (6%), showings (1), counted share (6%) and formations and palettes (1). Looks, bursts
  and cuts follow the map's sections and the beat, so a seed moves what is picked more than
  when. A figure moves when it passes the larger of its two spreads on its track.
- **The first baseline** has 18 figures out of band on 13 tracks, kept as found: they are the
  first round's material, not this part's to fix.

## Alternatives considered

- **The manifest beside the copies**, as the plan said. A file outside the repository has no
  history and no test reads it; the copies' folder can be made again from it.
- **Making features on every run.** Decoding the corpus in a debug build takes minutes a track;
  the director alone takes seconds.
- **Codable features.** JSON of 1.3 million frames is several times the size and slow to parse,
  and a float printed and read back isn't always the same bits.
- **The corpus code in a test target.** The second half's GPU tests are in `VisualizerTests` and
  need the same manifest, cache, causes and scorecard; two test targets can't share a file
  without a module, which ADR 0272 declined for six small helpers, and this is far more.
- **Reading the director's internals with `@testable` from the Tools module.** No module under
  `Sources` does, and the surface check couldn't see what the tools read.

## Consequences

- `./scripts/visualizer-corpus timeline` reads the director over the corpus in about the time
  above, after a one-time feature build, and needs no GPU, so it can run beside GPU work.
- A change to the analysis or the decoder rebuilds every cache on the next run.
- The second half adds its figures as cases of `Scorecard.Figure` with definitions on the
  picture's side, merged into the same row, and reads `causes.tsv` and `moments.tsv` with
  `CauseLog.parse` and `FlaggedMoments.parse`.
- Nothing is written in the library; the copies are read only; no music file is in the
  repository or goes to another Mac.
