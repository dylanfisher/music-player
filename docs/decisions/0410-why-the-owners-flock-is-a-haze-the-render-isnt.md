# 0410. Why the owner's flock is a haze where the render's is a body

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 1. ADR 0408's render of a snapshot draws the owner's look, seed, count
and camera pose, and still draws a gathered body where the owner's frame is a haze to the
frame's edges: on "Love Hurts" at 38.7 s (19-39-05, cells) the owner's frame is 99% lit with a
fog of 0.84, the render 71% lit with a fog of 0.24. Until the cause is known, a fix for the
softness can't be judged on renders.

## Decision

**`./scripts/visualizer-corpus snapshot` sets the render's directed values beside the
snapshot's** (`DirectedDifference`, each snapshot's `directed.tsv`): every value the snapshot
recorded under `frame.directed`, the render's at its still, and a mark where they differ by
more than a tenth of the larger of their sizes and 1; the table's `directed differ` column
counts them. The render's flock measures and pacing are listed under `measured.` and
`pacing.`, beside the snapshot's where it has them.

**A snapshot records what was missing** (`VisualizerSnapshot.Measured`, `.Pacing`): the GPU's
last occupancy count (occupancy, lit share, contrast, reach, fog), the occupancy light, the
burst's scatter, the camera floor by its names, the seconds the flock had stepped since it was
made and since the track started; the frame's step, the screen's interval, and over the last
3 s the frames' average and worst interval, their count and how many took more than one and a
half intervals. No new GPU pass: each is a value the app already kept.

**And what the frames and the Mac were doing** (`VisualizerSnapshot.Conditions`), for the
stutters the owner reported beside the haze: the screen's rate, the frame before's CPU time, the
frame's wait for its drawable and the GPU's last time, the thinning's changes in the last minute
and the seconds since the last, the steer kernel the frame stepped with and how many are ready,
whether the frame drew the HDR accents, the seconds since a map last arrived, whether the
particle count is the panel's, the thermal state, Low Power Mode, the load averages, whether the
build is a debug one; and from main, whether playback was paused when K was pressed (read before
the snapshot pauses it), how often the screen's parameters changed in the last minute, and how
long the window has been open. Each is read where it is already kept, or from `ProcessInfo` and
`getloadavg` once, at the snapshot.

**The render can hold what it otherwise makes itself**, one thing at a time, for this kind of
question (`SnapshotRender.Held`, environment variables in `CorpusRenderTests`): directed values
held at the snapshot's over the 10 s before the still (`SnapshotForce`, through
`FlockRenderer.directing`, nil in the app), a track run first, the frame rate, the headroom,
the field's thinning, a pause of the song with the flock stepping on silence, and a burst at a
given second.

## What the renders found

The eight soft snapshots at 4,000,000 particles, the camera posed, lit share and fog (owner,
render). Within 0.1 on both is marked ✓. Renders in the round's scratch folder,
`snapshots-round-1/haze/<run>/`, not checked in.

| run | 19-39-05 | 19-41-49 | 19-46-08 | 19-35-16 | 19-35-55 | 19-28-36 | 19-39-55 | 20-14-41 | ✓ |
|---|---|---|---|---|---|---|---|---|---|
| owner | .99, .84 | .75, .48 | .66, .24 | .46, .00 | .39, .00 | .25, .00 | .74, .45 | .72, .39 | |
| as ADR 0408 | .71, .24 | .34, .00 | .68, .19 ✓ | .54, .05 ✓ | .50, .00 | .31, .00 ✓ | .41, .04 | .81, .47 ✓ | 4 |
| directed held | .76, .36 | .23, .00 | .62, .12 | .50, .00 ✓ | .52, .01 | .44, .00 | .36, .00 | .80, .47 ✓ | 2 |
| + form's draws held | .76, .36 | .85, .47 ✓ | .62, .11 | .50, .01 ✓ | .51, .00 | .47, .00 | .55, .15 | .80, .47 ✓ | 3 |
| 60 fps | .68, .21 | .34, .00 | .35, .00 | .51, .16 | .77, .35 | .38, .00 | .95, .68 | .69, .24 | 0 |
| field thinned 4 times | .71, .24 | .35, .00 | .67, .19 ✓ | .54, .04 ✓ | .51, .00 | .31, .00 ✓ | .42, .05 | .81, .47 ✓ | 4 |
| headroom 4 | .70, .23 | .34, .00 | .62, .16 ✓ | .53, .04 ✓ | .49, .00 | .30, .00 ✓ | .44, .12 | .78, .45 ✓ | 4 |
| ADR 0396 and 0403 reverted | .70, .22 | .34, .00 | .67, .18 ✓ | .54, .04 ✓ | .50, .00 | .33, .00 ✓ | .44, .11 | .81, .47 ✓ | 4 |

