# 0273. The visualizer's corpus, its cached features, the timeline run, the renders and the scorecard

- **Date:** 2026-12-10
- **Status:** accepted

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

**Amended 2026-12-10: seven more tracks, 28 in all.** Of the 21 only Caspa's "Louder" and
Goldie's "Inner City Life" were breaks and bass music, so the deep map's pulsing, joins and
reverb (plan step 99v0c) would have shipped unmeasured on real music. The owner confirmed
these on 2026-12-10, ids 22 to 28: Burial's "Archangel" (2-step, vinyl crackle, a large
reverb), Ed Rush & Optical's "Mystery Machine" (a Reese bass), Daft Punk's "One More Time"
(sidechain pumping), Kaito's "Release Your Body" (trance; whether it has a gated pad is
unverified), Basic Channel's "Quadrant Dub I" (dub techno, a long reverb tail, 15.6 min), and
"Chubrub" and "Full Force", two consecutive tracks of Ed Rush & Optical's mixed CD Fabriclive
82, kept as a pair: the first's `runsInto` names the second, as Floyd's pair does, so the join
of a DJ mix can be tested. Their windows were picked from the cached maps, not by listening.
Their features took 1,136 s of cores, 5.3 min side by side; their baseline was recorded with
`baseline` over those ids only, which leaves the other tracks' figures as they were.
An eighth, Excision's one-file 92-minute Shambhala 2009 mix, was copied but held out of the
manifest by the orchestrator; its copy stays in the folder, unread by any run.

**Amended 2026-12-11: a second copy on `mbp2021`.** Music Understanding (99v0c2, ADR 0274)
needs macOS 27, which only `mbp2021` runs. The owner, on 2026-12-11: "allow mbp2021 access to
the same files as mbp2026 (isn't the corpus files enough?) otherwise pull a few of the relevant
files from the nas." So the manifest's copies, and nothing else of the folder (not its
`features/`, not the held-out mix), were copied with `rsync -a` from this Mac's corpus folder to
the same path on `mbp2021`, `~/Library/Application Support/MusicPlayerDev/visualizer-corpus/`,
outside every watched folder there and outside the owner's checkout; nothing was read from the
NAS or the library. Runs there read them only, through `scripts/remote`, and bring back only
results. The app has no config on `mbp2021`, so the folder check there finds no watched or sync
folder and says so; Caches and the checkout's copy are still fenced.

**Amended 2026-12-15: seven more tracks, 37 in all.** The owner took 38 snapshot notes on
eight tracks and confirmed them: "you can read the nas, add those". Vapourspace's "Breathe" was
already id 02, so ids 32 to 38 are Andrés's "Genos Pimp Suite" and "Love Hurts", Caspa's
"Bushido" remix, Emahoy's "The Homeless Wanderer", Vapourspace's "Steam" and "Worm", and
Vladislav Delay's "Otan Osaa" (lots of lulls and crashes; the director reads a crash at 0:35 as
a drop, which plan item 23 fixes). Each was copied with `./scripts/visualizer-corpus copy`, 152
MB in all, and sent to `mbp2021` over its Tailscale name with `rsync -a`, the files alone, as
on 2026-12-11. Their windows are the snapshots' moments. Their timelines ran with the others'.

**Amended 2026-12-17: five more tracks, 42 in all.** The owner took ten more snapshot notes and
said of their tracks: "add them to corpus". Ed Rush & Optical's "Chubrub" was already id 27 and
gains a window at its note (a first drop not heard). Ids 39 to 43 are Vladislav Delay's "Kaikki
Hyvin", "Kotilainen" and "Onttola", Aleksi Perälä's "FI3AC2381010" and Traversable Wormhole's
"Where 2D Meets 3D (Chris Liebing Remix)". Copied and sent to `mbp2021` as before; their
windows are the snapshots' moments.

**Amended 2026-12-20: no more tracks from notes.** The owner: "we should keep a small and
consistent core corpus, and analyze the other files only for that feedback, but not necessarily
running every test." A snapshot or a note no longer adds its track. The 14 added from notes
(ids 32 to 43) are to be marked as note tracks, read by id for their note and left out of the
runs over the corpus; until then a run names its ids ([plan.md](../plan.md), "Features first").

