# 0246. The visualizer's events, and the director

- **Date:** 2026-12-08
- **Status:** accepted
- **Amended by:** [ADR 0247](0247-the-visualizer-follows-the-songs-dynamics.md), which replaces the burst triggers, the clump rule and the intensity's range and light.

## Context

On 2026-12-08 the owner sent the settings they liked with the tuning panel (ADR 0245): no
trails, a close camera (distance 1.5, field of view 1.221), joined lines, the hard speed clamp.
They asked for the beat to show without the lens, for something to break the flock up when it
clumps, for the particles to fill the whole picture sometimes "like a field of sand", for
"something like a comet … that smashes into it periodically … and spreads the particles far",
and for the pixels not to stretch at the screen's sides. Their screenshots showed wide bands of
vertical stripes reaching the window's top or bottom edge.

## Decision

### 99e: events the flock can't ignore, and the look the owner tuned

**The smear was the lens.** Rendered with the owner's values, the clip showed the stripes at
the top and bottom; with only the lens switched off they were gone. The last pass bent its
sample past the scene's edge, and the clamped sampler repeated the edge's pixels across the
picture. A sample off the scene is now black. Separately, an orb closer than the near plane got
its radius from a depth clamped to 0.001, so a huge one; it now has no place on the target, and
the last pass neither draws nor bends around it. The line and sprite draws were already safe
near the camera: the hardware clips lines against the near plane, and sprites skip a particle
or tail behind it.

**The owner's values are the defaults** for the flock, the orbs, the particles, the color, the
camera's distance and field of view and the knee, with trails, the lens and the orbs' drawing
off and the hard clamp on. The particle tier, the scene cap, halving and the slow camera orbit
keep their defaults, since they guard a slower Mac.

**Events live in `FlockEvents`**, a value type with no Metal or AppKit, which the renderer owns
as `events`. Its starts are plain methods: `startShock(at:size:)`, `startBurst(size:)`,
`startComet(size:)`; `scatter` reads a burst's loosening. The counts are fixed (6 shocks, 2
comets), so the steer pass's cost per particle is too; a full array replaces the shock with the
least left (its size times the share of its life to come) and the oldest comet. Places and
directions come from a hash of a counter, so a run repeats. The shaders read them as arrays of
float4 structs, written in place each frame so a frame allocates nothing.

- **A shock** is a shell that leaves a point at its speed and widens to its reach, then ends.
  The acceleration at the shell is scaled so its passage adds its kick, in u/s, fading
  linearly with its age. Each rise of an onset (the analysis sets an onset to 1 and decays it,
  so any rise is a new one) starts one at each of its orbs, sized by the rise; the mid and high
  onsets' are scaled by the minor share. A step of zero only notes the onsets, so a pause keeps
  no backlog of beats. S fires one from the low orb by hand.
- **A hit.** The particle keeps the strongest hit it took, fading over the hit time, in the
  spare alpha of its light buffer. A hit raises that particle's top speed (up to 8 times) and
  its light, and whitens it. Raising the limit per particle is what lets an event throw
  particles far under the hard clamp, which would otherwise cut every kick to the top speed in
  the same step, and the limit easing back is what brings them in. Whitening shows a hit where
  the flock is already as bright as SDR goes, where more light changes nothing.
- **The beat** also brightens the picture by the beat pulse and narrows the field of view by
  the camera punch, both on the low orb's onset eased over its attack, so they follow the kick
  without a one-frame jump.
- **A burst** (B) is a shock from a point near the center that reaches across the whole grid,
  with a scatter, 1 at the start and easing to 0 over the scatter time, that acts as spread for
  as long as it lasts and raises the top speed. A first version only removed cohesion, the
  centering pull and the orbs' attraction: with nothing holding the flock and the speed limit
  raised it flew out of the sphere and the occupancy fell to 4%. As a temporary spread it fills
  the sphere instead.
