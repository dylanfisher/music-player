# 0249. The song's map

- **Date:** 2026-12-08
- **Status:** accepted

## Context

The owner, on 2026-12-08: the visualizer should look far ahead and judge the whole song, so it
can plan a look for each section, the largest burst for the largest drop, no burst for a change
that goes nowhere, and a calm track slow from its start. The live director (ADR 0246, 0247)
knows only what it has heard: its intensity range, its calm and its tempo take tens of seconds
to settle. Phase 99i reads the whole file once more when a track starts and keeps a map of it.
This record covers the Core half, the map and how it is made and kept, and the director half,
which plans from it.

## Decision

**What the map holds** (`SongMap`, in `Analysis`, `Sendable` and `Codable`): at 10 frames a
second over the whole track, the intensity, the level, the low bands' mean and the onsets a
second, each in 8 bits (about 24 kB for ten minutes, 860 kB for six hours, the most it
accepts); a `BeatGrid` (first beat, beat length, count, confidence) or none; the
`SongSection`s; and a `SongCharacter`.

**The same scales as the live director.** The map runs the live analyzer itself
(`LiveAnalyzer`, ADR 0243) over the file, one hop at a time, after the tap's own mono mix and
decimation (`TapDecimator`, now `package`), so its bands, level and onsets are the live ones at
any rate. The level and low bands are averaged over each tenth; the onset rate counts all three
groups' onsets over 3 s. The intensity is the live mix (0.35 level, 0.3 low bands, 0.35 onset
density, `IntensityMix`, the one definition the live `Intensity` imports too) over 3 s, scaled between the track's range and capped by the absolute
mix as `Intensity.scaled` does, but the range is the whole track's: its bottom is the 5th
percentile of the heard frames, so a fade in or out isn't the range (with the true minimum,
the outro of a hard techno track left everything else at 0.98).

**The beat** is found in the low group's spectral flux, one value a hop, not in the live low
onsets: under a hard kick a bass line fires those between the beats, and their adaptive
threshold can miss the kick (a hard techno reference gave 8 low onsets a second and no
pattern). The flux's peaks (the largest within half the shortest beat, over 0.2 and twice the
mean of 4 s around it) are judged in 8 s windows at every tempo from 70 to 180 BPM in quarter
steps, each window scoring the geometric mean of the share of its beats with a peak and the
share of its peaks on a beat, so neither a slow grid that random peaks fill nor a fast one
with empty beats wins. The best tempo is then judged against its half and double: the double replaces it if it
scores 85% of it and the peaks between the best's beats are 85% as many and 0.6 times as
strong as those on them (a bass note between kicks fills the double's beats without being a
beat), and the half replaces it if it scores 60% and those peaks are not; a tempo outside
90 to 140 BPM gives way to its half or double inside it at 90%. The phase comes from a window
of at least 8 peaks. The tempo is then fitted
by least squares to the peaks on its beat, taken outward from the best window so the tempo's
error never adds up to a beat. Confidence is the share of peaks on a beat or a quarter of one
above chance (0.48); under 0.3, or under 16 peaks on the beat, there is no grid. One tempo per
track: music that drifts or changes tempo gets none.

**Sections** are found where the frames' profiles (16 bands, and onset density at half the
weight) averaged over 6 s before and after differ most, at least 0.05 and half the 95th
percentile of those changes, 8 s apart at least, snapped to the nearest beat. That threshold
is relative to the track's own noise, so a pad that only wanders gave 35 and 57 sections in
two ambient references; neighboring sections are then merged, the most alike pair first, while
their mean intensities differ by under 0.1 or their profiles are within 0.01 (RMS), and in a
calm track (0.6 or more) a part under 25 s, but not an intro or outro, joins the neighbor
it is likelier to belong to. The references come out at 4 to 11 sections. A kind comes
from the intensity: the first part quieter than the next is the **intro**, the last quieter
than the one before the **outro**; a part rising 0.2 across itself into a more intense one is
a **build**; a part well under the one before it (0.15), with something well over it later,
is a **breakdown**, which can span parts; a **drop** rises at least 0.4 from the quietest
point since the music was last nearly as intense, jumps 0.2 from the end of the part before,
is at least 0.5 intense and has a hit a second; the rest is **main**. Drops are ranked by that
rise. A section that is no drop but rises as far into a part at least 0.5 intense and 0.2
above the track's median intensity has an **arrival rank** by its rise, 1 the largest: a calm
track has no drops, and its swells are what the director marks. A drop has no arrival rank. A part whose mean profile is within 0.02 (RMS) of an earlier, non-adjacent one is a
return of it (`returnOf`), whatever its kind, since a second drop is both.

