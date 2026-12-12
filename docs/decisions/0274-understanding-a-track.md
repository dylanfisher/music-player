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

### 99v0c: the deep map

The song map had no bars, no harmony, nothing of what repeats beyond `returnOf`, and no
reading of how the volume moves with the beat. Its grid locked to the low band alone, so a
drum and bass track, whose kick falls on 1 and the "and" of 2, read at half its tempo, and a
2-step, whose kick skips beats 2 and 4, often had no grid. This part adds what can be read
from the whole file with no live tracker. Key profiles are Krumhansl and Kessler's (1982),
roughness Plomp and Levelt's (1965), the structure features Serrà, Müller, Grosche and
Arcos's ("Unsupervised music structure annotation by time series structure features and
segment similarity", IEEE TMM 2014).

**The deep map is an optional part of the song map, `SongMap.deep`, made from the same single
read of the file.** The builder collects, per hop, the mid and high onset groups' flux and four
band groups' levels beside the low flux it already kept, and a chroma (below). At the end it
first makes the map as before and hands it to a `first` callback, then makes the deep map.
`SongMapper.map(of:first:)` passes the callback on, and the app's `SongSource` takes it, so the
map's first part arrives at the same time as before only for a caller that passes `first`;
without it the map arrives after the deep map. The deep map keeps its own sections, re-placed
on its boundaries, beside its readings of them; the map's sections, character and beats stay
the first part's. So the whole map is the first part with `deep` added, and the director, which
takes the first part when it arrives and the whole map after it, sees no section, beat or
intensity move: nothing on the timeline jumps. A first part that arrives after the whole map is
dropped. The store keeps only maps with a deep map; one without is discarded and rebuilt, so
the cache holds one shape.

**Every reading has a confidence, from 0 to 1**, so the director uses only what is sure.

**Bars and phrases** are read on the beat grid: each beat's kick and snare peaks, chord change
and band change are its accents; the meter (3, 4 or 6) is the fold of the accents whose spread
over the bar, less the spread chance would give, is largest, weighted toward 4; the downbeat is
the place in the bar where kick and chord changes are strongest against the snare and where the
bar's content turns (below). A phrase is
the bar length (4 to 32) at which the bars' novelty against the 4 bars on each side gathers,
the shortest length the changes gather on unless a longer one's bars change at least half as
much again, so a phrase of 8 with a quieter change at its middle reads as 8. The bars keep
two confidences: the meter's and the downbeat's (its margin over the next place, times the
share of 16-bar windows that agree on it, below). The meter's is how far the chosen fold's spread stands over
each other meter's, as a share of its own, after what both folds hold is taken from both,
divided by its own spread or by the least that says a meter (0.05), whichever is larger. Where
the other fold holds nothing of its own, as on every corpus track, that is min(1, P/0.05), P the
chosen fold's own spread: a threshold on power that ramps from 0 to 1 by 0.05, not a margin over
a runner-up, and not 0 under 0.05. It is not calibrated, so the director must gate on
`downbeatConfidence` and must not read `meterConfidence` as a probability. A 6/8 played on an
eighth-note pulse reads four with confidence 1.00: the bar's length is right and its beats are
on a grid that isn't in the music; no test covers it yet. A fold's spread is the power of what
repeats at the fold's length or a length that divides it, so a fold of 4 and one of 6 both hold
a backbeat's two beats, and only what repeats every bar (a kick or chord on 1) tells them
apart: the fold of 2 is taken from both before they are compared. A fold at a multiple of the
meter, 6 for 3, reads the same accents and isn't counted against it. A beat with nothing to
set one beat of the bar apart, such as a kick on every beat under chords that change every
five, reads near 0, and its sections aren't placed from what repeats. It first added 0.5 to
twice that share, so it never fell under the gate's 0.5 and every corpus track with bars read
1.00. Without the added 0.5, and with the backbeat still in both folds, the corpus read 01 0.42,
06 0.34, 08 0.48, 09 0.36, 10 0.41, 13 0.78, 14 0.25, 17 0.74, 18 0.43, 22 0.49, 23 0.99,
24 0.50, 25 0.75, 26 0.43, 27 0.95, 28 0.30, 30 0.97, ten of the seventeen under the gate,
four-on-the-floor tracks among them. Now 06 reads 0.93, 10 0.41 and the other fifteen 1.00. What
is left of a fold of 4 once the backbeat is out, against a fold of 6's, is small on some: PCB's
Delay Offset (10), a four-on-the-floor techno track whose accents barely differ from one beat
of the bar to the next (0.020 of the 0.05 that says a meter), is honestly unsure and stays
under the gate; Where 2D Meets 3D (01) has 0.053, just over the least, so its 1.00 rests on
a faint accent on the bar; 18 has 0.075 and 24 0.088. On every one the fold of 6 holds nothing
of its own (0.007 on 06, 0 on the rest). A track can be sure of its 4 and unsure where the bar
starts, and structure needs only the first.

