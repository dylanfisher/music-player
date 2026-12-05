# 0238. Open on Discogs opens the master

- **Date:** 2026-12-04
- **Status:** accepted
- **Amends:** [0205](0205-recommendations-in-the-player.md) (Open on Discogs in
  Recommendations)

## Context

Open on Discogs, ⇧⌘D, always opened a track's release page, though the index keeps the
master id too, `DISCOGS_MASTER_ID` as YATE writes it, "m542". The owner looks an album up by
its master far more often than by its pressing, and asked for the master page by default,
with a setting for the release page.

## Decision

**A setting, Open on Discogs (`library.discogsPage`), chooses Master or Release, Master
unless set.** It lives in Settings ▸ Library with the other browsing settings. A release with
no master id opens its own page either way.

- **⇧⌘D** reads the first selected track's master id from the index beside its release id.
  The value is read with or without its "m", as the Discogs Master ID column sorts it.
- **Get Info's Open on Discogs** takes the master of the release its Discogs tab shows, from
  the first track carrying that release and a master id. A typed release no track carries has
  no master the window knows, so it opens the release; the catalog read for the tab isn't
  waited for.
- **Recommendations' Open on Discogs** opens, with Release chosen, the release that stands
  for a master album, the reply's `release_id`, and the master when there is none.
- **The Discogs tagger's buttons still open the release.** Its sheets are about telling one
  release of a master from another, so its master's page would be the wrong page.
- The command is renamed from Open Discogs Release to Open on Discogs, the buttons' title, so
  the one title fits both choices. Its id, `track.openDiscogsRelease`, stays, so a shortcut
  set for it keeps working.

## Consequences

- Files tagged without a master id open the release page, as before.