**Hits, not onsets, for the character.** A loud ambient track fires 10 live onsets a second on
its texture's flicker, and a drone's beating fires hard low ones. A hit is a mid or high onset
with a flux of 0.5 or more: hard techno has about 4 a second, the ambient references under 1.
The character, 0 to 1 each: **calm** (0.4 sparse hits, 0.35 no beat, 0.1 a low level, 0.15
little bass, on `Calm`'s level and bass scales), **hardness** (0.3 low bands and 0.5 hits in
the intense parts, 0.2 the beat), **drops** (the largest drop's rise, 0.15 to 0.5) and
**pace** (the tempo, weighted by the beat's confidence, and the hits a second). A track with
calm 0.6 or more has no drops: its rises are swells.

**How it is made and kept.** `SongMapper.map(of:progress:)` reads the store first, else decodes
the file on `FileAnalyzer`'s path (`FileDecoder`, float client format) on a detached task at
utility priority, cancelled with the task that awaits it, and stores the result. DSD, a
non-finite sample or a file with no audio throws; nothing is stored then. `SongMapStore` keeps
maps in a `CacheFolder` named by a hash of the path and the file's stamp, as
`SpectrogramStore` does (ADR 0115): a changed file is mapped again, bytes that don't decode
(strict keys at every level, frame counts that match the length, sections that cover the track
in order, drop ranks 1 to n) are discarded and logged, and it trims itself past 200 MB (20 MB
until 2026-12-11, when the owner raised it).

**Cost** (M1 Max, release): a 10-minute 16/44.1 FLAC 1.1 s, a 10-minute 24/96 one 3.2 s, the
same on the slow simulated NAS 7.8 s, each adding under 10 MB at its peak; the owner's
references, from the page cache, 0.8 to 2.6 s for 7 to 22 minutes and 4.6 s for a 48-minute
48 kHz FLAC, 7.6 MB at the peak. Most of the 24/96 time is AudioToolbox decoding full-band
noise; the map's own work is under a second, so nothing was decimated before the decode.

**Time.** Every time in the map is the time of the audio it describes. A frame holds the
windows centered in it (the window's end less half its length); a beat is stamped a quarter of
a window before the end of the window whose flux peaks, where a click is when the Hann window
rises fastest, which lands a kick within a millisecond. A map of a file that decodes to under
98% of the length its decoder states isn't kept (`AnalysisError.shortRead`); a value that
isn't a number can't be packed (a precondition failure), and `frame(at:)` answers the first
frame for a time that isn't a number, since the draw path reads it.

## The director half

**The hand-over.** The App tier makes one `SongMapper` over a `SongMapStore` in the Caches
folder (`Song Maps`, beside `Spectrograms`) and hands the visualizer a `SongSource`: a closure
that maps a path, logging any failure but a cancellation before rethrowing it, and one that
asks the engine for the played position. The visualizer reads no file. While its window is
open, `SongFollower` starts the map of each track it hears of (by the path the track carries)
in a task cancelled when the track changes, drops a map that comes back for a track no longer
playing, and writes a failure to the director's log. It asks for the position four times a
second and runs it on at the frame clock's pace between reports while the reports move, at
most a second past the last; two equal reports are a pause and hold it.

**What the map decides and what stays live.** With a map, a position, and the panel's Plan
from the Song's Map switch on (the default), the director plans; otherwise it is the live
director of ADR 0247 and 0248, unchanged, and the log says when it switches between the two.
The map decides:

- The character. `TrackCharacter` eases over 2 s to three quarters the map's measured
  character and a quarter the tags' prior (the map's alone with no tag), and the sound no
  longer moves it. The map is measured over the whole track; tags are often missing or wrong,
  but they say something the sound can't, such as a dubstep track's taste for drops.
- The intensity's range. The live `Intensity` scales its own mix on the map's whole-track
  range (`SongMap.mixRange`, from the same `IntensityMix`), so a quiet intro of a loud track
  reads quiet from its first second. The shown values ease to the new range over the 2 s a
  track change takes.
- The beat, where the map has a grid: `BeatClock.follow` sets the count and phase from the
  played position, locked from the first beat. The count is offset so the largest event's
  beat starts a phrase. The kick drawn on the beat still needs a live low onset in the last
  two beats, so none is drawn in a breakdown.
- The events. Each drop bursts on its first beat (the grid's beat nearest its section's
  start), the largest drop at the full size and the others at 0.6, after the flock gathers,
  dims and slows over the `planLead` beats before it (8; seconds with no grid). Where the
  tags name a family whose drops prior is 0.6 or more (dubstep, trance, drum and bass) the
  preparation is twice as long, the burst 1.4 times larger and the cut to the new look a beat
  long. A track with no drops swells instead at its two largest arrivals: the field widens,
  brightens by up to 0.8 stops and speeds up by up to half a stop, rising over a second and
  fading over six, with no burst. The log notes each event's preparation as it starts ("drop
  #1 in 8 beats").
- The looks. A burst leaves its section in a new formation and palette, a takeover for the
  largest drop. Otherwise a look changes where a section starts, and within a section on a
  phrase's downbeat once 120 s down to 30 s have passed, by the pace (hard music changes one
  axis there, the rest its formation); a calm track's never changes within a section. The
  live director's 64-beat and phrase cuts don't run.
- The arc. Before the section of the largest event no pick is a takeover and the kick is held
  to 0.8 of its weight. Over a faded ending (an outro whose last 3 s are under half the part
  before it) the top speed falls by up to half, the light by up to a stop and the field
  widens; a track that ends on a cut has no outro and doesn't wind down.

The live analysis still decides everything moment to moment: the drive, the kick's weight,
the phrase events, comets, bar accents and the unclump rule.

**Planned and live bursts.** With a plan, a live burst (a drop cue or the kick back after a
lull) fires only where the map vouches for it: the track has drops, the section is a drop or
main part of intensity 0.6 or more, and no planned event is within 32 beats (seconds with no
grid). So a planned drop's own return, heard live a moment later, is not a second burst, and
a track with no drops never bursts.

**Seeking and a late map.** The plan reads the map at the played position each frame. A
position that moves more than half a second off the step's time is a seek: nothing fires on
that step, the preparation's note is armed again, and an event is fired when the position
next plays across it, so a seek back past a drop fires it again once. A map that arrives
mid-song takes its first step as a seek; the character, the range and the preparation ease
in, so no directed value moves faster than the 3 spans a second the director allows itself.

## Alternatives considered

- **A second, coarser analysis at a hop sized for ten frames a second** — rejected: the map's
  values would not be the live ones, and the live analyzer costs well under a second for ten
  minutes.
- **The live low onsets for the beat** — rejected after the hard techno reference: no grid.
- **The track's true minimum and maximum for the range** — rejected after the same reference.
- **The map alone for the character** — rejected: the tags are the only hint of a genre's
  habits the sound can't show over one track, and a quarter's vote keeps that without letting
  a wrong tag decide.
- **Live bursts suppressed entirely under a plan** — rejected: a track with drops can have a
  return the map's sections merge away; the map still vouches for where it may fire.
- **Onsets for calm and hardness** — rejected: the ambient references read as busy.

## Consequences

- Every threshold above was tuned on four of the owner's tracks and on generated audio; the
  tests use only generated audio. `SONG_MAP_FILE=<path> swift test --filter
  aReferenceTrackIsMappedAndDrawn` prints a file's map and draws it under `.build/song-maps`.
- A track whose tempo changes, a DJ mix or a live drummer, gets no grid.
- An ambient track can still get a dozen `main` sections; the director should weigh a
  section by its change of intensity, not its boundary alone.
- The system decoder clamps a truncated WAV's stated length to the bytes left, so the short
  read has no test from a generated file.

## The played position, after the 99i review (99i2)

- **It never steps back between seeks.** The app's reports, four a second, can each be tens
  of milliseconds off; each used to replace the estimate, so a report could step back and a
  planned event or a grid beat just crossed was crossed again. `PlayPosition` now catches up
  with a report near where it has run to by running at most half again faster or slower than
  the clock, and only a report more than 0.3 s off is a seek, jumped to and counted. The plan
  fires an event when the position first passes it since the last seek (a high-water mark),
  and the beat clock begins a beat only for a higher count, or any other after a seek. A
  position that goes back more than 0.5 s, or on more than 2 s, without a counted seek is one
  too; a frame that stalls less than that still fires what it passed.
- **The app says whether playback plays,** with the item and file the position belongs to
  (`PlaybackEngine.playedPosition()`), instead of the visualizer inferring motion from two
  reports: a pause holds the position at once and a seek while paused doesn't run on. The
  playing rate is taken as 1.
- **A position of another file is dropped,** as at a gapless change before the app says the
  next track started; the same file played again is another item, which starts the track over
  in the director, and asks again for a map that failed.
- **Map lead.** The position is what the output has taken, ahead of the sound by the device's
  latency, which the engine doesn't expose without reaching into the device output; a panel
  value, Map Lead, default 0, moves it back. Besides, a low onset within a quarter beat of a
  grid beat nudges the grid's phase a tenth of the gap toward it, up to a quarter beat, past a
  dead band of 0.03 beats, so the grid follows the sound whatever the latency.
- With the grid, a beat shows its kick only if one was heard within 1.25 beats, not 2.
- **A map with no drop vetoes a live burst less.** It may have missed one: a return whose
  fast intensity reaches 0.9, in a part of 0.6 or more, of a track the map doesn't call calm,
  away from every planned event, still bursts. Every live burst the map holds back is logged,
  at most once a burst's spacing.
- The intensity's mix range is worked out where the map is made or decoded, off the main
  thread. A drop on the fourth beat and two drops closer together than the lead were tested and
  each burst once, so nothing changed for them. The scans of the sections and events each frame
  are of a few dozen items at most and stay linear.

## Comets on a section's first phrase (99i2)

The hard reference track still had a dozen comets with its map, then eight: every phrase's
downbeat, in intense music, was a chance of one. With the map, a comet now lands on the first
phrase of an intense section, always, and on no other phrase, whose events are the gentle ones.
The hard track gets three (just after each drop, and at its last section); Breathe, whose
sections the map also gives, gets six, each on a section's first phrase. Without the map
nothing changed.

## The deep map's bars phrase the director (99v-a)

The director's phrase was 16 beats of its own count, from the grid's first beat, offset so the
largest event's beat starts one. It knew neither the deep map's downbeat nor its phrases
(ADR 0274). The 99v-a survey found it 3 bars off the deep phrases on Chubrub (27) and 1 bar
off on One More Time (24), and on the six tracks with sure bars but no felt grid (06, 13, 14,
18, 22, 30) the count was the live clock's. Only 13% of the changes of look landed within a
beat of an 8- or 16-bar phrase.

Now, where the deep map's bars are sure, a phrase is 8 of its bars on the bars' grid, phased
from its first phrase (`SongPlan.Phrases`): its downbeats are the deep phrase's first bar
and every 8 bars from it, of 16 or 32 bars alike, so a dance track's longer phrases are among
them. A phrase begins where the played position crosses one, as a planned event does, so a
seek fires none and a downbeat that falls between the felt grid's beats (on drum and bass,
whose felt grid is half the bars' tempo, a quarter of a felt beat off on 27) fires on its own
frame. Everything that waits for a phrase's downbeat reads it: the phrase's event, a
takeover's end, a look's change within a section and the free flock's band (ADR 0275), the
camera's sequences, the macro-events, the field takeovers and the shapes' retie. A phrase's
length in the clock's beats is what fits in 8 bars, for what counts phrases in beats. The
clock itself still counts the felt grid, or the live onsets where there is none, for the bars'
accents, the beat's kick and the sections of 64 beats; the panel's Phrase Length applies only
where the bars aren't sure.

**Sure** is a meter of 0.5 or more and a downbeat of 0.3 or more. The meter's confidence is a
threshold on power, not a probability (ADR 0274), and reads 0.93 to 1.00 on every corpus track
with bars but PCB's Delay Offset (0.41), so it only keeps out a track with no bar at all; the
downbeat's says where the bar starts, which the phrase needs. On the corpus 6 of the 30 tracks
passed, 6 of the 17 with bars: 06 (0.33), 08 (0.91), 22 (1.00), 23 (0.74), 24 (0.90) and 27
(1.00). The next were 13 (0.25) and 18 (0.20), then 09 (0.15) and 28 (0.14). Since the
downbeat also reads where the bar's content turns (ADR 0274), 9 pass: 06 (0.70), 08 (0.92),
09 (0.80), 14 (0.41), 18 (0.57), 22 (0.75), 24 (0.60), 27 (0.83) and 28 (0.35); 23 (0.11) no
longer does. The figures below are from the six. The gate held up
against the map's own boundaries: on the six that passed, 34% of the first part's section changes
and the deep map's letter changes fall within a beat of the 8-bar phrases and 58% within a bar;
on the ten with a sure meter and an unsure downbeat, 18% and 46%, against 9% and 28% by chance.
Live music, and a map whose bars are unsure or absent, keep the old count to the frame: the
director's log over 27, 06 and 22 with the map withheld is line for line what it was.

On the survey of 2026-12-11 (30 tracks, the six sure ones), the phrase events within a beat
of an 8- or 16-bar phrase went from 12% to 99%, every change of look from 20% to 73% (the free
flock's band, the gathers and the cuts to 100%, the bursts and the section changes keep the
map's own times), and the phrase events from 232 to 132, since most tracks' 16 beats were 4
bars. Over all 30 the looks within a beat of a phrase went from 15% to 29%. Each of the other
24 tracks' logs is line for line what it was.

## Looks wait for the phrase (99v-a)

On sure bars the free flock's band (ADR 0275) changes the look only on a phrase's downbeat.
Its phrases are known, so a stretch due before the next one changes on this one, and the
change two beats before the cap on any beat, kept for a count whose next phrase may run
longer than the last, isn't needed. A stretch whose downbeat change was held (a look not yet
shown long enough, a macro-event or field takeover hiding it) waits at most one phrase past its
cap, then changes on the clock's next beat as before. A calm look's drift waits the same way:
for a phrase's downbeat, at most a phrase past when it fell due. A takeover's gather and a hard
track's cut within a section were already on a phrase's downbeat, so the deep map's phrases
moved them.

A section's look changes at the deep map's change of letter where one, sure from 0.5, lies
within 4 s of the section's start, since the deep boundary is the bar the change falls in
(ADR 0274): it can come up to 4 s before the section, which the plan knows ahead. A section
with none, and every section on bars that aren't sure, changes at its start as before. The
section's start still opens it for everything else: its log line, the camera and the shapes.
Nothing else moves to the phrase: a dynamic contrast's change of look answers the music's
surge where it comes.

On the corpus it changes nothing yet: the six sure tracks' logs are line for line what they
were with the phrases alone. Their free flock's band already changed on the phrases (100%), no
calm track has sure bars, and where a deep change of letter is sure it falls on the first
part's own boundary, since that one kept its place (ADR 0274). The waits are for the tracks to
come; hand-built maps prove each.

## When a drop fires, and which drops take over (99v-a)

**A drop out of a rest fires where the music comes back.** A drop's boundary can fall before
the rest the drop hits out of (ADR 0274): on Chubrub (27) the map's drop starts at 1:07.05 and
the deep map's stop runs from 1:08.8 to 1:11.3, so its burst and takeover landed 4.2 s early,
before the rest and inside the build. Where a stop sure from 0.5 starts within 4 s of a drop's
first beat and ends after it, the drop fires at the stop's end, on the beat of the bars' grid
(or else the felt grid) within a quarter beat of it, else at the end itself. The section still
starts at its boundary, so its preparation runs through the rest, and its look is the drop's.
The stop's end and the letter's confidence became `package` for the plan.

**Only a drop something built up to takes over.** The map reads a hip-hop, rock or jazz
entrance as a drop: Coolio (09) and A Tribe Called Quest (13) after their intros, Black Dog
(11) and So What (15) on tracks with no bars, and each took the picture over. A drop takes over
only where a breakdown or build comes before it, or a rest (a stop at its start, or the map's
rest before it), and on a track whose bar is sure: its meter's confidence from 0.5, not its
downbeat's, since the takeover needs a beat that bars, not where the bar starts. The rest still
burst, at the same size, into a new look whose pick may not be a takeover, and the log says why
("drop #1: no takeover, nothing built up to it"). `SongPlan.BuildUp` keeps what built up and
for how long, and `Director.takeover(for:)` is where a drop's moves will be picked (99v-a's
next part).