- **A comet** (C) crosses from outside the grid on one side to outside it on the other in its
  crossing time, through a point near the center. Its head and a wake behind it (fading to its
  end) push particles away from its path and drag them along it. Head-only, it passed a point
  in a fifth of a second and its channel didn't show in a still; the wake keeps pushing, so the
  channel opens.

**Spread** (0 to 1) takes cohesion, alignment, the orbs' attraction and spin, the centering
pull and the lowest speed down to 0, and moves the settling density to 1 (the mean of a full
sphere), separation up 3 times, the flow's scale up 3 times and its speed down to a fifth. At 1
the occupancy after 10 s is 89% against 21% at 0. A director, or a person with the panel, sets
it as `tuning[.spread]`.

**Occupancy** is the share of the grid's cells inside the sphere whose density is at least a
quarter of the full sphere's mean. A compute pass counts them with one atomic add per occupied
cell into a shared buffer, after the splat, every 0.5 s of simulated time; the command buffer's
completion handler reads it on a Metal thread into `OccupancyCount`, behind a lock, and only
one count is on the GPU at a time. Reading `renderer.occupancy` never waits on the GPU. The
panel shows it, and Copy Settings writes it.

**A particle stops at 98% of the grid's half width,** keeping the velocity along the edge and
losing the part going out. With the hit and scatter speeds at their top and the bounding pull
at its bottom a step could carry a particle several units, past the grid, where nothing steers
it back; it was still out after six seconds.

**Lines are capped at 48 pixels**, the size sprites were already capped at. Particles that hits
let fly faster drew long lines, and the clip's GPU time rose from 6.6 to 9.2 ms; capped, it is
6.8 ms. The light per pixel is divided by the capped length, so a line adds the same light.

**The test pattern** runs in phrases of 32 beats; the last 8 are a breakdown, with no kick and
the low bands and level down, and the first beat of each phrase is the drop, louder.

### 99f: the director

The owner, on 2026-12-08: the settings should keep shifting, sometimes faster, sometimes
slower; clumps should be broken up; big audio cues should explode the flock; something should
happen on dance music's phrases; the color should morph; and intense parts of a song should go
brighter and whiter.

**The `Director` is values in, values out.** Each frame `FlockRenderer` gives it the shaped
features, the last occupancy count, the step and the panel's values, and gets back a
`Direction`: the values it moves, the light, the whiteness, the signs of the orbs' spin and of
the flow, and the sizes of a burst, a comet and a shock to start. It has no clock but the steps
it's given and draws its randomness from a seeded hash, so a run repeats and the tests drive
it frame by frame. The renderer owns it, like `events`, so the view, `--snapshot-of` and the
clip all run it the same way.

**The panel's values are the base.** The panel keeps showing and editing them; the director
moves around them, and with Director off the renderer reads the panel's values alone. The
renderer reads every float through `DirectedTuning`, which takes a moved value from the
direction and the rest from the base. A `Direction` is plain stored floats, unsnapped, so a hue
or a camera moves smoothly instead of in a parameter's steps, and making one allocates
nothing. Holding D gives the director the defaults as its base and leaves it running.

**The beat clock** locks when four intervals between low onsets in a row, folded into 70 to
180 BPM, agree within 6%, and from then on judges each onset by how near it lands to its grid
(12% of a beat), pulling the phase halfway to each that does. A missed kick, or a breakdown of
32 beats with none, keeps the count; four intervals that agree on another tempo relock it, and
five of the last eight onsets off the grid unlock it. An interval that is a whole number of
beats, or of quarters of one (within 4% of a beat), is on the grid, so onsets on eighths and
sixteenths don't unlock it, and a relock within 12% of the tempo it has keeps the phase and the
count. The locked tempo stays within 70 to 180 BPM. Unlocked, an onset is a beat unless one
began less than 0.3 s ago, counted from the last beat and not the last onset, so onsets 0.2 s
apart still give beats; with no onset for 1.7 s, or nothing tapped, it runs at 120, and the
first onset after that only sets the phase, since counting it would be two beats for one. Matching an interval by dividing it by
its whole number of beats, as a first version did, accepted nearly any long interval, and
three folded intervals agreeing locked it on random onsets; four, and the grid test, don't.