**The downbeat also reads where the bar's content turns.** The beats' accents alone left 11 of
the 17 corpus tracks with bars under the director's 0.3 (ADR 0249), four-on-the-floor tracks
among them, and on most the fault was a half bar: with a kick on every beat and a snare on 2 and
4, beats 1 and 3 read alike, and chords that change every few bars add too little to the means
to tell them apart. Some read the wrong one. The evidence that tells them apart is where the
music changes: each beat's distance between the mean of the bar before it and of the bar after
it, kept only at its peaks, a beat that is the largest within half a bar on either side and
over the track's mean, as standard deviations over it. A part entering or leaving, a chord or
bass turning, lands on the one; the distance rises and falls over a bar around it, so only its
peak says which beat, and half a bar is the most that still keeps the peaks of two turns a bar
apart. The distance is over the pitch classes, each beat's scaled to length 1, and the bands as
they are, 0 to 1 over 70 dB: two chords that share no note are 1.4 apart, a part 7 dB louder in
4 of the 16 bands 0.2, so the chords weigh most unless much of the spectrum changes. (The bands
were first taken less their mean over the track, which cancels between the two equal bars.)
Standardized, it is a fifth accent of weight 1, the kick's, the accent that marks the one best,
since a part entering marks it at least as well; it is read only for the downbeat, not the
meter. Its windows vote apart from the beats' accents': the agreement is the lesser of the
share of windows each alone puts on the chosen place, a window where one sets no place apart
not counting for it, so two kinds of evidence that agree make a downbeat sure and one that
outweighs the other doesn't. The bar's change votes only in a window with at least 2 peaks,
what 16 bars hold with a part entering or leaving every 8, since one turn may be a fill or a
stray and would decide the window alone; where no window has 2, it says nothing, adds nothing
to the accent, and the agreement is the beats' alone, so a clean kick under content that never
turns keeps the kick's confidence rather than half of it. A NaN in the content makes every
distance after it NaN, and no peak is kept, so the bar's change says nothing for that track.

**A known limit: a turn every bar off the one.** A riff or chord that turns on beat 3 every bar
(a loop of four chords, a chord a bar from beat 3), over a kick and snare that tie 1 and 3,
puts every peak on beat 3, and the downbeat reads beat 3 at 0.5, sure and likely wrong: a turn
every bar says where the riff starts, not the bar. A rare, larger turn (a part entering or
leaving) lands on the one more reliably, so the distance was tried over 4 bars on each side,
which holds a whole loop of one, two or four bars and leaves such a loop no peak. On the hand-
built riff it read unsure, and a part entering every 8 bars on beat 1 put the downbeat there.
Over the corpus it was worse: of the nine that passed, only 06, 08, 18, 24 and 27 still did,
four of them at 0.50 (09 0.19, 14 0.12, 22 0.00, 28 0.00), and none came in. So the span stays
one bar, and no test asserts the riff's reading: a test of it would assert a wrong downbeat.

On 2026-12-11 over the corpus (the deep-map report, `VISUALIZER_CORPUS_MAP=1 ./scripts/test
--filter DeepMapCorpusTests`, 14.6 min at load 4 to 50, about 13 min of it mapping 239 min of
audio from the files in a debug build), the downbeat went (before → after): 01 0.02 → 0.01,
06 0.33 → 0.70, 08 0.91 → 0.92, 09 0.15 → 0.80, 10 0.00 → 0.02, 13 0.25 → 0.21, 14 0.04 →
0.41, 17 0.02 → 0.10, 18 0.20 → 0.57, 22 1.00 → 0.75, 23 0.74 → 0.11, 24 0.90 → 0.60, 25 0.11
→ 0.11, 26 0.06 → 0.12, 27 1.00 → 0.83, 28 0.14 → 0.35, 30 0.00 → 0.13. Nine pass the gate where
six did: 06, 08, 09, 14, 18, 22, 24, 27 and 28; 23 no longer does. The place moved on 01, 10,
17, 25 and 30, none of which passes, and with it their deep sections (bar-placed units) and
30's roll. No meter, tempo or first part moved. There is no ground truth file, and nothing
here shows the downbeat is right. The one check is the first part's section starts and the ends
of stops, which `SectionFinder` places on the felt beat without the bars: over the tracks that
pass, 28 of 42 fall on the chosen downbeat (67%, against 25% by chance), where the six that
passed before held 15 of 27 (56%). That isn't independent evidence: a section start is where
the bands averaged over the seconds before differ most from those after, the same contrast of
content before and after a beat that the bar's change reads, and a stop's end is a band onset.
It shows two change detectors agree, not that the one is where they say. The deep sections
can't be used for it at all: they start at `firstDownbeat`. On 25 and 30,
whose place moved, 5 of 6 and 5 of 7 now fall on it, against 0 and 1 before; the bar's change
alone puts its peaks there too, and on 30 the beats' accents tied 1 and 3 (0.27 each). 23
(Mystery Machine, 170 BPM) is the one sure track it takes out: its accents say beat 1 by a wide
margin, but its section starts (none of 5 on that beat) and the bar's change (71% of its
weight a beat later) say otherwise. Reading it unsure is a judgment: it isn't known which is
right, and the sections and the bar's change are correlated, not two witnesses. Of
those that pass, 22 (1 of 5) and 14 (0 of 1) have little support from the sections, but the
bar's change and the accents agree on them. 13 (0.21) has both kinds agreeing weakly and 2 of
7 boundaries on its downbeat. 17, 01 and 26 stay unsure: their section starts spread over
the bar (3 of 10, 3 of 5, 1 of 3), as their accents and changes do. The owner's marks, tapped a few
hundred milliseconds late at 135 to 175 BPM, land a beat or more after a change (most on
beat 2 on 06 and 27, on beat 4 on 22) and can't judge the beat. The added work is a few multiplications a beat: the bench's deep map read 0.16 s of a
2.29 s map after, 0.17 and 0.18 s of 2.38 and 2.49 before, at load 4 to 7. A stored map's
shape doesn't change, so a map stored before keeps its old downbeat until its file changes.