On the survey of 2026-12-11, Chubrub's burst and takeover come at 1:11.4, 0.1 s after the deep
map's return at 1:11.3, against 4.2 s before it at the boundary. Of the 24 drops, 7 take over,
against 17: Caspa's two (06, after a 55 s intro and after a main part), Coolio's (09), Black
Dog's first (11), A Tribe Called Quest's (13), So What's (15), two of Higher State's (17, after
a drop and after a main part), Inner City Life's first (18, after a main part) and Quadrant Dub's
(26, after an intro) no longer do. The drops' camera's least distance over two bars, against
the bar before, went from a median 0.44 to 0.76, and the share under 0.6 from 71% to 33%.
Caspa's and Higher State's are drops a listener hears built up to, over a part the first map
calls intro or main: the build-up the rule reads is the map's, and it is the next thing to read
better.

**A drop's own rise counts as a build-up too.** The map's labels are enough but miss drops
built up to inside what it calls an intro or a main part. A drop with no breakdown, build or
rest before it takes over too where its `rise`, its first seconds over the quietest point since
the music was last nearly as intense, is at least 0.75, and it starts at least 6 bars into the
track. The deep map's fake-drop figure, read over the energy and the low bands, is 0 on every
drop in the corpus, so it can't tell them apart; the rise can. Of the 12 drops without a
labelled build-up, Caspa's two, Higher State's three and Inner City Life's two rise 0.77 to
0.93, and 01's first 0.81; Quadrant Dub's kick coming in rises 0.70, Wormhole's (30) drop out
of its intro 0.69 and A Tribe Called Quest's beat 0.64. Coolio's beat rises 0.92, which no
rise separates: it comes 3.9 bars in, and A Tribe Called Quest's 3.3, against 8.9 bars for
the earliest of the rest (01's, at 16.8 s), so 6 bars sits between them. The rise's margin is
narrow, 0.70 to 0.77, and one more track on either side would move it.

On the survey of 2026-12-11, with each drop timed where it fires, 12 of the 24 drops take
over, against 7: Caspa's two, Higher State's at 3:18.8 and 5:46.9, Inner City Life's first,
and Chubrub's, which the survey now judges at its return. Coolio's, A Tribe Called Quest's,
Black Dog's, So What's and Quadrant Dub's still don't. The drops' camera's least distance
over two bars, against the bar before, has a median of 0.71, and 50% go under 0.6.

The survey times a drop where the director fires it (`SongPlan.dropSeconds(of:map:)`), so a
drop out of a rest is judged from the music's return, not its boundary, and Chubrub's is in
its window.

## The deep map on a first play, and the review's fixes (99v-a)

**The deep map reaches the director on a first play.** A stored map arrives whole, but a map
read for the first time arrives in two parts (ADR 0274), and the follower told the director
only of the first, which has no deep map. On a first play none of the above applied: no deep
phrases, no drop at its rest's return, and, worse, with no deep map `takesOver` said no, so the
largest drop lost the takeover it always had. Now the follower hands on the whole map when its
deep map follows, and the director plans again from where the track has played
(`SongPlan.init(map:families:phraseBeats:following:)`): the beat count keeps its offset, so the
clock and anything counted in its beats, the hard cuts' alternation among them, don't jump; a
phrase or event begins where the position next crosses one, none fires for a time already
passed; and a drop fired at its old time doesn't fire again at its new one. A drop not fired
yet takes its new time and its new takeover. "Fired" means the plan's step fired it, not that
the position passed it: a first part that starts playing, or is sought to, between a drop's
boundary and its rest's end fired nothing there, so the deep map's plan fires it at the
rest's end. Before the deep map comes, `map.deep` nil, a drop
keeps the old rule, the largest takes over; a deep map whose bars are missing or whose meter
is unsure still gives no takeover unless the map built up to it.

How much of a first play runs without it: the bench maps a 10-minute 16/44.1 FLAC in 2.35 s
on a Mac17,6 at load 8, of which the deep map is the last 0.17 s, so the first part comes about
2.2 s into the track and the deep map 0.17 s later; a 5-minute track, about half that. The
director has no map at all before the first part, so the deep map's lateness costs a fraction
of a second. The old Mac is not measured; its budget for the deep map is 3 s.

**A drop's rest timing applies on unsure bars too.** `dropSeconds(of:map:)` reads the deep
map's stop, which needs no bar, and its return snaps to the bars' grid where there is one, else
the felt grid. That is intended: a stop sure from 0.5 is where the music comes back, whether or
not the bar's start is known.

**A drop after a long silent rest waits for the music.** The stop's end snaps up to a quarter
beat early, 2 s of quiet (on the level smoothed over 0.3 s) makes the director idle, and a
planned event fired only when it wasn't. A 2.5 s rest burst into the silence, at a fast
intensity of 0.00, and one of about 2.7 s or more lost its drop. A drop timed from a rest now waits, where
the level since it was announced fell silent, until the level rises over its quietest by the
silent level, or a beat past its time, then fires; a stop the map reads over a held sound fires
on time. Its section opens for the camera with the drop, not at the boundary, so the camera
doesn't turn in the silence.

**The plan's beat count reads the panel's phrase.** After a step on sure bars the director's
phrase length is the 8 bars' length in beats, and a restart or the director's switch made the
plan from that, giving a restarted sure track another beat offset than its first play. The
panel's length is kept apart and the plan reads it.

**The rise rule is fitted to this corpus.** Its 0.75 sits between the dub's kick coming in at
0.70 and the least of the drops a listener hears built up to at 0.77, and its 6 bars between
Coolio's 3.9 bars and 01's 8.9. Both margins are narrow, and a track on either side would move
them. A riser, roll or filter sweep the deep map finds ending just before a drop is the better
evidence to try next.

## A drop's move (99v-a)

Every drop that took over had played the same move: the takeover spread the flock whole and
the camera went to 0.35 of its distance for 16 beats or more, up to 30 s. The owner saw a field
of pixels that lingered, on every drop. A drop that takes over (`SongPlan.takesOver`) now gets
one of three moves (`DropMoves`), on top of its burst and its new look:

- **Zoom.** The takeover as before, but it gathers back on the beat 2 beats after the drop,
  over the 2-beat gather, so it is gone a bar after it, not on a phrase 16 or more beats on.
  At first it gathered 6 beats after, gone 2 bars after, and the field of pixels still showed
  for 6 beats. A takeover a live burst brings keeps the old end; only the drop's is bounded.
- **Compress.** A macro-event's sphere or block, drawn per drop from the drop moves' stream,
  gathered over 1 beat instead of 8, held to 2 bars, then let go, with no takeover, so the
  camera stays where it was. These two read as one dense mass; the daughter spheres need more
  than 2 bars to divide and the lattice reads as spread. It lets go with no burst of its own:
  the drop has had one, and two bursts 2 bars apart read as two drops. It gathers from the pull
  there is, through the inverse smoothstep, so a drop firing late out of a rest, its sequence
  in its let-go fade, goes on with no dip or jump. Its release spends none of the macro-events'
  128-beat rest, about 55 s at 140 BPM, which could cancel the gather into the next drop. The
  bar accents, which a macro-event holds back, come through its hold, the drop's hardest bars;
  its phrase events and new looks still wait.
- **Cut.** The look changes on the drop's frame, not over its ease, to one of the tight looks:
  sphere, torus knot, cells or shells, whose `LookShape` spread is 0.3 or less and which read
  as a form, not a diagram. No takeover. Mirror and cymatics are tight too, but their symmetric
  figures read as drawn, which the owner's taste rules out.

The pick is weighted: a lesser drop's zoom weighs half, a compression out of a look spread 0.5
or more weighs 1.5 and none while a field takeover holds the flock, the next drop comes within
3 bars or a macro-event is gathering into the drop, and a cut out of a look already tight
weighs half. A compression on a gathered macro-event held its sphere 2 bars more where it had
burst open on the drop, which muted the drop; that burst is a strong move of its own. No move comes twice running.
The design's other rule, no move over half of a track's drops, isn't needed with three moves
and that one.

The picks come from a seeded stream of their own, not the director's, so the director's other
draws are the same as without it and a restart with the same seed plays the same moves. A
drop's move is kept by its section, as `firedBefore` keeps its firing: a plan made again
mid-track, or a drop that fires late out of a rest, plays the move it was given.

A drop nothing built up to, or on bars that aren't sure, still gets no move and a look that
isn't a takeover. Before the deep map comes every drop takes over, so every drop gets a move.
A lesser drop used to take over by the look's own chance; now it gets a move like the largest.

**A compression or a cut keeps the camera outside the flock.** The first survey of 06, 17, 24
and 27 with the moves still had the camera at under 0.6 of its distance after 3 of the 5 drops
with no takeover: the drop's new look had picked the inside camera, or the tunnel, which is
flown through. Their new look now never picks either, and a look already inside leaves it. The
median least distance after those drops went from 0.56 of the bar before's to 0.99. After a
zoom, the gather's look is one that fills the frame (`Formation.framing`), as before, so the
camera can stay close on its form for a phrase: a form, not the even field.

The camera cut on the drop's frame, the strand count's jump, tracers past the boundary, the
fast morph and squash and bounce are later moves.

## The drop moves' third round (99v-a)

Stills at a beat and two bars after each drop on 06 and 17 showed the compression's sphere as a
small block alone on black two bars on, and the zoom landing on a faint ring or a grey sheet. The
owner wants the drop to come back to something dense and hard.

- **The compression frames the gathered mass, big and off center.** While the sphere's pull
  gathers and holds, the renderer frames the mass on the flock's reach as the GPU measures it,
  eased over 0.03 s (since 2026-12-23 over 0.05 s as it gathers and then 0.4 s, since each kick
  pumped the camera), so that it takes 1.15 of the frame's half height (`CameraFloor.framed`):
  the top and bottom cut it, its limb and spikes show at the sides. The GPU counts the reach
  about twice a second, and on every frame while a compression is framed
  (`CameraFloor.counts`); a count costs 0.006 to 0.012 ms of GPU time at 500,000 and 2 million
  particles. Counted twice a second and eased over 0.2 s, the camera framed the still-spread
  flock through the gather's beat, and the mass came to the frame's height 1 to 1.6 s after the
  drop. Leading the reach toward the gathered sphere's as the pull rose put the camera inside
  the flock, which gathers behind the pull: the stills at half a beat to two beats were even
  grain. The mass's center sits off the frame's, by 0.12 to 0.25 of its half width either
  side, drawn per drop (`DropMoves.drawAim`). Once it lets go, the camera eases back with a
  time constant of one beat; a new track mid-hold eases it out the same way, as the pull does.
  The director raises the look's `within` by the pull (`CameraFloor.outside`), so the floor
  and the body's aim give way and the compression's own aim places the mass. The floor frames
  the reach eased over 1.5 s, at 0.9 of the half height on music that isn't calm, so kept, it
  held the camera back to the spread flock's: a first version, whose test measured the
  distance before the floor, rendered the hold as a ball under half the frame's height on
  black. A second framed the nominal sphere at 1.2 of a 16:9 frame's half width, so the
  camera stood inside the mass: an even mass read as the field of grain the owner objects to.
  A third raised the mass's light 1.6 times, for the frame it covers; the light ceiling came
  down 1.25 stops in 06's hold and was still 0.5 stops down four seconds after the release,
  so the raise is gone. While it is compressed, the look's shapes and a field form's
  treatment give way: a shape lights the particles it holds, and a field form those it
  doesn't, for a share of the flock spread over it, and the sphere holds all of it; on a
  galaxy and a torus the mass drew dim and dark red two bars on. They come back as the flock
  bursts out into them. The block is gone: its even grid read as drawn. A drop of another
  move inside the hold, as a plan made again mid-track can bring, lets it go.
- **The zoom is the rare move and lands dense.** Its weight is half the others' (a quarter for
  a lesser drop), and its gather after the bar picks one of the cut's dense looks, not the
  looks that fill the frame, of which the field, sheets, rings and mirror are spread.
