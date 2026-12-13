# 0289. The terrains bend in 3D

- **Date:** 2026-12-12
- **Status:** accepted

## Context

The owner's seventeenth note on the wave terrain: it "still looks like a drawing on top of a
field of static ... would be cooler if it could expand in 3d more, like wrapping around itself,
or curve, etc, and take up the full field of view". ADR 0287 gave the terrains the helix's close
camera, size, place off the center, coherent steering and light, so the terrain now fills the
view, but its places still lie on one flat disc: a ridged plate seen at an angle, pale on calm
music. The bar is the helix's 3D mass that the light plays across. The owner's rule for every
shape slice (2026-12-12): a shape's defining quantities are continuous, drawn per showing from
the seed and moved by the music, not constants or a short list of presets.

## Decision

**The plate curls.** The wave terrain and the spectrum landscape share the plate (12 or 16 rings
of a disc, `shapeRing`, kinds 9 and 10 of `shapeMusicDelta`), so both bend; the landscape is
still never picked (ADR 0287's note). Each place, after its height and the rings' unevenness,
is mapped onto a bent sheet (`FlockTerrainShaders.terrainBent`):

- **The bend:** the plate's diameter along a way across it turns through an angle on a
  cylinder: flat at 0, a trough, a half-pipe at π, a nearly closed tube at 1.7π. The sheet's
  mean lift is taken off, so the body stays where the flat plate stood.
- **A saddle or bowl:** the way across the bend curves by −1 to 1 of the bend's curve, a saddle
  one way and a bowl the other.
- **A twist:** the bend's plane turns about the way across, up to 0.8π end to end either hand,
  so a curled sheet spirals.
- **The waves:** the wave terrain's waves' height (0.5 to 1.45 of the old) and length (0.5 to
  1.3 radii, the old 0.8) are a showing's too.

**Drawn per showing, moved by the music** (`TerrainBend`, which the organic treatment owns and
puts in its frame). Each terrain showing draws its values from a stream of its own (`seed ^
0x0289_7E44`), so the treatment's other draws keep their order. The bend wanders by a quarter
of its range each way over 12 to 40 s, opens with the intensity (±0.15 of its range) and the
build (up to a quarter), and breathes with the bass (up to 0.35 rad, eased over 0.4 s); its
way across the plate drifts at up to 0.05 rad/s, faster on intense music. Every value eases
over 2.5 s, so a new showing curls in from the last one's shape, and nothing snaps. A
`pinned` draw takes the place of the music and the wander, for stills.

**The free flock follows the sheet.** `oneBodyAround`'s free particles are unbent
(`terrainUnbent`: the twist undone, then the cylinder's angle and radius) and gathered and
streamed about the bent sheet, not the flat disc. The stream turns from round the axis on a
flat plate to across the bend as it curls past π, so in a tube the field streams round through
it; the two ways keep their side, so they never cancel.

**Four panel levers,** Look group, 0 to 1, default 1: Terrain Bend, Terrain Saddle or Bowl,
Terrain Twist and Terrain Wave Range, each the share of the showing's draw shown. At 0 they
give the flat plate and the old waves.

**Bit for bit at the neutral values.** With the bend and the twist 0 neither shader runs the
bend's code: the flat plate's lines are kept apart from the bent sheet's, since sharing them
compiled to other roundings and the flat terrain's field no longer drew bit for bit. The waves
are multipliers of the old constants (`terrainWave`, 1 and 1), not new constants, for the same
reason. A wave terrain with the treatment on and the levers at 0 draws the same positions,
velocities and lights, by digest, as before this record.

## Alternatives considered

- **Presets** (a trough, a tube, a saddle): the owner's rule rules them out, and in-between
  shapes are where the motion is.
- **Making the terrains field forms** (`organicField`, a guide surface with no places): it
  would lose the ridgelines, which are the terrain, and add kernels (ADR 0284).
- **Drawing the values in `ShapeMusic`**, beside the fountain's jets: it would bend the
  terrain with the treatment off, the director-off tests' frame. In the treatment's frame the
  legacy frame is the flat plate.

## Consequences

- Two uniforms, `terrainBend` and `terrainWave` (+32 bytes); the Swift mirrors
  `FlockMusicShapeTests.place` and `offTerrain` take the bend.
- `TerrainBend` keeps its values behind one reference, copied before a write while shared.
  Held inline, it grew the director's debug frames by 7 KB along `Director.step`, `onBeat`
  and `driveShapes` (each copy of the shapes' state carries it), and
  `SwarmPhysicsTests.theDirectorReleasesAnIntroMacroEventWithItsOwnSingleBurst` overflowed its
  512 KB test thread (ADR 0288). Boxed, `Director.step` grew by 192 bytes and `driveShapes` by
  160, from the treatment's frame's two new vectors.
- With the director off and the treatment on, as the panel runs, a fixed terrain now draws a
  bend as it draws the treatment: the perf lane's `landscape` state draws one, so its picture
  digest and its timing row move.
- Stills (`Note17Stills`, the terrain-bend shots): the bend reads as a curved body on calm
  music, but the free flock around it is still a bright haze there; the range from flat to a
  nearly closed tube is visible from outside, and the tube is too narrow (0.39 of the form's
  radius at 1.65π) for the inside view's camera to stand in it.
