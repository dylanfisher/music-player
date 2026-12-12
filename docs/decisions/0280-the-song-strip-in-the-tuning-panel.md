# 0280. The song strip in the tuning panel

- **Date:** 2026-12-11
- **Status:** accepted

## Context

The owner asked for "a timeline in the visualizer tuner where the EQ and other timeline is,
that gives a more zoomed out overview of the song architecture as the director sees it:
upcoming drops, changes, etc." The tuning panel (ADR 0245) shows the last few seconds: the
frame-time chart, the audio meters and the director's readout lines. Nothing shows the whole
track or what the director is about to do; the director's log says what it planned only as
a line when the map arrives (`SongPlan.summary`).

## Decision

**A strip under the meters shows the director's `SongPlan`, not the analysis.** What it draws
is what the director acts on: the plan's events, with their timing after a rest
(`dropSeconds(of:map:)`), their build-up and whether a drop may take over, which the map
alone doesn't say. When the deep map arrives and the director plans again, the strip shows the
new plan. It draws, along the track's whole length:

- the map's sections, colored by kind and shaded by their intensity, with the map's intensity
  curve over them; the colors are the corpus reading sheets' (`SongStrip.sectionColor`, which
  both use);
- a marker for each drop and arrival, labelled by kind and rank ("D1", "A2"), its head filled
  where a drop may take the picture over and open where it may not; a breakdown or build before
  a drop as a ramp up to it, a rest before it as a darker stretch; a drop the deep map reads
  as a fake (`SongPlan.fakes`) as a gray dashed line with no head, labelled "F" and its rank,
  since nothing fires or prepares there;
- a tick at each phrase downbeat where the deep map's bars are sure (`SongPlan.Phrases`), and
  none where they aren't, since the director then counts its own;
- the fade out, where the plan has one, as the track darkening to its end;
- the playhead, at the position the director plans from (the played position less Map Lead),
  and the lead window before the next event: the Build before a Drop beats, doubled for a
  drop-led genre's drops, as `SongPlan.lead` gives it. The window is brighter, with a yellow
  edge, while the director is preparing.

Without a plan, before the map is made or with no map, the strip says so in words rather than
drawing an empty track. A plan made before the deep map says that the deep map is still being
made.

**Layout is a pure model; the view draws it once a plan.** `SongStrip` in `Choreography` takes
the plan and a width and gives the spans, markers, ticks, curve and fade in points, and for a
time the playhead and lead window. The view, `SongStripView`, draws the layout into an image it
keeps and redraws it only when the plan's map or the width changes; each refresh draws the
image and then only the lead window and the playhead, and asks for a redraw only when those
moved. The plan reaches the panel as the other readouts do: `FlockFrames` copies it into the
frame report's panel part, which is built only while the panel is open, and the panel hands it
to the strip at the chart's 15 refreshes a second. A plan is a value whose arrays share their
storage, so the copy allocates nothing, and comparing the same map with itself costs next to
nothing.

### The analyzers' lanes, the beat source and the analysis line

The owner asked to "see the results of the Music Understanding and SoundAnalysis, in addition
to the new strip", and "which of the beat detections is going on, and if the Apple Neural
Engine is being used".

**Three lanes under the strip, on its time axis.** Voice, drums and bass, 12 points each, in
the strip's cached image, with its playhead running through them. Each lane draws the reader's
strength a second as an area from its foot, over a tint where the reader calls the part
present, and the part's changes from `LayerEvents` as ticks, the head at the top for an
entrance or a return and at the foot for an exit or a dropout; these are the changes the
director answers, after the holds and the bar lines, so a tick can sit off the edge of a tinted
stretch. The lane's name is at its left and the reader's tag at its right: "MU" for Music
Understanding and "SA" for SoundAnalysis (`SoundLayers.Reader.tag`, beside its `name`, which
the analysis line uses). The layout is `SongStrip.lanes(of:width:)`, with the strip's
`x(at:duration:width:)`, so a lane and the strip put a time at one x.

A part no reader on this Mac gives is hatched and says "absent: no reader on this Mac gives
it", with no zero line; a part the reader read and heard nowhere keeps its zero line and says
"none heard". Before the layers are read, the lanes give way to one line saying they are still
being read, or that the reader failed on the file (`SongMap.layersFailed`, now `package`).