The same day, after the bar's change was made to vote only in a window with 2 peaks or more,
to say nothing where no window has them, and to take the bands without their mean, the report
was the same line for line but the timings: no corpus track has a window under 2 peaks.

**Structure** follows Serrà: a self-similarity matrix over bar-synchronous features (chroma,
the bands less their mean, and the 16th-note rhythm of each group), with novelty from Foote's
kernel at 4 and 12 bars and from the structure features. Without bars the units are 2 s
blocks. Boundaries confirmed by both are kept by the section merge; others are offered to
`SectionFinder` beside its own, and one of its own within 4 s of a deep boundary keeps its
place, as its place is the change where the deep map's is the bar the change falls in. With
a meter less sure than 0.5 only the tempo changes are offered. Sections get letters by how well
their diagonals match (A, B, A′), a refrain (the letter heard most, weighted by its intensity)
and each unit's surprise. `returnOf` stays beside the letters: the director reads the letters
for a section that returns, and `returnOf` only where it agrees with them (ADR 0249, "A
section that returns").

**Drops and fake drops**: a jump in energy that falls back within 8 s is a fake drop, marked
on the section and as a moment, only where the 8 s before it built to it (no second of them
within half the jump of where it lands), so an outro whose beat cuts out every other bar is no
fake; and only on a track with a beat grid, since in a string quartet the same shape is a
swell. A drop section whose start holds a rest (half a second or more 6 dB under the build's
energy, starting within 4 s of the boundary) is read from where the music comes back, and the
rest is a stop: Chubrub's drop at 1:07 starts 1.6 s before a 2.4 s rest. A drop is real as its
energy or its intensity over the 8 s after it stands over the build's. The first build asked
the rest to fall under half the build's energy and the drop to be louder than the build, and
on the file it read the drop a fake (1.00) with no stop: the energy is on the level's dB scale
and the track is mastered loud, so the build is as loud as the drop (0.91 and 0.90), and the
rest, the bass out under a roll, falls only 10 dB (to 0.76), while the intensity climbs from
0.45 to about 0.7. Now it reads no fake (0.00) and a stop at 68.8 s. The intensity counts only
where the low bands come back to within the rest's 6 dB of the build's: drums back without the
bass are busier than the build, so its intensity climbs, but they are a fake drop, and read
0.00 before this rule.

**Harmony**: the chroma is read from its own 4,096-point FFT every 2,048 samples, peaks from
110 Hz to 2 kHz each to its nearest pitch class. The live analyzer's 1,024 points give 43 Hz
bins, too wide to tell the classes apart below 500 Hz, so a chord's notes smeared into each
other. Keys come from the Krumhansl-Kessler profiles over 30 s windows, joined by a cheapest
path with a cost for each change; the chord-change rate per bar and a dissonance per second
from the chroma's interval roughness. The roughness is read from pitch classes, not partials:
it tells a consonant chord from a dissonant one, but not a detuned unison.

**Volume pulsing**: each band group's level folded over two beats. A dip after the kick that
recovers is a sidechain; a square on 8ths or 16ths a gate; a bass level moving at a part of the
beat other than the beat itself a wobble; a modulation not locked to the beat, found as the one
tall peak of the level's spectrum (Hann window, mean removed, taller than the rates beside it,
not at a part of the beat, held over two 8 s windows at least), a tremolo, or in the low group
a beating, as of a Reese bass. The corpus showed one-window free pulses on most acoustic
tracks, from notes and chords, hence the two windows.

**Rhythm** per section: four on the floor, half time, breakbeat, 2-step, tresillo or straight,
from the kicks and snares folded over the bar. Kicks and snares are the low and mid peaks less
those with a peak of the other group 1.5 times stronger within 30 ms, so a kick's click is not a
snare. Swing from where the offbeats fall.

