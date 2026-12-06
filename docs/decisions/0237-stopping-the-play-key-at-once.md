# 0237. Stopping the Play key at once

- **Date:** 2026-12-04
- **Status:** superseded by `0241-leaving-the-play-key-to-macos.md`
- **Amends:** [0229](0229-stopping-the-play-key-opening-apple-music.md) (the change takes
  effect at the next login)

## Context

The owner ticked Stop the Play Key from Opening Apple Music, and the Play key still opened it.
`launchctl disable` had recorded the service as off, but the running `rcd` was left alone, as
ADR 0229 expected. Killing `rcd` didn't help: launchd started it again, on demand, the next
time the Play key was pressed, because a disabled service stays loaded in the session until the
next login. `launchctl bootout gui/<uid>/com.apple.rcd` unloaded it without an administrator,
on macOS 26 and 12, and the Play key then opened nothing.

## Decision

**Turning the service off also unloads it**, with `launchctl bootout`, after `disable`.
**Turning it on loads it again**, with `launchctl bootstrap gui/<uid>` and its property list,
after `enable`. Each first asks `launchctl print` whether the service is loaded, status 0 for
loaded and 113 for not, and skips a step that's done already: `bootout` of a service not loaded
fails with status 3, and `bootstrap` of one that's loaded fails with status 5, the same status
as for one that's disabled.

## Consequences

- The question and the setting no longer say "from the next time you log in".
- Unticking the setting puts the service back at once, too.