- **The cut leaves out the sphere.** A field form draws the flock off its guide at 8% of
  its light; two of two cuts to it showed a few sparse grains two bars on.

Stills of the three compressions (06 at 3:12, 17 at 0:30 and 5:47) chose the fill: at 1.0
the mass sat whole in the frame, a large ball; at 1.3 the frame cut 17's rays short and 06's
even mass filled more of it; 1.15 keeps the rays' tips and the limb. Mid-hold, 17 at 0:30 is
a star of rays and then a dense field of streaks and sparks, cut by the top and bottom; 17 at
5:47 a grey mass of soft blobs at four beats, still dim, and bright blue filaments at seven;
06 a large, even pink mass with a seam across it, crisp grain with no form. More light
doesn't fill that: per lit pixel the hold is darker than the small ball's was, whose
particles overlapped. Without the raise the ceiling still comes down in the hold where white
spikes on a bar's accent, to 0.47 on 06 and 0.51 on 17 at 0:30, and on all three it is
0.4 to 0.75 four seconds after the release, as trails the drop lit fade and give back the
stops they held. 06's director counts its beat at about half a second, slower than the map's
0.43, so its hold runs about 4 s and ends near 196.7 s; a beat after it, the next look
shows as a small ball on black.

The zoom's first beat is still the field of streaks: its takeover spreads the flock whole in
the renderer, and nothing the director sends makes it dense there.