**Texture**: reverb as the decay time of isolated hits' tails; grain as soft, narrow high
spikes off the 16th notes over a quiet floor; the loudness range, the arc (ramp, arch,
terraces, plateau, drone, through-composed) and the peak's time. Moments: stops, fills, the
largest hit, the quietest point, key and tempo changes (a tempo change only between spans sure
from 0.5), the fade's start (within the last 30 s), the last chord, risers (a climb in the
centroid or highs that holds over each third of it), snare rolls (hits counted in steps of the
bar, from peaks 25 ms apart), filter sweeps (the low bands emptied by 0.2 over 4 s at least
while the mids hold), fake drops. Without the 0.2 and the 4 s the corpus had dozens of sweeps
on the long ambient and gabber tracks, from slow fades of their low end; with them it has none
there and 3 on the Beethoven quartet. Risers were many on the quartet (18), from its
crescendos, so a riser is kept only on a track with a beat grid; the quartet now has none.
No confidence has a floor: each runs from 0, so a reading just past its threshold is unsure.
The first build added floors to the fade's (0.4), the ramp's and arch's (0.5), the terraces'
(0.3), the letters' (0.3), the refrain's (0.4) and no grain's (0.5); they are gone. Three
values are priors rather than measures, and are named here: a through-composed arc reads 0.5
and an arc that is none of the named ones 0.3, since nothing is measured for either, and the
downbeat's agreement is 0.5 on a track too short for one window of 16 bars to judge it.

