# 0241. Leaving the Play key to macOS

- **Date:** 2026-12-05
- **Status:** accepted
- **Supersedes:** [0229](0229-stopping-the-play-key-opening-apple-music.md) and
  [0237](0237-stopping-the-play-key-at-once.md) (turning off `com.apple.rcd`)

## Context

The owner ticked Stop the Play Key from Opening Apple Music, and then no media key worked at all:
Play, Pause, Next and Previous reached no app, Music Player included. `com.apple.rcd` doesn't only
open Apple Music. It's the service that sends those keys to the app in Now Playing, so turning it
off stops them everywhere, as ADR 0229's consequences feared. The owner wants the keys to keep
working for every app, and macOS has no way to turn off only the part that opens Apple Music:
no setting, no `defaults` key, and Apple Music sits under System Integrity Protection.

## Decision

**The app no longer touches `com.apple.rcd`.** The launch's question, the Playback pane's Media
Keys section, the `mediaKeys.askedAboutPlayKey` state key and the `LaunchdService` primitive are
gone. Stopping the Play key opening Apple Music is left to a tool outside the app, such as
noTunes, which quits Apple Music as it opens and leaves the keys alone.

## Alternatives considered

- **Keeping the setting with a warning** — rejected: what it turns off is every app's media keys,
  which nobody wants in exchange for not opening Apple Music.
- **Quitting Apple Music from inside Music Player** — not done for now: it only works while Music
  Player is open. The owner will try noTunes, or an alternative, first.

## Consequences

- A Mac where the setting was ticked keeps the service off after this version, with no way back in
  the app. It's put back with `launchctl enable gui/$(id -u)/com.apple.rcd` and then `launchctl
  bootstrap gui/$(id -u) /System/Library/LaunchAgents/com.apple.rcd.plist`; the owner's Macs were
  put back that way.
- A Mac that was asked the question has `mediaKeys.askedAboutPlayKey` in its state file. Its first
  launch of this version drops the key, says so once as it does for any key the schema no longer
  has, and the next save writes over it.
