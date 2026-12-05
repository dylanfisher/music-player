# 0239. Renaming a track table column

- **Date:** 2026-12-05
- **Status:** accepted
- **Amends:** [0227](0227-the-community-rating-column.md) (the column's title)

## Context

The owner asked for the Community Rating column to be titled Discogs Rating, and for a way to
give any track table column a title of their own, such as just "Rating" for that one: a first
item in the header's right-click menu to type it in, kept with the rest of the config.

## Decision

**Community Rating is titled Discogs Rating** wherever the column's title shows: the header,
the header's menu and the smart playlist fields.

**A new config key, `browser.columnTitles`**, holds the user's titles by column name, such as
`{"communityRating": "Rating"}`. A column it doesn't list keeps its own title. It's
`.windowState`, as `browser.columnGroupings` is (ADR 0106), so the Settings window has no row
for it; the header menu is where it changes, and the file can be edited by hand. A name that
isn't a track column, or an empty title, is a problem in the file, which blocks it as any bad
value does, so a typo doesn't go unnoticed.

**The header menu's first items act on the column right-clicked**: Rename “Title”…, which asks
for the title in a sheet filled with the current one, and Use Default Title, once the column
has one of the user's. A rename to the column's own title takes the user's away. A right-click
past the last column adds neither. As for the groupings, the menu only asks: the headers change
once the config file holds the titles.

- **What the user's title changes.** The track table's header, and the timeline's, which shows
  the same columns. The header's tooltip keeps the column's own title, and the menu's column
  list shows both, "Discogs Rating (Rating)", so a renamed column still reads apart from one
  whose own title is the same, here the star Rating column. Sorting, smart playlists and every
  other place a column is named keep its own title.
- **Now Playing**, which shows no header title for its width, shows the user's if they give it
  one.

Rejected keeping the titles in the state file with the column widths: the owner asked for them
in the config, and like the groupings they are a choice to sync to the other Macs, not this
Mac's window layout.