**Joins** (`TrackJoin.between`): a track whose last second's level and bands are near the next
one's first, after 0.3 s for the analysis to settle, runs into it. A DJ mix cuts where a part
comes in, so there the bands differ (Fabriclive's 27 to 28: the low bands jump by 0.3); what
holds is the level and the beat, which runs on in phase across the cut, so a join is also sure
when both grids reach the cut at one tempo and the next track's first beat falls within 0.15
of a beat of where the last track's beat puts it. It keeps the beat clock when both keep one
tempo. This is what rule 4's reset can keep across a segue: the clock, and the look's
continuity, when the join is sure.

**The grid's half and double time** is read inside `BeatGrid`, which returns two grids. The felt
grid is the low band's, fitted as before; it is the map's `beats`, so a drum and bass track
still reads at the pulse its bass and kick are felt at (87.5 on Chubrub), and no timeline figure
moves. The tempo grid is the bars' (`DeepMap.Bars.grid`): the felt grid, its double, or, where
the low band keeps no grid, the low and mid peaks fitted together. The double is read from the
snares, the mid peaks less the kick's and, apart, the high peaks less the kick's, in windows of
32 felt beats 16 apart. In each window, each place in the felt beat where the low peaks gather
is tried as the doubled bar's first beat, as long as it holds at least the kick that the place
half a beat on does. There the snares must fall halfway between the felt beats for 35 to 75% of
them, and their weight there, summed, must stand 1.2 to 2 times over what falls on the beats, as
a backbeat does. A reading of the mids also needs 10 to 30% of the low peaks' weight a quarter
beat off, the kick on the "and" of 2 of the doubled bar, since an offbeat skank or stab is mids
too; a reading of the highs, a snare's crack, doesn't. The window's confidence is the product,
of the mids or the highs, whichever is larger; `doubledByMids` is the lower median of the
windows' confidences, and from 0.5 the bars double, from the surest window's place. It is one
decision for the whole track, so a track that changes between half and double time keeps one;
the last 1 to 15 felt beats after the last whole window are not read; and the place comes from
the surest window, which in a DJ mix may be the outgoing track's. What the highs can't tell from
a snare is an open hat on every offbeat over hats on the beat, at 76 to 90 BPM: no corpus track
has one, and it doubles. Hip-hop at 85 with a kick on 1 and 3, a snare on 2 and 4 and an open
hat on every offbeat ringing 120 ms reads 0.60 with the open hat as loud as the closed ones and
1.00 at twice that; at 78, 0.69 at twice and 1.00 at four times. Nothing tried tells it from
Full Force (28), whose six windows reading 0.82 to 1.00 look the same: how far the highs' level
falls 80 ms after the halfway peaks (about 5 dB under the open hat, about 1 dB on 28, whose
highs never empty), what share of the rise is left then (0.83 to 0.88 against 0.93 to 1.01), the
mids on the beats outweighing those halfway (halfway over on 0.25 to 0.71 against 0.30 to 0.83),
and those on-beat mids falling on every other beat (the quieter beats' share of the louder's
0.00 to 0.09 against 0.00 to 0.35). Timing alone doubled a one-drop under an offbeat skank and a
four-on-the-floor or boom-bap at 76 with an offbeat stab (`doubledByMids` 1.00, before the
backbeat and kick terms), and 80 BPM hip-hop under 8th-note keys to 160 (0.92); none doubles.
The fallback never doubles: it is fitted at whatever tempo the peaks together give.

The first reading, of the mids alone over the whole grid with their means, left Chubrub (27)
and Full Force (28) at 87.5 (`doubledByMids` 0.02 and 0.03): their snares stood only 1.26 and
1.33 times over the on-beat mids, under hats on every 8th, and Coolio's Gangsta's Paradise
(09), 80 BPM hip-hop that must not double, read the same (coverage 0.71, ratio 1.29, quarter
kicks 0.20, against 28's 0.61, 1.33, 0.22). What told them apart, each tried on the corpus:
- On 09 the place it doubled from was half a beat off the felt beat: its kicks on the "and"s
  gather enough to be tried, and from there its snares on 2 and 4, on the felt beats, fall
  halfway, as a drum and bass snare does. A felt beat's kicks outweigh the "and"'s, so that
  place is no longer tried; without the rule 09 reads 0.33.
- The hats add many soft peaks to both places, so a mean on the beats sits near the snares'
  mean; the sum isn't pulled up by them. On 27 the summed ratio is 1.63 to the means' 1.26.
- Full Force's snare is a crack in the highs: its mid peaks fall on its beats, or a 16th
  before them, and its kick plays on 1 and 3 of the doubled bar, so neither the mids nor the
  quarter kicks say anything (0.07 to 0.09 of the low weight from 0:43 on). In the highs its
  snares outweigh the beats 1.8 to 5.2 times in every window from 0:43 on.
- 27 and 28 are cut from a DJ mix, Fabriclive 82, and each opens over the last of the track
  before it: Chubrub's windows that start in its first 34 s, and Full Force's that start from
  0:11 to 0:32, read under 0.2, and over the whole grid they blur the rest (Full Force's highs
  stand 1.35 times over its beats over the whole grid).
Two leads were tried and left: taking the hats out of the mid peaks with the high flux took
the snares too, which crack in the highs as well, and folding the mids over two felt beats to
find hip-hop's snare on every other beat didn't: Gangsta's Paradise has mid peaks of about the
same weight on every felt beat, and Chubrub's two halfway places differ more (52 against 28
of the strongest).

Over the corpus the map's first part, beats included, is byte for byte what it was before this
part on all 31 tracks. The tempo grids: 23 and 30 read 170 (30 from the fallback, with no felt
grid), 27 and 28 175.0 (`doubledByMids` 0.88 and 0.82), with bars from the beat of the kick
that starts the bar: on 27 the snare's peaks are highest on the bar's second and fourth beats
(0.68 and 0.57, against 0.50 and 0.51), on 28 the highs on the second and fourth (0.69, 0.64)
and the first, which holds the kick (0.72), against 0.40 on the third. 09 reads 0.00, and every
other track's bars keep their tempo: only 09, 27 and 28 have a felt grid whose double is under
180.

**Cost.** The deep map adds a 4,096-point FFT every 2,048 samples during the read and the
stage after it. On the corpus in a release build, with all 28 tracks mapped side by side, the
stage after the map's first part took 0.40 to 0.51 s of thread time per 10 minutes of audio.
The budget to hold it to is 0.5 s on Apple Silicon and 3 s on the old Mac for a 10-minute
16/44.1 FLAC, the plan's row and the bench's "the deep map of a 10-minute 16/44.1 FLAC, after
the map's first part", which maps the file with no store, so no store write is timed with it.
On 2026-12-11, on a Mac17,6 at load 8, it took 0.17 s of a 2.35 s map; the old Mac is not
measured yet.

**The deep map's and grids' tests run beside the trackers', in `AnalysisTrackerTests`** (ADR
0261), a process of their own. They map generated tracks of 16 s to 2 minutes on the CPU
throughout, about 800 s of cores in a debug build, and inside `AnalysisTests` they held its
threads long enough that its tests that wait on a clock missed their deadlines on a quiet Mac.
There they run side by side. A test that needs no length maps 16 s. The rest keep theirs: the
dembow's meter read 6 at 40 s; at 16 s the boom-bap under offbeat stabs doubled; drum and
bass after a mix needs 48 s, three windows of the doubling; no
sidechain, gate or wobble was found; the others need their bars, phrases, 30 s key windows,
tempo spans or a fade within the last 30 s.

**Left for 99v-b's trackers over the whole file:** the layers per bar (kick, bass, hats, pad,
lead, piano, voice) and their entrances and exits, the voice's sections, the melody and riff, the
kinds of bass beyond its pulses (an 808's glide), the stereo width, applause. Their interface is
`DeepMap` fields beside these, each with a confidence, fed by the trackers from the builder's
per-hop loop. The director's use of the deep map is part 99v's part 2.

**Not yet for the director**, read but wrong too often on real music:
- Rhythm names and pulses. Basic Channel's Quadrant Dub, a four-on-the-floor dub techno
  track, reads breakbeat, 2-step and half time by section, with tremolos at 2.6 Hz over most
  of it; Billie Jean reads breakbeat throughout, with a 28.7 dB gate on 8ths from 0:08 to
  4:08 and seven wobbles that aren't there.
- Risers on real music: Chubrub's riser before its drop is missed, and Higher State of
  Consciousness has 6. Per track over the corpus: 01 4, 06 2, 10 3, 13 1, 17 6, 18 2, 22 3,
  23 3, 24 4, 25 1, 28 1, 30 2, the rest none; rolls 04 12, 11 5, 07 4, 16 3; filter sweeps
  07 3, 10 2, 02 1, 18 1, 31 1.
- Letters across a long track: Caspa's Louder reads A B C D E, its second drop (3:05) a new
  letter rather than the first drop's; PCB's Delay Offset reads nearly all A′.
- The trackers' drum pattern counts the felt grid's beats, `beats`, which on drum and bass
  are half its tempo and need not start on its bar's first kick. On 27 and 28 the trackers'
  report put the snare at one off-beat eighth of the felt beat (81% from 0.625 to 0.75, 62%
  from 0.375 to 0.5), which was read as a second grid at a wrong phase. It is `beats` itself:
  Chubrub's felt grid sits on its kick on the "and" of 2, a quarter of a felt beat before the
  bar's first kick (the trackers' kicks fall from 0.125 to 0.375), so its snare, halfway after
  that kick, falls at 0.75; on Full Force kick and snare both fall just before their places
  (the kick 42% from 0.875 to 1), the grid a little late there or the report's fixed lag
  long. The bars' grid is right on both; the trackers' pattern on drum and bass waits for
  them to count the bars' grid.