**A missing track fails the run** with its id and path. Nothing is skipped with a note.

AGENTS.md's boundary names the copy: it reads the library, as the Discogs survey's runs do, and
writes only in its own folder.

### Cached features

**Each track's live features at 120 frames a second and its song map are written once, beside
the copies**, in `features/`, named by the track, the file's size and modification time, and
a hash of the sources that make features: `Sources/Core/Analysis`, the decoder, the tap's
decimator and the corpus module's decoding and file format. A retag or a change to any of them
makes a new cache. The features file is a JSON header, then each
frame's `LiveFeatures` as it lies in memory, so a replay gives the decoded frames bit for bit;
the header records the struct's stride, and the hash covers its definition. About 36 KB a
second of music, 400 MB for the corpus.

**Caches made by other sources stay, up to four a track.** The folder is one for every
worktree, and agents in several at once are often on commits whose analysis differs. Making a
cache once deleted every other of its track, so two worktrees deleted each other's and each run
decoded the corpus again, about ten minutes instead of seconds. Now making one deletes only the
caches of an older stamp of the file, which no sources can use, and, past four of the track,
the least recently used: a cache read is marked used by its modification time. Worktrees with
the same sources share their caches. The bound keeps the folder under four times one set of caches however many
worktrees come and go, and an old worktree's caches go as newer ones are made. The survey,
which reads and never makes, takes the cache of its own sources when there is one.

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

### The renders

Three depths, each through `FlockRenderer` at 1920×1080 and 60 frames a second, fed the cached
features the app would hear (the 120-a-second frames, every other one), with the director the
renderer makes itself, so the causes are the render's own and not the timeline run's:

- **Sheets** steps the flock over the whole track at 500k particles and draws only around the
  timeline's flagged moments: a contact sheet of 5 columns, a full still, a critic's still
  (long edge 1,456 px, what a model judge is shown), and a motion strip a moment, 8 frames
  1/8 s apart then 8 consecutive, with a small chart of the motion curve around it. Moments
  that land on the same frame are drawn once with their labels joined. A look's still is 3 s
  after its start, a burst's 0.3 s, a window's 4 s, so the still shows what formed.
  Amended in quality round 1: the looks and shapes are the render's own director's, not the
  timeline's. The two part within seconds (the render's director hears the GPU's counts and
  steps at 60 a second, not 120), and round 0's stills showed a look other than their label on
  most look rows, 75 of 106 on tracks 13–21. As the render steps, each look its director starts
  is planned at once (its still is 3 s on and its lead 2 s, so every frame is still to come); a
  look replaced before its still gets none, since the still would show the other look. So a
  look still's label is the look drawn. Bursts, stretches and windows stay the timeline's: a
  burst's still is 0.3 s after it with 2 s of lead, which a render can't plan once the burst
  has come.
- **Full** draws every frame at 2 million and reads the light grid back, writing
  `flashes.tsv`, `motion.tsv` and `picture.txt`. The GPU's time is each command buffer's,
  after the first second.
- **Clips** draw a list of windows (`id start seconds name note`) with 2 s of lead, at 2
  million, in both formats with the window's audio.

One renderer runs at a time, one track after another, never side by side. Each frame is
encoded in its own autorelease pool: its command buffers and encoders are autoreleased, and
without the pool a run kept every frame's until the test ended, about 22 MB a second of track
in a sheets run. A sheets baseline over the corpus grew that way to 46.7 GB on the 48 GB Mac
and the kernel panicked. `MemoryGuard` samples the process's resident memory every 2 s, logs
it to `memory.tsv` beside each track's results, and stops the run with an error past **8 GB**;
with the pools a sheets run holds about 360 MB, a full run about 105 MB and a clip about 145 MB.

Readback never reads a whole frame: `FrameGrid` reduces each frame on the GPU to a 64×36 grid
of mean relative luminance, lit share and near-white share, and every 2 s to a 480×270 image for
the descriptors. Three frames are in flight. The flock is stepped in batches of 30 frames when
drawn and 240 when not.

### The picture's figures