**The lanes read the map the app has, not the plan.** The layers arrive after the deep map,
and on this branch nothing hands the director a map with layers for a track mapped fresh:
`SongFollower.layered` has no listener. So the panel reads `SongFollower.map` on main, where
the follower keeps the latest map, through the view's `songMap`, at the chart's 15 refreshes
a second; the plan still comes through the frame report. A new map, with or without layers,
draws the image again; the same map again only moves the playhead. The render thread does
nothing for the lanes.

**A beat-source line** under the director's lines: `BeatSource`, read from the director's
choice at its last step (`Director.wasPlanning`, now readable), not worked out again. Where the
director planned from a map with a grid, the map's grid counts the beats, with its tempo and
confidence; otherwise the live beat clock, locked or searching, with its tempo. Phrases are the
deep map's bars where the plan has them, else the director's own count. Where the clock counts
and the map's tempo (its grid's, else its deep map's bars') differs from the clock's by more
than 2% (`BeatSource.tempoTolerance`), the line gives both. A half or double tempo counts as a
difference: it counts other beats, which is what the owner asked to see. The source crosses
from the render queue as a few numbers in the panel's part of the frame report, built only
while the panel is open, as the director's lines already are.

**An analysis line:** `AnalysisStatus`, from the same map as the lanes: the map being made,
the deep map being made, the layers being read, the reader failed, or done with the reader and
the parts it gave. It has no seconds: the follower, where the stages arrive, keeps no times,
and the stage with the layers is heard only inside it.

**No Neural Engine light.** Apple gives no way to ask which compute unit Music Understanding or
SoundAnalysis ran a request on. Which units they use is to be measured once on `mbp2021`, with Instruments,
and recorded here.

### The look line and the look's mark

The owner asked for the panel to "always show the current look and when a new look transitions
in, and the transition time while the look transition is in progress".

**Two lines under the beat source, read from the director's state** (`LookStatus`, as
`BeatSource` is): the look by the panel's names for its formation, palette and camera
("Rings/Complement/Orbit"). While it comes in, the look it leaves and the one arriving, then
the kind of change, a bar of ten cells, the seconds elapsed of its seconds and the cause:
`ease ■■■■■□□□□□ 0.90 of 1.76 s, free flock's share`. After it, the look it was, how long ago
it arrived, the cause and the change's length. The lines are two in every state, so the panel
below them doesn't move by a line at each change of look.

- The progress is `LookDirector.progress`. `LookDirector` counts the seconds a change has
  run and keeps the ease's seconds at its last step, which a comeback shortens (`step`'s
  `fastest`); the length shown is the seconds run and those left at that pace, so it is the
  seconds the change takes, while it runs and after.
- A change cut short by the next is kept with how far it had gone, and the line names it by
  formation, "Ribbons → Sheets (30% in) → Helix/Mono/Orbit", since the picture leaves a mix
  of the two, not the look it was heading to. The kind is "wipe" where any library shape in
  that mix differs from the arriving one.
- The cause is the `LookDirector.Reason` the director already keeps (`lastReason`); a panel's
  fixed axis taking over (`hold`) changes the look but keeps the last cause and time.
- The kind is "wipe" where both looks are shapes of the shape library, which the steer pass
  hands over particle by particle (`shapeSecond`), else "ease". A change is a case of
  `LookStatus.Change` with its own length, so a later kind of change is a case beside `ease`.
- The time since is `Director.sinceLook`. The look it leaves is stored in `LookDirector`
  (`from`, with `earlier` for a change cut short), and where in the track it arrived in
  `Director` (`lookArrival`), set at the start of the step after the change, from the position
  less the seconds since, and cleared when a track starts. They cross from the render queue in
  the panel's part of the frame report, only while the panel is open, as numbers and enums:
  the text is made on main.

**On the strip,** the arrival is a magenta line through the track, edged in black, with a head
in the tick row; while the look comes in, a band in the tick row from there to the playhead,
drawn each refresh with the playhead, not in the cached image. Most changes take a second or
two, a point or two on a whole track, so the band is mostly under the playhead; the line says
how far through it is.

**The lanes wait for the plan's track.** The plan comes through the render queue and the lanes'
map from main, so for a refresh or two after a track change, longer with the render loop
stalled, the new track's lanes would be drawn under the old track's strip. The strip draws the
lanes only where the plan's map and theirs are the same length, else it says it is waiting for
the map.

## Consequences

- The panel's top is 90 points taller for the strip, and 36 more for its lanes and two lines
  of text for the beat source and the analysis, and two more for the look; the sections below
  scroll in what's left.
- The strip follows the director's plan, so a change to how the director plans shows on it
  with no change to the strip.
- The labels are kept apart in two rows; three events within a label's width of each other
  still overlap on the second row.