### 99v0c3: `SoundAnalysis`'s labels, measured

**Amended 2026-12-11.** The owner approved `SoundAnalysis`, a system framework on macOS 12.
**`./scripts/visualizer-corpus understanding [id…]`** runs
`SNClassifySoundRequest(classifierIdentifier: .version1)` through `SNAudioFileAnalyzer` over
each corpus copy, read only, one track at a time, and then the reading. It keeps 50 labels:
the plan's 49 and `music`. A second takes the window whose middle is nearest its own, each
score in a byte. It writes `<id>/understanding/` (`sounds.json`, the bytes in base64 with the
labels, window and hop; `sounds.tsv`; `sounds-summary.tsv`, each label's share of seconds
over 0.3 and 0.6 and its three strongest passages, gaps of 2 s bridged) and
`understanding.md`. The reading sheet draws the three strongest labels a second, `music` left
out, in a row under the deep map's layers. Music Understanding (99v0c2) is a second section of
the same report and a second file in the same folder; nothing for it is built yet.
`VISUALIZER_CORPUS_WINDOW` measures another window beside the 3 s one.

**From the SDK (Xcode 27.2).** 303 labels; the plan's list matches them. Windows of 0.5 to
15 s. The overlap factor is the share of a window the next repeats, so the hop is the window
times one less the overlap: 2/3 for 3 s, measured 1 s apart. The analyzer reads only the
file's first channel. Neither the request nor the analyzer picks a compute unit; only a
request made from an `MLModel` could, and the built-in model isn't exposed.

**Cost, on a Mac17,6 at load 6 to 12, `nice -n 10`.** 52 s for 30 tracks and 239 minutes of
music: 0.19 to 0.30 s a minute of audio, 1 to 2 s a typical track, 9.3 s for 48 minutes. CPU
time matches the wall clock, so it runs on one core. A `sample` of a run puts most of its main
thread in Core ML's CPU convolutions (BNNS) and under 1% waiting on Metal command buffers: it
sends a little work to the GPU the visualizer draws on, which can't be turned off. The run
doesn't take the GPU test lock (ADR 0270): under 1% of its time waits on Metal, too little to
disturb a GPU test.

**What it reads.** Right: the string quartets (07, 31) as violin and cello in nearly every
second; jazz (15, 19) as saxophone, brass and drum kit; rock (11, 12, 21) as electric guitar,
bass guitar and drum kit; the solo piano (05); hip-hop (09, 13) as rapping and singing; the
children's choir on Another Brick (21) as choir_singing; the applause ending Unplugged (16,
4:30). Wrong: every electronic track is "synthesizer" and little else, with theremin on the
ambient pads (02, 03, 04) and disc_scratching on filtered synth lines and basses (02 44%, 17
43%, 28 65%, 23 60%); the quartets also read orchestra and double bass; Burial (22) reads tabla;
Billie Jean (14) reads rapping 19%; Göttsching (08) reads piano and organ, not his guitar.
Whistling, rain, thunder, sea_waves and silence never reach 0.3.

**The voice**, sorted by what is known of each track, not by its scores. The figure is the
share of seconds where any of singing, rapping, speech, choir_singing or humming is over 0.3
(over 0.6 in brackets).

| group | tracks |
|---|---|
| (a) a sung, rapped or spoken voice for a real part | 09 95% (90%), 13 93% (78%), 14 75% (24%), 16 58% (20%), 24 52% (16%), 18 40% (18%), 21 27% (14%), 20 25% (10%), 11 22% (5%), 12 22% (1%) |
| (b) instrumental | 01, 07, 08, 15, 19, 26, 31 0%; 05 (solo piano, by its album) 1% |
| (c) vocal samples or chops, or not known | 22 30% (1%), 28 5%, 03 1%; 02, 04, 06, 10, 17, 23, 25, 27, 30 0% |