**Built and left out: the morph and the strands.** A morph eased the look over a beat to
another field form (helix, galaxy, sphere, torus) with the camera kept; the strands added two to
a helix's strand count over a beat, held two bars and eased back over four. Rendered on 06 and
17, two morphs to a helix and one helix's strands read near black by two bars on, for the same
reason as the sphere: a field form draws the flock it doesn't hold at `organicFreeLight`, 0.08,
a shader constant. Both need that light raised on a drop, a uniform the director could set, and
the strands need a helix on screen at a drop, which none of the three tracks has. **Tracers past
the boundary** need the shader too: the tracers are a palette's share of particles by their own
number, and nothing in the steering knows which they are. It would need the tracer share's test
in the steering and an outward push, or a looser bound, for those particles, scaled by a uniform
the drop raises for two bars.

## More ways a drop can hit (99v-a, drop moves' second slice)

The owner: "when a drop hits, it seems like right now the only thing (or the main thing) is the
super dramatic zoom in. we should have other big and dramatic emergent behaviors happen so it
always feels unique and fresh". Two moves join the draw, both the flock's own motion through
the macro-event's pull (`macroTarget`), not the camera's:

- **Shatter.** The flock is thrown into 7 to 13 clumps, drawn per drop, along ways spread over
  the sphere, each as far out as its own number says (0.47 to 0.85 world units); they fly apart
  over half a beat, are held apart to the beat and slammed back into one dense mass by beat 1.75,
  which is held to the bar's end and let go with no burst. On 06 and 17 the clumps show at a
  beat, the mass at two, both cut by the frame's edges.