On the picture's side of the scorecard, merged into the director's row; the sheets' own carry
the prefix `sheets `. One line each:

- **lit:** the mean share of grid cells brighter than 0.02 relative luminance.
- **white:** the mean share of pixels with a channel at 0.9 or more, the clipped look.
- **luma white** (quality round 1): the mean share of pixels with every channel at 0.9 or
  more, a flat white or pastel core. The white share also counts a saturated colour (harry's
  confetti: 8% white, 1.1% white in every channel), so a fix for clipped cores reads this one
  and leaves colour alone. Same band as white.
- **focus:** the share of the frame's light in its brightest tenth of cells; low is a haze.
- **fog** (quality round 1): on the reduced frame, (1 − the coefficient of variation of L*'s
  means over a 16×9 grid, floored at 0) × (1 − the share of pixels truly black, relative
  luminance under 0.0028, the clip rubric's floor of 24 in video range's 16–235). It names the
  critics' top round-0 finding, grain or haze from edge to edge with no form, focal point or
  black, which white share and focus only came near. Read on each still (`stills.tsv`'s `fog`)
  and on the full run's frame every 2 s. Proved on round 0's critics' stills: it ranks 129 of
  the 133 stills they named fog (97%) above all 15 named good; the good reach 0.18 (15 at 14 s,
  a receding point grid) and the band is **0–0.2**. It misses dim fog that is mostly black
  (19 at 71.8 s, 0.007; 16 at 129 s, 0.13) and fog with a faint structure (17 at 261 s, 04 at
  1804 s, 0.16–0.17); and a lattice of points evenly over black scores near the band's top
  (03 at 1186 and 1229 s, 0.09). Its noise, on the round-0 sheets' track means: rerun at most
  0.044 (03, a drone); second seed at most 0.155, median 0.073. The dark share (L* under 0.1)
  in place of true black missed dim felt (18 at 77.5 s) and ranked 95%; black share under 5%
  alone, the rubric's own fog test, ranks 50%.
- **empty share** and **empty after a start share** (quality round 1): the share of sampled
  frames (every frame of a full run, each still of the sheets) whose lit share is under
  **0.015**, over the track and over the frames within 2 s after a section starts (a drop is a
  section; the track's own start isn't counted). The floor sits above the critics' near-black
  stills: 06 at 195 s 0.000, 01 at 175 s 0.004, 16 at 34 s 0.005, 15 at 471 s 0.013. Their
  fifth, 19 at 71.8 s, is a dim brown haze lit at 0.064, which a floor that high would share
  with good sparse frames (01 at 69 s, two crescents on black, 0.068), so it is left to fog.
  One good still falls under the floor: 17 at 495 s, a sparse dot lattice at 0.013, on the
  quietest moment, not after a start. Bands: the track under 1%, after a start none. The
  rubric's "over 85% black" would call good frames empty (01 at 69 s is 91% black).
- **uncaused flashes a minute** and **uncaused flash runs:** below.
- **The motion curve** m(t) is the mean absolute change of the grid's cells from one frame to
  the next, scaled to 60 frames a second.
- **stuck share:** the share of time in stretches of 3 s or more where m stays under 1e-4, the
  picture frozen.
- **jumps a minute:** frames whose motion is over 8 times the median and over 0.004, with no
  cause's edge within 0.1 s: a pop nothing asked for.
- **flicker share:** the frame's mean light's power from 3 to 30 Hz over all its power above
  the lowest bin (Welch, 2 s Hann windows); high is a flicker, not a swell.
- **follows lag and margin:** the music's onset curve (the positive rises of the three onset
  groups, summed) against the motion curve, Pearson correlation over lags of ±250 ms; the lag
  is the peak's, the margin its r less the same against the next track's onsets, the null. Also
  printed: the share of onsets with a motion peak within 50 ms, and of motion peaks (a local
  maximum over ±50 ms above 1.2 times the mean of the 0.5 s around it) on an onset.