The (c) group is the electronic tracks whose vocals, if any, this reading can't vouch for:
Burial's chopped vocal (22), the techno and drum and bass tracks, the two unknown ambient and
gabber tracks; no claim is made on them. On the eight instrumental tracks the false-voice
rate is 0 to 1%. Every (a) track reads a voice in at least 22% of its seconds, so none falls
under 10%, but the rock tracks (11, 12, 20, 21) read 22 to 27% and Teen Spirit's verses go
unmarked, so on dense rock mixes it finds only part of the voice. Eight instrumental tracks
are too few to call the gate reliable: it reads no voice where there is none on them, and on
the hip-hop, pop and sparse tracks of (a) it finds most of it.

**A 1.5 s window reads less, at the same cost.** On Teen Spirit (12) electric_guitar falls
from 66% to 31% of seconds and singing from 21% to 10%; on Award Tour (13) singing from 80%
to 63% and rapping from 81% to 71%. The 3 s window stays.

So: good enough to tell acoustic families apart (strings, jazz, rock band, piano, hip-hop)
and for applause, and, on these tracks, to read no voice on instrumental music; not good
enough to name layers in electronic music, where it gives one label for everything, nor to
find the whole of a sung voice under a dense rock mix.

### 99v0c2: Music Understanding, measured

**Amended 2026-12-11.** The measure step of 99v0c2. On macOS 27 the understanding run also
runs `MusicUnderstandingSession(asset:).analyze()`, every analysis, over each copy, and writes
beside the labels `music-understanding.json` (its `SessionResult` as it encodes it, infinities
as strings: silence's momentary loudness is minus infinity), `music-run.json` (wall and CPU
seconds, the Mac and system) and `music-summary.txt`. `MusicReading` reads that JSON on any
macOS; an analysis with no result is named, not failed (the key on 06 and 30). Its results are
compared with the deep map on this Mac, in a section of `understanding.md` that replaces only
itself, and the sheet draws four rows under the sound labels: its beats and bars, its sections
with segment and phrase ticks, its keys, and drum, bass and vocal activity in lanes. Pace,
loudness and the `other` instrument are stored and summed up, not drawn. The runs were on
`mbp2021` (MacBookPro18,2, M1 Max, macOS 27.2), between the performance lane's rounds, at
`nice -n 10`, with the corpus copies the owner allowed there (ADR 0273).

**From the SDK (Xcode 27.2).** macOS 27.0 and later; the SDK has the framework for Intel as well
as Apple silicon. Nothing in its interface picks or names a compute unit. Every result is
`Codable` (times as `CMTime`'s fields). A command-line process runs it with no app bundle and
no entitlement. Its JSON has an undocumented `structurePredictions` too, unread.

**Cost.** 354 s of wall clock for the 30 tracks, 239 minutes of music: 1.48 s a minute, 0.9 to
1.9 s a minute for all but the 48-minute track (2.6), 2 to 18 s a track. CPU time is 134% of
the wall clock. A `sample` of 15 minutes of generated clicks puts its busiest thread in Core ML
waiting on Neural Engine requests (`AneInferenceOperation`, `_ANEClient`) and the rest in its
own code and Core ML on the CPU, with 2 samples in `MetalPerformanceShadersGraph`: the Neural
Engine and CPU, the GPU barely. About seven times SoundAnalysis's cost a minute, on a slower
Mac. The first run on a Mac took 12 s for 8 s of audio, compiling its models; after that 0.7 s.

**Rhythm.** It finds a grid on all 30 tracks; the deep map has bars on 17, and on none where it
has none. Where both have one, the tempo agrees or is its half on 16 of 17: half on drum and
bass (18, 23, 27, 28), where the deep map's grid runs at the double; 10 is 113.2 against 120.0.
Its beats fall within 70 ms of the deep map's on 98 to 100% on 06, 09, 13, 22, 24, 25 and 30,
its median a few ms early (−1 to −12 ms). A beat falling anywhere would hit that window 19 to
40% of the time at a ratio of 1 (the window, 140 ms, over the beat), and 34 to 41% at a ratio
of 1/2. On the half-tempo tracks (18, 23, 27, 28) the 100% shows only that the beats line up:
theirs fall on every other of ours, and which of each pair is the beat is not tested. On 08
and 17 only 17 and 18% do, under chance (26 and 29%), the median lag +255 and +222 ms, about
half a beat: one of the two is on the off-beat. 01 (54%, chance 30%) and 10 (77%, chance 28%,
its tempo 6% off) are well short of agreement, nearer chance than the agreeing tracks, and 26
(68%) is between. Its bars start on the deep map's downbeat on 06, 09, 13, 14, 18, 22, 24, 27,
28 and 30 (98 to 100%), on another beat of the bar on 01 (the second), 10, 26 (the fourth) and
23 (the second, at its half tempo), and on 25 60% and 17 39%. That share counts only the bar
starts on a beat, so it is conditional on the beats that hit; by chance it would be one over
the beats in a bar, 25% on every track here, and 17's 39% is near that. Which is right on those
is for the sheets and the owner. Where the deep map has no bars
(classical 07 and 31, jazz 15 and 19, rock 11, 12, 16, 20 and 21, ambient 02, 03, 04 and solo
piano 05) its tempos are unchecked here: on 12 its 116.4 BPM, and on 21 its 106.6, are near
the tempos those songs are usually given, and on 04 its 53.6 is a guess about a beatless track.

**Boundaries.** It places two to three times the deep map's sections (19 a track against 7,
57 on 26), and about half the deep map's boundaries (120 of 218) have one of its within a bar,
against 44 if its boundaries fell anywhere (each track's count times the share of it within a
bar of the other source's): about 2.7 times chance.
Against the owner's marks, read as ideas: on the six tracks with marks, its boundaries have
more marks within a bar than the deep map's (01 17 of 29 against 8; 06 15 of 55 against 5;
22 24 of 49 against 9; 27 16 of 59 against 9; 30 19 of 49 against 7; 31 35 of 163 against
15), but it also covers more of the track: by chance a mark would fall that near its
boundaries 12 to 25% of the time and the deep map's 5 to 14%. Over chance, its share is 2 to
2.8 times on 01, 06, 22 and 30 and the deep map's 1.8 to 3.9; on 27 its is 1.7 and the deep
map's near chance; on the Beethoven presto (31) both are at chance.
Per boundary, it reads no better than the deep map; it reaches more of the marks by placing
more boundaries.