**An onset counts only when its pulse rises by half a scale or more** (`FlockEvents.isOnset`),
and not on the first step with something tapped, in the clock, the director and the shocks at
the orbs. The analysis's pulse decays over about 0.15 s, so a retrigger soon after an onset rose
a little and started a second, small shock and a second clock onset, and a pulse still
decaying when the tap started, or when Audio went from none or frozen to live, was compared
against zero.

**The cues.** A breakdown is the low bands 0.2 under their 8-second average, with no low
onset, for four beats; the average freezes while it lasts and the next low onset ends it as a
drop, so the burst comes on the kick and not half a beat later when the smoothed bands climb
back. A drop moves the beat count forward to a phrase's downbeat, since a drop starts a phrase
in nearly all dance music, and its burst stands for that downbeat's event; both happen at most
once in 16 beats, and a drop sooner is a shock at 0.3 of a burst's size, since kick-light music
can fall quiet and return every few beats. A surge is the
level's 1-second average 0.1 over its 16-second one, once until it falls back; sound after
1.5 s of silence is a cue too. A surge fires a comet, sound after silence a burst. The
averages are plain means until they've heard as long as they average over, and no breakdown
starts in the first 4 s: the clip's first run found a false drop every 1.5 s while the average
still held the first frame.

**Phrases, sections and bars.** Each phrase's downbeat (16 beats by default) fires one of a
comet, a burst, a jump of hue, a flip of the orbs' spin or of the flow, or a change of spread,
never the last one's. Each section's (64 beats) changes the mood, eased over a bar, never to
the last two, so three changes go through all four: ribbons; a field, spread 1 with the camera
in; a vortex, fast with strong attraction and spin and little flow; shells, strong attraction,
little spin, the camera back. Each bar's downbeat starts a shock at the low orb and a short
rise of light, both at the bar accent. A jump of hue, a flip and a change of spread ease over
half a beat to a beat, so nothing steps between frames.

**Drift.** Fifteen wanderers, each two sines with seeded rates and phases, move the spread,
the top and path speeds, the orbs' attraction and spin, the flow's strength and scale, the
streak length, the camera's distance, field of view and orbit, the hue band and step and the
saturation, by up to the drift depth's share of a reach set for each. The base hue also turns
once around the wheel in 150 s at rate 1. They run on a drift clock whose rate eases over 2 s
toward the drift rate times 0.4 to 1.6 with the intensity, times 0.4 in a breakdown, times a
slow wander of its own between about 0.6 and 1.6.

**Intensity** is a mix of the level (0.45), the low bands (0.35) and the onsets a second over 8
(0.2), each smoothed over 3 s, scaled between a low and a high that forget over 60 s; below a
span of 0.08 the mix is scaled about its middle as if the span were 0.08. The low and high
start only after 15 s, five time constants, so the smoothed mix has settled when the range
starts from it (at 6 s it was 14% short, and a steady track read about 0.9 for a minute), and
sound after 1.5 s of silence starts the range over. The onset count is smoothed twice, since
each onset steps a leaky count. The light is multiplied by 2 to the power of
Intensity to Brightness (in stops) times twice the intensity less 1: half at 0, twice at 1 at
the default. Intensity to Whiteness lowers the white-hot threshold, raises its amount, and adds
a whiteness for every particle, crowded or not, from intensity 0.4 up: the white-hot term alone
needs a crowd, so a field never whitened.

**Starting and calm.** Switching the director on starts a fresh one, so no clock, cue or onset
state resumes, and the drift's depth and the intensity's whitening ease in over its first 2 s,
since the wanderers aren't at zero. With nothing tapped, or silence for over 2 s, it is calm:
the tempo lock is released, the drift goes on, a phrase's downbeat fires a hue jump, a flow
flip or a change of spread on every other phrase, and there are no bar shocks, bursts or comets
except to unclump. The panel's readout is two lines so that the longest event keeps the panel
at the width its other lines set.