- **gpu ms mean** and **worst:** above; the band is the 120 Hz frame, 8.33 ms.
- **The descriptors**, on the reduced frame: colorfulness (Hasler and Süsstrunk, on 0–255
  sRGB-curve values), the entropy of L*'s 256-bin histogram, the edge share (a central
  difference of L* of 0.05 or more), RMS contrast (L*'s standard deviation), the dark share
  (L* under 0.1), the mirror r (the frame against itself flipped left to right) and the light's
  offset (the luminance centroid's distance from the center, in frame heights). A track's
  vector is the mean of its frames'; the distance between two tracks is Euclidean over the
  descriptors scaled by their spread across tracks, and the report names each track's nearest
  and the least pair, since a corpus whose tracks all look alike fails the rounds' aim.
- **seconds to form** stays a gap for 99u's Legibility: it needs to know what shape was meant.

The bands guard against collapse (a black, white or frozen picture, a haze, a strobe) and are
first guesses for the rounds; the descriptors are banded only that loosely.

### Flashes and their causes

The owner: "i don't care about WCAG flash safety… what i want to avoid is unintentional strobing
and flickering. if a flash is intentional that is OK". So a flash is found as WCAG counts one,
per grid cell a pair of opposing changes of 0.10 or more in relative luminance with the darker
side under 0.8 within 0.5 s, and a frame with 3% of cells or more flashing within one frame of
it (bright and dark counted apart) is one flash with its box, swing and share, but it fails
only if nothing meant it.

A flash is matched to a cause that is **near in time and plausibly of its size**. Near alone
won't do: the shock fires about 8.5 times a second on a hard track, and the strobe is asked
for about 99.8% of a hard track's time, so either would excuse every flash. The rules:

| Cause | Window around the flash's peak | Size |
|---|---|---|
| camera cut, burst, comet, planned event, phrase | from a frame before its start to 0.25, 1.5, 1.5, 1.0, 0.5 s after | any |
| light state | its span, 0.125 s before to 0.15 s after | any |
| macro-event or takeover | 0.25 s before to 1 s after its arrival or its leaving, not its span | any |
| hit, shock, accent | a frame before to 0.15 s after | share up to 0.1 + kick weight, 0.15, 0.3; each covers one flash |
| strobe | while on | a flash of share 0.25 or more on an unconsumed hit or accent ("strobe on hit") |
| pump | a frame before a tick of the locked beat clock to 0.3 s after | any |

A look covers nothing: its change is a form, not a flash. A cause that covers any number is
preferred over one that covers one. Three or more uncaused flashes within 1 s is an uncaused
run, the strobing the owner means, and fails the track.

Amended in quality round 1. **The beat pump** is a cause: the renderer multiplies the
particles' brightness by 1 + beat pulse × kick hardness × the director's kick × the look's
strobe × the low orb's eased onset, which is the beat clock's own pulse once the clock is
locked. Each tick of the locked clock while that depth is 0.1 or more is a `pump` cause, its
depth in the detail; it covers the flash of light on the tick and of the fall after it. Round 0
counted these as uncaused (track 10 at 5:04–6:01, 35–50% of the frame every beat). The pump is
preferred last, after any cause that covers many flashes and before an onset, so a flash a cut
or a burst meant is still named for it; nothing without a director cause is excused. The full
run reports **pump flashes a minute** and **pump flash share**, their mean share of the frame,
banded at a quarter. **Timer flashes:** uncaused flashes, 4 or more each the same 0.2–4 s after
the last within 2 frames, as on a fixed timer (round 1's clip marks: 12, 14 and 16 s of track
10's clip), are counted apart, banded at none, and stay uncaused.

### Clips

The owner, on VideoToolbox: "yes, we want the option for hdr video, too". Every window is
written twice from the same frame: `FlockRenderer.secondTone` re-runs the tone pass at another
headroom into a second target, so the two formats differ only in their tone and encoding.

- **SDR:** H.264, BT.709, the tone at headroom 1, P3 to 709, clipped, gamma 1/1.961, BGRA.
- **HDR:** HEVC Main10, HLG, BT.2020, the tone at headroom 3.78, so the SDR white sits at HLG's
  reference white (0.2647 of scene light, 203 nits on a 1,000-nit display); P3 to 2020, the HLG
  curve, Y'CbCr 4:2:0 at video range, 10 bits.
- Both conversions are our own shaders, writing into the pool's pixel buffers through a
  `CVMetalTextureCache`, never `getBytes`. The audio is the window's, decoded with the app's
  decoder, AAC at 256 kbit/s, handed to the writer whole and fed whenever it waits, since
  AVAssetWriter holds video back for audio past it.

Clips hold music, so they stay on this Mac, in
`~/Library/Application Support/MusicPlayerDev/visualizer-clips/`, outside the repository and
every watched folder.

### The second lane and the controls

`./scripts/visualizer-corpus remote <host> sheets|full <id…>` copies each track's cached
features, map and identity (`RenderLane`; title, artist, genre and styles, which make its seed)
to the other Mac through `scripts/remote --send`, renders there, and copies the results back.
No music goes: the clips, which need the audio, stay here, and `scripts/remote` refuses a music
file in what it sends.

A sheets baseline also writes the judge's controls: for each critic's still, the same picture
from the run repeated, the same moment with the second seed, and the still with a planted
defect (a soft white blob over about a tenth of the frame), listed in `controls/pairs.tsv`. A
round shows them to its judges among the real pairs: a judge that tells a same pair apart, or
misses the blob, isn't read.

### Before and after

A round renders its before with `sheets` (or `full`) on the old build and keeps the results
folder; its after runs on the new build with `VISUALIZER_CORPUS_MOMENTS` set to the before's
folder, so the stills are of the same moments, and the same seed, which comes from the track.
The before's `moments.tsv` holds the looks its render drew, so the after draws those times; a
look still's label there is the look the after's render drew. `VISUALIZER_CORPUS_LOOKS=own`
with `VISUALIZER_CORPUS_MOMENTS` takes only the folder's bursts, stretches and windows and the
render's own looks, for a fresh before beside an older run.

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

The renders, on the same Mac, after the perf lane's 3D grids and species target landed:

- **Sheets:** the 21 tracks, 3 h 1 min of music, in 17.6 min (about a tenth of real time;
  the 48-minute track takes 187 s), 351 stills. A sheets baseline is three of these, 85 min.
  Resident memory peaks at 720 MB.
- **Full:** 8 tracks, 72 min of music, in 26 min (about 0.36 of real time, 0.27–0.58 by the
  track). Memory peaks at 355 MB. GPU time per frame at 2 million averages 4.6–9.2 ms; the
  worst frames, 15–52 ms, came while another agent's GPU tests ran beside the renders, so read
  the worst with care.
- **Clips:** 11 windows of 12–24 s in both formats, 2.6 GB, in 22 min, mostly spent stepping
  up to each window (8.6 min to reach 46 min into the longest track).
- **The noise floor, sheets:** unlike the timeline, a render isn't deterministic: the splat's
  atomics and the director hearing the GPU's counts make the same build differ a little run to
  run (largest: colorfulness 0.78, entropy 0.49 bits, lit share 0.037, white share 0.008).
  With a second seed the largest spreads are colorfulness 15, entropy 1.7 bits, lit share 0.20,
  dark share 0.26, mirror r 0.41, focus 0.20; the medians are about a third of those.
- **The noise floor, full,** on two tracks (05 and 06, 20 min for the three runs): the same
  build moves little (uncaused flashes 0.43 a minute, flashes 1.5 a minute, GPU mean 0.26 ms,
  worst 3.4 ms); a second seed moves flashes by 19 a minute, uncaused flashes by 3.3 a minute
  and one uncaused run, follows r by 0.08, lit share by 0.13, mirror r by 0.43.
- **The first picture baseline** has white share out of band on 15 of 21 tracks at the
  sheets' depth (a near-white sparkle in the haze looks) and edge share on the drone and
  ambient tracks. In the full runs every track but the drone one has uncaused flash runs.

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
- A change to the analysis or the decoder rebuilds every cache on the next run, and a worktree
  back on sources it ran before finds its caches, unless four newer ones replaced them.
- The second half adds its figures as cases of `Scorecard.Figure` with definitions on the
  picture's side, merged into the same row, and reads `causes.tsv` and `moments.tsv` with
  `CauseLog.parse` and `FlaggedMoments.parse`.
- Nothing is written in the library; the copies are read only; no music file is in the
  repository or goes to another Mac.
