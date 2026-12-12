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

**Not in the strip yet:** the analyzers' lanes, the beat source and the analyzers' status
(99v0c4's later slices).

## Consequences

- The panel's top is 90 points taller; the sections below scroll in what's left.
- The strip follows the director's plan, so a change to how the director plans shows on it
  with no change to the strip.
- The labels are kept apart in two rows; three events within a label's width of each other
  still overlap on the second row.