**The voice**, sorted by what is known of each track, not by its figures: its vocal ranges'
share of seconds, `SoundAnalysis`'s voice share, the share of `SoundAnalysis`'s voice seconds
it also calls vocal, and the share of its vocal seconds `SoundAnalysis` hears a voice in.

| group | tracks: vocal, SA voice, SA voice called vocal, vocal heard as voice |
|---|---|
| (a) a sung, rapped or spoken voice | 09 94%, 95%, 99%, 100%; 13 92%, 93%, 96%, 97%; 14 77%, 75%, 95%, 94%; 24 66%, 52%, 95%, 75%; 12 65%, 21%, 98%, 33%; 16 58%, 58%, 88%, 88%; 20 54%, 24%, 96%, 43%; 18 43%, 40%, 87%, 80%; 11 42%, 21%, 79%, 40%; 21 25%, 27%, 83%, 88% |
| (b) instrumental | 01, 05, 07, 08, 26, 31 0%; 15 and 19 (jazz, horns) 2% |
| (c) vocal samples or chops, or not known | 22 80%; 17 5%; 28 4%; 30 1%; 02, 03, 04, 06, 10, 23, 25, 27 0% |

On the rock tracks where SoundAnalysis found a fifth of the voice, it finds two to three times
as much: Black Dog (11) 42% against 21%, Teen Spirit (12) 65% against 21%, Happiest Days (20)
54% against 24%, and it holds nearly all the seconds SoundAnalysis heard, while SoundAnalysis
hears a voice in only 33 to 43% of its vocal seconds there. On the eight
instrumental tracks it reads 0 to 2%. It reads a voice in 80% of Burial's track (22), whose
vocal is chopped samples, SoundAnalysis in 37% of those seconds. Eight instrumental tracks are still few, and nothing here says its extra seconds on the
rock tracks are all voice; the sheets show where they are.

**Instruments as layers.** Drums: none on the quartets (07, 31), the ambient tracks (03) and the
solo piano (05); 50 to 99% on the rock, hip-hop, jazz and dance tracks; 100% on Göttsching
(08), whose drum machine runs through. Bass: 96% on So What (15), the double bass, none on the
quartets. On the one sheet looked at closely (12) the vocal lane runs in stretches whose gaps
fall near section changes; a listener should check them. As a first per-bar layer of drums,
bass and voice the shares look usable; their timing within a bar is not measured here.

**Key.** None on 06 and 30, drum and bass. It agrees with the deep map's F minor on Teen
Spirit; it was not compared across the corpus.

**For the adopt step**, in this order: its vocal activity as the map's voice layer (the
largest gain, and nothing in the deep map gives it); its drum and bass activity as layers; its
beats and bars where the deep map has none (13 tracks: rock, jazz, classical, ambient), with
the tempo octave and the downbeat left to the deep map where both have bars, and the half-beat
disagreements (08, 17) and the shifted downbeats (01, 10, 23, 26) settled on the sheets first.
Its boundaries only as candidates for the deep map's, not in their place.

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
- A cached map without a deep map is discarded, so every corpus cache and every user's maps
  are rebuilt once.
- The map is larger by the chroma (12 bytes a beat) and the dissonance (one byte a second).
- The map's beats, sections and character do not move: over the corpus the first part is
  byte for byte the same as before this part, four-on-the-floor tracks (08, 10, 17, 24, 25,
  26) included. Only the deep map's bars can sit at the double of `beats`.
- A stored map's key holds `SongMapStore.analysisRevision`, bumped by hand in the commit of
  any change to the analysis that changes a map's values, so maps of an older revision are
  never found and age out under the store's trim.
