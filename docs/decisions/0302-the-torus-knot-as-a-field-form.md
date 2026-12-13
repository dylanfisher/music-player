# 0302. The torus knot as a field form, with proportions drawn per showing

- **Date:** 2026-12-13
- **Status:** accepted

## Context

The owner, 2026-12-12: "do any other phrases/shapes have "presets" that we might want to adjust
to be force parameters? thats generally the goal of all our shapes". The survey of that day put
the torus knot second, after the fountain: its (p, q) one of five, its core 0.5 and its tube 0.22
of the shape's radius, constants, and no organic treatment. Each held particle had a place on
the knot, by its identity, and a spring held it there: a clean tube drawn over the free flock,
the diagram the owner rejects. The owner's standing judgement on a shape: it emerges from
forces in the music and occupies 3D space in an interesting way; structure may be strong, in
ambient music too, and hard music gets a looser hold. The helix is the owner's example of a
shape that does: "big swirling masses of 3 dimensional space".

## Decision

**The torus knot is a field form** (`ShapeKind.organicField` and `organicFramed`, the `.object`
character), as the helix, galaxy, sphere and torus are (ADR 0276, 0287). No particle has a
place. Its guide is the knot's nearest point (`FlockOrganicShaders.organicKnot`): for each of
its p winds round the axis, the point at the angle about the axis of the particle, moved by two
Gauss-Newton steps along the curve, the nearest of them kept, with the curve's direction there.
The field's forces do the rest: the skeleton's narrow well for the tight share, the flesh's and
the funnel's wells, the carry along the knot at the showing's flow, the swirl round it, a kick
throwing the flesh out, the warp bending the guide, the cover and the pull varying the wells.
Those are drawn per showing and moved by the music as the other field forms' are: the intensity
brings the form forward, calm settles more of it onto the filaments, the bass pulls its low
half. It is framed as a field form: the camera in its radii, the form grown and off the center,
the flock's steering eased to the panel's.

**Proportions per showing** (`ShapeProportions`): the core's radius 0.8 to 1.2 of the old and
the tube's 0.7 to 1.5, even draws from a stream of their own (`seed ^ 0x0302_C0DE`), so the
treatment's other draws keep their order. Within a showing the core wanders 8% each way over 12
to 40 s, and the tube breathes with the bass (up to 30%, eased over 0.4 s) and opens with the
intensity on music that isn't calm (up to 35%): hard music gets a looser, fatter knot. The tube
stays under 0.85 of the core, so the knot never crosses its axis. Both ease over 2.5 s.

**The winding numbers stay the variant.** A knot's (p, q) are whole: between two knots there is
no knot, only an open curve with a seam. The continuous quantities are its proportions.

**One lever and one uniform.** Shape Proportions, Look group, 0 to 1, default 1, scales the
drawn offsets from the old proportions into `FlockUniforms.shapeForm` (16 B, at the end of the
struct, which grows to `109 * 16 + 64` bytes). At 0 the guide's core and tube are the old ones.
It is a fixed panel lever, as the terrains' are (ADR 0289, 0293): the music moves the drawn
values, the lever only scales them.

### Fix round: framed whole, held whole

The first stills passed one frame of eight (the knot on calm music at 12 s). Two causes, found
by printing the step's uniforms and the camera's distance from where the form stands at each
still:

- **The camera stood inside the figure.** A field form draws its view from the object odds:
  inside, among the strands (which becomes inside for a shape that isn't a curve), crossing,
  along or oblique. Both corpus showings drew inside, which on music that isn't calm stands at
  1.1 of the form's radii from the flock's center; with the form 0.25 to 0.5 radii off the
  center, the camera stood 0.86 to 1.3 radii from the knot's middle, inside loops that reach
  0.95, and the treatment counted it half among the strands (`organicE.z` 0.55), so the near
  fade took the loops in front and the among light lit the rest 5.4 times over: the pale band
  across the frame. The 30 s frames differ from the 12 s ones not by the camera's wander (it
  held its distance) nor by the drawn proportions (the core and tube moved under 15%), but by
  the showing's own values wandering, below.
- **The cover let the figure go.** The cover, the share of the form held at a time, is drawn
  0.45 to 0.85 for an object and moves with the intensity and a slow wander; where it falls
  under 0.6 the field's wells let go and the light dims to the free flock's. A helix seen in
  part keeps reading; a knot with stretches gone does not, and its loose particles spread as
  fur where its loops were. On 06 at 30 s the cover had fallen to 0.48; on 02 at 30 s it leaned
  wholly to one side (`lean` -1) and the thickness had wandered to 0.79, billowing the loops
  that were left to four times their mean into a dim haze: one strand and lobes.

So the torus knot and the Möbius strip are **figures read whole** (`ShapeKind.organicWhole`):

- **One view, outside, at `View.wholeRadii` (1.9) of the form's radii** on any music, never on
  the calm journey into the form; the calm turn with the flow stays, so the loops part in depth
  as the camera moves. Their loops, within `ShapeProportions.reach` of the axis and their flesh
  round them, fill about three quarters of the frame's height.
- **Near the center and filling the ball:** the drawn off-center is taken at 0.3 of itself
  (`wholeStand`), and the size is 1.5 (`wholeSize`), so the flock's ball doesn't show round
  the figure as a shell.
- **The tube and the width reach 0.85 of the shape's radius at most**
  (`ShapeProportions.reach`, `organicWholeReach` in the shader): the draw and the music's
  opening give way past it, so hard music's fatter knot never outgrows the frame or the ball.
  The old proportions reach 0.72 and 0.75, so all 0 is still the old figure.
- **Held whole:** the object's coverage is carried onto 0.92 to 1 (`wholeCover`), where the
  cover's waves dim stretches but leave none, and the thickness is halved (`wholeThickness`),
  billows under twice the mean. Hard music still loosens the knot by the treatment's own
  looseness, tendrils and kick's throw, and by its tube's opening.

## Alternatives considered

- **Views of their own, as the terrains and the jet have (ADR 0287), with inside kept:** from
  inside a knot or a strip the lens sees a stretch of one loop, which names neither.
- **Moving the light's focus plane to the form:** with the form near the center, the plane
  already lies across it; the dim frames came from the cover and the near fade.

- **Keeping the places and loosening them:** the treatment's looseness on a shape of places
  spread a fog round the guide (ADR 0276's first try).
- **A continuous (p, q):** the curve no longer closes; its seam would show as a jump in the
  guide.
- **A true nearest point by a search along the whole curve:** two Newton steps from a candidate
  per wind cost three evaluations each, and a guide point near the nearest is what the wells
  need.

## Consequences

- With the treatment off, as the legibility tests run, the knot keeps its places and is drawn as
  before: `ShapeLegibilityTests` and `FlockShapeTests` read it unchanged.
- `ShapeOrganicTests.aShapeOfPlacesIsLeftAlone` no longer takes the knot, which is not a shape
  of places; the camera's and the form's ease through a change of look leave the helix for the
  tunnel, a shape of places, where they left it for the knot.
- The knot takes the `fieldOnly` kernel when it is up alone, and the `field` kernel beside a
  shape of places, as the galaxy and the torus do; no kernel is added.
- `ShapeOrganicCameraTests.aFigureReadWholeIsFramedWhole` holds the knot's and the strip's
  camera at the whole view's distance after the floor, calm or loud, over six seeds, their
  stand near the center and their cover at 0.92 or more. Their stills print what each frame
  shows of the figure (`Note17Stills.framed`): its points in the frame, the frame's light on
  it, its pixels lit, the frame's pixels lit and the fog figure.
