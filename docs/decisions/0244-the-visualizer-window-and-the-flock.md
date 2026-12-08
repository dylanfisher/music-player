# 0244. The visualizer window and the flock

- **Date:** 2026-12-07
- **Status:** accepted

## Context

Phase 99b draws what 99a's tap and analysis (ADR 0243) hear: a window with a flock of up to a
million particles in the manner of Magnetosphere, a zero-gravity fluid rather than a uniform
cloud, in HDR on a screen with the headroom, and still running on the 2015 MacBook Pro (Iris
Pro, or a Radeon R9 M370X) on macOS 12. The owner asked for no third-party dependency.

## Decision

**Metal, MetalKit and QuartzCore, nothing else.** A million particles a frame is GPU work;
Core Animation or Core Image can't steer them, and a game engine or a wrapper is a dependency.
The feature `Visualizer` splits `FlockRenderer`, which holds the device, pipelines, buffers and
textures and draws one frame into any texture it's given, from `VisualizerView`, the `MTKView`
that hands it the drawable. The tests hand it an offscreen texture and read the pixels back.

**Shaders are source in a Swift string,** `FlockShaders.source`, compiled with
`makeLibrary(source:options:)` when the renderer is made: `swift build` compiles no `.metal`
file, and a build step to make a `.metallib` would be a second build system. The language
version is set to 2.4, the newest macOS 12 has, and the source uses nothing past the Mac1
family: whole threadgroups only (no uneven dispatch), no atomics on floats, no mesh shaders or
ray tracing. A compile error is thrown with the compiler's text, and the window shows it.

