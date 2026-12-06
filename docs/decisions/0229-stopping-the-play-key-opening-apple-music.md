# 0229. Stopping the Play key opening Apple Music

- **Date:** 2026-12-03
- **Status:** superseded by `0241-leaving-the-play-key-to-macos.md`
- **Amended by:** [0237](0237-stopping-the-play-key-at-once.md): turning the service off also
  unloads it, so it takes effect at once, not at the next login.
- **See also:** [0093](0093-signal-path-stages-sonos-groups-receiver-keys.md) (the volume
  keys, the other keys the app asks about)

## Context

The owner (2026-12-03): "is it possible to make it so the media play button opens music
player instead of apple music when nothing is playing?" With no app in Now Playing, macOS's
remote control service, `com.apple.rcd`, opens Apple Music when the Play key is pressed. No
API lets another app take that over. Three ways around it were weighed: watching for Apple
Music and quitting it, as noTunes does, which only works while something keeps running and
also blocks opening Apple Music on purpose; a login helper that does the same with Music
Player closed, which is a second bundle in the `.app`; and turning off the service itself,
which lasts after the app quits, with nothing left running. The owner chose the last.

## Decision

**Turning it off.** `launchctl disable gui/<uid>/com.apple.rcd`, and `enable` to turn it
back on, run by the `LaunchdService` primitive. It needs no administrator and lasts across
logins. launchd refuses to signal Apple's service ("Not privileged to signal service"), so
the change takes effect at the next login, and both the question and the setting say so. The
app reads the state from `launchctl print-disabled` each time it shows it rather than keeping
a copy, since it can also be changed outside the app.

**Asking.** At launch, over the main window, the app asks once whether to turn the service
off: "Stop Opening Apple Music" or "No Thanks". It doesn't ask while the service is off
already. Either answer is final, recorded in the state file as `mediaKeys.askedAboutPlayKey`,
so a Mac that ran an earlier version is asked at its first launch of this one.

**The setting.** The Playback pane's Media Keys section has one checkbox, Stop the Play Key
from Opening Apple Music, that turns the service off and on. It isn't in the config file: the
system holds the value, and a config key would be a second copy that could disagree with it.

## Consequences

- If the service turns out to carry the media keys to other apps too, turning it off stops
  the keys reaching Music Player as well; unticking the setting puts it back
  (ADR 0237).
- The app runs `/bin/launchctl`, its first system tool besides the shell that relaunches it.