- **Bands.** The flock is packed into a ball of bands, tilted 0.2 to 0.7 rad off upright per
  drop, whose count jumps on each beat, 2, 3, 5 and 8, held two bars like a compression; each
  jump moves most particles to another band. The bands are hollow belts with black between
  them (the owner's "multiple bands within the sphere"). Seen along their axis they read as a
  ring or a donut rather than as bands.

Both pull with a **snap**: while it is 1 the macro spring is four times stiffer and its damping
ratio falls from 0.71 to about 0.32, so the flock is in place inside a beat and overshoots by
about a third, ringing down over a second, and its top speed is three times the macro-event's.
The snap is a uniform (`macroAt.w`); at 0, as every macro-event that isn't a drop's has it, the
steering is as before.

Each holds the flock as the compression does, so it shares its rules: none while a field
takeover holds the flock, the next drop is within its room, or a macro-event gathers into the
drop; the camera frames the mass on its measured reach, the floor and the body's split give
way, and the look's shapes give way to it; no light is raised. A seek ends it over the
macro-event's abort, as it ends a compression. Each weighs 1, as a cut out of a spread look
does, so with five moves no one is drawn more than a third of the time out of a spread look.
The new kinds are a drop's only: a macro-event of its own still picks among the first four.

**The zoom is dense from the drop.** It opens on the sphere snapped shut over a quarter beat,
the camera closing in on it as on a compression's, held two beats; only then, as the sphere
bursts, does the takeover come in, and it gathers onto a dense look a bar later. A first
version took the takeover on the drop as before: its look's spread of 1 loosened the held
sphere into an even grain at one and two beats on four of six drops, and gating the spread,
the scatter and the takeover's sprites by the hold in the renderer changed nothing visible,
so the look waits instead. The zoom weighs none while a field takeover holds the flock or a
macro-event gathers into the drop, where its sphere can't snap shut and it was the old field
of grain (06 at 0:55); with every other move unable to run, the cut comes again.

**A drop that holds a mass doesn't pick the tracer palette.** On 17 at 3:19 the held mass
read as a dim grey haze a beat on: not the light ceiling (its picture factor stayed 1.0) nor
the camera (it framed the measured reach at 1.15, outside the mass), but the new look's
tracer palette, whose grey majority buries its few lit tracers in a dense mass. The bright
first half beat was the burst's hit light. A compression's, shatter's, bands' or zoom's new
look now leaves the tracer palette out.

The cost per particle: nothing when no macro-event is up (the pull's branch is on its weight);
with one up, about 7 more operations for the snap, and in the target about 20 for a shatter's
clump and 22 for a band (a square root, sines and cosines). No new pass.

The director's survey of the 30 corpus tracks, with no GPU, drew on 24 drops: no move 7 (a
drop nothing built up to), cut 5, compression 4, shatter 4, bands 2, zoom 2, and no move twice
running. Of the 17 drops with a move, none is drawn more than 29% of the time (before the zoom's gate
on a field takeover and a gathering macro-event). Stills of each
move forced on the six drops of 06 and 17 are made by `DropStills`
(`VISUALIZER_DROP_STILLS=<folder> VISUALIZER_DROP_MOVE=<move or drawn>`), which plays every
drop with the move through `DropMoves.forced`, nil in the app.

## Builds, stops and fake drops (99v-a, slice 5)

Every drop the map found was played as real, and nothing answered what came before one. The
deep map now reads each drop of the map's own sections (`DeepMap.drops`, a `DropReading` by
section, in its own property so another slice's additions to the map rebase apart; the
analysis revision is 3):