**Clumps.** The occupancy under 10% for 4 s fires a burst or a comet, in turn, on the next
beat, or at once with nothing tapped. In the clip's ribbons the occupancy sits at 12 to 20%.

**Light that keeps up with the spread.** The brightness is multiplied by the occupancy over the
ribbons' 20%, to the power Light Follows Occupancy (1.5), between 1 and 5, eased over 0.4 s,
with the director on or off. A burst throws much of the flock out of the sphere, where the
count doesn't look, so its scatter counts as filling the sphere, which also covers the frames
before the first count. With that, 99e's stills of a burst and of spread 1 are as bright as
the ribbons.

**The comet** kicks at 16 u/s, from 10, and particles within about one and a half of its radii
of its head are lit by up to the Comet Head Light (6) more and whitened, so it shows as a
white streak in a still; 99e's comet barely showed.

**The clip** runs the director over the test pattern for 140 s, prints a timeline of every
beat and event, and writes stills after each phrase's event, after each drop, in each mood, at
the lowest and highest intensity, and a sheet of one frame a beat over 64 beats. The event
stills turn the director off, so only the event moves, and commit a buffer a frame, as the
view does, so the occupancy counts arrive.

## Alternatives considered

- **Sampling with `clamp_to_zero`** — rejected: a filtered sample at the scene's edge would mix
  in black whenever the scene is scaled up, darkening the edge row with no lens at all. The
  explicit bounds check leaves samples inside the scene alone.
- **Raising the global top speed during an event** instead of each hit particle's — rejected:
  it would let the whole flock speed up, not what the event struck.
- **A drawn comet body** in the last pass — not done: the owner turned the orbs' drawing off,
  and what they asked for is the particles thrown. The comet shows through what it moves and
  lights.
- **Counting the occupancy on the CPU from read-back positions** — rejected: a million
  positions read back twice a second, where the atlas already holds the counts.
- **SIMD-group reductions for the count** — rejected: the Mac1 family (the 2015 MacBook Pro)
  doesn't have them; one atomic per occupied cell, about 33,000 at most, twice a second, costs
  too little to measure.

- **The director in the view rather than the renderer** — rejected: the clip and the snapshot
  would each need their own copy of the wiring, and the renderer already owns the events it
  starts.
- **Writing the directed values into `TuningValues`** — rejected: they'd snap, so the hue would
  step by a thousandth of a turn and the camera by a millimeter, and setting its dictionary
  each frame copies it.
- **Mood picks with no memory** — rejected: the clip's first run went field, shells, field and
  never reached a vortex in 140 s.
- **Light from the occupancy count alone** — rejected: a burst's scatter puts most of the light
  outside the sphere the count looks at, and the burst stayed dim.
- **Changing the analysis** for a cue — not needed: the onsets, bands and level gave every cue.

## Consequences

GPU time for the clip at 1,000,000 particles and 1920×1080 on the M1 Max: 6.63 ms a frame
before with the owner's values (6.89 with the lens on), 6.42 ms after with the same values and
6.81 ms at the new defaults (the slow camera orbit on), with shocks on every onset. The steer pass's six shocks and two comets cost about 0.4 ms of that
before the line cap; the cap paid back the rest. The event strengths were tuned from stills at
SDR headroom; on the owner's EDR screen the hit light has headroom to show as well, so it may
read stronger there. Every event parameter is a `Tune` case, so the owner can turn any of them
down, or to 0, in the panel.

For 99f, the clip's GPU time at the same size went from 6.81 ms a frame (7.82 at the 95th
percentile) before to 6.38 ms (7.57) after with the director on, and 6.78 ms with it off: the
shaders' additions cost nothing measurable, and with the drift off it's 6.78 ms too, so the
drift lowered it, likely by moving the camera back at times.
The director's constants (the cue thresholds, the moods, the reaches) were tuned on the test
pattern only, which has one tempo and a breakdown that drops 0.35 in the low bands; real
tracks filter the bass more gently, and the owner's screen will show whether breakdowns and
drops are found there. Any of its strengths can be turned to 0, and Director off restores the
panel's picture exactly.
