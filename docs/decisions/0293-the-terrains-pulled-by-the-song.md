# 0293. The terrains pulled by the song

- **Date:** 2026-12-12
- **Status:** accepted

## Context

The owner's seventeenth note on the wave terrain: "it still looks like a drawing on top of a
field of static ... not dynamic or interesting enough yet." On 2026-12-11 they sent a
screenshot of it: thin, clean, concentric contour lines, like a topographic map. ADR 0287 and
ADR 0289 made the terrain larger, off the center, lit as a field form and bent in 3D, but
wherever the sheet faced the camera the stills still showed evenly spaced concentric bands.
The bands are the layout: `shapeRing` snaps each held particle's place to one of 12 rings (16
for the landscape), and `shapeLineSpring` holds it there stiffly, so half the flock sits on 12
circles.

The owner then gave the direction (2026-12-12): "i imagine the drawing would instead be 3
dimensional, like individual columns or forces pulling it in that way, or the frequency and
vibration of the song as a whole is what allows these emergent patterns to come about", and
later: "if the cymatics already does it we might not need both ... as long as its physics
based and occupies 3d space in a interesting way, and emerges based on logical forces in our
music."

What cymatics does today (kind 8 of `shapeMusicDelta`): each held particle's place is found by
Newton's steps from an even place on a flat square plate to the nearest nodal line of one
Chladni mode, the showing's variant, and held there by the same stiff line spring. Its stills
(`Note17Stills`, `cymatics-calm`) are a few thin flat lines in the middle of the frame.

## Decision

**The song's pulls take a terrain's held particles off their rings.** Under a terrain showing's
pulls (`FlockTerrainShaders.terrainPulled`) a held particle's place is no longer its ring
place but where the particle is on the sheet, unbent if the plate is bent:

- **Seven wells** stand on the plate, each fed by its own band of the spectrum, the second,
  fourth and so on to the fourteenth of the 16 bands (`ShapeMusic` now passes the bands to the
  wave terrain as well as the landscape). Each draws the particles near it toward its middle
  by its band's level, and raises the sheet into a column or sinks it into a well, every other
  one each way, by 0.1 of the plate's radius plus half of it at the band's full level. The
  wells drift round the plate, each its own way.
- **The sheet's own height** stays: the wave terrain's waves, or the landscape's bands from
  the middle out, now eased between rings, read where the particle is.
- **A weak pull home**, 0.05 of the way to the particle's even place on the plate a step, keeps
  the wells from emptying the rest of the sheet.
- The place is then bent as the plate is (ADR 0289), and its normal, from the slope of the
  waves and the wells together, lights it, so the relief catches the light.

Nothing is drawn: the pattern is where the particles end up between the wells' pulls, the
sheet's spring and the flock's own motion. A loud band raises its column and gathers more; a
silent one lets go. A different song, with another spectrum, raises other columns.

**Drawn per showing.** `TerrainBend` draws the pulls, 0.6 to 1, last in its draw, so the draws
before it keep their values, and eases them over 2.5 s as it does the bend. The pinned flat
draw has none. With any pulls the place is the pulled one alone, no share of the ring place
and none of the rings' gap spring, which goes ring by ring; the pulls shown scale the wells'
draw and lift. A first build mixed the ring place and the pulled one by the pulls, and a
showing that drew 0.6 kept faint rings on hard music.

**One lever and no new uniform.** Terrain Pulls, Look group, 0 to 1, default 1, the share of
the showing's pulls shown. It rides in `terrainWave.z`, which was spare. At 0 the kernel takes
none of the new code, and the old picture returns bit for bit
(`aFlatTerrainShowingIsTheOldPicture`, with the new lever in its list).

## Alternatives considered

- **Standing waves through the sheet**, a wave a quarter of the spectrum, the particles
  gathering at their nodes (one still, experiment a): the rings went, but the nodes are lines,
  and the result was cymatics again, curved brush strokes on a sheet. The owner did not want a
  second cymatics.
- **Retiring the terrain for cymatics:** cymatics is flat lines; it would lose the terrain's
  relief and the bend.
- **Thicker or noisier rings:** still a contour map; ruled out by the brief.

## Consequences

- With the director off and the treatment on, a fixed terrain now draws its pulls too, so the
  perf lane's `landscape` state's picture and timing move.
- The wave terrain's held particles leave the ring layout the director-off figure tests
  measure; those tests run with the treatment off, whose frame has no pulls, and are
  unchanged.
- Stills (`Note17Stills`, terrain and landscape shots, views oblique and along, into
  `.build/note17-b2/fix/`): on calm music the terrain is a lit body of folds and mounds, and
  on hard music a lit relief surface, with no rings in either. The landscape on hard music
  still shows soft concentric terraces: its bands raise the sheet from the middle out, which
  is the landscape's own relief, not the ring layout.
- `ShapeMusicTests.theTerrainsFollowTheBands` now expects the wave terrain to hear the bands.