- **A fake.** From the build's last two bars to the hit's first half bar, the energy (level and
  low bands), the low bands and the onsets a second each rise; a measure that rose at least
  0.06 on the level's scale (1 onset a second for the onsets) is read for how much of its rise
  it keeps from one bar to two bars past the hit. Keeping 60% or more is a real drop, 10% or
  less a sure fake, linear between, on the mean of the measures that rose. A fake no real drop
  follows within 8 bars (the energy back within 30% of the rise of the hit's) is 0.7 as sure.
  The hit is where the music comes back after the drop's stop. This is the drop "checked
  against what follows it" of 99v0c's tension; the older readings stay as they were: the
  section reading's `fakeDrop` (no louder than its build) and the `fakeDrop` moment (a jump
  that falls back), which nothing plays from.
- **A build.** The risers, rolls and filter sweeps that end within two bars of the build's end
  (the stop's start, else the hit), and those ending within two bars of the start of one of
  them, no further back than 16 bars or the last drop's hit. It starts at the earliest; its
  tension is 1 − Π(1 − share) over the kinds present, each kind's share 0.4 to 0.8 by its
  surest moment. With none, a build part of the map before the drop is a build of tension
  0.35 from its start.
- **A stop.** The deep map's rest the drop hits out of (`DeepMap.rest(at:)`, moved from
  `SongPlan` so both read one rule), else a gap just before the hit, ending within a quarter
  beat of it, whose low bands stay 6 dB under the hit's and either its low bands or its level
  6 dB under the bar before it: near silence, or the bass out. Half a beat to two bars; longer
  is a build without its bass. Its start and its length in beats.

**A fake fires nothing.** A drop read as a fake, sure from 0.5, leaves the plan's events for
`SongPlan.fakes`: no burst, look, move, kick or preparation, nothing gathers into it, it is not
the next drop for a move's room, its part is read as the build it pulls back into, and its
section start keeps the look. The real drop after it builds up from what came before the fake.
Each drop's move is now drawn from the track's seed and its section (`DropMoves.draw`), not
from one stream in the order drops fire, so a fake, a drop a seek passed or a plan made again
moves no other drop's draw; the picks for a seed differ from before this slice once. The
earlier design gave a fake a half-size move that reverts within a bar; the brief for this
slice asked for none.

**The build and the stop on the flock** (`DropLeadIn`), from the played position alone, so a
seek shows the state there within a beat. Over a build the weight rises as the square root of
its progress to 0.5 + 0.5 × tension: the swarm's noise falls by up to 0.9 and its alignment
rises up to 7 times, the streaks lengthen up to 4 times and the top speed rises up to 1.6 times.
A stop is a held breath: eased in over a quarter of it, the swarm's noise falls by 0.9 and the
streaks by 0.7. Neither changes the flock's size, its speeds or the camera, and both let go
over a tenth of a beat at the hit. The first version also condensed the stop (spread 0.7,
attraction 1.5 times, the camera 0.2 nearer), cut its speeds by 0.85 and tightened the build:
on 06 at 3:12 the drop's compression then landed as a small ball half a beat and two beats on
where without it the flock filled the frame. Taking out the condensing and the camera alone
left it as small, with the director's lead-in already gone at the hit; taking out the speed cut
too made it land as large as without the lead-in (stills in `.build/builds/round3/`). Cutting a
stop's speeds made the compression that followed land small. On 17 at 2:48 and 30 at 1:30 the
build does not read on stills, with nothing holding the flock: noise, alignment and streaks
don't show in those looks, and it wants a different lever in a later look slice. Both act after the pacing and before the
drop's move, times one less the share a takeover, a macro-event, a field or a drop's move
holds; no light is raised. Their strengths are fixed, as the build's gather and slow are
(`Director.buildGather`): they shape one moment the music names, and a value that wandered
would blur it; no panel row.

The director's survey of the 30 corpus tracks read 21 of the 24 drops (11's two and 15's have
no grid, so no reading). **No drop is read as a fake.** The survey's first pass read
Chubrub's drop at 1:11 (27) as a sure fake: its mastered build is as loud as its drop, so only
the onsets rose into the hit, with the roll that ends the build; a drop is now read only where
its energy or low bands rise, which leaves every other reading as it was. The four drops the
earlier survey called false are entrances, not fakes: 09 (0:11.8) and 13 (0:08.2) hold up past
their hit and read 0, 13 with a build of 3.7 s; 11 and 15 have no grid. Eleven drops have a
build: 1.8 to 3.7 s for the seven from risers and rolls just before the hit (01, 13, 17, 23
twice, 30 twice), 8.4 s on 30 at 1:30, and 13.9 s (22) and 27.1 s (17 at 2:48) from a build
part alone. Three have a stop: 06 at 3:12 (7.7 beats), 27 at 1:11 (7.3 beats) and 23 at 5:17
(0.9 beats). The fake reading is so far tested only on written frames.

## A section that returns (99v-a, slice 6)

A section heard again got a new look like any other. Now a section that returns to one heard
before brings back the look that one showed, with one axis moved.

