# 0422. A brightness change leaves the display link ticking

- **Date:** 2026-12-16
- **Status:** accepted

## Context

The owner: "when i change brightness the visualizer stutters." On an HDR screen the headroom,
`NSScreen.maximumExtendedDynamicRangeColorComponentValue`, follows the brightness, and AppKit
posts `NSApplication.didChangeScreenParametersNotification` each time it changes (the property's
documentation says so). A brightness key ramps the headroom over many steps, so one press posts
many notifications.

`VisualizerWindow` sent each one to `VisualizerView.screenChanged`, which followed the display
again, set `preferredFramesPerSecond` again, and called `DisplayTicks.displaysChanged`, which
stopped and started the live `CVDisplayLink` every time (ADR 0278 made the restart
unconditional, for a display that slept). `CVDisplayLinkStop` waits for a tick in flight and the
start puts the link on a new phase, so each notification could cost a frame, many times a
second while the brightness moved. The headroom itself needs none of it: `VisualizerView.collect`
reads it after every frame and posts it to the frames when it changes.

## Decision

**The link restarts only when it was just made, a display woke, the window moved to another
display, or that display's refresh changed.** `DisplayTicks.follow(display:)` does nothing for
the display it already follows, and notes a move; `displaysChanged(woke:refreshed:)` restarts
the link only for a move, a wake (`screensDidWakeNotification`, which the window passes as
`woke`) or a new refresh, which the view reports when `screen.maximumFramesPerSecond` differs
from the rate it set. A link made for the first display to wake starts as before. Any other
change of the screens, a brightness step or an arrangement change that leaves the window's
display and rate alone, leaves the link ticking; the view still reads the rate and headroom.

`VisualizerWindowTests.withEveryDisplayAsleepTheViewWaitsForOne` still has a wake stop and
start the link. `aChangeOfTheScreensParametersLeavesTheLinkTicking` posts three parameter
changes to an open window and expects no call on the link, not even a follow; it fails when
the restart is unconditional, and when the view follows the same display again.
`theTicksRestartOnlyForAWakeAMoveOrANewRefresh` drives `DisplayTicks` alone.

**No hysteresis on the accents' room.** `FlockRenderer.hasAccentRoom` switches the frame
between the accents' pipelines and the plain ones as the headroom crosses the room's threshold,
and a brightness ramp can cross it back and forth. The switch costs no compile after the first
(the accents compile once, off the frames' thread, ADR 0257) and draws the same picture at the
threshold, so it isn't a known cause of the stutter; a hysteresis needs state the static test
doesn't have, in `FlockRenderer`, which is at its file length limit. Left as it is.

## Consequences

A brightness change no longer stops the frames. Whether a display link left running through an
arrangement change, with the window's display and rate the same, keeps its pace is not
documented; a wake still restarts it, and the frame journal (ADR 0423) records each screen
change and whether the link restarted, so a stall after one would show there.