One snapshot at a time:

- **The note's pause** (the song paused 6 to 39 s before the frame, as each earlier snapshot's
  note paused it, the flock stepping on silence into its rest): 19-39-05 .57, .06; 19-39-55
  .44, .18; 19-46-08 .55, .02; 19-35-55 .77, .29; 19-28-36 .49, .00. Not it.
- **A track first** (Genos Pimp Suite's first 300 s before Love Hurts, the flock, the
  ambience's clock and the director's state carried across, as in the app): 19-39-05 .25, .00;
  19-41-49 .31, .00; 19-39-55 .41, .00; 19-46-08 .73, .27. Not it.
- **The burst that brought the look in**, fired at its second: 19-39-05 .69, .22; 19-41-49
  .33, .00; 19-39-55 .42, .05; 19-46-08 .71, .24 ✓. Not it.
- **The form's draws apart**: on 19-41-49 the field form's values (`shapeOrganic`,
  `shapeParams`) alone give .84, .45, the galaxy's axis and measures alone .54, .03; on
  19-39-55 .56, .26 and .54, .10.

The directed values differ, 50 to 100 of them per snapshot: the field takeover (in on 19-39-05,
19-41-49 and 19-35-16 in the app; in on 19-39-55 in the render only), the ambience's wandering
values, whose clock runs from when the visualizer opened (`cloudSeconds` 444 against 12), the
banks the ambience loosens by its lit count, the body's drawn softness (0.12 to 0.66 in the app,
0.53 to 0.99 in the render), and the form's draws. The music's values (kick, light, heat,
intensity) match. Holding every scalar of them changes little; holding the form's draws turns
the galaxy at 19-41-49 into the owner's haze.

The camera: where the look keeps it outside (19-46-08, 19-35-16, 19-35-55, 19-28-36, 20-14-41)
the owner's eye stands 1.4 to 1.9 from the center and the render's flock reaches 0.8 to 1.2, so
the camera was not framed for a smaller body than the flock. On the three Love Hurts frames the
look let the camera in (`outside` 0.5, 0, 0) and the eye stands 1.0 to 1.25 from the center,
about the render's reach of 0.8 to 1.0: in or at the edge of the flock. A scatter still decaying
there would put it deeper inside; the snapshots of 2026-12-15 don't record the scatter or the
reach, which new snapshots do.

## Consequences

- **One cause is found, and it is the render's, not the app's.** The render pins the look
  through the panel's choices, so its director draws a showing (the form's axis and measures, a
  field form's values, the body's softness) once, at the track's start; the app draws them at
  each change of look, on Love Hurts at the burst that brought the look in. For a field form
  seen from inside its radii (the galaxies) those draws decide whether the camera stands in the
  disc, and the haze follows. No change to the app is made.
- **The cells frame at 19-39-05 and the galaxy at 19-39-55 are not reproduced** by any one
  thing tried, nor with all of the directed values and the form held. What a render can't take
  from these snapshots is the flock itself: where its particles were. The next snapshot records
  its reach, occupancy, fog, scatter and pacing, so a render's flock can be compared with the
  app's at the frame, not only the director's values.
- A judge of a softness fix should render a field-form snapshot with the form's draws held
  (`VISUALIZER_CORPUS_FORCE='shapeOrganic.,shapeParams[0],…'`) until the render draws the
  showing the snapshot had.