- **Where it returns** (`SongPlan.roots`). The deep map's letters say what repeats; each plan
  section is read in the deep section that starts within 4 s of its look time, else the one it
  falls in, since the deep map's sections are another list with more boundaries. A section's
  root is the first earlier section of its letter, where the letter differs from the section's
  before (an A′ straight after A is one part going on) and covers no more than two thirds of
  the deep map's sections (Delay Offset's nearly all A′ is its ground, not a return). The
  letter must be sure from 0.3 (`leastReturn`), or the first part's `returnOf` must name a
  section of the same letter. A repeat's letter confidence is its match over the threshold,
  median about 0.15 on the corpus, so `leastLetter`'s 0.5 let three sections through; at 0.3
  alone nine pass, and agreement alone seven, the two signals being independent. With no deep
  map nothing returns: `returnOf` alone stands for nothing (the note's recommended answer to
  the owner's question).
- **What comes back** (`LookRecall`). Each section played into keeps the look it opened
  with: the one showing once its look time's change is made, the first section's the track's
  look. Not the look it ends on, the simpler choice and the one that keeps a drop's or a
  burst's look within the section from standing for it. A first hearing's look is never
  replaced by a later pass after a seek back. Nothing is kept for a drop's section, whose look
  is its drop's, for a takeover, or for a section a seek put the position in. Kept across a
  seek and a plan made again with the deep map; a new track starts with none.
- **The recall** (`LookDirector.Reason.recall`). At a returning section's look time, where its
  section change would happen and under the same conditions, the root's look comes back with
  one of palette, camera, law or orbs moved as a phrase's cut moves it, picked off the
  recalled look's own value, a palette waiting for one still easing; its formation is the
  recalled one, even where that is the
  formation two looks back, the one exception to "never the last formation". Where the free
  flock's band gives that formation no weight, it is a section's new look instead. Its draws
  are the director's, so a seed plays the same recalls. A recalled geometric or cells
  formation draws a fresh geometry (axis, planes, turns) or cells showing, as any change into
  one does, so the look returns but not its exact geometry.
- **What wins.** A drop's section, a fake's too, keeps its drop's rules and recalls nothing;
  a takeover holding the picture holds it; a burst or the N key within the bar before takes
  the section's change, and nothing is recalled, as no section change would happen; within
  the section, bursts, cuts and the N key change the look as before.

The director's survey of the 30 corpus tracks (maps made by effe795994e8314a) recalls 9
times on 7 tracks: 02 1, 07 2, 11 1, 12 1, 15 1, 24 1, 31 2. On the earlier cached maps
(8c7dee079aa021c9) the roots alone come to 11 on the same 7 tracks, 0.3 alone giving 9 on 5
and agreement alone 7 on 7. Louder (06), Delay Offset (10) and the tracks whose letters never
return recall nothing. 99v0e's score takes this over as its return rule.

## The fast morph and the shockwave (99v-a, drop moves' third slice)

The owner: "when the drop hits the visualization often zooms in so close that all you see is a
field of pixels, it isn't very impactful unless the shape quickly morphs back, or the particles
compress, or some how you jump back to a dense, agressive quality", and drops should bring
"other big and dramatic emergent behaviors". Two drop-only moves join the draw; a macro-event
of its own never picks either.

**The shockwave is a front that travels through the flock, which rings behind it.** Of the
research note's three candidates (a front through a held mass, a torn shell flung outward, a
pair of fronts on the beats), the front: the flock stays one mass, and the shell, a sphere about
a point, is what the drop's burst already is and reads as drawn. The flock is pulled into the
compression's ball over a quarter beat, snapped as the shatter's is; a front starts at a point
on the ball's surface, drawn per drop (`DropMoves.drawAim`'s variant), and travels four radii
from it over two and a half beats, so it is partway through the ball at half a beat and at a
beat. Each particle's place in the ball (from its own number, as every `macroTarget` shape) is
pushed away from that point once the front has passed it, by 0.9 of its distance behind the
front times `exp(-2 × behind)` in radii: those just behind bunch at the crest, those half a
radius to two radii back are drawn thin, and the snapped spring overshoots and rings. A first
version rang each place by a sine behind the front; the ball only swelled evenly, no front
showed on the stills (round 1), and the crest replaced it. The front's distance is bent by a
slow ripple across the ball, so it is uneven, not a circle. It holds six beats, still one mass a bar on, and lets go with no burst, as the
compression does. It stays as light as the compression: the ball's size, no frames spent wide.
**It replaces the drop's burst**: on its drop the burst's shock and scatter don't start in the
flock (`Direction.burstShock`), so there is one shock, the front; the burst's size, its kick,
its light and the moment's records stay. It reuses the macro-event's pull, its snap and the
compression's camera, with its front's travel in `macro.z` and the point's angle in `macroAt.x`,
the lanes the shatter and the bands use for their own numbers; the uniforms keep their size.

**The travelling front does not read on stills**, after two rounds on 06 and 17 (the ring, then
the crest). The ball's places do move with the front, but the camera frames the ball on its
reach at 1.15 of the frame's height, and the crest and its wake show as one even soft mass. On
stills the move reads as a snap to a tight ball at half a beat, a soft mass filling the frame at
beats 1 and 2, and a ringing, branching star by beat 4, still one mass a bar on. It is kept for
that: a different hit from the compression's held ball and the shatter's clumps. The front is
unfinished, not tuned further. The `macroTarget` branch costs about 30 operations a particle
while it holds (a length, a sine, a cosine and an exponential), nothing otherwise.

**The morph eases the look over a beat to a dense form**, the cut's torus knot, cells or shells,
with the camera outside the flock and no tracer palette, as a held mass's look. Its form is
framed on the flock's measured reach for its beat and one more, as the compression's mass
is (`compressFill`, off center by `drawAim`), then the camera eases back over a beat, and its
drop's burst starts no shock or scatter in the flock. On round 1's stills 06's two morphs read
as a field of pixels for two beats: the burst's scatter threw the flock to the bounding
sphere (half of it past 1.2 world units against a form of about 0.6 to 1), and the look's
own camera stood inside it (92% of the particles beyond the camera on 06 at 0:55, 89% on 17
at 5:47, whose dark middle was that view from inside) or at its edge. Withholding the scatter
and framing the form fixed 06 at 0:55, a dense body of clumps from half a beat. 06 at 3:12 is
still an even haze for its first beat, and only shows its knot from two beats on. 17 at 5:47 is
dim at half a beat and a beat, and 17 at 0:30 is grain until four beats where round 1 had a ball
by one; these stay as they are. A seek or a new track ends the framing, which belongs to its
drop's place. Not the helix,
galaxy, sphere or torus of the first morph, which read near black: those field forms draw the
flock off their guide at `organicFreeLight`, and the light uniform that would lift it is not
built. A first version gave the look's shapes way through the beat, as for a held mass; it
only held the new form's pull off while it eased, and the field forms' treatment was 0 on
every drop measured, so it is gone. It weighs as the cut does, half out of a look already
dense, but none while a field takeover holds the flock, which keeps any form from landing within the beat: the
cut alone answers a drop there, so the cut still comes again when no other move can run.

Adding the two moves redraws every seed's picks once, as slice 5 did; the survey test's seeds
are found again. The director's survey of the 30 corpus tracks (maps made by effe795994e8314a)
drew on its 24 drops: no move 7, bands 5, cut 5, compression 2, shatter 2, morph 1, shockwave 1,
zoom 1. Of the 17 drops with a move none is drawn more than 30% of the time (bands and cut, 5
each, 29%). One pair of neighbouring drops has the same move: 23's cut at 0:46 and its cut at
5:17, under a field takeover (a haze from 5:10), where every other move weighs none and the cut
comes again. The morph fell on 27 at 1:11 and the shockwave on 01 at 0:17.
