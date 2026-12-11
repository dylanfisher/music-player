# 0274. Understanding a track: the reading sheet, the owner's marks, and the deep map

- **Date:** 2026-12-10
- **Status:** accepted

## Context

Phase 99v0 in [plan.md](../plan.md): the director should know a track's shape ahead of time,
know its opening at once after a track change, and understand the rest once it is processed.
`SongMap` today holds intensity, level, low bands and onsets at 10 frames a second, a beat
grid, sections named in a dance track's vocabulary, peak stretches and a four-number
character. Nothing showed a person or a critic agent what the map and the director made of a
track beside what the track sounds like, and nothing recorded where a listener hears the music
change, so no later part of 99v0 could be judged.

### From the research

Structure analysis has three families (Paulus, Müller and Klapuri, "Audio-based music
structure analysis", ISMIR 2010; Nieto et al., "Audio-based music structure analysis: current
trends, open challenges, and applications", TISMIR 2020): **novelty**, a checkerboard kernel
along the diagonal of a self-similarity matrix (Foote, "Automatic audio segmentation using a
measure of audio novelty", ICME 2000); **homogeneity**, clustering frames into states; and
**repetition**, stripes off the diagonal (McFee and Ellis, "Analyzing song structure with
spectral clustering", ISMIR 2014, combine the last two). Novelty from local features alone is
noisy; the methods that hold up add repetition over the whole track, on beat- or
bar-synchronous features. For dance music the cues that mark a transition are the energy's
novelty, the count of drum onsets and the timbre, and a drop is told from a fake one by the
energy after it against the build before it (Yadati, Larson, Liem and Hanjalic, "Detecting
drops in electronic dance music", ISMIR 2014). Boundary detection is scored by hit rate within
a window, 0.5 s and 3 s in MIREX. All of it is spectra, matrices and clustering, which
Accelerate does: no model, no new dependency.

## Decision

### 99v0a: the reading sheet

**`./scripts/visualizer-corpus reading [id…]`**, no GPU, runs each track's timeline (writing
what `timeline` writes) and then draws, with Core Graphics, into
`.build/visualizer-corpus/<id>/reading/`:

- **`sheet.png`**: the whole track on one time axis, 1,456 px wide, the long edge a model judge
  is shown (`StillImage.criticEdge`); its pixels a second are a parameter of
  `ReadingSheet.overview`, and by default the track fits the plot.
- **`section-NN.png`** (and `section-NN-2.png` and on for a long section): each section of the
  map in zoom strips at 30 px a second, two strips an image, so a bar at 130 BPM is 55 px and
  its beats 14 px apart. A zoom starts 4 s before its section and runs past its end to the
  strip's, so its boundaries are seen from both sides.
- **`marks-report.txt`**, the report against the owner's marks, below; `reading.txt` beside the
  tracks' folders has every track's report and the run's times.

**The spectrogram** is the file's own, decoded with the app's decoder, the channels' mean, a
Hann window of 92.9 ms at every rate (4,096 samples at 44.1 kHz), zero-padded to a power of
two at least twice its length, so files at 44.1, 48 and 96 kHz resolve the same, every 20 ms,
in 200 rows evenly spaced in log frequency from 30 Hz to 16 kHz, each the loudest bin in it, as
dB against a full-scale sine. It is drawn on a fixed scale, **−90 to −10 dB of
full scale**, black through purple, red and orange to pale yellow, written on every sheet with
the frequency marks, so two sheets compare. A pixel covering several columns shows their
loudest, so a short hit survives the reduction. It is computed on each run (about a second for
a few minutes of music) and not cached.

**Under it, on the same axis, a table of rows** (`ReadingRow.all`), each a name, a height and a
function that draws what it reads of the track or returns what it lacks, which the sheet writes
in the row: intensity; the map's onsets a second; the live onsets the director heard, low, mid
and high; the beat grid; bars (the director's downbeat accents, since the map has no downbeats yet);
sections, colored by kind, with each drop's and arrival's rank and `=n` for a return; the map's
events (peak stretches, the rest before a drop); layers; the director's looks; lead voices (the
hue's lead until 99u2); bursts and comets; planned events; camera cuts; takeovers and
macro-events; and the owner's marks. The section boundaries and the marks are also drawn down
the whole sheet. A part not built yet shows as a gap with its name ("layers: not in the map
yet (99v0c)"), and a new row (downbeats, harmony, a tracker's output) is one line in the table.

**The map is read through its own type.** Its frames, beat grid, sections, kinds, ranks and
character were already `package`; the peak stretches (their start and end), each section's
`returnOf` and rest before a drop, the beat grid's confidence and the map's frame rate became
`package` for the sheet, so a rename fails to build rather than emptying a row.

### 99v0a: the owner's marks

**M in the visualizer's window** appends the track playing and the played position to the
marks; **U** takes the last mark back. Every write, to any marks file, runs on one serial queue
in the order the keys were pressed, so a U takes back the M pressed just before it, nothing
lands between an unmark's read of the file and its append, and a new file gets one header.
Each says what it did in the director's log, or why nothing was marked (nothing playing, no
position yet). A mark of a track with no title has an empty title, which the reader accepts.

**Only a development build marks, and not under `--home`.** The App hands the visualizer the
marks only in a debug build (the one `scripts/dev` runs) started without `--home`; anywhere
else M and U write nothing and say so in the log. A release build is the owner's player, and a
`--home` run (tests, Bench, a drill) keeps its files in its own folder.

**The marks are `~/Library/Application Support/MusicPlayerDev/visualizer-marks.tsv`**, beside
the corpus and its clips (ADR 0273): outside the repository, so no music metadata goes into
git, and outside every watched folder and the sync folder, which the reading run proves with
the corpus's own check before it reads them. It is not the app's data folder, because the marks
are the visualizer's ground truth for development, not the player's state.

**The file only grows.** Tab-separated: a header, then a line a mark (`written`, `mark`, the
seconds, the path, artist and title, with tabs and line breaks in a tag made spaces) or an
unmark (`written`, `unmark`), which takes back the latest mark not already taken back. It is
opened to append on every write, so nothing in it is ever rewritten, and a mistake by the owner
or by the code costs one line, not the marks. A line that is neither fails the read with its
number.

**A mark belongs to a corpus track** when its path is the track's source under the
manifest's `sourceRoot`, as the app plays it from the library, or the corpus copy's path.

### 99v0a: the report

For each track, against its marks, two shares: **the marks with one of the map's boundaries or
events within a bar**, which judges the map, and **the marks with those or one of the
director's big gestures that near**, the map and plan together. The director's gestures keep
their own timing, so the second share alone could read high where the map found nothing. Then
**the boundaries and big gestures with no mark within a bar**, and the marks the map has
nothing near, the changes it missed. A bar is four beats at the map's tempo, or 2 s with no beat
grid. The map's events are its peak stretches' starts and its rests before a drop; the big
gestures are the director's bursts, comets, takeovers, macro-events and planned events. Camera
cuts are left out: on a hard track there can be 30 a minute.

A bar, not MIREX's 0.5 s or 3 s: the owner taps on hearing a change, a few hundred
milliseconds late, and a change in this music lands on a bar's downbeat, so a bar is the unit
a boundary can be off by and still be the same boundary. At 120 to 140 BPM it is 1.7 to 2 s.

### Results

On 2026-12-10, on a Mac17,6 in a debug build, with other agents' builds and tests loading it:
the reading run over the 28 tracks (3 h 47 min of music) took 2 min 43 s with the features
cached, the timeline included; the spectrograms and sheets alone took 208 s of cores, 9.1 s per
10 minutes of music (the 48-minute track 38 s). It adds nothing to the app's analysis or its
live path. A reader's findings on five of the sheets (boundaries the map lacks, sections named
wrongly, bursts where nothing changes) went to 99v0c in the orchestrator's round 1. The owner
has no marks yet, so every report lists only what is unmarked; the report is proved on a
generated track whose four parts change at known times, mapped as the app maps it, with marks
0.4 s after each change and one where nothing changes (the map's share 3 of 4, the stray
listed).

## Alternatives considered

- **Drawing the sheet on the GPU** with the renders. It needs no GPU, and drawing with Core
  Graphics lets it run beside the GPU lanes.
- **The live features' 16 bands as the spectrogram.** At 16 rows, a bass line, a pad and a
  vocal can't be told apart, which is what a reader looks for at a boundary.
- **Reading the map's internals from its JSON**, leniently, which the first build did to keep
  out of `SongMap` while 99v0c changes it. A renamed key would have read as missing and
  emptied a row with no error, and the key names were declared twice.
- **A task for each key press.** Two tasks can run in either order, so a U could take back the
  mark before the one just pressed, and two first writes could each write the header.
- **Rewriting the marks file on undo.** One bad write would lose the owner's listening; an
  appended undo can't.
- **Shift-M for undo.** The window's keys ignore Shift and Caps Lock, so Caps Lock would turn
  every mark into an undo.

## Consequences

- Every later part of 99v0 is judged on the sheets, and on the report once the owner has
  marked tracks; with no marks, the report lists what the owner hasn't marked.
- The marks file is the one file the app writes in the development folder, and only a
  development build writes it; nothing else there is written by the app.
- A change to `Sources/Core/Analysis` rebuilds the corpus's feature caches (ADR 0273), as any
  analysis change does.