**A grid in place of a neighbor search.** Each frame every particle is drawn as a one-pixel
point into a 64³ grid, laid out as an 8 by 8 atlas of 64 by 64 slices in one 512 by 512
`rgba16Float` texture, with additive blending: velocity times weight in rgb and weight in a.
The weight makes a sphere filled evenly read 1, so the half floats stay in their precise range
at any count. A compute kernel then samples the grid trilinearly at each particle (two
bilinear samples, each kept inside its slice's tile, mixed) and steers: alignment toward the
cell's mean velocity; cohesion and separation along the density gradient, toward the crowd
below a settling density and away above it; an ABC flow, divergence free, whose phases drift,
so the flock keeps moving, its large-scale term less its mean over the unit ball (left in, that
mean carried the whole flock off center); a speed band; a weak spring to the center; and a
pull back once it's outside a unit sphere. The gradient is taken once per cell, from the cells
two away, into a second atlas laid out like the first, so a particle samples the grid 4 times
instead of 14. A one-sided difference at the particle would save samples too, but the
particle's own splat biases it the same way on every axis and the flock drifts along (1, 1, 1). The
cost is linear in the count, and the gradient step of two cells gives sheets and voids a few
cells wide. Positions and velocities live in private buffers, seeded from a hash of the index,
so every run, and every test, starts the same.

**HDR.** The particles add a little light each into an `rgba16Float` scene target, so a dense
part counts its particles above 1. The view's layer is `rgba16Float` with
`wantsExtendedDynamicRangeContent`, in extended linear Display P3: the screens with headroom
here (the Studio Display XDR, MacBook Pro screens) are P3, and 99c's colors can use the gamut;
an sRGB screen is converted by the system. The last pass maps scene light to the screen's
headroom, `NSScreen.maximumExtendedDynamicRangeColorComponentValue`: unchanged up to a knee
(80% of the headroom, at most 1, so SDR white looks as it would without EDR), then
`knee + room · (1 − e^(−(x − knee)/room))`, slope 1 at the knee and never past the headroom, on
the brightest channel so a highlight keeps its hue. On an SDR screen the headroom is 1, so
nothing above 1 is written. The headroom follows the screen's brightness, so it's read each
frame (a property read), and on a screen change or a change to the screens' parameters, which
also set the frame rate again.

**Tiers.** A million particles where the GPU supports an Apple family
(`supportsFamily(.apple1)`, true only on Apple silicon; Intel integrated GPUs report
`hasUnifiedMemory` too, so that can't tell them apart), 150,000 otherwise, until the 2015 MacBook Pro is measured from the window's stats line (the I key: the
frame interval, fps, the count and the headroom). Brightness per particle scales with the
scene's pixels over the count, so a smaller tier looks as bright, and each particle's line
spans more frames of its motion (up to 3), so it looks as full. If the frames run later than
the screen's interval (by a fifth, on the 5% running average) for 2 s, `ParticleBudget`, which
`VisualizerModel` holds, halves the count, down to 50,000; it never rises again while the window
is open, so the picture doesn't step up and down, and a pause forgets a late run. The buffers
keep the full count; only the first particles are stepped and drawn. The current Metal
feature tables give `rgba16Float` every capability, blending and filtering included, in every
family they list; they no longer list Mac1, which the 2015 Mac's GPUs are, and its hardware
checkpoint confirms it.

**When it draws.** `VisualizerModel` holds the rules, without AppKit: the view draws, at the
screen's top rate, only while the window is open, not occluded and not miniaturized; paused,
`MTKView` stops its display link, so nothing is simulated or drawn. A frame steps the time since
the last one, at most 1/30 s, and the first frame after a pause steps one nominal frame, so
the flock doesn't jump. Closing the window releases the renderer, and with it every Metal
resource.

**The tap stays on while the window is open,** drawing or not, which amends the plan's "only
while it draws": a tap turned on shows nothing until audio queued after that moment plays, up
to about 8 s (ADR 0243), so a window uncovered or brought back from the Dock would show an
unforced flock for seconds each time. The tap's cost, a copy on the control thread, is small
next to that. It's off when the window closes. `FlockAudio` checks each frame that the output
it taps is still the one in use and moves to the new one otherwise; an output changed while
the window is paused is picked up at the next drawn frame.

**The orbs (99c).** `Orbs` holds four, one per band group: the analyzer's low group (on the low
onset), its mid group in two halves (both on the mid onset) and its high group (on the high
onset). Each sits at a corner of a tetrahedron that turns slowly about a drifting axis, swinging
in and out a little, so the orbs stay spread out and balanced about the center: on independent
paths they bunched on one side and dragged the flock off the screen. Each has a spin axis that
drifts, and a radius and strength that grow with its bands' energy and jump with its onset
pulse; with nothing tapped (no audio, UPnP, DoP) they idle at strength 0.3, so the flock still
swirls. Per orb the steering adds, with the falloff e^(−(d/7r)²): a push outward inside a shell
at 2.2 radii and a pull inward beyond it, so particles gather around an orb rather than on it;
a push around its axis; and an outward kick on its onset. The constants live once in `Orbs` and
`FlockRenderer` and reach the shaders as uniforms; `Orbs.acceleration` states the force in Swift
for the tests. The level raises the top speed. The orbs are `Orb` structs of float4s passed
with `setBytes`, their screen position and radius projected on the CPU for the last pass.

**The picture (99c).** Each particle is a line over the way it moved this frame, two vertices,
with the same light whatever its length, and the scene is no longer cleared but kept as a
running average of the frames weighted by e^(−age/0.08 s): one full-screen blend pass scales
what it holds and the new frame is added at the weight that keeps the light the same, the
first frame after a resize at full weight. The two together give continuous streaks: points
alone left dotted trails at 60 Hz, and lines over the whole trail cost more fragments than the
blend pass at every size. Particles take the hue of the orbs that pull on them most (weighted
by strength over the fourth power of the distance), brighten with speed, and go toward white
only where fast and above the settling density. The palette is four steps of 0.045 around a
base hue that swings between cyan and violet over five minutes, saturation 0.7, so the colors
stay related. The last pass, per orb within 16 radii: samples the scene from farther out and
turned a little, so the flock looks drawn in and around it (the lens); adds a core (7 times its
strength at the peak, half toward white), a halo, and on an onset a ring that leaves the core as
the pulse decays, brightest along seven rays. The core is past SDR white even idling, so
headroom 4 shows something above 1 by construction. The shoulder already scales by the
brightest channel, so a core keeps its hue at any headroom; a test checks it at 1, 4 and 16.

**Cost (99c).** On the M1 Max, 1,000,000 particles take 6.2 ms of GPU a frame into 1920 by 1200
(the default window on a Retina screen), 8.2 ms full screen at 6016 by 3384. Drawing the lines
costs with the scene's pixels and the primitives, not the vertex math, so a scene bigger than
1920 by 1200 is drawn at that size and the last pass scales it up; the orbs are drawn at full
size. A bigger screen is seen from far enough off not to tell.

## Consequences

- A window snapshot can't read a Metal layer, so `--snapshot-of visualizer` steps the flock
  600 frames and shows one frame rendered offscreen, mapped for SDR, as an image over the view.
- The look is tuned against frames rendered offscreen from generated features (a kick on
  every beat, a snare, hats, moving bands): `VISUALIZER_CLIP=1 swift test --filter
  FlockClipTests` writes PNGs to `.build/visualizer-clip/` and prints the GPU time per frame.
- Rejected: a neighbor search (sorting a million particles a frame, and much more code); a
  `.metal` file (no build support in SwiftPM); a 3D texture for the grid (drawing into its
  slices needs layered rendering where the atlas needs only points); `rgba32Float` for the
  grid (the tables list no filtering for it on most families, and it doubles the traffic).
