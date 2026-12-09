# 0248. The track's character picks the visualizer's looks

- **Date:** 2026-12-08
- **Status:** accepted

## Context

After 99g the owner asked for hard techno and ambient to look plainly unlike each other, from
the track's tags as well as its sound, with a drop accented where the genre is known for
them (dubstep). They asked for more looks and more emergence so the picture doesn't get old:
whole-field takeovers that feel zoomed in, then a shape that fills the frame; geometric,
parallel and symmetric arrangements at times; palettes such as mostly black and white with a
few saturated streaks, or tracer fire; particles of unlike brightness, leaning bright. Orbs
changing in number must fade, never jolt, and a particle stays one crisp pixel. ADR 0246 had
four moods, each a set of value changes, and ADR 0247's `Calm` measured only how calm a track
is.

## Decision

**`TrackCharacter`: hardness, pace, drops and calm, each 0 to 1.** Two sources, mixed:

- **The tags.** `GenreFamily` is one table of thirteen families (ambient, downtempo, house,
  techno, hard techno, trance, drum and bass, dubstep, rock, metal, pop, jazz, classical),
  each with its words and a prior. The genre and the styles are matched against it, longest
  phrase first, and never the artist or the title: a word there says nothing of the sound
  ("peakgabber" makes ambient music). Several families average; none gives no prior.
  `VisualizedTrack.styles` comes from the index's MOOD column, where YATE writes Discogs
  styles.
- **The sound.** The onset rate, the tempo lock and BPM, the level, the low bands, the
  intensity's span and the drops heard give traits of their own. With a prior, the character
  follows the sound over 40 s; with none, or once the sound contradicts the tag by 0.35 after
  15 s, over 12 s. The sound overrules a tag the audio contradicts.

The log says what the tags gave, and each later move of 0.15 or more. The readout shows it.

**The character shapes the director.** The kick is the drive's 1.5th power times 0.6 + 0.6 ×
hardness, softened by calm (× (1 − 0.8 calm)), and so are the shocks; the strobe multiplies
the beat's light pulse by 1 + Strobe (2) × how hard the track is; the drift's pace follows the
pace trait; a bar's shock fades with calm. These ease over 2 s, so a new track's character
doesn't jump them. Hard music (hardness over 0.65) cuts the look on phrases, alternating a
section's change and a quick cut; calm music eases over two bars. Where drops matter, a build
of up to 8 beats gathers, dims and slows the flock, and the drop's burst is scaled by
1 + how much drops matter, with the thump. The mids steer the flow's scale and the highs the
streaks.

**A look is five axes picked one by one,** so the combinations multiply, each weighted by the
character (`LookDirector`):

- **Formation**: ribbons, field, vortex, shells (the four moods), sheets (parallel planes),
  lattice (lines of a grid along three axes), mirror (one to three planes or an n-fold turn, a kaleidoscope),
  rings (stacked about an axis), columns, and takeover (the camera zoomed into a full field
  drawn with larger sprites; it ends on a downbeat by gathering into a frame-filling
  formation). Never the formation it has or the one before. Lattice and columns are hard
  looks, which a calm track (calm over 0.6) never gets.
- **Palette**: the orbs' hues; mono, gray with Mono Accents (2%) of particles in one bright
  saturated hue, which show as streaks; tracer, dark with the fastest particles hot and
  saturated, judged by the speed over the top speed unclamped, since the soft limits and hits
  let most of the flock past it; duotone by crowding;
  ember by speed; a hue by the direction of travel. Tracer is a hard look. A palette cross-fades
  and doesn't change again until it has.
- **Brightness law**: each particle's light is (k + 1) xᵏ of its own number x, whose mean is 1:
  even (k = 0), power (k = 5, most faint and a few very bright) and bright (k = 0.5, most
  bright), bright weighted most.
- **Camera**: orbit, inside, a slow push, from above.
- **Orbs**: 2 to 8, on their paths, a ring, a line or the corners of a solid, and pairs that
  circle each other.

Every axis can be fixed in the panel's Look group; N in the window picks the next look. A
burst's look changes the orb count at once; any other change fades.

**Formations are forces behind weights,** so two cross-fade and each costs nothing at weight 0.
Sheets, lattice, rings and columns are springs toward their shapes in an axis's frame, at
Formation Pull. The mirror lets a share of particles that grows with its weight steer as their
image in the folded part would, sampling the grid, flow and orbs there and unfolding the
result: the halves become each other's image without doubling any work. It folds in the
camera's frame, left from right, then top from bottom, then near from far, or n-fold about the
line of sight, so the symmetry faces the screen as the camera orbits; folded in a fixed frame
it was often seen face-on, where it doesn't show. The flock stirs
itself by the curl of its own velocity grid, written beside the gradient and fed back behind
Self-Stir. A comet's swirl stays along the path it flew for Comet Wake Time.

**Orbs come and go without a jolt.** `Orbs` keeps eight slots, each with a presence that eases
over Orb Fade Time: a leaving orb shrinks and loses its pull and light, a new one grows from
nothing, and the corners and bands cross-fade between layouts.

**Size stays.** No formation, palette or law changes a particle's drawn size. Only the takeover
draws larger sprites, cross-faded with the lines by its weight, so the size eases.

**The seed comes from the track and the time,** an FNV-1a hash the view passes with a new
track, so no two plays match and a test repeats.

## Consequences

Hard techno now picks geometric looks and tracer, cuts on phrases and strobes; ambient picks
fields, shells, sheets and rings in hues or duotone, eased slowly, with no hard look. The hard
GPU test runs over every formation the hard character can pick and over the director's own
picks; the takeover is exempt from the upper occupancy bound, since filling the frame is what
it is for. The uniforms grow by five float4s. The genre table and the weights are guesses to be
tuned against the owner's library; 99i's song map can later replace the live character with
one known from the first second.
