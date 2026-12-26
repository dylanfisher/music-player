# 0608. The room's lights, and the visualizer's settings

- **Date:** 2026-12-25
- **Status:** accepted; the owner has judged the colors, not yet the settings or the long fade

## Context

The owner wanted the room's lights to follow the visualizer, tried it behind a launch flag and
liked it. It needed a place in Settings, with the few "big global things, not individual
parameters": the particle count, a frame rate limit and the displays it opens on. The trial also
showed the color on screen toggling between two very different ones, which the lights followed.

## Decision

**The player posts one color to one Home Assistant webhook, and Settings ▸ Visualizer says whether
and where.**

- **The color** is the one the eye sees: the GPU samples 128 by 72 points of the frame five times a
  second, and their blocks vote for a hue (`ScreenColor`). While a scheme comes in it is sent a
  second ahead (`ScreenColorLead`), about what the lights take. It has no brightness, which stays
  the room's. A post goes every half second while a song plays; ten seconds after the last, Home
  Assistant puts the lights back, so the player never has to.
- **The address is an ordinary setting** (`LightsAddress`), with the owner's agreement, because it
  must end in the integration's fixed ID, `visualizer_lights`. A webhook's ID is all Home Assistant
  asks for, so any other address would be a secret, and is refused without being repeated.
- **It must be `http` at an IP address on a network this Mac is on.** The form is checked wherever
  the setting is read. The network is checked as the window saves it and at each post, not in the
  file, or a laptop away from home would have a config the app refuses.
- **Two very different colors** (`LightTurn`): one 0.12 or more in CIE u′v′ from the last sent waits
  until it has held for 1.5 s, then goes with a 2.5 s fade, during which nothing else is sent. A
  flip back sooner sends nothing of it. A picture that never holds sends what it has after 4 s.
- **The particle count stays the tuning panel's value.** The row reads and writes it there
  (`OutsideChoice`), so the presets and snapshots keep it and there is one count.
- **The frame rate limit** holds frames to whole refreshes through `FramePacer`, so 60 on a 144 Hz
  display is an even 48. The flock's steps and its GPU budget go by the limited rate.
- **Where it opens** is its window, every display or across them all, as ADR 0533 arranges them.

## Alternatives considered

- **Easing in the Home Assistant integration** — rejected: it takes any `transition` already, so
  the player can do it with no change or restart there.
- **A color between the two during a flip** — rejected: red and blue average to a purple the
  picture hasn't got.
- **The address as a third secret** — rejected by the owner, on condition of the fixed ID.
- **A setting of its own for the particle count** — rejected: a second copy to keep the same as the
  panel's, or the owner's saved count dropped.
- **An integer field for the frame rate** — rejected: most numbers can't be shown evenly.
- **One named display to open on** — not built: the window opens on the display it was left on.

## Consequences

A sample takes 0.03 ms of GPU time, five times a second: at 2M particles and 2560x1440 the frames
with one and without were the same (5.1 ms in hard music, 3.0 in calm, on the owner's Mac). Its color
is picked off the frames' thread.
Another webhook, or Home Assistant behind `https` or a host name, can't be used. A real, lasting
change of color reaches the lights 1.5 to 2 s later than before. Which lights follow is chosen in
the integration. The evening light schedule there doesn't know of the visualizer yet.
