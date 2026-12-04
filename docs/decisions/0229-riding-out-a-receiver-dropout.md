# 0229. Riding out a receiver's dropout

- **Date:** 2026-12-03
- **Status:** accepted
- **Amends:** [0039](0039-network-control.md) (no retry of a dropped receiver connection),
  [0223](0223-falling-back-to-system-default.md) (an output's return leaves playback paused)

## Context

On 2026-12-03 the Denon AVR-X1800H stopped answering for about 15 s: two polls timed out, its
UPnP control URL answered 404 three times, then it answered again. Ping and its ports were fine
before and after, so its network module most likely restarted. The app counted it gone after
three failed polls, fell back to System Default paused, and moved back to it paused when it
answered (ADR 0223). The receiver control connection dropped too and wasn't tried again, so the
next volume key waited on a 3 s SSDP search before anything went out. The owner asked whether
the app could ride out a dropout, and agreed to: play again when the receiver returns, try the
dropped control connection again, and skip the search for a receiver that answered before.

Waiting longer before counting the renderer gone was considered and dropped. A receiver whose
network restarts comes back stopped, and a stop mid-track ends the track as stopped on the
renderer; the loss and return path already reloads the track where it was.

## Decision

**An output's return resumes what its loss paused.** The engine notes when a loss paused
playback. When that output reports its return within `resumeWithinSeconds` (120 s), and nobody
pressed Play, Pause or Stop or chose another output since, the engine plays. This holds for a
renderer, the fallback's own return path, and a device such as a DAC. A return later than that
stays paused as before, so a receiver switched off in the evening doesn't start playing when
it's switched on the next day. A loss while paused stays paused.

**A dropped receiver connection is tried again.** After a connection that had answered ends
as refused, dropped or timed out, receiver control connects to the same address again every
`reconnectSeconds` (3 s), up to `reconnectTries` (10) times, showing it connecting meanwhile and
reporting nothing until the last try fails. Commands given meanwhile wait, up to 16, and go out
once it answers. A silent connection isn't tried again: another app holds the receiver's one
control slot, and a try would fight it for the slot. Nor is a receiver that sent an overlong
line or flooded.

**A command tries the receiver's last address before searching.** Receiver control keeps the
address the receiver last answered at until it's stopped. A command with no connection
connects there first, and searches only when that connection doesn't answer, so a receiver
that moved by DHCP is still found.

## Alternatives considered

- **More failed polls before a renderer counts as gone.** Rejected, for the reason above: it
  turns a dropout into a stopped track.
- **Resuming on any return, however late.** Rejected: music starting on its own hours later.
- **Retrying the receiver connection without limit.** Rejected: a receiver switched off would
  be tried for good, and each try could take a slot an app on a phone wants.

## Consequences

- A dropout of the receiver of up to two minutes pauses the music and plays it again, from
  where it was, a few seconds after the receiver answers.
- The volume keys work again within about 3 s of the receiver's return, without a search.
- Unplugging a DAC and plugging it back in within two minutes resumes playback.
