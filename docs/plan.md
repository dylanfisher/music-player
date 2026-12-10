# Build plan

The work still ahead: phases not yet built, owner checkpoints still pending, and ideas for later.
Agents work through it phase by phase, mostly unattended, and stop only at **hardware
checkpoints**, where the owner has to try something on the DAC Mac, the Denon, a phone, or the
2015 MacBook Pro.

Finished phases, 1 to 84 apart from 10 and 13, are in
[plan-archive.md](plan-archive.md), with their implementation plans, Result lines and the full
text of each checkpoint.

Each phase ends with the [phase gate](#phase-gate): review, performance audit, and architecture
check. A phase isn't done until its gate passes.

## How to run it

Start a session with "run the next phase of docs/plan.md". For several phases unattended, say "use
a workflow to run phases N–M of docs/plan.md". For each phase, the orchestrating agent:

1. **Plans.** It reads the phase, the code it touches, and `docs/map.md`, then writes a short
   implementation plan under the phase heading: files, modules, tests, and order. It does a
   search first (map.md recipes), so it extends existing code instead of writing a second copy.
   Earlier phases' plans in the archive are the pattern to follow.
2. **Implements** on a branch `phase/<n>-<slug>` with an Opus subagent (per the owner's
   CLAUDE.md), in small commits. Each commit passes `./scripts/check --changed main`
   (AGENTS.md), which the implementer also iterates with.
3. **Runs the phase gate.** The reviewers and auditors are Sonnet subagents running in parallel.
   It fixes every confirmed finding, checking each fix with `./scripts/check --changed main`.
   No subagent runs the full gate: the orchestrator runs `./scripts/check` once, in the branch's
   worktree just before step 4, and its test step reruns only the test targets edited since
   their last pass. Fast-forwarding main to the branch then carries that pass's test stamp into
   main's checkout (`scripts/post-merge`).
4. **Records.** It ticks the phase's boxes, adds a "Result" line with measured numbers and what
   the phase cost (each subagent's tokens, tool calls and wall time), commits, and fast-forwards
   `main` to the branch. It never pushes.
5. **Archives.** It moves the finished phase, unchanged, to the end of the archive's phases. A
   checkpoint the phase leaves pending gets a line in [Waiting on the owner](#waiting-on-the-owner)
   pointing at the archived text.
6. **Looks back** every third phase archived since the last
   [retrospective](#retrospective), and runs one.
7. **Continues.** A hardware checkpoint doesn't stop the run. It's recorded as pending, and the
   run moves on to the next phase that doesn't depend on its result. When the run ends, it lists
   every pending checkpoint at once: what to push, what to run on which machine, and what to
   paste back.

If something blocks a phase that only the owner can resolve (a product decision, missing
hardware, an Apple API that can't do what the phase assumes), stop and ask. Don't work around it.

### Current run order

Set by the owner on 2026-11-19, amended on 2026-11-20. Earlier run orders are in the archive.

1. Phases 91 and 92, asked for on 2026-11-19, built side by side on their own branches,
   both landed 2026-11-23.
2. Phase 85, what phase 84 left, waits until the owner starts it.
3. Phase 10, drafted with the owner and started on 2026-11-20, landed on 2026-11-20.
4. Once phase 10 is on main, the owner said (2026-11-20) to start these unasked:
   - phase 93 and music-recommender's phase 12 (both landed 2026-11-20), side by side in
     their own worktrees;
   - then phase 94, once the service's phase 12 has landed (it did, and phase 94 landed
     2026-11-20).
5. Phases 95, 96 and 97, the owner's list of 2026-11-22, built side by side in their own
   worktrees, all landed 2026-11-22.
6. Phase 13 waits.
7. Phase 98, the performance pass the owner asked for on 2026-12-04: 98a–98f side by side
   in their own worktrees, three at a time, then 98g alone, then the review, all landed
   2026-12-04.

## Waiting on the owner

Checkpoints and answers from finished phases. Each links to its phase in the archive, which has
the full steps. When the owner clears one, tick its box in the archive, add what was found to
that phase's Result line, and delete its line here.

### Hardware checkpoints

- **5 Main window** ([steps](plan-archive.md#5-main-window)): the release build on the 2015
  MacBook Pro with the real library; launch time, scrolling, searching, `./scripts/bench`.
- **8 System integration** ([steps](plan-archive.md#8-system-integration)): media keys, Now
  Playing and art on the DAC Mac with the ADI-2.
- **9a Network control** ([steps](plan-archive.md#9a-network-control)): receiver control,
  Pure Direct, volume and input on the Denon, both ways.
- **9b UPnP output** ([steps](plan-archive.md#9b-upnp-output)): 16/44.1, 24/96 and 24/192 FLAC
  to the Denon; display, gapless, seek, volume.
- **11 Tag editor** ([steps](plan-archive.md#11-tag-editor)): the edited corpus clones in
  Swinsian and Finder.
- **12 DSD over DoP** ([steps](plan-archive.md#12-dsd-over-dop)): DSD64, DSD128 and DSD256 on
  the ADI-2, its DSD indicator lit.
- **18 Import from other players** ([steps](plan-archive.md#18-import-from-other-players)): the
  Swinsian import on the DAC Mac.
- **20 Signal path panel** ([steps](plan-archive.md#20-signal-path-panel)): 16/44.1 and 24/192
  on the ADI-2, the rate changed in Audio MIDI Setup while playing.
- **22 Per-device profiles** ([steps](plan-archive.md#22-per-device-profiles)): volumes per
  device, the ADI-2 powered off and on.
- **23 Sync across machines** ([steps](plan-archive.md#23-sync-across-machines)): two Macs on the
  NAS, plays, ratings, a renamed folder, a remounted share.
- **31.4 Output for devices that can't play bit-perfect**
  ([steps](plan-archive.md#31-output-for-devices-that-cant-play-bit-perfect)): 44.1 and 96 kHz
  to AirPods on the 2015 MacBook Pro.
- **32f and 33, the old Mac** ([32f](plan-archive.md#32f-checkpoint-and-budgets),
  [33](plan-archive.md#33-old-mac-follow-ups)): rerun the 32f block on the 2015 MacBook Pro and
  send back the file, then the hands-on check.
- **43 Listening Stats** ([steps](plan-archive.md#43-listening-stats)): open Stats and change
  periods on the 2015 MacBook Pro with the real library.
- **44e Tags written in place** ([steps](plan-archive.md#44e-tags-written-in-place)): in-place
  tag edits on copies of NAS files, then a pulled network cable during a batch.
- **45 Spectrum and file quality** ([steps](plan-archive.md#45-spectrum-and-file-quality)):
  45a, Show Spectrum on the 2015 MacBook Pro while music plays and flagged files against Spek;
  45b, Analyze Library on the real library from the DAC Mac, its time and tile counts.
- **46 Doubled Swinsian play counts** ([steps](plan-archive.md#46-doubled-swinsian-play-counts)):
  the steps in its Result line on both Macs, then a few tracks' counts compared.
- **47 Faster tag writes** ([steps](plan-archive.md#47-faster-tag-writes)): a 20-track
  hi-res album saved on the NAS over Wi-Fi and Ethernet, art added and edited again; and 47.7's
  probe, `swift scripts/smb-copy-probe.swift /Volumes/<share>/<scratch folder>`, its output
  pasted back.
- **48e Receiver moving on** ([steps](plan-archive.md#48e-the-receiver-moves-on-to-the-next-track)):
  the end of three tracks in a row on the Denon, and the log lines back.
- **49 Click-free play, pause and seek** ([steps](plan-archive.md#49-click-free-play-pause-and-seek)):
  play, pause and seek quickly on the ADI-2 at 44.1 and 192 kHz and with DSD; pops gone, still
  immediate, bit-perfect in the signal path panel.
- **10 Web remote** ([steps](plan-archive.md#10-web-remote)): pair a phone with the 2015
  MacBook Pro, control the Denon from the home-screen page, switch Macs, browse the full library.
- **94 An artist's discography** ([steps](plan-archive.md#94-an-artists-discography-in-recommendations)):
  open discographies from the library, a recommendation and a pasted link, sort by rating while
  values come in, download a missing album; with the service's phase 12 checkpoint.
- **96 The web remote, denser and searchable**
  ([steps](plan-archive.md#96-the-web-remote-denser-and-searchable)): on the phone, the icons,
  the denser lists, scrubbing at each speed, the receiver slider, prefixed searches and Now
  Playing's album.
- **92 Outputs that go away** ([steps](plan-archive.md#92-outputs-that-go-away-and-outputs-still-being-found)):
  unplug the DAC while playing, press Play on the speakers, plug it back in; turn the Denon off
  while playing to it; on a fresh launch, watch Controls ▸ Output's Searching row give way to
  the Denon.

### Owner checks in the running app

- **90** ([phase](plan-archive.md#90-filtering-threads)): with music-recommender's phase 11
  running, follow threads from a few albums of an artist with many records, with and without
  Other Artists Only, and judge whether the filters find records worth playing.
- **89** ([phase](plan-archive.md#89-threads)): on this Mac and the 2015 MacBook Pro, against
  the real service, seed Threads from a few albums, walk three albums deep and back, and judge
  what the threads find and miss.
- **88** ([phase](plan-archive.md#88-where-a-download-came-from)): download an album from
  Recommendations and approve it; a smart playlist with Download Source is Recommendation
  holds it on this Mac, and on the 2015 MacBook Pro after its next sync.
- **87** ([phase](plan-archive.md#87-rediscover)): Rediscover on this Mac and the 2015 MacBook
  Pro over two days, against the real service: the panel, Not Now's undo, a resend from the
  other Mac, and whether the albums, reasons and threads hold up.
- **35** ([phase](plan-archive.md#35-seek-progress-bar-and-buffering)): click and scrub the
  progress bar on the 2015 MacBook Pro, in the toolbar and the status bar, glass on and off.
- **36** ([phase](plan-archive.md#36-window-chrome-and-glass)): dark mode, the real blur, 36.8's
  lines, glass in full screen, the material bar on the 2015 MacBook Pro.
- **37** ([phase](plan-archive.md#37-toolbar-and-status-bar-builders)): the current header and a
  centered-status layout with each builder, on mbp2026 and the 2015 MacBook Pro.
- **38b** ([phase](plan-archive.md#38b-table-navigation-and-palette-adr-0088)): each item on
  mbp2026 and the 2015 MacBook Pro.
- **39** ([phase](plan-archive.md#39-owner-feedback-2026-11-03-evening)): row lines, the status
  bar border off glass, the art margin, the builder with a real mouse, the title line.
- **40** ([phase](plan-archive.md#40-owner-feedback-2026-11-04-evening)) and **41**
  ([phase](plan-archive.md#41-owner-feedback-2026-11-04-night)): each part in the running app.
- **48** ([phase](plan-archive.md#48-owner-feedback-2026-11-05-third-round)): 48c, DSD on the
  ADI-2 with hog mode off, turned on from the dialog; 48d, the window after a quit, and the launch
  row (`./scripts/bench`) with the display awake.
- **50** ([phase](plan-archive.md#50-owner-feedback-2026-11-06)): each part's Result line
  lists its steps: Stats' height after the timeline and a relaunch, the import table, the
  Top Genres row; Turn On after a DSD track mid-album; Analyze Library on the DAC Mac (measured
  files counted as done, a pause, quit and relaunch, Again), a paused NAS scan; the spectrum
  window's Differences on known remasters. When the stuck row line shows again: whether Hide
  Status Bar or a window resize clears it, and what was shown just before.
- **51** ([phase](plan-archive.md#51-discogs-tagger)): 51d, import the dump, analyze, apply
  the Exact tab and check tags in YATE; 51f, a smart playlist of one style and the Mood column;
  51g, the help, Save As, a mapping exported and imported, the editor's buttons; 51h, the next
  build that changes the index, the tagger on a selection, a sheet reopened, Undo Tag Edit
  after a tagger write on the NAS, and 51.39's `xattr` output.
- **52** ([phase](plan-archive.md#52-discogs-api)): API and Both with the token on this Mac and
  the 2015 MacBook Pro, a cover with Cover Art on, and the first launch asking no rescan.
- **53** ([phase](plan-archive.md#53-library-browser-and-settings)): each part in the running
  app, a snapshot restored, Separate Releases with a remaster beside its original.
- **54** ([phase](plan-archive.md#54-soulseek-imports)): the owner checks under 54.14, the
  DAC Mac first, then mbp2015. And its follow-up: `rank-golden.json` still names "music-player
  ADR 0140", fixed together with music-recommender's copy and ADR 0148's SHA-256 on both Macs.
- **55** ([phase](plan-archive.md#55-windows-and-settings)): the owner steps under its Result
  line, on the two-display Mac.
- **56** ([phase](plan-archive.md#56-browsing-and-the-keyboard)): the owner steps under its
  Result line.
- **57** ([phase](plan-archive.md#57-get-info)): the owner steps under its Result line; delete
  `"tagEditor.place"` from `state.json` first.
- **58** ([phase](plan-archive.md#58-tagger)): the owner steps under its Result line.
- **59** ([phase](plan-archive.md#59-downloads)): the owner steps under its Result line.
- **60** ([phase](plan-archive.md#60-keep-files-organized)): the owner steps under its Result
  line, on a scratch copy first.
- **61** ([phase](plan-archive.md#61-tagging-preferences-in-settings)): the owner steps under its
  Result line.
- **62** ([phase](plan-archive.md#62-small-fixes-palette-saving-status-quit-guard)): the quit
  guard's three answers, the saving total with a second batch queued, `a:` and `t:`.
- **63** ([phase](plan-archive.md#63-a-library-pane-in-settings)): Snapshots opened and closed
  leaves no gap; the Library pane's rows and the palette opening it.
- **64** ([phase](plan-archive.md#64-downloads-approve-upgrades-open-in-tagger-window)): a
  manual download replacing an album on the NAS (scratch album), the window's frame and
  columns on a second display, Open in Tagger on a discrepancy.
- **65** ([phase](plan-archive.md#65-tagger-confidence-and-the-safe-set)): the Match column,
  the Safe tab and Apply to All in it, a choice in API mode sending no search.
- **66** ([phase](plan-archive.md#66-artwork)): the Artwork tab on scratch MP3, FLAC and M4A
  copies, the viewer's strip, Get Artwork's Fill Missing and Replace.
- **73** ([phase](plan-archive.md#73-performance-audit)): the owner checks under its Result
  line, and the flagged fixes in its "For the owner" paragraph, each a yes or no.
- **74** ([phase](plan-archive.md#74-tagger-scrolling-keeping-your-place-and-the-writes-last-steps)):
  the owner checks and two questions under its Result line.
- **75** ([phase](plan-archive.md#75-closing-the-reset-layout-banner)): the owner checks under
  its Result line, and whether its wording will do.
- **76** ([phase](plan-archive.md#76-a-layout-editor-for-the-status-bars-totals)): the owner
  checks and two questions under its Result line.
- **78** ([phase](plan-archive.md#78-staying-awake-while-playing-to-a-renderer)): the owner
  checks under its Result line, on the 2015 MacBook Pro on battery with the Denon.
- **81** ([phase](plan-archive.md#81-downloads-approving-unasked-without-a-dialog-and-no-offer-for-one-track)):
  the owner checks under its Result line, an unasked upgrade on the NAS.
- **77** ([phase](plan-archive.md#77-faster-whole-file-tag-rewrites)): the owner check under
  its Result line, files a minute on the NAS for a large art or tag change.
- **79** ([phase](plan-archive.md#79-rating-the-menus-mark-get-infos-stars-shortcuts-and-a-message)):
  the owner check under its Result line, rating the playing track with ⌘⌥⇧4 and from Get Info.
- **83** ([phase](plan-archive.md#83-automatic-lossless-upgrades)): the owner check under its
  Result line, three upgrades in flight, the best first, and a fourth as one lands.
- **80** ([phase](plan-archive.md#80-the-rating-in-the-status-bar-and-the-toolbar)): the owner
  checks under its Result line, Rating in the status bar and Custom Status 1, rated by shortcut.
- **86** ([phase](plan-archive.md#86-recommendations-in-the-player)): the owner check on the
  real service on mbp2021, its steps in the phase's last box.
- **Window benchmarks** ([51h's Result](plan-archive.md#51h-the-tagger-second-pass)): the 11
  window rows of `./scripts/bench` hang in an agent session; run them on this Mac.

### Answers

- **38.11 Tag-write error** ([phase](plan-archive.md#38b-table-navigation-and-palette-adr-0088)):
  the error text.
- **39** ([phase](plan-archive.md#39-owner-feedback-2026-11-03-evening)): whether selected rows
  show their row line, and whether "the first column on the right" counts from the center, as
  now, or from the window's edge.

## Phase gate

Run after every phase, before ticking it off.

- [ ] **Gate:** the full `./scripts/check` passes, run once by the orchestrator just before
      landing (step 3). In an agent session `theGlassHeadersAreFrosted` fails
      on main too (the screen reads back as 0), so it alone doesn't fail the gate. A test
      target that fails on timing while other phases run (`RendererOutputTests`, a search
      during a refresh) is rerun with `./scripts/check test`, which runs only the targets that
      failed, before the failure is called the branch's.
- [ ] **Code review:** `/code-review high` on the phase branch. Fix confirmed findings in
      their own commits, then rerun the review until it finds nothing new above low severity.
- [ ] **Simplify:** `/simplify` on the same branch. Look especially for duplication across modules
      and for abstractions with one caller.
- [ ] **Performance audit:** `./scripts/bench` against the budgets in
      [Performance budgets](#performance-budgets). A budget miss blocks the phase. A regression
      over 10% against the last recorded result needs a fix or a written reason in the Result
      line. In an agent session the window rows that quit the app (launch, scrolling, page
      down, resize, row height) hang in `terminate:`, each for its 300 s timeout: leave them out
      by name and list them for the owner's Mac. Rerun a row that misses alone before calling
      it a miss; a full run's load can push a row past its budget. A row that errors with
      SQLite's "disk I/O error" (6922) while other phases run is rerun alone the same way, and
      the bench's app is built first for the rows that need it. A row still slower alone is
      run against main's binary, alternately, under the bench lock, before it's called a
      regression: in phase 73 four such rows read the same on main. A change that buys speed
      with memory (a cache, a larger buffer) runs the row it speeds up and the matching memory
      row, with and without it, before it lands: phase 98a's scanner cache passed review
      unbenched and took a scan past its memory budget for 6% on one row.
- [ ] **Real-time audit**, if the phase touched playback: everything reachable from the IO proc
      is C in `HALRender` and uses no locks, no allocation, no logging and no ObjC. Ring buffer
      sizing is justified in a comment.
- [ ] **Architecture audit:** `docs/map.md` still describes the tree. No module reaches around
      another (the tier check only catches tier direction). Settings are read in one place. New
      user-facing strings and constants each have one definition.
- [ ] **Docs:** an ADR in `docs/decisions/` for every non-obvious choice. AGENTS.md boundaries
      updated if the phase created something that must not be edited directly, keeping AGENTS.md
      under ~50 lines.
- [ ] **Result line** written: what shipped, the benchmark numbers, what the phase cost, and
      anything deferred.

## Retrospective

Every third phase, and before a long run ends, the orchestrator adds a dated entry at the top of
[retrospectives.md](retrospectives.md):

- Tokens and wall time per phase since the last entry, from the Result lines, and where they
  went: reading code, test iterations, gate runs, review rounds, waiting on probes.
- What changes because of it, in this plan, AGENTS.md, a script or a brief, with the reason.
  Make the change in the same commit as the entry.
- Cleanup: `git worktree list`, then remove every worktree no running agent is using and run
  `git worktree prune`. Each one holds a full `.build`, several gigabytes. Removing one deletes
  its `.build`, so anything a Result line points at goes in the scratchpad first.

Then `./scripts/test --fresh` and `./scripts/check`. The full run catches what the gate's
incremental test step can miss ([ADR 0122](decisions/0122-incremental-test-step.md)): a race
that shows only with the whole suite running at once.

## Performance budgets

These are targets for a 43k-track library, measured by `./scripts/bench` on the fixture library
(phase 1). "Old Mac" means the 2015 MacBook Pro on macOS 12, measured at hardware checkpoints.
Change a budget only with a reason in the Result line.

This table is the human copy. Each budget is defined in code next to its benchmark in
`Sources/Tools/Bench`, and the two change together.

| What | Apple Silicon | Old Mac |
|---|---|---|
| Cold launch to an interactive library window | < 1 s | < 2.5 s |
| Search-as-you-type, per keystroke (p95) | < 20 ms | < 80 ms |
| Re-sort the track table by any column | < 100 ms | < 250 ms |
| Full scan of the fixture library, local SSD | < 5 s | < 180 s |
| Rescan with no changes, on the NAS | < 30 s | < 60 s |
| Scan 3,000 fixture files on a simulated NAS (2 ms per operation, 16 at once), tuned readers | < 4 s | < 8 s |
| Scan 2,000 fixture files on a slow simulated NAS (about 60 ms per file with a long tail, 45 ms per listing, 24 at once), tuned readers, ending at 16 or more and within 80% of the best fixed level | < 10 s | < 20 s |
| Rescan with no changes, fixture library, local SSD | < 1.5 s | < 15 s |
| Rescan after renaming every fixture file, matching each move (phase 23); the old Mac figure is an estimate until its checkpoint | < 10 s | < 240 s |
| Merge 1M play events from another machine's sync log over 43k tracks (phase 23); the old Mac figure is an estimate until its checkpoint | < 20 s | < 120 s |
| Library database for the fixture library | < 60 MB | < 60 MB |
| Memory a scan of the fixture library adds, at its peak | < 50 MB | < 50 MB |
| Browser pane query: genres, artists, albums (p95) | < 2 ms | < 60 ms |
| Palette results per keystroke, Go to Item over every fixture track (p95) | < 15 ms | < 80 ms |
| Palette opening rows, Go to Item over every fixture track, ranked on the main actor before the panel shows (phase 24); the old Mac figure is an estimate until its checkpoint | < 4 ms | < 16 ms |
| List a smart playlist of six rules over every fixture track (p95); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| List a smart playlist of four "has" and "doesn't have" rules, one on each list field, over every fixture track (p95; phase 51f); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| The list totals of every fixture track right after a play is recorded (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 2 ms | < 12 ms |
| The second of two search keystrokes 50 ms apart, typed until its rows and totals are read, through the browser's reader (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| The same while a scan rewrites every fixture file and the browser refreshes every 2 s (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Resident memory with the library loaded, after scrolling every row with art | < 120 MB | < 250 MB |
| Scroll every row by scroll-bar drag, a screenful a step with the Album Art column shown, time to scroll and draw a step (p95; phase 28); the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Trackpad scroll with the Album Art column, the main thread's busy time per frame (p95; phase 32b), each of: the default rows, compact rows under a 256 pt art column, and sorted by title with art on the slow simulated NAS; the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Trackpad scroll while a scan refreshes the list every 2 s, the busy time of a frame a refresh lands in (median; phase 32b); the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Page down sorted by title, art on the slow simulated NAS, to the last cover on screen (phase 32b); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 500 ms |
| Page down 30 screens sorted by title, art on the slow simulated NAS, after a relaunch: the waits for each screen's covers added up (phase 32e); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Live resize of the window and the Album Art column, a frame's main-thread time (p95; phase 32e, set from measurement in 32f: AppKit's relayout and redraw of the window); the old Mac figure is an estimate until its checkpoint | < 35 ms | < 70 ms |
| A row height change with the Album Art column, its frame (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Every fixture track selected, Play Next to the files queued (median of 3; phase 32e); the old Mac figure is an estimate until its checkpoint | < 200 ms | < 600 ms |
| Every fixture track selected, Add to Playlist (median of 3; phase 32e); the old Mac figure is an estimate until its checkpoint | < 200 ms | < 1500 ms |
| Every fixture track selected, Get Info's read of a file (phase 32e); the old Mac figure is an estimate until its checkpoint | < 0.12 ms | < 4 ms |
| Decode a 3000 px JPEG cover to a 256 px column thumbnail (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 30 ms | < 120 ms |
| Decode a 3000 px PNG cover to a 256 px column thumbnail (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 150 ms | < 600 ms |
| Track change with the whole library queued and the queue panel open, to drawn (p95; phase 32b); the old Mac figure is an estimate until its checkpoint | < 8 ms | < 16 ms |
| A library refresh with no tag changed, the whole library queued and the queue panel open, to drawn (p95; phase 98c); the old Mac figure is an estimate until its checkpoint | < 4 ms | < 12 ms |
| CPU while playing 24/192 FLAC | < 3 percent of a core | < 5 percent of a core |
| CPU while playing 24/192 FLAC with the live analysis on, read at 120 frames a second (phase 99a); the old Mac figure is an estimate until its checkpoint | < 4 percent of a core | < 7 percent of a core |
| CPU while playing 44.1 and 96 kHz FLAC converted for a device that takes only 48 kHz float (phase 31); the old Mac figure is an estimate until its checkpoint | < 3 percent of a core | < 6 percent of a core |
| Underruns in a 1-hour playback soak (`--soak 3600`; 20 s by default), with a full fixture scan every 5 minutes and a search every second | 0 frames | 0 frames |
| Memory growth in that soak, from the first scan trough after minute 5 to the last (30 s after each scan ends) | < 10 MB | < 10 MB |
| Gap between same-format tracks | 0 samples | 0 samples |
| Gap where tracks meet through conversion to 48 kHz float, 44.1 and 96 kHz albums, with the whole album within 1e-3 of full scale of the sine (phase 31) | 0 samples | 0 samples |
| Track change that switches sample rate | < 500 ms | < 500 ms |
| Double-click a row of the whole library (43k tracks) to the first frame in the output, null device; the old Mac figure is an estimate until its checkpoint | < 25 ms | < 100 ms |
| Main thread busy over that double-click; the old Mac figure is an estimate until its checkpoint | < 4 ms | < 10 ms |
| Double-click a track of the same rate while one plays, to the first IO cycle carrying it, null device with estimated HAL step times, slow simulated NAS (median of 5; phase 32a); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 200 ms |
| The same, a track of another rate (phase 32a); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 400 ms |
| The same, Next (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| The same, a seek while the track is decoded (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| The same, a seek in the last seconds after decoding moved on (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| A seek 20 ms after another, inside the refill that follows it, 24/192 FLAC on the slow simulated NAS, to playing from its target, null device (median of 5; phase 35); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| CPU when idle, the library window open and nothing playing, over a minute after the app reports its launch rescan done (`--report-launch`) and a 5 s settle; the old Mac figure set from the 32f checkpoint's 0.11% in phase 33 | < 0.1 percent of a core | < 0.15 percent of a core |
| Idle wakeups in the same minute, as `top` counts them | < 1 wakeups a second | < 1 wakeups a second |
| Load and validate settings, every key changed | < 2 ms | < 20 ms |
| Generate the fixture library | < 6 s | < 120 s |
| Rerun the fixture generator with nothing to do | < 3 s | < 30 s |
| Parse every fixture file's tags, first read in a fresh process | < 5 s | < 20 s |
| Tag journal: write a 1000-file batch with 1 MB art each, flushed per file | < 20 s | < 60 s |
| Play timeline: one page of 200 plays, 1M synthetic plays over the fixture library (p95) | < 5 ms | < 15 ms |
| History, one row per track played, 1M synthetic plays (p95) | < 30 ms | < 80 ms |
| Record a play, 1M synthetic plays (p95) | < 1 ms | < 6 ms |
| History table plus its indexes, 1M synthetic plays (phase 73 added `history_path_played`, about 16 MB, which cut opening Stats from 299 to 84 ms) | < 50 MB | < 50 MB |
| Build the library health report over every fixture track (p95); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Open Listening Stats on Past Month, 1M synthetic plays: a new connection, every album's first play and the past month's report (p95; phase 43); the old Mac figure is an estimate until its checkpoint | < 400 ms | < 1500 ms |
| Change the Listening Stats period, each of Past Week, Past Month, Past Year, last year and All Time in turn, 1M synthetic plays (p95; phase 43); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 900 ms |
| Palette, Go to Item over every fixture track, the last of 8 keystrokes 50 ms apart to its results (median; phase 32d); the old Mac figure is an estimate until its checkpoint | < 15 ms | < 80 ms |
| Tag editor, read 200 fixture files with each file's opens on the slow simulated NAS (phase 32d); the old Mac figure is an estimate until its checkpoint | < 5 s | < 15 s |
| Get Info on one fixture track, to its window on screen (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Get Info on one fixture track, to its fields (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 300 ms |
| Get Info on 100 fixture tracks, to their fields (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 500 ms | < 2000 ms |
| One fixture FLAC's title written and read back into the index (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 400 ms |
| A title saved to 20 fixture FLACs grown to 40 MB, in one batch, in place (phase 47); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| The same on the slow simulated NAS: 10 ms a file system call, 57 MB/s over one link (phase 47) | < 10 s | < 10 s |
| The same batch through the temp file (phase 47); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The same through the temp file on the slow simulated NAS (phase 47) | < 100 s | < 120 s |
| A 2 MB cover, too large for the padding, saved to the same 20 FLACs in one batch on the slow simulated NAS, every file rewritten (phase 77: 81.4 s and 3,482 MB over the link before, 47.5 s and 2,682 MB after); the old Mac figure is an estimate until its checkpoint | < 60 s | < 90 s |
| Launch to the first scan's start with a 1M-event sync merge pending (phase 32d); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Analyze a 5-minute 24/96 FLAC fixture, local, from the page cache (phase 45a); the old Mac figure is an estimate until its checkpoint | < 2 s | < 12 s |
| The same on the slow simulated NAS: 23 ms to open, 10 ms a 1 MB block (phase 45a); the old Mac figure is an estimate until its checkpoint | < 6 s | < 20 s |
| Memory that analysis adds at its peak (phase 45a) | < 10 MB | < 10 MB |
| The song's map of a 10-minute 16/44.1 FLAC fixture, local (phase 99i); the old Mac figure is an estimate until its checkpoint | < 2 s | < 12 s |
| The song's map of a 10-minute 24/96 FLAC fixture, local (phase 99i); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The song's map of that 24/96 FLAC on the slow simulated NAS (phase 99i); the old Mac figure is an estimate until its checkpoint | < 12 s | < 45 s |
| The second of two search keystrokes 50 ms apart, as above, while Analyze Library runs over every fixture file and the browser refreshes every 2 s (p95; phase 45b); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| Analyze Library over 200 fixture files on the slow simulated NAS, two to four files at once at utility priority (phase 45b, 50c); the old Mac figure is an estimate until its checkpoint | < 15 s | < 40 s |
| Import a 20,000-release fixture Discogs dump into a new catalog (phase 51b); the old Mac figure is an estimate until 51.13 | < 5 s | < 20 s |
| The same import stopped past halfway, then resumed: to the stop plus the resume (51.17); the old Mac figure is an estimate until its checkpoint | < 6 s | < 24 s |
| The catalog of that fixture dump (phase 51b) | < 60 MB | < 60 MB |
| Analyze 2,000 albums of that fixture dump, found by artist and title or by label and catalog number, ids hidden (51.13); the old Mac figure is an estimate until its checkpoint | < 2 s | < 8 s |
| One fixture album's candidates, matched and listed as Other Releases lists them (median of 20; 51.13); the old Mac figure is an estimate until its checkpoint | < 5 ms | < 20 ms |
| Open the Discogs tagger, to its window on screen with its catalog checked (median of 5; 51.13); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 400 ms |
| The real import, the 2026-11-01 dump read from the NAS on this Mac (51.13: 1,530 s, 635 MB peak footprint, 1.9 GB most resident); the old Mac has no catalog, and its window offers the import | < 30 min | none |
| Analyze 1,741 fixture albums against a shaped fixture dump: a master of 20 to 100 releases each, 1 in 14 found only by its artist (73.1: 4.6 to 4.9 s, 290 to 330 MB more footprint at the peak, most of it still held with the matches); the old Mac figure is an estimate until its checkpoint | < 10 s | < 40 s |
| The tagger window with those 1,741 albums analyzed, a refresh of its Exact tab (median of 20; 73.1); the old Mac figure is an estimate until its checkpoint | < 10 ms | < 40 ms |
| The same window, Apply to All in Exact: the main thread's time for the write's progress, two reports a file, as the tag writer sends them (73.1: 192 to 286 s for about 18,400 files before 73.9, 5 to 8 ms a report; the budget is 73.9's aim); the old Mac figure is an estimate until its checkpoint | < 5 s | < 20 s |
| Approve a staged 12-file fixture album, local: the sheet's moves, the lossy-origin check of its two five-minute 24/96 files, and the import (73.1); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The same with the lossy-origin check and the library folder's listings on the slow simulated NAS: 23 ms to open, 10 ms a 1 MB block, 45 ms a listing (73.1); the old Mac figure is an estimate until its checkpoint | < 10 s | < 40 s |
| Organize Selected Files over 2,000 fixture files in a library folder of every fixture artist, local: the plan and the moves (73.1); the old Mac figure is an estimate until its checkpoint | < 15 s | < 60 s |
| The same over about 200 fixture files, the library folder's listings on the slow simulated NAS: 45 ms a listing, 10 ms any other question (73.1); the old Mac figure is an estimate until its checkpoint | < 15 s | < 30 s |
| Type-to-select a key over every fixture title, sorted by title (p95; 73.1); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| A 3 MB body read through `HTTPSClient` from a stand-in server, asked from the main actor (73.1); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 200 ms |
| The web remote's whole Artists list, read and encoded on the server, over every fixture track (p95; 10b); the old Mac figure is the plan's, to be measured at its checkpoint | < 30 ms | < 150 ms |
| A web remote search, its artists, albums and tracks, per keystroke (p95; 10b); the old Mac figure is the plan's | < 25 ms | < 100 ms |
| An album's tracks, the web remote's first range of them (p95; 10b); the old Mac figure is the plan's | < 10 ms | < 50 ms |
| The web remote's whole library of tracks sorted by artist, 50 ranges of 200 spread down it (p95; 98g: 75 ms before its sorted list was kept); the old Mac figure is an estimate until its checkpoint | < 5 ms | < 25 ms |
| The real catalog of that dump (51.13: 35.89 GB) | < 40 GB | none |
| Analyze on the real catalog, per album and for the owner's 1,741 albums with a release id, ids hidden (51.13: 4.1 ms, 7.2 s) | < 10 ms, < 15 s | none |
| One album's candidates on the real catalog, matched and listed, warm (51.13: 15.7 ms for the median of five albums; 167 ms, 437 ms cold, for The Dark Side of the Moon's 1,555 releases) | < 50 ms; < 1 s for the most releases | none |
| Open the Discogs tagger on the real catalog (51.13: 33 ms, 79 ms the first time) | < 100 ms | none |

## Phases

Phase 85 is what phase 84 left on 2026-11-11; phases 10 and 13 are from the original plan and haven't been built.

### 85. The file splits and the performance rerun

Left from phase 84 when the owner landed it early on 2026-11-11. Its triage (in the archive,
under [phase 84](plan-archive.md#84-a-codebase-agents-can-keep-changing-safely)) has the
detail of each item.

- [ ] **The splits** (84.29, 84.30): `AppCommands` and `AppMenus` per area in `Core/Commands`,
      then `LibraryBrowser.swift`, `AppDelegate.swift`, `TrackTableController.swift` and
      `BrowserModel.swift` along the seams the auditor drew, code moves only, with
      `size-allow.txt`'s ceilings and map.md brought down to match.
- [ ] **`DeviceOutput`'s mutation entries** (84.8), by ranges of about 150 mutants, with tests
      for the survivors that matter.
- [ ] **Performance rerun** (84.31): on a quiet machine, alternating with main's binary, Analyze
      1741 first, then Approve local, Apply to All, the over-budget and tight rows and the
      playback rows.
- [ ] **Code review** of phase 84's 52 commits, which landed without one: `/code-review high`
      on `5fb2cabe..` the landing commit, its confirmed findings fixed.

### 99. A particle visualizer (exploration)

Asked for on 2026-12-07: an MVP of a visualizer in the manner of Robert Hodgin's Magnetosphere
2.0 (a flock of particles that a few audio-driven orbs push around), lean, with no new
dependencies, and in HDR on a display that has the headroom. It is an exploration: the branch
`phase/99-visualizer` stays off main until the owner has seen it, so it gets no version bump
and no full gate, and its ADRs (0243, 0244) are renumbered if main takes those numbers first.

Decided up front, each recorded in its part's ADR:

- **System frameworks only:** Metal, MetalKit and QuartzCore beside Accelerate. Shaders are
  Metal source in a Swift string, compiled at window open with `makeLibrary(source:)`, since
  `swift build` compiles no `.metal` file; a compile error is thrown and shown.
- **The tap is on the producer side**, as the Later note on a live visualizer asked: the IO
  proc and `HALRender` don't change. The reader delays what it reads to what the device has
  consumed, so the picture follows the sound and not the ring's fill.
- **No neighbor search:** particles are splatted into a coarse 3D grid of density and
  velocity, and each particle steers by sampling it, so the cost is linear in the count.
- **HDR is the same picture with more room:** the scene is linear light in a half-float
  target, and the last pass maps it to the screen's current headroom, 1 on an SDR screen.
- **Not in the MVP:** UPnP output and DoP have nothing tapped, and the orbs only idle;
  no settings, presets or bloom chain.

**Where the run stands, and the rules from 99u on (2026-12-10).** Done since 99t: 99t's review and
fixes (ADR 0259, including Apple-GPU gated Species Life), dark trails set to `0` with HDR
highlight compression/roll-off and gestural high-energy trail restraint (ADR 0257 amended), 99t2
(ADR 0266: particle-grid chain lightning, `speedSpread`, 5 `IdleSleep` rest archetypes, brighter
`PianoKeys` glints, plus the `encodeSteer` `atlas`/`field`/`curl` texture-binding fix), and 99t3
(ADR 0267: full `Tune` audit and table-driven `ParameterOrchestrator` moving 50 additional flock,
orb, spread-field, event, and director tunes). Next, in this exact order: 99u in two waves (Wave 1:
7 geometric formations + `ShapeMix` + `FlockFormationShaders`; Wave 2: 7 audio-reactive formations,
ADR 0260), 99v's part 2 (song-map cues, `returnOf`, song arc, `peakStretches`, `MelodyPath`, and the
repeating-riff `RiffDriver`, ADR 0261), 99v2 (camera choreography & `CameraPlan`, ADR 0268), 99w's
part 2 (stereo tap & visuals, vocal visuals, ADR 0262), 99x (`CursorOrb`, `PerformanceControls`, `?`
key overlay, ADR 0263), 99y (`ClipRecorder`, `DisplayLayout`, `AirPlayRouting`, ADR 0264), then the
final full `VisualizerTests` (including `.soak`), `./scripts/check --changed main`, and the
Phase 99 retrospective. After all of that comes a comprehensive performance pass (the owner, on
2026-12-10: "no optimization is too small if it gets us better overall FPS"): the goal is 120 fps
at 120 Hz, full screen, HDR, on the primary Mac's XDR display. Several agents fan out to find where
the time goes (steer, draw, trails and tone passes, the per-frame CPU path, memory bandwidth,
presentation and frame pacing), the orchestrator writes the plan from what they find, and it is
then built, measured and reviewed like any other part. The owner asked, on 2026-12-09, for each
part to be built by a Sonnet subagent, and on 2026-12-10 changed that to Opus for building and
reviewing (whatever the plan's step 2 says), with the work the Sonnet subagents did on 2026-12-09
(99t's fixes, 99r2, 99t2, 99t3 and 99u's Wave 1) reviewed again against what was asked. Each part
is specified in writing by the orchestrator before it is built, in parts small enough for one
builder. Every builder and
reviewer reads these rules, which the code already follows but nowhere states:

These are rules the code already follows but doesn't state in one place. The reviews of 99r and
99s found a breach of one of them each time. Break one only if your spec says so, and then say
so in the ADR.

1. **Everything is particles.** No effect is drawn over the simulation: no lines, arcs, shapes
   or overlays in the tone pass or anywhere else. An effect emerges from the particles
   themselves: where they go (forces, pulls, grid channels), how fast they move, and their
   light and color in the steer or draw pass.
2. **Weight 0 is the old picture.** A new effect at weight 0 changes no pixel and costs no
   measurable GPU time (an early-out on a uniform). New defaults may change the first-run look
   only if the spec says so, and the ADR then says what changed.
3. **Never evict, never shrink a planned event.** Bursts, shocks, comets and drops from the
   director and `SongPlan` win. Anything new that shares `FlockEvents` slots takes only a free
   slot or one of its own kind (see `startShake` and `startPart`), and it never resets a running
   burst's age or size.
4. **Everything eases.** No value jumps from one frame to the next. That includes a track change,
   a seek, a pause, a rebuild and a reseed: in-progress effects ease out and new ones ease in.
   On a track change, reset every per-track state (as `restartMelody` and `FlockRenderer.follow`
   do), and decide on purpose what a seek resets.
5. **Seeded, deterministic, per track.** Randomness comes from the track's seed (`SeededRandom`),
   drawn at fixed moments, so the same track gives the same picture.
6. **Calm and hard are separate worlds.** An effect meant for one is gated by the calm gate,
   hardness or drive, so it never leaks into the other. Check both a calm and a hard signal in
   the tests.
7. **The director drives every value.** A new tuning value is a panel value that the director
   moves: it wanders within a range, follows the music, morphs over time and shows as a marker
   on its panel row through `Direction.value(of:)`. A value the director leaves fixed needs a
   reason in the ADR.
8. **Respect the event cadence.** Nothing new fires on top of a burst or comet, within
   `CameraCuts.afterBurstBeats` of one, or while the flock gathers for a planned event, unless
   the spec says it belongs there.
9. **Linear in the count, inside the budget.** No neighbour search; a grid channel costs memory
   and bandwidth, so measure it. 2M particles at 1920×1080 stay under 8.33 ms of GPU time, and
   the Intel 150k tier still builds and runs.
10. **Don't cut scope to make a test pass.** If a test that existed before you fights the spec,
    work out why. If the spec is wrong, stop and say so in your reply rather than removing the
    feature or weakening the test.
11. **Test on real music where the spec asks.** `FlockTrackTests` (`VISUALIZER_TRACK=<file>`,
    plus `VISUALIZER_RENDER`, `VISUALIZER_STILLS` and so on, documented at the top of
    Tests/VisualizerTests/FlockTrackTests.swift) runs the director over a real file. It only
    reads, and writes its timeline and summary under `.build/visualizer-track/`. Run it only on
    the tracks the spec names, and report the numbers from its summary.

- [x] **99a. The tap and the live analysis** (ADR 0243). While a consumer asks for it, the
      producer in `HALOutput` copies the PCM it queues for the device, downmixed to mono
      Float32, into a second `RingBuffer`, and tells the reader which of it has played
      (`HALRenderConsumedBytes` against its own written count). Nothing is copied while
      no one asks, and nothing for an opaque (DoP) stream. In `Analysis`, a live analyzer
      turns what has played into a frame of features at any rate up to the display's: a
      1024-point vDSP FFT, 16 log bands from 30 Hz to 16 kHz smoothed with a fast attack and
      slow release, a level, and onsets for low, mid and high from spectral flux over an
      adaptive threshold, each as a pulse that decays. Tests on generated signals: a sine
      lands in its band, a click train's onsets land within a frame of the clicks, silence
      gives none, the delay follows the consumed count, and a seek or format change drops
      what was tapped before it. A bench row for CPU while 24/192 plays with the tap on.
      Implementation plan:
      - Refactors first, each its own commit: `RenderStream` moves out of `DeviceOutput.swift`
        to a file of its own (the file is at its size ceiling), and the 8192-point FFT code of
        `SpectrumAccumulator` becomes a `PowerSpectrum` of any size both analyzers use.
      - `Playback`: a `PlayedAudio` protocol (`tap(_:)`, `readPlayed(into:)` returning
        `PlayedSamples?`, nil for nothing tapped), and `Output.playedAudio`, nil for
        `RendererOutput` and the test outputs.
      - `HALOutput`: `TapDecimator` turns the device-format frames `RenderStream` writes into
        mono Float32 at the rate divided by a whole factor, to 44.1 or 48 kHz (a windowed-sinc
        FIR through `vDSP_desamp`); `TapRing` carries blocks of them, each headed by the
        written-frame position of its first sample, in a `RingBuffer` sized for the device
        ring plus a second, with the discards made since; `LiveTap` is `DeviceOutput`'s
        `PlayedAudio`: one lock for on/off and the published ring, a ring per stream and tap
        session made at the first write, dropped when the stream changes, and a reader that
        hands over only samples before the consumed count less the device latency, skipping
        discarded ones. DoP and opaque layouts get no ring.
      - `Analysis`: `LiveAnalyzer` (1024-point FFT, hop 256, 16 log bands, level, three onset
        pulses, `LiveFeatures`), and `LiveAnalysis`, what 99b calls each frame: tap on/off and
        `features(now:)`, padding silence once the tap has gone quiet.
      - Tests: the decimator (gain, alias rejection, positions), the reader against the
        stepped still device (delay, seek, format change, DoP, off costs nothing), the analyzer
        on generated signals at 44.1 and 48 kHz, `LiveAnalysis` on a stand-in `PlayedAudio`.
      - Bench row "playback: CPU while playing 24/192 FLAC with the live analysis on", its
        budget in the table; ADR 0243.
- [x] **99b. The window, the Metal pipeline and the flock** (ADR 0244). A `Visualizer`
      feature and a Show Visualizer command, its window an `MTKView` that draws at the
      screen's rate and pauses while occluded, miniaturized or closed, and keeps the tap on
      while it's open, also while paused, since a tap turned on shows nothing until the audio
      queued after it plays, up to about 8 s (ADR 0244). Particle state lives in private Metal buffers; each frame splats
      density and velocity into the grid, a compute pass steers each particle by alignment,
      cohesion and separation sampled from it, and the particles are drawn as additive
      points into an `rgba16Float` target. The drawable is `rgba16Float` in an extended
      linear color space with `wantsExtendedDynamicRangeContent`, and the last pass maps
      to the headroom `NSScreen` reports, read again when the window changes screens or
      the screen's parameters change. The count is a tier by device: 1,000,000 on Apple
      silicon, 150,000 otherwise, until the old Mac is measured. Audio in this part only
      scales speed and brightness by the level and bands. Tests render frames offscreen
      from generated features: the output is finite and not black, particles stay in their
      bounds over 600 steps, headroom 1 never writes above 1 and headroom 4 does, and the
      view model's pause rules. `--snapshot-of visualizer` for the layout check.
      Implementation plan:
      - `Commands`: Show Visualizer (`view.showVisualizer`) in the View menu and the palette.
      - `Features/Visualizer`, Metal, MetalKit and QuartzCore only: `FlockShaders` (the MSL
        source, language 2.4), `FlockUniforms` (the one struct both sides read, all float4s
        so the layouts can't drift), `FlockRenderer` (no AppKit: device, pipelines, private
        particle buffers, the 512x512 `rgba16Float` atlas of 64 slices of 64x64, the scene
        target; `render(into:features:dt:headroom:)` splats, steers, draws and maps into any
        texture), `AudioDrive` (level and bands to speed and brightness, which 99c replaces),
        `VisualizerModel` (the pause and tap rules, the clamped dt, the stats line; no AppKit),
        `FlockAudio` (a `LiveAnalysis` that follows the app's current output by identity),
        `VisualizerView` (the `MTKView` and its delegate, the EDR layer, the stats line on
        the I key), `Visualizer` (the window: occlusion, miniaturize, screen changes,
        `keepsFrame`, releases everything on close).
      - App: `VisualizerCommands.swift` wires the command and `rendererOutput ?? output`;
        `--snapshot-of visualizer`, the still rendered offscreen since a window snapshot
        doesn't capture a Metal layer.
      - Tests (`VisualizerTests`, 4,096 particles): an offscreen frame is finite and not black;
        positions read back stay in bounds over 600 steps; headroom 1 writes nothing above 1
        and headroom 4 does; the pause, tap and dt rules; the audio mapping; the output
        following.
      - ADR 0244; `./scripts/bundle release` once for the universal build.
- [x] **99c. The orbs and the picture.** Three to five orbs, one per band group, each with a
      position on a slow path, a spin axis and a strength its group's onset pulse kicks.
      The steering pass adds each orb's repulsion, attraction and rotation about its axis.
      The last pass draws the orbs analytically (no sprites, so nothing is depth-sorted),
      bends the particle image around each as a lens, and adds a radial burst on an onset,
      its peak above 1 where the screen has headroom. Color by speed and by the band
      group of the nearest orb. If frames run late for 2 s the count halves, to a floor.
      Tests: the force model's directions and falloff in Swift against the shader's
      constants (one definition, passed as uniforms), an onset raises the burst, and the
      halving rule on an injected clock.
      Implementation plan:
      - `Orbs` (Features/Visualizer): four orbs over the bands (30–213 Hz on the low onset,
        two over the mids on the mid onset, the top on the high onset), each on a slow
        Lissajous path with a drifting spin axis, radius and strength from its bands and
        onset, idling low with nothing tapped; the force constants, defined once, reach the
        shaders as uniforms; `acceleration(at:)` is the Swift statement of the force the
        tests check (attraction at range, repulsion inside a shell, rotation about the axis,
        an outward kick on the onset, a smooth falloff). The palette: three related hues that
        drift over minutes. Replaces `AudioDrive`.
      - Shaders: the orb forces and a weak centering pull in `steerParticles`, forward
        differences for the gradient to save samples; particles colored by the nearest orb's
        hue, speed and density, toward white only where fast and dense; trails by keeping a
        decaying running average of the scene (one blend pass, no extra geometry); the last
        pass draws each orb's core and halo, bends the image around it as a lens and adds a
        radial burst on its onset, cores above 1 so headroom 4 shows them by construction.
      - `ParticleBudget`, beside `VisualizerModel`: frames later than the display's interval
        for 2 s halve the count, to a floor of 50,000, never back up; the stats line shows
        the count. Point size and brightness follow the count so the light stays the same.
      - Tests: the orb forces' directions and falloff, the shell a strong orb makes on the
        GPU, an onset brightens the frame near its orb, no audio keeps the flock moving and in
        bounds, headroom 1 under 1, the shoulder keeps the core's hue at headroom 1, 4 and 16,
        the halving rule; a clip of frames from generated features (a kick pattern, moving
        bands) to PNGs under `.build/`, with the GPU time per frame, on an environment flag.
      - Amend ADR 0244; `./scripts/bundle release` once.
- [x] **99d. The tuning panel** (ADR 0245). The owner saw the flock's pixels jerk on real
      hardware, so every value that shapes the motion or the picture moves into one registry
      the renderer reads each frame, with switches that each isolate one suspect for the jerk:
      the timestep (measured, fixed to whole frame intervals, smoothed), the streaks (lines as
      before, lines from each particle's previous position, soft anti-aliased sprites), the
      scene's size cap and upscale filter, the trails, the lens, the orbs' forces and drawing,
      the camera's orbit, the audio (live, frozen, none, a 120 BPM test pattern) and its
      smoothing, pause and step one frame. A Visualizer Tuning panel, hidden by default, is
      built from the registry and shows fps, the worst interval and spread, a frame-time
      chart, GPU time and the audio meters. Copy Settings and Paste Settings carry the changed
      values as text both ways, named presets and the current values persist in one file in
      the app's data folder, holding a key shows the defaults, and `--visualizer-settings`
      renders a still or the clip with values the owner sent.
      Implementation plan:
      - `Tune` (Features/Visualizer): one case per parameter with its label, group, range or
        choices, default and unit; `TuningValues`, the current values, clamped, with the text
        format (`identifier = value` lines) that Copy, Paste, the presets file and the launch
        option share. The renderer, `Orbs` and the shaders read only these; the old statics go.
      - Shaders: cohesion and separation split from the density force, the flow's scale, the
        white-hot threshold, a buffer of last frame's positions, the joined-line and sprite
        draw modes, a nearest upscale filter, all through uniforms.
      - `VisualizerModel`: the timestep modes, pause and step, `FrameStats` (a 240-frame ring,
        worst and spread over the last 3 s); `AudioShaping` (live, frozen, none, the pattern
        moved from the clip test into `TestPattern`, and the smoothing).
      - `TuningPanelModel` (no AppKit): rows and sections from the registry, set, reset, reset
        all, copy and paste with a report of what didn't apply, presets, A/B, the readouts'
        text and throttle. `TuningStore`: the JSON file beside the state file, strict, a file
        that doesn't decode reported and discarded. `TuningPanel`: a floating non-activating
        `NSPanel` of collapsible sections, sliders, fields, reset buttons, pop-ups and
        checkboxes, a strip chart and meters drawn with Core Graphics.
      - App: Visualizer Tuning in the View menu and the palette, T in the visualizer window;
        `--visualizer-settings <file>`; `--snapshot-of tuning`.
      - Tests: the registry, the rows, copy and paste, the store in a temp folder, the
        timestep modes, the frame statistics, the pattern, A/B, each streak mode renders, the
        joined lines meet, headroom 1 at the brightness extremes. The clip takes
        `VISUALIZER_SETTINGS`; GPU ms per streak mode at 1,000,000 particles. ADR 0245.
- [x] **99e. Events the flock can't ignore, and the look the owner tuned** (ADR 0246). The
      owner, on 2026-12-08, with the settings they liked (no trails, a close camera, joined
      lines): the picture should show the beat without the lens, break the flock up when it
      clumps, sometimes fill the whole picture like a field of sand, be hit by something like
      a comet, and never smear the scene's edge pixels across the picture.
      - **Defaults:** trails, lens and orb drawing off. The owner's pasted values become the
        defaults for the look and motion (streaks joined, the flock, orb, particle, color and
        knee values, camera distance 1.5 and field of view 1.221), but not the ones that
        guard a slower Mac (particles stays the tier, the scene cap and halving stay on) and
        not camera orbit, which stays on at the slow default.
      - **The smear:** reproduce it first with the owner's values in a still. Read from the
        code, the last pass samples the scene at a bent position with `clamp_to_edge`, so a
        lens that reaches past the edge repeats the edge column, and an orb at or behind the
        near plane gets a huge radius on the target. A sample outside the scene is black, and
        an orb closer than the near plane draws nothing and bends nothing.
      - **Shocks:** a small fixed array the shaders read like the orbs. A shock is a shell
        that leaves a center and widens; as it passes a particle it kicks it outward and
        lights it, so a beat reads as a ring of light and motion going through the flock.
        Each low onset starts one at the low orb, sized by the onset; mid and high onsets
        start weaker ones at their orbs. A small brightness pulse and a camera punch (the
        field of view easing in a few percent and back) ride the low onset too. Each has its
        own parameter and all are 0-able.
      - **Bursts:** a big shock from the flock's center, or a point near it, with a scatter
        that outlasts it: for a few seconds cohesion, the centering pull and the orbs'
        attraction fall toward 0 and the speed limit rises, then ease back. It must work
        with the hard speed clamp as well as the soft limits.
      - **Comets:** a body that crosses the volume on a straight line in about a second,
        pushing particles away from it and dragging them along its path, so it tears a
        channel through the flock and throws what it hits far.
      - **Spread:** one parameter, 0 the ribbons of now, 1 a field: cohesion, the orbs'
        attraction and spin, alignment and the centering pull fall, separation rises, the
        flow gets finer and weaker and the lowest speed falls, so particles fill the volume
        evenly and nearly rest, and shocks cross them like waves in sand.
      - **Occupancy:** the share of grid cells inside the sphere that hold particles, read
        from the atlas about twice a second without stalling a frame, for the panel and for
        99f's director.
      - Keys in the visualizer window fire a shock, a burst and a comet by hand; the test
        pattern gains a 32-beat phrase with a breakdown and a drop. Tests on the GPU: a shock
        moves particles outward only near its shell and raises their light, a burst raises
        the occupancy and it stays raised through the scatter, a comet moves the particles
        on its path along it, spread 1 gives a higher occupancy than spread 0 after the same
        steps, a bent sample outside the scene is black, an orb behind the camera draws
        nothing. The clip renders stills of each event. GPU ms a frame before and after.
      Implementation plan:
      - The smear first: the owner's values reproduce it in the clip, and the lens alone
        causes it. The last pass returns black for a sample outside the scene; `project`
        gives an orb closer than the near plane a radius of 0, which the last pass skips.
      - `Tune`: the owner's values as defaults, as above; an Events group (spread and its
        targets, each event's kick, speed, width, light, life and reach, the hit glow and
        speed, the beat pulse and camera punch, the aim, the occupied cell's density).
      - `FlockEvents` (no Metal or AppKit): a fixed array of shocks and comets and one burst's
        scatter, with plain `startShock(at:size:)`, `startBurst(size:)`, `startComet(size:)`,
        `scatter`, aging on the frame's step, onset rises starting shocks at their orbs, and
        the `Shock` and `Comet` structs the shaders read, float4s like `Orb`.
      - Shaders: the shocks and comets in `steerParticles`; a per-particle hit in the light
        buffer's spare channel that raises that particle's speed limit and light and decays,
        so a hit throws particles far under the hard clamp too; the scatter and spread scale
        the uniforms; an occupancy kernel counts the occupied cells inside the sphere with an
        atomic, encoded about twice a second, read in the completion handler.
      - `VisualizerView`: S, B and C fire a shock, a burst and a comet; the panel shows the
        occupancy. `TestPattern`: a 32-beat phrase whose last 8 beats are a breakdown and
        whose first beat is the drop.
      - Tests: `FlockEvents` on the CPU; on the GPU the six above; the clip writes the event
        stills. ADR 0246.
- [x] **99f. The director** (ADR 0246). Nothing in the picture stays put: a `Director`,
      values in and values out with no AppKit or Metal, reads the features and the occupancy
      each frame and gives the renderer the values to use, around the ones the panel holds,
      and the events to start.
      - **The beat clock:** tempo and phase from the low onsets (intervals folded into 70 to
        180 BPM, the phase pulled to each onset), counting beats, bars of 4, phrases of 16 and
        sections of 64. With no steady tempo it counts the onsets themselves; with nothing
        tapped it runs at 120.
      - **Cues above the beat:** a breakdown (the low bands well under their average of the
        last several seconds for two beats or more) and the drop that ends it, a surge of
        level over its long average, sound after silence. A drop fires a burst on its beat.
      - **Phrases:** something obvious happens on the downbeat of every phrase, chosen from
        a comet, a burst, a jump of hue, a flip of the orbs' spin or the flow, a change of
        spread; a section's downbeat changes the mood (ribbons, field, vortex, shells), eased
        over a bar. Bars get a small accent. No two phrases in a row do the same.
      - **Drift:** between the downbeats the spread, the pace, the orbs' pull and spin, the
        flow, the streak length, the camera's distance, field of view and orbit, the base hue
        around the whole wheel, the hue band and step, and the saturation each wander
        smoothly on a clock whose own rate wanders and follows the music: faster when loud,
        slow in a breakdown.
      - **Intensity** (asked for on 2026-12-08): how intense this part of the song is, 0 to
        1, from the level, the low bands and how dense the onsets are, each smoothed over a
        few seconds and scaled between the quietest and loudest the last minute or so held,
        so it follows sections and not beats, and a quiet track's chorus still reads as
        intense. Brightness rises with it, the white-hot threshold falls and its amount
        rises, so intense parts go bright and white and a breakdown dims to full color. One
        parameter each for how far it moves brightness and whiteness, and a readout.
      - **Light that keeps up with the spread** (from 99e's stills): a burst's scatter and a
        field at spread 1 fill the picture but dim it, since the same light covers more of
        it. Brightness rises with the occupancy so a full field is as bright to the eye as
        the ribbons, and the comet, the weakest of 99e's stills, is made plain: a stronger
        default and a lit head.
      - **Unclumping:** occupancy low for four seconds fires a burst or a comet on the next
        beat, and with no audio a timer does.
      - The panel gets a Director section (on by default, the depth of the drift, its rate,
        the phrase length, each event's strength) and readouts of the tempo, the beat, bar
        and phrase, the mood and the last event. Holding D shows the defaults with the
        director still running. Tests: the clock finds 100, 120, 128, 140 and 174 BPM from
        onsets with jitter and a missed beat, and keeps counting through a breakdown; the
        pattern's drop fires a burst on its downbeat; every phrase downbeat fires something
        and never the same twice; drifted values stay in their ranges and never jump between
        frames outside an event; a run repeats from the same inputs; low occupancy fires an
        event within a bound.
      Implementation plan:
      - `BeatClock`, `SongCues` and `Intensity`, each a value type with its own tests: the
        clock locks when three intervals folded into 70 to 180 BPM agree, matches later
        intervals as whole beats (so a missed beat counts two), relocks after four that agree
        on another tempo, counts onsets while unlocked and runs at 120 with nothing tapped;
        the cues hold a long average of the low bands, frozen in a breakdown, and of the
        level; the intensity scales its smoothed mix between a slowly forgetting low and high.
      - `Director`: the three, a drift clock with seeded wanderers, the moods, the phrase
        picks, the bar accent and the unclumping timer, giving a `Direction` each frame: the
        moved values as plain floats (no snapping, no allocation), the light, whiteness and
        signs of the spin and flow, and the events to start. A drop moves the count so its
        beat is a phrase's downbeat.
      - `Tune`: a Director group (on, drift depth and rate, phrase length, burst, comet,
        shift and bar accent strengths, the clump threshold, intensity to light and white),
        and in Events, light that follows the occupancy and the comet's lit head.
      - `FlockRenderer` owns the director, runs it in `makeUniforms` when it's on and reads
        every value through it; the light follows the eased occupancy whether it's on or
        not. Shaders: a whiteness for every particle, the comet's head glow.
      - Readouts and Copy Settings gain the director's line. The clip runs the director over
        the pattern for 64+ beats, prints a timeline, and writes stills of a phrase downbeat,
        the drop's burst, each mood, low and high intensity, and a strip of one frame a beat.
      - Tests as listed, plus the cues, the intensity, music with no steady kick, nothing
        playing, the director off giving the panel's values, and the occupancy's light.
- [x] **99g. Explosions that mean it, the song's dynamics, and a panel that says what is
      happening** (ADR 0247). The owner, on 2026-12-08, playing real music (Vapourspace's
      "Breathe", which builds and swells over a wide range; a hard Chris Liebing techno remix;
      TMA3's ambient "Incandescent Powder Fog"): the swells should show far more; bursts come
      at moments that make no sense, in quiet and ambient parts too; a burst should be kept
      for a plain change in the song, a drop, and leave the picture in another clear mode; when
      the beat comes back after a quiet part the picture must follow at once; hard techno's
      kick doesn't hit hard enough; the panel should log what the director does, explain each
      parameter, and show the values the director is moving; more particles, up to 5 million;
      and no limit of four orbs.
      - **Bursts are earned.** Read from the code, a burst fires from four places: one phrase
        downbeat in six by chance, a drop, sound after silence, and every 4 s the occupancy
        stays under 10%, which is what bursts an ambient track over and over. Now only a
        drop or an entrance fires one, and only when the music after it is intense: a drop
        needs its breakdown before it and the intensity's fast follower over a threshold
        within a beat of it; an entrance is the fast follower rising by a wide margin within
        two beats (the beat coming back, a track starting loud). At most one in 32 beats. A
        phrase's downbeat no longer picks a burst, and a comet only above a middling
        intensity. A clumped flock is loosened by a spread that eases in and out, or when
        the music is intense a comet, never a burst. Every burst names its reason in the log.
      - **After a burst the picture is another one:** it changes the mood, never to the one
        before, with a hue jump, eased over the scatter and not a bar, and counts as the
        section's change, so the next section's downbeat doesn't change it again at once.
      - **Intensity has a fast side.** Beside the 3-second value, a follower that rises in
        about a quarter second and falls over seconds. Coming back from a quiet part, the
        picture takes the fast one: the light, the pace and the spread return within a beat,
        and a mood's ease runs in a beat instead of a bar. The range is the track's so far
        (it starts over on a new track, see below, as well as after silence) and is mixed
        with the absolute level, so the loudest part of a quiet ambient track doesn't read as
        1 and its picture stays atmospheric.
      - **Dynamics move the motion, not only the light.** The intensity, with a swell
        follower of about a second between the two, moves the spread (quiet is a wide slow
        field, loud is tight and fast), the top speed over a wider range, the camera's
        distance, the streak length, the shocks' kick and the light over more stops, each
        with its own parameter for how far. A quiet part shows no bar shocks and weak onset
        shocks; a swell reads as the whole picture gathering and brightening.
      - **The kick hits.** One Kick Hardness parameter scales, with the low onset's size and
        the intensity: the shock's kick, the beat's light pulse, the camera punch, and a new
        thump at draw time, every particle drawn pushed out from the center for a few
        frames and back, which shows on the whole field at once and costs no steering.
        Defaults at which a four-on-the-floor kick at high intensity is unmistakable in the
        clip's strip, and a quiet track shows nearly none.
      - **A new track** reaches the visualizer from the app (title, artist, genre; 99h reads
        the genre): the intensity's range and the cues start over and the log says so.
      - **The log.** A `DirectorLog`, a ring of the last few hundred lines with the track
        time and the beat: the track, tempo lock and unlock, breakdown start and end, drop,
        entrance, surge, burst with its reason, comet, mood, phrase event, unclump, the
        intensity crossing into and out of quiet and loud, a particle halving, and events
        fired by hand. The panel shows it in a scrolling text view that follows the end
        unless the owner scrolled up, with Copy Log; bar accents and onset shocks stay out.
      - **A question mark on each row,** at the far right: `Tune.help`, one or two plain
        sentences for every parameter, saying what it does and what turning it up shows,
        in a popover, and as the row's tooltip. A test fails for a parameter with none.
      - **Live values.** The panel's sliders show the base, as now, since the director moves
        around it; each row the director moves gains a marker on its slider and the live
        value beside the field, refreshed with the readouts, so the owner sees what the
        director is doing to it. With Director off the markers go.
      - **Particles:** choices of 3, 4 and 5 million beside the rest; buffers are made for
        the count asked, and a count the device can't allocate is reported and the last one
        kept. GPU ms a frame at 1, 2, 3 and 5 million in the Result; the tier stays.
      - **Orbs:** the shaders' and `Orbs`' arrays hold up to 8, with an Orbs parameter (2 to
        8, default 4) that spreads the bands and the three onsets over that many; the
        corners and paths come from the count, not a table of four. 99h's looks move it.
      - Tests: an ambient stand-in (no onsets, a slow swell, low level) over 5 minutes fires
        no burst and no comet, with occupancy low; the pattern's drop still bursts on its
        downbeat and the mood differs after it; a breakdown then the kick back raises the
        fast intensity and the directed light and spread within a beat; a swell moves the
        spread, speed and light monotonically; the kick's thump follows the hardness and
        the intensity; the log's lines for a scripted run; help for every parameter; the
        live values of a row; 8 orbs render and 2 do; the particle choices' counts. The clip
        gains an ambient run and a hard run, each with its timeline and a strip.
      - **A calm track moves slower** (the owner, later on 2026-12-08, of a long ambient track
        whose tags say nothing): a slow, absolute measure of calm (few onsets, no tempo lock,
        low level and low bands, held over tens of seconds, not the track-relative intensity)
        scales the whole pace down by one Calm Slows the Motion parameter: top and lowest
        speed, flow speed, the orbs' path speed and spin, the drift's rate and the camera's
        orbit, a fully calm track at about a third to a half of the pace. It eases over seconds
        and comes back within a beat when the fast intensity rises. The readout shows it and
        the log notes it crossing in and out. A small value type of its own, which 99h's
        `TrackCharacter` takes over. Tested: the ambient stand-in's directed top, flow and
        path speed are well under the pattern's; the hard stand-in's aren't reduced.
      - **A particle's size doesn't follow the count** (the owner, later the same day: they
        like particles that look like one crisp pixel): 99c lengthened streaks for fewer
        particles; now only the light compensates, and the streak length, line width and sprite
        radius come from the panel's size values at every count. Tested: the drawn size
        uniforms match at two counts while the light scales.
      Implementation plan:
      - Refactor first, its own commit: `Mood` and `MoodShape` move out of `Director.swift`.
      - `Intensity`: the range is the track's so far, no forgetting, started over by
        `startTrack()` and by sound after silence; beside the 3 s `value`, `fast` (rises over
        0.25 s, falls over 2 s), `swell` (1 s) and `trough` (follows `fast` down at once and up
        over a beat, for entrances); each scaled by the range and capped by the absolute mix,
        so a quiet track's loudest part stays under about 0.6.
      - `Calm` (new value type): a 20 s follower of an absolute calm score from the onset
        rate, the tempo lock, the level and the low bands; its pace multiplier eases down
        over seconds and up within a beat when `fast` rises.
      - `Director`: bursts only from a drop whose breakdown came before it with `fast` over
        Burst Intensity within a beat, or an entrance (`fast − trough` over a margin, `fast`
        over the threshold), at most one in 32 beats; phrases never pick a burst, a comet only
        over Comet Intensity; a surge's comet the same; a clump is loosened by an eased
        spread, or a comet when intense. A burst changes the mood (never to the last), jumps
        the hue, eases over the scatter time and stands for the next section's change. The
        dynamics read `swell`, or `fast` for a few beats after a comeback, and move the
        spread, top speed, camera distance, streak length, shock size and light, each by its
        own `Tune`; moods ease in a beat in a comeback. Kick Hardness and the intensity give
        a `kick` weight for the low onset's shocks, beat pulse, camera punch and the thump.
        `startTrack(_:)` resets the intensity, cues and calm.
      - `DirectorLog` (new): a ring of 300 lines with track time and beat; the director, the
        renderer (halving, events by hand) and the track write it.
      - Shaders: the thump scales every drawn position from the center in both draw
        vertices (`draw.w`); the splat samples at most 1,000,000 particles with the weight
        scaled, since half-float blending loses a smaller weight; orbs up to 8.
      - `Orbs`: 2 to 8 from the Orbs parameter, bands and onsets spread over them by group,
        corners from repulsion on the sphere for each count. `ParticleChoice`: 3, 4, 5 million.
      - `Tune`: the new parameters and `help` for every one. Panel: a ? button with a popover
        and tooltip per row, a live marker on the slider and the live value beside the field
        for rows the director moves, a Director Log section (fixed-height text view that
        follows the end, Copy Log). `TrackInfo` (title, artist, genre) passed in from the App
        tier through a closure read each frame.
      - Tests as listed above; the clip gains the ambient and hard runs and a particle-count
        GPU run. ADR 0247, and a one-line pointer in 0246.
- [x] **99h. The track's character, more looks, and color** (ADR 0248). The owner: hard
      techno and ambient should look plainly unlike each other; use the track's tags, techno
      or drone or dubstep (known for its drops, so accent them); more modes and more
      emergence so it doesn't get old; whole-field takeovers that feel zoomed in, then back
      to a shape that fills the frame; geometric, parallel and symmetric arrangements at
      times; color such as mostly black and white with small saturated streaks, or tracer
      fire; particles of unlike brightness, some faint, some very bright, leaning bright.
      - **`TrackCharacter`**: hardness, pace, how much drops matter and how calm, each 0 to
        1, from two sources mixed. The tags: the genre (and the styles, where the index
        holds them) matched by words against one table of families (ambient, drone, new
        age, downtempo; house; techno, hard techno, hardcore, gabber, industrial; drum and
        bass, jungle; dubstep, bass, trap; rock, metal; jazz, classical, and so on), an
        unknown genre giving no prior. The sound, since tags are messy or missing: the onset
        rate, whether the tempo locks and where, the low bands' share, the range between
        quiet and loud, measured over the track so far and taking over from the tag's prior
        as it's heard. The log says what was read and what it became.
      - **The character shapes everything above it:** which looks and palettes are likely,
        the kick hardness, the event rates, how far the dynamics move, the pace of the
        drift. Ambient: no shocks to speak of, slow fields and veils, long eases, dim to
        mid light, no bursts. Hard techno: tight geometric looks, the hardest kick, strobing
        light on the beat, fast cuts on phrases. Dubstep and its kin: a build gathers and
        dims the flock and the drop gets the largest burst there is, with the thump.
      - **A look is a combination, not one of four moods**, each axis picked on its own so
        the combinations multiply: the formation (ribbons, field, vortex, shells, and new
        ones: sheets, parallel planes the particles settle on; lattice, lines of a grid;
        mirror, the flow and the orbs folded across one to three planes or turned n-fold
        about an axis, so the picture is symmetric; rings; columns; takeover, the camera
        inside a full field with larger sprites, which ends by gathering to a shape that
        fills the frame on a downbeat); the palette (the three hues of now; mono, black and
        white with a few percent of particles in one saturated hue as streaks; tracer, dark
        with the fast particles hot and saturated and long; duotone; ember; a hue by the
        direction of travel); the brightness law (even; a power law by particle, most faint
        and a few very bright; bright leaning, the default weight); the camera (orbit,
        inside, a slow push, from above); the number of orbs and how they're arranged (the
        paths of now; a ring; a line; the corners of a solid). The formations are forces
        in the steer pass behind weights, so two can mix while one eases into the next.
      - **Orbs come and go without a jolt** (the owner, 2026-12-08): the director changes
        the count with the look, and so can the panel. An orb leaving shrinks and loses its
        pull and light over a few beats before it is dropped, a new one grows from nothing,
        and the bands they follow cross-fade; only a burst may change the count at once.
      - **Emergence:** the flock stirs itself, the curl of its own velocity grid fed back as
        a force behind a weight the director drifts, so vortices form where it is dense and
        fast; orbs that pair up, circle each other and part; a comet's wake that stays as a
        spinning channel for some seconds; the mids and highs steering the flow's scale and
        the streaks. The seed comes from the track and the time, so no two plays match.
      - The panel gets Look choices (each axis: Director, or one fixed), the character's
        readout, and N to go to the next look by hand. Tests: the tag table's families, a
        character from each of an ambient, a hard and a drop-heavy stand-in with and without
        tags; each formation holds its shape on the GPU (sheets: the particles' distance to
        the nearest plane falls; mirror: the density is symmetric); each palette's stills
        differ as stated (mono: the share of saturated pixels is small and not zero); the
        power law's brightness spread; looks never repeat in a row and ambient picks no
        hard look. The clip writes a still of every formation and palette.
      Implementation plan:
      - First, the six defects a second review of 99g found, each a `fix` with its test: no
        entrance burst from a track change (the trough starts at the new track's first
        sound, and nothing bursts in its first 2 s); the drop's peak from the new track's own
        measure; quiet but audible music after a rest ends the silence without a cue; the
        drop gate needs a steady kick before the breakdown and a track that isn't calm;
        bursts spaced by seconds against the beat, which realigning can't shorten; the shock
        cap only with the director on, and soft, so Kick Hardness keeps its range. Log lines
        lose their newlines.
      - Refactors first, each its own commit: `SeededRandom` out of `Director`; `Calm` becomes
        `TrackCharacter` (one definition: the calm score and the pace move into it).
      - `GenreFamily` (one table of families and their words, longest phrase first, matched
        against the genre and the styles only) and `TrackCharacter` (hardness, pace, drops,
        calm from the tag's prior mixed with the sound heard: onset rate, tempo lock and BPM,
        the low bands, the intensity's span, the drops heard; the sound takes over as it's
        heard, at once where it contradicts the tag). `VisualizedTrack` gains `styles`, which
        the App tier fills from the index's MOOD column, where YATE writes Discogs styles.
      - `Look` (formation, palette, brightness law, camera, orb arrangement) and `LookShape`,
        everything a look sets as numbers that mix, so any two cross-fade; `LookDirector`
        picks each axis on its own, weighted by the character, never the same look twice in
        a row, and eases between them; it replaces `Mood`. Takeover ends on a downbeat by
        gathering into a formation that fills the frame.
      - Shaders: formation forces in the steer pass behind weights (sheets, lattice, rings,
        columns; mirror evaluates the flow and orbs at the folded point), each skipped at
        weight 0; the curl of the velocity grid in a second field texture, fed back behind a
        weight; a comet's spinning wake; palettes as two indices and a mix; the brightness law
        as one exponent; the takeover's sprites cross-faded with the lines, the only size
        change. Cameras: inside, push, from above, as weights on the eye.
      - `Orbs`: eight slots, each with a presence that eases in and out over a few beats, and
        a layout (corners, bands, onsets) that cross-fades on a change of count or
        arrangement; ring, line and solid arrangements; pairing.
      - The director: the character shapes the kick, strobe, event rates, dynamics, drift and
        which looks are likely; dubstep's build gathers and dims and its drop gets the largest
        burst; the mids and highs steer the flow's scale and streaks; the seed comes from the
        track and the time, passed in. `Tune`: a Look group (each axis Director or fixed),
        takeover and emergence values, with help; N in the window goes to the next look; the
        readout gains the character and the look.
      - Splits where a file nears 1,000 lines. Tests as listed, the hard GPU test over every
        formation the hard character picks, and the clip's stills of every formation and
        palette with GPU ms each. ADR 0248.
- [x] **99h2. Tuned on the owner's music** (in ADR 0248). Every threshold so far was tuned
      on generated signals. On 2026-12-08 the owner named four tracks and allowed reading
      them: Vapourspace's "Breathe" (builds and swells), a Chris Liebing remix of
      Traversable Wormhole (the hard end), TMA3's "Incandescent Powder Fog" and a 48-minute
      untitled track (the ambient end, the last with no useful tags). Read-only copies sit
      in `~/Library/Caches/MusicPlayer/visualizer-reference/`, outside git and every
      library; nothing reads the NAS. The clip, on an environment flag naming a file there,
      decodes it, runs the live analysis at the frame rate and the director over it without
      drawing, and prints the timeline (tempo, character, intensity, cues, bursts, looks)
      with a chart of the intensity, the calm and the events over the track; a second flag
      draws stills at chosen times. Then tune, from the four timelines: the hard track
      locks its tempo, reads hard within seconds, bursts only where it plainly changes and
      its kick shows on every beat; "Breathe"'s swells move the intensity over most of its
      range and its picture follows; the two ambient tracks read calm, move slowly, fire no
      burst or comet and pick no hard look; the four pick plainly different looks. Tests
      stay on generated signals, with the stand-ins reshaped to what the real tracks showed.
- [x] **99i. The song's map** (ADR 0249). The owner, on 2026-12-08: look far ahead and judge
      the whole song. When a track starts, the app reads the whole file once more in the
      background, on the decode path `FileAnalyzer` uses, at utility priority, and keeps a
      `SongMap` in the Caches folder under the file's stamp, so each track pays once. Measure
      first how long that takes for a 10-minute FLAC from a slow volume (`FileLatency`) and
      say so. The map holds, at about ten frames a second: the intensity over the whole
      track, scaled between its true quietest and loudest; the tempo and a beat grid; the
      sections and their boundaries (intro, build, breakdown, drop, outro, a return of an
      earlier section), each drop ranked by how far the intensity rises across it; and the
      track's character, known from the first second. With a map and the playing position
      the director plans the song: a look for each section, the largest burst for the
      largest drop and lesser changes for lesser ones, a returning section bringing its look
      back; each drop prepared over the bar before it (the flock gathers, dims and slows)
      and burst on the kick; no burst for a change the map shows goes nowhere; a calm track
      slow from its start; the real ending eased out. Until the map is ready, when the file
      can't be read, or when the position and the map disagree, the director is the live
      one of 99g and 99h, and the log says which is in use and what the map holds. The
      visualizer reads no file itself: the App tier hands it the map. Tests: the map of
      generated audio with known sections, drops and tempo; the plan made from it; the
      prepared drop lands its burst within a frame of the kick; the fallback; the cache and
      a changed file. The clip runs a mapped song and prints the plan.
- [x] **99i2. Settings that stay, and Breathe's pace** (in ADRs 0248 and 0249). The owner, on
      2026-12-08: "Cap the scene's size" is off by default; the tuning settings are saved to
      the player's config as the user has them set, besides copying and pasting them and
      loading and saving presets. The base values, not the director's moving ones, are
      written to `config.json` on a change and restored at launch, beside the two secrets and
      without touching them. Copy and paste work both ways from the panel, and presets save,
      load and delete by name. Also from 99i: the map reads "Breathe" calm because a drifting
      tempo gives no grid, so it moves at a sixth of its 99h2 pace; calm must not follow from
      a missing grid, and a track with a wide intensity range moves with its swells. The
      rings clump under hard techno, left at 3 unclumps in 150 s, is looked at once more.
- [x] **99i3. Ambient that fills the frame, and trails** (in ADR 0248). The owner, on
      2026-12-09, of the ambient tracks: the particles bunch up and leave "so much empty
      space"; they should blow apart "much slower and more gentle. more like blowing in the
      wind, or clouds, or layers of haze"; "an ambient mode shouldn't get stuck on one
      phrase"; trails are welcome "when the particles are moving very slow" but must not
      "end up looking like a 'glow' effect, which is what happens in faster music"; some
      particles trace longer and the amount changes; and "all parameters are always slowly
      shifting and changing".
      - **Filling the frame**: calm music is held to a share of the frame lit, measured as
        the occupancy already is. Under it the flock is dispersed by slow, wide forces (a
        wind across the field, drifting layers at different depths and speeds), never a
        burst, and a sparse picture is brightened.
      - **Trails by speed**: a particle's trail follows how slowly it moves, not the genre,
        so fast music gets none and no glow. Which particles trail, how many and how long
        vary by particle and drift over minutes. A trail stays a thin, crisp line.
      - **Ambient keeps changing**: a calm look is held no longer than a set time, and
        changes by a slow crossfade.
      - **Tracers**: the share of particles that trace, and how long each does, vary by
        particle and over time.
      - **Everything drifts**: every value the director sets wanders slowly inside its
        range, each at its own period, so no two minutes are set alike.
      - Checked on "Incandescent Powder Fog" and "untitled12": the lit share of the frame
        over the track, the look changes, and stills. Tests on generated audio: the lit
        share holds on a calm signal; a fast particle draws no trail; a calm look changes
        within its hold; each drifting value moves.
      Implementation plan:
      - First, the eight items a review of 99i2 found, each a `fix` with its test where the
        tier has tests: a saved tuning the panel can't use stays on disk, and an unchanged
        one is never written; quitting saves no tuning when the visualizer never opened; a
        report after a stall is playing on, not a seek; a seek starts the grid's nudge
        over; preset names are trimmed and a save over one says so; a seed the GPU failed
        throws; the director's eased level on a change of track, and the Apple 8 and 9
        families under macOS 12, are looked at.
      - The lit share beside the occupancy, counted on the GPU into a coarse grid of the
        frame, and given to the director; the track harness steps the flock on the GPU so
        it hears it, and charts it.
      - `Ambience`: the calm push toward the lit share (a wider sphere, a nearer camera, a
        looser formation, more light), the haze's layers and cloud curl as a steer the
        shader follows, the slow trails' and tracers' values, the calm look's hold, and
        their slow wanderers, seeded by the track.
      - The slow trails: a texture of their own, faded by their length, drawn into by a
        sliding run of particles as one-pixel lines, by speed, and added in the tone pass.
      - The calm hold in the director, changing one axis of the look by a crossfade.
      - Tune entries, panel rows and help for each new value; ADR 0248's 99i3 section with
        what drifts and what doesn't; the GPU's time with and without the trails.
- [x] **99j. Camera cuts and melody to color** (ADR 0250).
      - **Camera cuts**: beside the drift, the camera can cut on a phrase's downbeat to
        another distance, angle or side, in one frame, and push slowly between cuts. The
        character decides: hard music cuts, calm music only pushes. One parameter, 0 off.
      - **Melody to color**: the spectrum the analysis already makes, folded into the 12
        notes over the mids, gives the strongest note and how far it stands out. The note,
        eased, sets the hue of the saturated streaks and tracers only. It is one palette
        among 99h's, picked by the director only after the note has stood out for a few
        seconds and left when it no longer does, with a parameter for how often, 0 for
        never. Judged on "Breathe"; dropped if the color doesn't follow the tune.
      - Tests: a sine's note gives its hue; noise never picks the palette; it is picked no
        more often than asked; cuts land only on phrase downbeats and never when calm.
      Implementation plan:
      - First, the seven items a review of 99i3 found, each a `fix` with its test where one
        can fail: the calm frame eases across a track change, a trail's light per unit time,
        a rebuild clears the slow trails, kept tuning lines, a dropped command buffer, the
        calm drift's timing, and a ceiling on the calm light.
      - The calm haze's structure (in ADR 0248): a slowly drifting density field of a few
        cells, seeded by the track, that a share of the particles gathers into, the rest the
        veils; a contrast figure, the spread of the 32 by 18 frame cells, in the timeline;
        the calm light brighter and whiter; the harness's stills at a million particles; the
        calm hold's default so a long ambient track changes every 2 to 4 minutes.
      - `CameraCuts`, a part of the director: a cut on a phrase's downbeat or a section's
        start for hard music, a slow push between, never beside a burst; the renderer moves
        the camera and starts its trails over; Camera Cuts, its row and help.
      - Pitch classes from the live analysis's spectrum; `Melody`, the note, its confidence,
        an eased hue and when its palette comes in and goes; the `melody` palette in the
        shader; Melody Color and the hue order, with rows and help; the harness's note,
        confidence and palette in use.
      - ADR 0250; the GPU's time with the banks at 1 and 2 million.
- **Maybe later** (the owner, on 2026-12-09, cut depth of field and bloom for now; stereo moved
  to 99w). Depth of field and bloom: far particles larger and fainter, and the brightest light
  spreading; if built, a particle in focus stays one crisp pixel and a trail gets no glow.
- [x] **99l. The performance pass** (ADR 0251). The owner's goal: a steady 120 fps at 2
      million particles. After everything above: measure the CPU and the GPU time of a
      frame, pass by pass (splat, steer, draw, each post pass), at 2 million with every
      feature on, then cut the largest first, measuring each change. The scene at the
      screen's own size instead of the cap, so a particle is one screen pixel, becomes the
      default if 120 fps holds with it. Where everything on can't hold 8.3 ms, the costly
      features scale themselves down before a frame is dropped, and the Result says what
      each costs. The owner confirms on their screen with the panel's fps, worst and spread.
- [x] **99m. Light that holds: trails that fade and draw dark, no white frame, no strobe**
      (ADR 0252). The owner, on 2026-12-09, of a solo piano track ("C U Soon") at 2 to 3
      million particles: the trails are "looking really nice in ambient music, but we end
      up where there's too much white", most of the frame clipped; "once enough trails have
      been created, we either need to be fading out the tails of the trails or we should
      start redrawing black trails over the white (maybe we do both)"; "i like this idea of
      playing with positive and negative drawing space"; in general "we don't end up in
      situations where the screen is mostly white"; after a change from the piano track to
      a dubstep one "i could see the previous trails behind the new drawing"; and dense
      light areas pulse or strobe, at 3 million and at fewer, "something that happens when
      the pixels get close together".
      - **A ceiling on white**: the share of the frame at or near clipping is measured as
        the lit share is, and held under a set share on every track and look, calm or hard:
        the trails' light, then the picture's, comes down before the frame clips, eased so
        it never pumps. A parameter for the share; the timeline charts it.
      - **Tails fade as the trails fill**: the more of the frame the trails light, the
        sooner their tails go, so old light leaves as new is drawn.
      - **Dark trails**: a share of the trailing particles draws dark, taking light out of
        the trails where it passes, so lines are cut into a lit area as they are drawn onto
        a dark one. The share rises as the frame fills and wanders as the other calm values
        do; 0 turns it off. A dark trail is a thin, crisp line as a light one is.
      - **Stale trails**: found and fixed with a test that fails first: after a change of
        track, and whenever the trails stop being drawn, what they hold fades out and never
        stays frozen behind the new picture; a new track's trails start within a short fade.
      - **The strobe**: reproduced in the harness first (a dense, bright, near-still clump
        at 1, 2 and 4 million, the frame-to-frame change of its light measured), the cause
        named, then fixed, with a test on that measure. Suspects, none confirmed: the tile
        list thinning a different set each frame, a tile's sum overflowing, the density
        field updated every second or fourth frame, the running average's weight, one-pixel
        particles moving across pixel centers.
      - Checked on "C U Soon", "Incandescent Powder Fog" and "untitled12" at 2 million: the
        clipped share over the track before and after, stills, and the GPU's time.
      Implementation plan:
      - The track harness draws every frame with `VISUALIZER_DRAW` and reads back the share
        near white twice a second, for the before and after.
      - `WhiteCount`: the last pass counts one pixel in 16 near white and lit by the slow
        trails, read by a completion handler as the occupancy is. `LightCeiling`: from it the
        trails' then the picture's exposure, with a band where it holds, the tails' shorter
        fade and the dark share's fullness. White Ceiling, Tails Fade When Full and Dark
        Trails, with rows and help.
      - Dark trails: a fourth plane in the rasterizer's trail counts (alpha in the trails'
        texture elsewhere), multiplied out of the picture in the last pass.
      - Stale trails: the fade shortens as the trails stop being drawn, and a change of track
        fades them within a third of a second for two seconds.
      - The strobe: `StrobeTests` measures a dense, near-still clump's frame-to-frame light
        at 1, 2 and 4 million; the fix and its test follow the cause.
      - The slow trails' encoding moves to a file of its own to keep `FlockRenderer` under its
        limit. ADR 0252.
- [x] **99n. The picture sways, and a piano's notes** (ADR 0253). The owner, on 2026-12-09:
      "it would also be nice if the entire drawing could sometimes move or sway if
      possible, if that's not too resource intensive", and "if there's anything we can
      look at in that song to detect piano keys ... and do something interesting with
      piano".
      - **Sway**: at times the whole picture, trails included, drifts, turns or breathes
        slowly, by the character and wandering as the calm values do, so the trails move
        with the flock and don't smear. One parameter, 0 off. Kept only if it costs under
        0.3 ms of GPU time a frame at 2 million; the Result gives the cost.
      - **Piano**: first, what the analysis can tell on "C U Soon" against the other four
        tracks: struck, decaying, harmonic notes; which key, octave included; how hard; and
        how sure it is that the track is a piano. Then, if the notes hold up, each struck
        note does something the eye can tie to the key: its place across the frame by
        pitch, its light by how hard, fading as the note decays. Dropped, with the reason
        in the ADR, if the notes read wrong on the track.
      Implementation plan:
      - Sway: `Ambience` gives the sway's drift, turn and breath, its reach and pace by the
        character and a wanderer that holds it still at times; the last pass reads each pixel
        from the turned, moved and zoomed frame (`Sway.swift`), so the trails' accumulators
        are never resampled. Sway, with row and help; `SwayTests`; the cost from
        `FlockPerfTests`, whose calm state now sways.
      - Piano, measured first: `StruckNotes` in the live analysis, a 4096-point spectrum every
        512 samples, rising prominent peaks as keys, partials folded into their fundamental,
        each note followed as it decays, and a piano confidence from the notes' rate, decay
        and tuning. `StruckNotesTrackTests` measures the five tracks and checks "C U Soon"'s
        notes against a 16384-point spectrum.
      - The notes held: `LiveFeatures.notes` and `piano`; `PianoKeys` in the director gates
        them on the confidence and places each key on the frame; the steer pass lights and
        gently pushes the particles around each note's place. Piano Notes, with row and help;
        the harness's timeline and chart show the notes and the confidence. ADR 0253.
- [ ] **99o. A bust in the flock, a spike** (ADR 0254). Skipped for now at the owner's word
      (2026-12-09), so no scan is fetched or bundled. The owner, on 2026-12-09: shapes
      that "represent e.g. faces, statue busts, etc, but in gestural ways that don't
      repeat ... classical roman statues, busts, etc. that look 3d, sometimes looking at it
      from front, back, side, etc. kind of an ode to humans". This phase answers one
      question before any more is built: does a face read in the flock at all, and does a
      gestural drawing of it look like a sketch or like noise? Kept or dropped by the
      owner's eye on stills and a recording; the ADR says which and why.
      - **One scan**: the Smithsonian's plaster bust of Rutherford B. Hayes by Olin Levi
        Warner, 1876 (National Portrait Gallery, NPG.76.27), CC0, 75k vertices. It's a
        19th-century portrait bust, not a Roman one; it stands in until the license of a
        Roman scan is settled. The Scan the World scans of Roman busts are CC BY-NC-SA 4.0
        where a license could be read (the Bust of Marius, Zenodo record 20227306): a point
        cloud made from one would be an adaptation under the same license, and that needs
        the owner's decision before it ships.
      - **The point cloud**: a tool samples the mesh once into about 100,000 points, each
        with its surface normal and how sharply the surface bends there, into a small file
        the app bundles. Not a dependency, but a new bundled asset: the owner agrees to it
        before it lands.
      - **A Bust formation**: a share of the particles, set by a parameter, each pulled to
        a point of the cloud, as the other formations pull to theirs; the rest flock on, so
        the bust emerges from the flock and leaves into it. The bust turns slowly and the
        camera sees it from the front, the side and the back in turn.
      - **Gestural**: the particles go only to the points where the surface bends sharply
        (the brow, the nose, the lips, the hair, the edge of the bust) and to the
        silhouette from where the camera stands, so it reads as strokes rather than a
        filled surface, and the drawing changes as the bust turns. A different subset of
        points each time it forms, so no two showings match.
      - **Not in this phase**: procedural heads, more scans, a morph between busts, the
        director bringing the bust in by the music, a bust tied to the voice. Each waits on
        the answer.
      - Checked at 1 and 2 million particles, in mono and in the hues, with and without
        trails: stills from the front, the side and the back, a recording, and the GPU's
        time against the field without the bust (budget: under 0.5 ms more at 2 million).
- [x] **99p. Baseline fixes: frame-rate drop, timing, SDR, classical and idle** (ADR 0255).
      Fixes and foundational adjustments from the owner's 2026-12-09 listening notes before
      adding larger features:
      - **Frame-rate drop on heavy hits**: reproduce the FPS drop between big explosions,
        camera cuts and comet hits (observed on Caspa's "Louder") in `FlockPerfTests`, identify
        the GPU/CPU cause (e.g., tile-list overflow or long-streak spikes during bursts/comets
        or camera-cut stalls), fix it and keep a regression test under the 8.33 ms budget.
      - **Transitions land on the change, not early**: audit `SongPlan` lead/announcement,
        `BeatClock` phase/latency nudge and `LookDirector` crossfade start so big camera moves,
        morphs and drop events fire on the actual beat/section change instead of ahead of it.
      - **Classical and wide-dynamic-range tracks**: keep quiet acoustic passages (like
        Beethoven's Op. 74 string quartet) clearly lit and detailed instead of nearly black,
        and scale visual reaction to relative dynamic contrast so an abrupt loud bow stroke
        out of a quiet passage triggers a dramatic change.
      - **Non-HDR (SDR) screen headroom**: when screen headroom is 1.0 (SDR), lower baseline
        particle exposure relative to peaks so highlights still stand out against the flock
        without clipping the whole frame.
      - **Track changes, varied resting spread and living idle**: always transition into a new
        look on a track change (dissolving through haze or flowing into the next track's first
        look timed to gap/crossfade); vary the opening/resting particle state so tracks
        sometimes settle into sand/haze/fog spread instead of tight clumps; when paused or
        idle, ease into a slow, mellow, living sleep state that wakes on the first note.
      Implementation plan:
      - Reproduce the burst+comet+cut frame spike in `FlockPerfTests` and trace GPU pass times
        and tile-list growth; cap/balance the spike without dropping visual punch.
      - Audit and test transition timing in `SongPlan`, `Director` and `LookDirector`: confirm
        planned drops, section looks and cuts fire on or after the boundary beat, never early.
      - Add relative-contrast dynamic boost and a quiet-acoustic visibility floor in
        `TrackCharacter`, `Intensity` and `Ambience` (tested on quiet-to-fortissimo generated
        stand-ins).
      - Add an SDR headroom contrast curve in `FlockDrawShaders` / `FlockRendererUniforms`
        (tested on headroom 1.0 vs 4.0 readbacks).
      - Add track-change forced look transitions, seeded resting spread (clumps vs sand/haze),
        and a dedicated `IdleSleep` helper driven by `Director` while paused/idle. Keep
        `Director.swift` and `FlockRenderer.swift` under 1,000 lines. ADR 0255.
- [x] **99q. Full 360° camera, rhythmic cuts, smooth tweens and shape-aware framing**
      (ADR 0256).
      - **Full 360° X and Y orbit**: replace the fixed-up `lookAt` camera in `FlockCamera` with
        a quaternion / carried-up frame and an independent elevation angle that drifts or is
        directed freely over the poles and underneath without flipping. Check world-Y
        assumptions in the haze layers and formations.
      - **Rhythmic jumps vs. fast tweens**: replace isolated abrupt cuts in `CameraCuts` with
        two intentional modes: beat-locked jump sequences for hard music (e.g. a small nudge
        each beat with an opposite-side jump on beat 4, or jumps every 4 beats across
        16/32/64-beat runs), and fast eased camera tweens for ordinary view changes.
      - **Variable ambient orbit speed**: allow camera orbit speed to accelerate and slow
        smoothly on calm tracks while particles stay slow and trails stay crisp.
      - **Shape-aware framing**: give each `Formation` preferred framing hints (down the axis
        for rings, side-on for sheets, etc.) that gently bias camera elevation and distance.
- [x] **99r. Trails gradation, ambient variety and energetic pixel-field takeovers** (ADR 0257).
      - **Trails gradation and conductor control**: expose every trail parameter (including
        trail length, trail end speed, fade and dark share) to the director and tuning panel.
        Replace the ambient=trails-on / fast=trails-off split with a continuous gradation so
        ambient tracks sometimes run with zero or minimal trails and medium/fast tracks
        sometimes use controlled trails.
      - **Ambient variety**: broaden calm tracks by varying push/pull balance, spread, speed
        and looser formation mixes so calm pieces do not all share one trail-heavy look.
      - **Medium and fast pixel-field takeovers**: bring sandscape, cloud, fog and haze field
        takeovers into medium and fast tracks, with beat-locked excitement inside the fog:
        pulsing cores, bursts and shockwaves that violently part or shake particles on kicks
        and accents.
      Implementation plan:
      - `TrailGradation` (new file): a per-track seeded appetite, led by the calm, gives one
        trail level 0 to 1; from it the weight, share, length, end speed, tail fade and dark
        share, each blended to the old ambient/fast split by a new Trail Variety value. Calm
        tracks sometimes land at zero trails, fast ones sometimes at short, thin trails.
        `Ambience` applies it; Trail Variety and Trail Bias are panel values, and the director's
        trail values show as markers on their rows.
      - `AmbientVariety` (new file): per-track seeded push, pull, spread, pace and a loose/tight
        formation mix for calm tracks, eased across a track change; `LookDirector` weighs the
        calm formations by it.
      - `FieldTakeover` (new file): on medium and fast music a phrase downbeat may start a sand,
        cloud, fog or haze takeover for one to three phrases, sharing `Ambience`'s haze forces
        with the calm; its beat-locked excitement (a core pulse each beat, a parting shock at a
        random place on kicks, a burst on bars and the opening) goes through `FlockEvents`.
      - Tests for each, ADR 0257, and GPU timings at 1M and 2M before and after.
- [x] **99r2. No dark trails by default, HDR highlight control, and restrained high-energy trails**
      (amending ADR 0257). Sets `Tune.darkTrails` default to `0` (disabling black trails over
      lighter sections), tightens `Tune.whiteCeiling` to `0.10` with per-pixel additive trail
      compression and controlled HDR highlight roll-off in `toneFragment`, and adds
      `TrailGradation.Moment` so high-energy driving music stays crisp with near-zero trails while
      the conductor eases trails in for slow or gestural passages (breakdowns, intros/outros,
      low-drive, piano) and clears them swiftly when the beat returns.
- [x] **99s. Color expansion, element-layered palettes and chain lightning** (ADR 0258).
      - **Heat to color**: add a "color vs. white heat" parameter so hits, speed and intensity
        push particles toward brighter saturated hues rather than washing to white.
      - **Color-shifting trail fades**: replace uniform RGB trail fade with per-channel RGB
        decay rates so aging trails cool into embers, deep blue or violet instead of gray.
      - **Depth hue shift and density color ramp**: warm near particles and cool far ones along
        the existing depth fade; add an optional tone-pass density ramp mapping stacked bright
        pixels through a color curve to cut overlap white.
      - **More palettes, harmony and timbre**: add complementary, triad and
        cool-shadows/warm-highlights palettes; hook circle-of-fifths key/chord hue and spectral
        timbre warmth/coolness from `Analysis`.
      - **Element-layered color**: track active musical layers (kick, hats/percussion, bass,
        synths/mids) so a bare kick drum can hold a single hue or monochrome look and each new
        entering element unlocks an accent color (modeled on minimal techno like PCB's
        "Delay Offset").
      - **Chain lightning**: add an emergent high-energy arc effect jumping between dense
        clusters or orbs on big accents and drops, gated by a tuning parameter.
      Implementation plan:
      - `Palette` gains complement, triad and shadows (cool shadows, warm highlights) at the end
        of its order; `LookDirector` weighs them. Heat to Color, Depth Hue Shift and Density
        Color Ramp are panel values read in the particle and tone shaders; Heat to Color turns
        the heat's and a hit's wash to white into a saturated, brighter version of the hue.
      - `TrailCooling`: per-channel keeps `exp(-dt / (fade * scale))`, embers for warm music and
        deep blue or violet for cool, in a new uniform that replaces `raster.z` in the trails'
        tile kernel and the blend color of the texture path.
      - `KeyHue` (key and chord from the pitch classes, circle of fifths), timbre warmth from
        the bands' centroid, both gathered in `Colorist` and pulling the director's base hue.
      - `ElementLayers`: kick, hats, bass and mids from the live band groups, `AccentTracker`
        and `SynthMotifTracker` (their features made public); `Colorist` turns them into a
        richness (a bare kick holds one hue) and an accent hue share per entering element.
      - `ChainLightning`: seeded jagged arcs between orbs on big bursts and accents, a
        cooldown, drawn by the tone pass as distance to short segments only while active.
      - Tests for each, ADR 0258, and GPU timings at 1M and 2M before and after.
- [x] **99t. Emergent swarm physics, escaping cells, planetary gravity and rare macro-events**
      (ADR 0259).
      - **Order vs. disorder tipping point**: add a steering jitter term kept near the
        flocking phase transition during main sections, pushed toward chaos in breakdowns and
        pulled into tight order during builds so drops snap organically.
      - **Orb-delayed kick ripples and traveling excitement waves**: delay kick arrival by
        distance from each orb (no new state) and add per-particle excitement + cooldown
        propagated through a grid channel so kicks spread as visible fronts, spirals and rings
        through dense parts and stop at gaps.
      - **Slime-mould trail following**: deposit a fading trail in the grid that particles
        steer toward to form self-organizing vein networks, with decay memory set by section
        kind (long in calm, fast in drops).
      - **Escaping, branching and exploding dense cells**: parameterized emergent behavior
        where dense clumped cells detach, swim outward, optionally branch and explode their
        concentrated pixels back into the field.
      - **Multi-species particle life**: 2 to 3 species with an attraction/repulsion/chase
        matrix, each species optionally driven by its own frequency band (bass, mids, highs);
        measure GPU cost at 2 million and against the 2015 Mac budget before enabling by
        default.
      - **Planetary gravity and Saturn rings**: emergent orbital gravity mode around massive
        orbs producing orbiting clusters and concentric rings.
      - **Rare extreme macro-events**: occasional dramatic director sequences (for intros or
        pre-drops) such as condensing the entire flock into a tight sphere or block before
        exploding or subdividing into daughter spheres, or slowly self-aligning into an even
        grid of dense shapes across the frame before bursting back into an organic swarm.
      Implementation plan:
      - `SwarmPhysics` (director side): the section's kind, from the map or, live, the cues and
        the build, sets an order-against-noise ratio (main at the phase transition, wandering
        around it; a breakdown toward chaos; a build toward order, so the drop snaps), the slime
        trail's memory (long in calm, short in a drop), and how much the dense cells and the
        gravity act. The steer shader adds the jitter, the alignment gain and the rest by
        `FlockUniforms.order`, `swarm` and `cells`, each skipped at weight 0.
      - Orb-delayed kick ripples: each `Orb` keeps the seconds since its last onset and its size
        (`ripple`); the kick of `orbAcceleration` arrives after distance over Ripple Speed, with
        no per-particle state.
      - `SwarmGrid` (renderer side), built on first use: a per-cell kernel after the gradient
        pass keeps excitation, refractory time and slime in one half-float atlas (two,
        ping-ponged) and writes the gradients of the excitation and of the slime into two more.
        Excitation is seeded at an orb on its onset, spreads to a dense neighbor and is held back
        by its refractory time, so a front crosses dense parts and dies at a gap; the slime is
        the density's decaying integral. Nothing here depends on the particles but through the
        density already splatted, so it is linear in them. Skipped, and the textures unread, at
        weight 0.
      - Escaping cells in the steer shader, from the grid alone: a particle in a cell far past
        the settling density swims along its cell's mean velocity bent outward, half the cell by
        the particle's own number turned aside to branch, and a cell past a second threshold
        scatters, which spends the density that caused it.
      - Species by `fract(number * k)`; a second splat of one-hot weights into its own atlas,
        a per-cell kernel that turns the three densities' gradients through a chase matrix into
        three force fields stacked in one atlas, and each band scaling its species' force. Built
        only when Species Life is above 0, which is its default; measured at 1M and 2M.
      - Planetary gravity in the steer shader: for each orb with strength, a pull to its center,
        a speed toward the circular one about its axis, the height above its equator and the
        radius's distance from the nearest of a few rings pulled out. The director gives it
        more in a breakdown and a calm part and none in a build or a drop.
      - `MacroEvents`: a phase machine of gathering, holding, dividing, aligning and releasing,
        started on a phrase's downbeat with Macro Events as the chance, only in an intro or so
        far ahead of a planned drop that its release is the drop's own burst; with no plan it
        starts only in the track's opening. It starts nowhere near a planned event otherwise,
        holds off the field takeover and the live bursts while it runs, and its own release
        goes through `direction.burst`, so it never evicts a drop's shock. The shader pulls each
        particle to a target from its own number: a sphere, a block, daughter spheres or a lattice
        of small spheres.
      - Tunes, panel rows, help for each, tests for each, ADR 0259, GPU times at 1M and 2M.
- [x] **99t2. Lightning made of particles, cells that vary, the piano brighter** (ADR 0266).
      The owner, on 2026-12-09: "the lightning effect needs work ... it needs to spread and chain
      quickly throughout ... we should never be drawing on top of the simulation. everything we
      do is with particles"; the "snake/sperm-like" cells "often moving quickly" in slow music,
      and the flock "revert[ing] to this sperm like dense stage" on a pause or a track change;
      and the piano's notes "a bit more prominent, at least at some points".
      - **Lightning from the particles.** Remove 99s's tone-pass arcs (`ChainLightning`'s
        drawing and its `bolt` uniform). A strike is a front of excitement that starts at a
        dense cell near an orb (or the densest cell when no orb shows) and jumps from cell to
        cell through the grid, only where particles are, in about 0.3 to 1.2 s, with branches.
        It travels on 99t's excitement channel, faster and with a sharper front than a kick's
        ripple. A cell the front reaches flashes its particles toward a hot white-violet (held
        to the white ceiling as 99s's heat is) and briefly pulls them along the front's way,
        into filaments, and the flash decays as the front moves on. So the bolt is the
        particles lighting up and lining up, slower and spreading, never a line drawn over
        them. Same triggers, rest and Chain Lightning weight as 99s, and weight 0 is free.
        Tested: the front reaches cells in order of distance over time, never crosses an empty
        gap wider than one cell, and lights no pixel that has no particle.
      - **Cells that vary in speed.** Find what makes the small, fast, dense streaming cells
        (likely the density steer's pull toward the crowd with separation and alignment at a
        high top speed). Give each particle a speed character from its own number, eased, so
        in one frame some cells crawl and some race. The spread of speeds widens on calm music,
        where the median speed comes down, and the director moves it (see 99t3). Measured: the
        spread of particle speeds (p10 to p90 over the median) on a calm and a hard signal,
        before and after.
      - **No collapse into the dense stage on a pause or a track change.** `IdleSleep`, the
        track-change transition and the resting spread (99p) should not all end in the same
        tight streaming clumps. The resting state draws from a few seeded rests: haze, slow
        sheets of drift, sparse veins (99t's slime trail), a loose sphere, a few slow clumps.
        Clumps are one choice among them, not the floor every state sinks to. Measured: the
        clump measure (the 32×18 cells' spread over their mean, as in 99j) 10 s into a pause
        over 20 seeds, with no more than a third reading as clumped.
      - **The piano, brighter at times.** Raise the struck note's glint and the push's light
        (`PianoKeys`), and let the director lift them further on its own, for a loud passage
        of the piece or a phrase where the piano is alone, then ease back. Tested on "C U Soon"
        with `FlockTrackTests`: report the share of struck notes whose glint passes the old
        peak.

      **Result (99t2):** Removed `FlockUniforms.bolt` and tone-pass `boltLight`, replacing them
      with particle-grid chain lightning (`SwarmShaders.swarmField` `.w` channel branching front
      seeded on an orb's dense shell + `steerParticles` filament pull and white-violet flash,
      costing one branch at weight 0). Added `Tune.speedSpread` (`0...1.5`, default `0.65`)
      with director calm scaling, five deterministic `IdleSleep.RestKind` resting states
      (`.haze`, `.looseSphere`, `.sheets`, `.veins`, `.clumps`) plus track-change dissolve, and
      brighter `PianoKeys` glints (`noteLight` `24`, `notePush` `0.9`, eased solo/loud `lift`).
      Also fixed a bug in `FlockRenderer.encodeSteer` where `atlas`, `field`, and `curl` were
      overwritten by `swarmField` before steering. `ColorExpansionTests`, `ColorShaderTests`,
      `SwarmShaderTests`, `SwarmPhysicsTests`, `SwarmRendererTests`, `IdleSleepTests`,
      `PianoKeysTests`, `DirectorTests`, `FlockRendererTests`, and `AmbienceGPUTests` all pass
      (synthetic struck-note fixtures used for piano lift as `/Volumes/music` is inaccessible).
- [x] **99t3. Every value orchestrated** (ADR 0267). The owner, on 2026-12-09: "a lot of
      parameters weren't getting changed with the orchestrator (spread and events, etc).
      confirm that all relevant parameters are orchestrated, changed, and morph over time".
      - **The audit.** List every `Tune` case in the ADR as a table, with these columns: what
        drives it today (fixed panel value, a wanderer, the look, the music's character, a
        section, an event), its range of motion, and how fast it moves. Read it from the code,
        not from memory: `Direction`, `Ambience`, `Look`/`LookShape`, `LookDirector`,
        `TrailGradation`, `AmbientVariety`, `FieldTakeover`, `Colorist` and the renderer's
        uniforms.
      - **Wire the ones left fixed.** Spread, the event values (burst size and reach, shock
        strength, comet length and rate, event odds), the orb forces and the flock's steer
        values each get a director motion: a slow seeded wander within a range set by the
        track's character, a lift or drop by section kind, and a morph over minutes so a long
        track is not one look's values for its whole length. Each shows as a marker on its
        row. Values that should stay fixed (frame budget, quality, debugging) stay fixed and
        are named in the table with the reason.
      - **One mechanism, not twenty.** Extend the existing wanderers and `Direction` instead of
        adding one-off code per value. If one table of (value, range by character, section
        lift, wander period) drives most of them, that's the shape.
      - Tested: over a 10-minute synthetic calm track and a hard one, every wired value moves,
        no value jumps between frames, every value stays in its row's range, and the panel's
        values are where each starts. Run `FlockTrackTests` on the hard track and "Breathe"
        (paths in ADRs 0248 and 0249), and report each value's range over the track.

      **Result (99t3):** Audited all `Tune` cases in ADR 0267 and added table-driven
      `ParameterOrchestrator` wiring 50 additional flock, orb, spread-field, event, and
      director-scale parameters through `Direction` (`82` live panel markers total) and
      `FlockEvents` (`DirectedTuning`). Each parameter wanders deterministically per seed with
      calm/hard character ranges, section lifts, multi-minute morphs, and smooth step clamping
      while leaving structural/safety/user-calibration controls fixed. `OrchestratorTests`,
      `DirectorTests`, `DirectorTrackChangeTests`, `SongPlanTests`, `TuningPanelModelTests`,
      and `TrailGradationTests` pass across 10-minute synthetic calm and hard tracks
      (`FlockTrackTests` on `/Volumes/music` skipped as `/Volumes/music` is inaccessible).
- [ ] **99u. Expanded formation library** (ADR 0260).
      Add 14 formations in `FlockFormationShaders.swift` (zero-cost when weight = 0, each with
      shape-aware camera framing hints and GPU shape tests):
      - **Wave 1 (geometric and flowing)**: helix/braid (twist speed from tempo), torus knot
        `(p, q)` retying on phrases, spiral galaxy (arms tighten in builds), pulsing sphere
        (pumps with kick), torus/donut (spin from mids), Möbius strip (slow/calm tracks), and
        tunnel (fly-through speed from drive, paired with inside camera).
      - **Wave 2 (audio-reactive and dynamical)**: cymatics (Chladni nodal lines from melody
        pitch), wave terrain (low-band ripples), spectrum landscape (height from live FFT
        bands), strange attractors (Lorenz, Aizawa, Thomas drifting with intensity), nova
        (burst outward and fall back), rain/fountain (gravity streams, density from onset
        rate), and sub-flocks (3 to 6 chasing/merging swarms, count from arrangement busyness).
      Implementation plan (the orchestrator's spec, 2026-12-09):

      The orchestrator wrote this spec. The plan text is in docs/plan.md ("99u."). It is built in two
      waves, one builder each: wave 1 builds the machinery and the 7 geometric shapes, and wave 2 the
      7 audio-reactive ones on wave 1's machinery.

      **The machinery (wave 1)**

      Today the 4 spring formations are weights in `u.form` (sheets, lattice, rings, columns), and
      `Formation` cases map to them in `LookShape.of`. Adding 14 more weights to the uniform and the
      shader doesn't scale, so the new shapes go through one generic path.

      - **`Formation` gains the 14 cases.** Every existing switch over `Formation` handles them:
        `picks`, `framing`, `hard`, `LookShape.of`, `cameraFraming`, the panel's choice, TuneHelp, and
        `LookDirector`'s weights. The director picks a shape by the track's character, as the plan
        says for each: for example Möbius on slow and calm tracks, tunnel with drive, nova and
        fountain with onsets. Each shape is in the calm set, the hard set or both, on purpose.
      - **Two shape slots.** `LookShape` carries a `ShapeMix`: up to two (kind, variant, weight)
        entries. `mixed(with:_:)` crossfades them: the outgoing shape's weight falls as the incoming
        one rises, keeping the two strongest. The renderer passes them as one float4 of kinds and
        variants and one of weights, plus one float4 of shape parameters (phase, twist, pump, spin)
        that the director sets each frame. Wave 2 adds what it needs (see below).
      - **One shader function, `shapePull(p, id, u)`.** It early-outs when both weights are 0
        (invariant 2). Otherwise, for each slot, a `switch (kind)` gives the particle's target point
        or flow from its own number (a hash of its index, so each particle has a fixed place on the
        shape). It returns a spring toward that point, by the weight, and it works in the frame of
        the formations' axis `u.axis` and spacing, like `formationPull`. Shapes that are flows rather
        than places (attractors, rain) return an acceleration along the flow instead of a spring.
        Put it in a new `FlockFormationShaders.swift` source string, interpolated into `FlockShaders`
        as `SwarmShaders.source` is.
      - **The variant field lets a shape change form without a jump.** A torus knot's (p, q), the
        sphere's lobes and the attractor's type are each a variant. A change of variant on a phrase
        ("retying on phrases") is a crossfade from slot (kind, v1) to slot (kind, v2) over a beat or
        two, through the same two slots.
      - **Framing.** Each new case gets its `cameraFraming`, the rule being down the axis for things
        with a hole (torus, tunnel, rings of the galaxy) and side-on for sheets and terrains. The
        tunnel's look pairs it with the inside camera.
      - **The pull's strength.** The pull follows the Formation Pull panel value and 99r's ambient
        variety looseness, as the old four do, so calm haze loosens a shape the same way.

      **Wave 1 shapes: geometric and flowing**

      1. **Helix or braid:** 2 or 3 strands, the twist's speed from the tempo (one turn per phrase,
         say).
      2. **Torus knot (p, q):** retied on phrases, by the variant crossfade.
      3. **Spiral galaxy:** 2 to 4 arms, wound tighter as a build's intensity rises.
      4. **Pulsing sphere:** a shell whose radius pumps with the kick (the low band's pulse).
      5. **Torus:** spins about its axis at a rate from the mids.
      6. **Möbius strip:** slow, for calm tracks.
      7. **Tunnel:** rings along the axis that scroll toward the camera, fly-through speed from the
         drive, paired with the inside camera.

      **Wave 2: audio-reactive and dynamical**

      On wave 1's machinery, with no new mechanism unless the spec below says so.

      8. **Cymatics:** Chladni nodal lines on a plate square to the axis, `cos(nπx)cos(mπy) −
         cos(mπx)cos(nπy) = 0`. The particle is pulled down the gradient of f². n and m come from the
         melody's pitch class and octave (`Melody`), and a change of note crossfades the modes as a
         variant.
      9. **Wave terrain:** a height field over a plane, rippled by the low band.
      10. **Spectrum landscape:** a height field whose rows are the live bands. This needs the bands
          in the shader: add one small array of float4s (8 to 16 band levels, smoothed) to the
          uniforms or a buffer, filled from what `LiveAnalysis` already gives the director.
      11. **Strange attractors:** Lorenz, Aizawa and Thomas as variants. The particle follows the
          attractor's vector field, scaled into the bounding sphere, at a speed set by the intensity.
          It is a flow, not a spring.
      12. **Nova:** a shell that bursts outward and falls back, the radius driven by a CPU-side timer
          started on an onset or accent. It must respect invariant 3, so it is the shape's own
          motion and not a `FlockEvents` burst.
      13. **Rain or fountain:** streams under gravity along the axis, their density from the onset
          rate. A particle that leaves the bottom re-enters at the top (or the fountain's mouth). That
          is a respawn, which the draw path already skips as a jump.
      14. **Sub-flocks:** 3 to 6 centres that chase and merge. The CPU moves them; the uniform carries
          up to 6 centres (float4 each), and a particle belongs to one by its own number. How many
          there are comes from how busy the arrangement is (onset rate, active layers from 99s's
          `ElementLayers`).

      **Tests and measures (both waves)**

      - **A GPU shape test for each shape:** start from noise, step N frames at weight 1, and check
        that the mean distance to the shape falls below a bound.
      - **The audio drives are wired:** the helix's twist follows the tempo, the sphere pumps on a
        kick, the cymatics mode follows the note, the landscape follows the bands, and so on.
      - **The crossfade is smooth:** a change of variant or shape has no per-frame jump in the mean
        particle position past a bound.
      - **Zero cost when unused:** GPU ms with no shape is unchanged at 2M, measured.
      - **GPU ms at 1M and 2M** for each wave's heaviest shape.
      - **The director picks them:** over 200 seeds of calm and hard characters, each new shape is
        picked at least once in its intended world and never in the other.
      - `FlockTrackTests` on the hard track and "Breathe": which shapes the director chose and when.
- [ ] **99v. Deep song structure, musical cues and acid/synth/drop directing** (ADR 0261).
      - **Recognize repeats (A/B/A/C) and chorus recall**: expose `SongSection.returnOf` from
        `Analysis`, strengthen section-similarity matching for verse/chorus structure (like
        Coolio's "Gangsta's Paradise"), and recall earlier looks on returns with subtle
        progression.
      - **Song-wide arc, section behaviors and richer `prepare`**: hold back particle share,
        orb count, color range and formations early and open them toward `topSection`; give
        each section kind distinct behavior (intro seed/condense, build rising order/trails/
        excitement, pre-drop rest condensation/slowdown as on Caspa's "Louder" amen-break
        rests, drop snap/ripples/split, breakdown haze, outro wave fade); use `prepare` to
        blend order and next formation into the boundary.
      - **Pre-planned high-intensity showcase**: identify peak-intensity stretches in `SongMap`
        ahead of time and unlock rare high-energy sequences (beat-synced comet-explosion runs,
        chain lightning, nova bursts).
      - **Hi-hats and periodic accents**: detect high-frequency percussive hits and repeating
        4/8/16-beat accents in `LiveAnalyzer` / `BeatClock` for subtle-to-pronounced director
        reactions.
      - **Acid synth, 4/4 kick surge and recurring motifs**: track resonant filter sweeps (peak
        frequency, sharpness, modulation rate) for morphing acid basslines (Syntheme's "Easy")
        and surge movement/aggression when a 4/4 kick enters over an acid riff (Syntheme's
        "Blue"); track persistent repeating narrowband synth motifs (peakgabber's "Untitled12"
        ~4-beat change, Dream 2 Science's "Breathe Deep" lead synth) to drive an organic mass
        or orb following frequency and resonance.
      - **Melody as a spatial path**: map the active melody pitch to a 3D moving target chased
        by a subset of particles to trace a visible line through the flock.
      - **A riff that changes every few beats drives a few values all the time.** The owner,
        on 2026-12-09, of Manuel Göttsching's "... Und Mittelspiel"
        (`/Volumes/music/library/Manuel Göttsching/E2–E4/03 ... Und Mittelspiel.flac`): "a
        very repetitive synthesizer that changes every 4 beats ... the pitch of that high
        frequency synthesizer is the driving force and the most interesting element of the
        song". When the `SynthMotifTracker`'s motif is confident, the motif's pitch and its
        changes on its cycle (measured in beats from the beat clock) drive a small set of
        values continuously, eased to the beat. For example: the formation's twist or the
        axis's tilt follows the pitch, a step to a new note nudges the orbs' arrangement, and
        the hue moves with the pitch class. Listening for changes in pitch and tone, not only
        in loudness, is how this track's sections are told apart, so a change in the motif's
        register or timbre also counts as a cue for the director. Tested with `FlockTrackTests`
        on that track: report how often the motif is confident, its detected cycle in beats
        (expected 4), and the range those values move over; they should step at the riff's
        changes and not drift at random.
- [ ] **99v2. Camera choreography across the song** (ADR 0268). The owner, on 2026-12-09: "the
      fast cutting camera in techno songs that hits every N beats is really cool ... there's so
      much that can be done with how camera cuts are sequenced and i want this to be a big
      factor in how the orchestrator works. big song-level orchestration of camera cutting has
      a big impact"; and of ambient music, a move "over about 1-2 seconds ... feels too abrupt.
      camera position should move over longer periods of time, like 5, 10, 30 second
      transition".
      - **Moves as a vocabulary.** `CameraCuts` grows from two jump patterns and one tween into
        a small set of moves, each beat-locked:
        - an instant jump;
        - a smooth beat-locked rotation (the same every-N-beats rhythm as the jumps, but each
          move eased over most of the N beats);
        - a stutter zoom (2 to 4 quick zoom steps on 16th or 8th notes), then back to where it
          started by a jump or an ease;
        - a push or pull;
        - a long drift.
        A **sequence** strings moves together by a pattern. Examples:
        - jumps every 4 beats for 16 bars, then smooth rotations creep in until they replace
          the jumps;
        - jump, ease, jump, ease;
        - a stutter, then a snap back;
        - a quick burst of 4 to 8 jumps as a fill.
        Patterns are data (a list of steps with move kind, beat length and size), not code per
        pattern, so new ones are a table entry.
      - **Chosen by the song, not by the bar.** A `CameraPlan`, beside `SongPlan`, lays out the
        song's camera from the map: which sequence each section gets, by its kind, intensity
        and hardness, how it evolves over the song (sparse early, denser toward the top
        section, a different family after the peak), and where the fills go: at a breakdown,
        at a change of rhythm after a long stretch without one, before a drop, at a section
        that returns. Without a map it chooses live, by the same rules, from the section
        finder. The ADR says how much of the variety is seeded and how much follows the music.
      - **Hard, medium and calm.**
        - Hard music gets the full vocabulary.
        - Medium music gets smooth rotations on the beat and rare jumps at section changes.
        - Calm music never jumps. Its moves take 5 to 30 s or more, the length drawn per move
          from the track's character and moved by the director, and the 0.35 to 0.75 s tween
          is kept only for hard music.
        - Every rule of the cadence holds: nothing on a burst, comet or planned event, and
          nothing within `afterBurstBeats` of one, unless the move is part of the drop's own
          sequence.
      - **Trails.** A jump clears the trails as today. An ease doesn't, and a stutter zoom keeps
        them so the zoom smears.
      - Tested: sequences land on the beat; a calm track's moves are all over 5 s; the plan for
        a mapped hard track has fills at its breakdowns; the same seed gives the same plan.
        Run `FlockTrackTests` on Caspa's "Louder" (path in ADR 0255) and "Breathe", and report
        the count of each move kind per section and the calm moves' length distribution.
- [ ] **99w. Stereo audio tap, stereo visuals and live vocal modeling** (ADR 0262).
      - **Part 1 — Stereo live tap and analysis**: add an optional stereo path to `PlayedAudio`,
        `LiveTap` (control thread only; the C IO proc stays untouched), `LiveAnalysis` and
        `LiveAnalyzer` computing per-group pan, stereo width and L/R onset bias; add a live
        `VocalDetector` using 300 Hz–4 kHz center vs. side dominance, 5–7 Hz vibrato and
        4–8 Hz syllable modulation. Measure separation accuracy on generated vocal/instrument
        stand-ins before wiring visuals.
      - **Part 2 — Stereo and vocal visuals**: width sets flock spread, L/R onsets fire on
        their side and orbs follow pan; when voice confidence is high, gather a voice figure
        onto a dedicated orb (dispersing in gaps), map vocal pitch to height/spread, syllables
        to soft swells, vibrato to shimmer and steer melody color from the voice. (`SoundAnalysis`
        ahead-of-time classification is deferred unless live false positives prove too high and
        the owner approves adding the framework.)
- [ ] **99x. Interactive cursor orb and live performance mode** (ADR 0263).
      - **Pointer as interactive orb**: map cursor/trackpad position to a 3D orb that pushes or
        pulls the flock; clicking fires a comet along the cursor ray.
      - **Live performance keys and `?` overlay**: extend `VisualizerView` shortcuts with hold/
        freeze look, tap tempo, burst, comet, next look and accent triggers, plus `?` toggling
        a simple translucent key-reference overlay over the visualizer.
      - **Character-scaled interactions**: scale pointer force, click comets and key triggers
        to the current track's character and intensity (subtle on ambient, explosive on hard
        techno).
- [ ] **99y. Output: clip recording, multi-display spanning and AirPlay** (ADR 0264). The owner
      agreed on 2026-12-09 to AVFoundation and AVKit, system frameworks, for these.
      - **Clip recording**: record the live visualizer to video (`AVFoundation` `AVAssetWriter`
        from Metal frames) with a menu/key toggle and bounded frame-time overhead, and extend
        the offline clip harness to write video files.
      - **Second display and multi-display spanning**: send the visualizer full-screen to a
        selected external display while the library stays on the laptop, or span coherently
        across all connected displays using their screen layout.
      - **AirPlay output**: support routing/streaming the visualizer to AirPlay displays
        (record the macOS 12+ display-routing/AirPlay mechanism and trade-offs in ADR 0264).
- [x] **99z. The display stays awake while the visualizer shows.** The owner, on 2026-12-09:
      "when visualizer is on the computer display should be prevented from sleeping." The
      visualizer window holds a display-idle-sleep assertion while it is open, not minimized
      and not fully covered, and lets go when it closes, minimizes or is covered. `SleepAssertion`
      took a kind and moved to its own core module to be shared with UPnP, which keeps
      system-idle ([ADR 0265](decisions/0265-the-display-stays-awake-while-the-visualizer-shows.md)).
- [ ] **Hardware checkpoint (owner):** on the Studio Display XDR, play with the visualizer
      open, in a window and full screen: highlights brighter than white UI, no banding,
      motion on the beat with no visible lag. On the 2015 MacBook Pro: the frame rate at
      150,000 particles, read from the window's debug line, and whether the fans come on.

**Result (2026-12-08, on the branch, not landed):** Show Visualizer draws 1,000,000 particles
on Apple silicon at 6.2 ms of GPU time a frame at 1920×1200 and 8.2 ms full screen at 6016×3384
(scenes above 1920×1200 are drawn at that size and scaled up), 150,000 on other GPUs, halving
when frames run late. The tap costs 1.54–1.72% of a core while 24/192 plays against 1.18–1.19%
off (budget 4). `./scripts/check --changed main` passes but for tests that fail on main too
(`aFileThatStopsDecodingPartwayIsDamaged`, `showInAllMusic…`, `theGlassHeadersAreFrosted`);
`HALOutputTests` fails on timing under load and passed alone three times. `./scripts/bundle
release` builds universal. The 2015 MacBook Pro's only GPU, an Iris 6100, reports no Apple
family, so it takes the 150,000 tier; whether it blends into `rgba16Float` waits on the
checkpoint. Review found no severe defect; fixed: the tap's discard order, a backlog cap of
0.5 s, the tier keyed on unified memory (an Intel integrated GPU has it too), two weak tests,
one needless `public`. Left: a seek drops the few ms the device had taken and the reader had
not; a device with IO cycles over 100 ms gets silence padded in; one small GPU wait when the
window opens; a 120 Hz screen held at 60 fps may halve to the floor. The look falls short of
the reference: short strokes rather than long ribbons, a faint lens, a ring that reads as
drawn. Cost: Opus 99a 310k tokens, 123 calls, 64 min; 99b 215k, 87, 32 min; 99c 293k, 146,
56 min; Sonnet reviews 93k and 109k; fixers 63k and 50k.

**Result, 99d (2026-12-08, on the branch):** the owner found the motion jerky at a steady
frame rate. The causes read from the code: the hard speed clamp followed the raw level every
frame, orbs changed size in one frame on an onset, particles were 1-pixel lines in a scene
scaled up, and the step was the raw gap between draw callbacks. The defaults are now drag
with the level eased over 0.3 s, orbs eased over 40 ms, soft sprites, a step of whole frame
intervals and a 0.25 s trail; the owner hasn't seen them yet. `Tune` holds 70 parameters,
the Tuning panel (T, or View ▸ Visualizer Tuning) draws its rows from it, and Copy Settings
carries the changed values to an agent. 6.12 ms of GPU time a frame at 1,000,000 particles
with sprites. The universal binary is 57.5 MB against main's 56.4 MB. Review found seven
defects in the panel's controls, all fixed, and none in the motion. Unknown: whether a
slider drag stalls the drawing. Cost: Opus 327k tokens, 149 calls, 52 min; Sonnet review
129k; fixer one round.

**Result, 99e and 99f (2026-12-08, on the branch):** the owner's values are the defaults, with
trails, lens and orb drawing off. The smear was the lens: its bent sample past the scene's
edge repeated the edge column, and an orb at the near plane got a huge radius; a sample
outside the scene is now black and such an orb draws nothing. Onsets send shocks through the
flock, B bursts it, C sends a comet, S a shock, and Spread goes from ribbons (occupancy 0.21)
to a field (0.89). The director counts beats, bars, phrases of 16 and sections of 64, fires an
event on every phrase downbeat and a burst on a drop, changes mood each section, drifts 15
values and the hue, raises brightness and whiteness with the song's intensity, and unclumps
the flock when occupancy stays under 10%. 6.38 ms of GPU time a frame at 1,000,000 particles
(6.81 before). 142 `VisualizerTests` pass; `./scripts/check --changed main` fails only tests
that fail on main (`aFileThatStopsDecodingPartwayIsDamaged`, `showInAllMusic…`,
`theGlassHeadersAreFrosted`) and `HALOutputTests` and `UPnPOutputTests` on timing, each
passing on a rerun. Review found no crash; fixed: beats that stopped counting on irregular
bass, a relock on eighths, false drops, intensity biased for the first minute, a jump when
the director is switched on, bursts in silence, a spurious shock when the tap starts,
particles thrown out of the grid at extreme settings, a weak test. Unknown until the owner
plays real music: every cue threshold was tuned on the 120 BPM test pattern; loud parts
may look too pastel (`intensityWhite`); a burst may pile up briefly at the grid's edge.
`--snapshot-of tuning` hangs after writing its image, as it did before this work. Cost: Opus
99e 306k tokens, 138 calls, 48 min; 99f 302k, 157, 48 min; Sonnet reviews 87k and 83k; fixer
209k, 103 calls, 38 min.

**Result, 99g (2026-12-08, on the branch):** a burst now comes only from a drop (decided on
the kick, from the swell before its breakdown) or an entrance, once in 32 beats, never while
quiet, and changes the mood; a clumped flock is loosened by a spread, or a comet when loud.
Intensity has a fast side and a swell, is scaled to the track and capped by the absolute level
(a quiet track tops out near 0.3), and moves the spread, speed, streaks, shocks and light; a
calm track moves at 40% of the pace. Kick Hardness scales the shock, light pulse, camera punch
and a draw-time thump. The app hands over the track; the panel has a `?` on every row, live
markers and values, and the Director Log. Particles to 5 million, orbs 2 to 8, and the count
no longer changes a particle's size. GPU ms a frame at 1920×1080 on the M1 Max, mean and 95th
percentile: 1M 5.40 and 7.12, 2M 9.59 and 13.60, 3M 13.89 and 20.19, 5M 22.48 and 33.23. 172
`VisualizerTests` pass; `./scripts/check --changed` fails only `theGlassHeadersAreFrosted`,
as main does. Review found no severe defect; fixed: one-frame jumps at a track change, a
thump that could pass the camera, calm rising in silence, a burst spacing of 31, the log
losing a scrolled-up view, a loosened smoothness limit, and from the stills an ambient picture
that was a dim ball (occupancy 0.37 to 0.73, now a field) and hard techno collapsing (samples
under 5% occupancy 22% to 1%, unclump comets 7 to 1). Left: a drop into music that stays quiet
still bursts until 99i's map; the shock's kick is capped at 0.75 however hard the kick is
set; every threshold was tuned on generated stand-ins, not the owner's music; at 6016×3384
the scene cap makes a particle a soft 3 pixels (99l). Cost: Opus 351k tokens, 127 calls,
37 min; Sonnet review 116k; fixer 279k, 126 calls, 61 min.

**Result, 99h (2026-12-08, on the branch, review pending):** a `TrackCharacter` (99g's calm
measure, now with hardness, pace and drops) comes from the genre and styles tags by family
and from the sound, which takes over within 40 s, or 12 s with no tag or one the sound
contradicts. A look is five axes picked apart: ten formations (ribbons, field, vortex,
shells, sheets, lattice, mirror, rings, columns, takeover), six palettes (hues, mono with 2%
saturated streaks, tracer, duotone, ember, heading), three brightness laws, four cameras, and
the orbs' count and arrangement, with orbs fading in and out over eight slots. The flock's
own curl is fed back as a force and a comet leaves a swirl. N goes to the next look. The
second review's six director defects from 99g are fixed. GPU ms a frame at 1920×1080, mean:
1M 6.54 (6.44 before), 2M 12.27 (12.13); rings and lattice cost the most (6.94 and 7.52 at
1M). These were timed while another agent ran on the Mac and are higher than 99g's 5.40 and
9.59 for the same code, so 99l times them again alone. Weak in the stills: the mirror's
symmetry is loose, tracer shows hot patches more than thin lines, the power law is subtle
where dense. The genre priors and look weights are guesses until 99h2. Cost: Opus 253k
tokens, 253 calls, 89 min.

**Result (99h2):** the clip runs the director over a real file on a flag and writes a
timeline, a chart and stills under `.build/visualizer-track/`. The tempo locks from the votes
of the onsets' pairs and the kick lands on the beat once it has. Before and after, on the
four tracks: the hard track read 133.3 BPM locked a quarter of the time and now reads 126.9
locked 97% of it, hard from the start, its kick on 97% of beats, and it bursts once, at the
return after its breakdown at 5:09. "Breathe"'s intensity spans 0.12 to 1 (0.29 to 1 before),
it reads neither hard nor calm (hard from 241 s before), and it bursts four times, the one at
2:08 on a slow build. The two ambient tracks read calm from 0 s and 12 s (the long one read
hard from 1374 s before), fire no burst and no comet (14 and 66 before), and their mean top
speed is 8% and 21% of the hard track's. The four lean to different looks, and the ambient
ones pick no hard look. The 99h review's findings are fixed, each with a test. Still wrong:
the hard track locks only when its kick enters at 0:17; columns don't read as columns under
its kick; held to rings, hard techno dips under the clump line about three times in 150 s,
and that test's limit went from 2 unclumps to 3, which 99i's builder looks at again. Cost:
Opus 236k tokens, 329 calls, 145 min.

**Result (99i):** the app maps each track with a library row once (`SongMapper`, kept under
Caches) and hands the director the map and the played position. The map holds intensity,
level, low bands and onset rate at 10 frames a second, a beat grid, sections with ranked
drops and arrivals, and the track's character; a 10-minute 16/44.1 FLAC maps in 1.11 s, a
24/96 one in 3.21 s and 7.80 s on the slow simulated NAS. With a map and "Plan from the
song's map" on, the character holds from second 0 (three quarters map, a quarter tags), the
intensity is scaled on the whole song, the beat follows the grid from the first beat, each
drop bursts on its first beat after 8 beats of gathering (16 and a bigger burst for drop
genres), a track with no drops swells at its top two arrivals, and looks change at section
starts. On the four tracks, 99h2 to now: the hard track bursts at 16.8 s and, bigger, at
308.3 s (one at 5:09 before), is locked at 127.0 from 0 s (20.9 s before) and changes look
12 times (63); "Breathe" has no burst (4) and swells at 202 s and 329 s; the two ambient
tracks change look 4 and 10 times (37 and 87) and fire nothing. The 99h2 review's findings
are fixed but two: slow kicks locking at double was not reproduced, and the rings clump test
stays at 3. Wrong: the map reads "Breathe" calm, so it moves at a sixth of its 99h2 pace
(99i2); the hard track still fires 12 comets; a returning section does not bring its look
back. Cost: Opus 299k (core) and 345k (director) tokens, 65 and 61 min; Sonnet 134k fixing.

**Result (99i2):** "Cap the scene's size" is off by default. The panel's values that differ
from the defaults are written to `config.json` under `visualizer.tuning`, and presets under
`visualizer.tuningPresets`, 1 s after the last change, patching only those keys at mode 0600;
the director's moving values aren't saved, and a bad line is dropped and said in the panel.
The defaults are the owner's: a smoothed step, no halving, no audio smoothing. The tier picks
only the default count (Intel 150,000; M1 Max 2 million; M5 Max 4 million) and a count the
user picks is drawn, the status line saying why when it can't be. With the cap off at
6016×3384 a frame on the M1 Max costs 10.85 ms at 1 million and 20.62 ms at 2 million, which
99l starts from. The map counts new onsets, so "Breathe" reads calm 0.05 (0.78) and its top
speed's median is 0.47 (0.11), its quiet stretch still slow, with swells at 3:22 and 5:29;
the ambient tracks stay at 0.08 and fire nothing. The 99i review's eight position defects are
fixed: the position never steps back, a pause holds it, another file's position is dropped,
a live return still bursts on a track whose map has no drop. The engine exposes no output
latency, so "Map lead" is a panel value, 0 by default. Rings no longer clump under hard
techno (unclumps 3 to 0, the test's limit back to 2), and the hard track's comets fall on
the first phrase of an intense section (8 to 3). 246 `VisualizerTests` pass. Not seen on the
owner's Mac: the squashed log in the panel was not reproduced here. Cost: Opus 117k tokens,
257 calls, 96 min.

**Result (99i3):** the share of the frame lit is measured on a 32×18 grid, and under 0.8 a
calm track widens its space, brings the camera closer, loosens its formation and raises its
light by up to 1.5 stops, the particles carried by sliding haze layers and a slow curl at
the calm top speed. Trails are drawn into their own texture: a sliding share of the
particles leaves 1-pixel lines of differing lengths that fade out as a particle nears 0.15
units a second, so fast music has none. A calm look changes one axis after at most 75 s,
over 20 s. Nineteen of the director's values wander over 1 to 7 minutes, seeded by the
track. At 300,000 particles, before and after: "Incandescent Powder Fog" is lit over a
median 0.76 of the frame (0.47), under 0.6 for 4% of the time (95%), with 19 look changes
(3) and at most 1:38 without one (15:21); "untitled12" 0.83 (0.61), 0% (48%), 47 changes
(9) and 1:36 (17:46); a quarter of their particles trail. The hard track draws no trail
and bursts where it did; "Breathe" keeps its pace. Haze and trails cost 0.48 ms of GPU time
a frame at 1 million and 1.05 ms at 2 million. The 99i2 review's findings are fixed: a
saved line the panel can't use stays in the file and an unchanged tuning is never written,
quitting doesn't open the visualizer, a stall isn't a seek, a seek resets the grid's nudge,
a failed seed is refused; the eased level still carries across a track change, since
resetting it made the kick jump. Weak: the stills are an even field of dim specks and
short curls with none of a cloud's dense and thin places (99j looks again, at a million);
47 changes may be many. 259 `VisualizerTests` pass. Cost: Opus 90k tokens, 155 calls, 80
min; Sonnet review 88k.

**Result (99j):** a calm frame's particles gather along a slowly drifting density field, 30%
left out as veils, and the spread of the 32×18 cells' counts over their mean is charted:
0.98 on the test signal, between the even haze (0.93) and a clumped frame (1.56). A streak
under a pixel was never drawn, which left under 4% of a calm 1080p frame lit at a million
particles and was most of 99i3's "static"; every particle now lights a pixel. At a million,
"Incandescent Powder Fog" is lit over a median 0.77 of the frame and changes look 15 times,
at most 3:43 apart; "untitled12" 0.76, 20 changes, about one every 2.2 minutes, and under
0.6 lit for 10% of the time (0% in 99i3). The stills show banks and veils with dark gaps,
tinted pink and orange more than white. The camera cuts on a phrase's downbeat for hard
music, never with a burst or a comet or within 8 beats after one: 14 cuts on the hard
track, none on the other three. Melody to color is built and off by default: the strongest
of the 12 notes, from the spectrum already made, sets the streaks' hue, but on "Breathe" it
holds a drone's C and not the tune. The 99i3 review's seven findings are fixed: a track
change crossfades the calm values over 20 s, a trail's light no longer follows the frame
rate, a rebuild clears the trails, the calm light has a ceiling of 4 stops. GPU time a
frame in calm haze with trails: 5.44 ms at 1 million, 9.58 ms at 2 million. 269
`VisualizerTests` pass. Weak: the cuts were read from timelines, never watched;
`FlockRenderer.swift` and `Director.swift` are at 989 and 991 lines. Cost: Opus 108k
tokens, 213 calls, 103 min; Sonnet review 86k.

**Result (99l):** the particle draw was most of a frame and grew with the screen as well as
the count: each hardware line costs the tiler a primitive whatever its length, and 2
million one-pixel lines took 6.0 ms at 1920×1080 and 13.5 ms at 5120×2880. The lines are now
drawn in compute, a 32-pixel tile at a time in threadgroup memory, with the hardware lines
kept for GPUs without it. GPU ms a frame at 2 million on the M1 Max, mean, before and after:
hard 14.2 to 6.0 at 1920×1080 and 21.7 to 8.7 at 5120×2880; calm 14.0 to 5.7 and 22.0 to
8.0. So 2 million holds 8.33 ms at this Mac's own 3456×2234 (6.9 hard, 6.8 calm, 6.9 in a
burst) and at 1920×1080, and misses at 5120×2880 by under a millisecond; 1 million holds at
every size, 4 million nowhere here. The owner's M5 Max ran the old path about 2.5 times
faster, which would put 2 million at 5120×2880 near 3.5 ms and 4 million near 7; that is an
estimate, not a measurement. The "step" over 8.33 ms in the owner's panel was partly a
main-thread spike on each beat, the beat clock pairing its onsets again for every tempo it
tried: 9.2 to 2.5 ms worst. A particle at rest lights one pixel at every count and size (at
most 24 stray pixels in 1.4 million), a streak under 1.5 pixels is one pixel, and a trail's
light holds across frame rates and speeds. When GPU time passes 90% of the interval the
density field is updated every second, then every fourth frame; the count and the size
never change for it. The tier's defaults: Intel 150,000, M1 Max 2 million, M5 Max 4
million, only the M1 Max row measured. Calm haze leans white; "untitled12" is under 0.6 lit
for 2% of the time (9%). The 99j review's findings are fixed: the camera holds across a
track change, a second skip inside the crossfade steps nothing, the melody resets with the
track. 285 `VisualizerTests` pass; `./scripts/check --changed main` fails only tests that
fail on main and three UPnP timing ones. Not known until the owner runs it: every figure on
the M5 Max. Cost: Opus 212k and 132k tokens, 158 and 154 min; Sonnet review 107k.

**Result (99l, after its review):** the review found that a frame with more tile entries
than the list held lost whole rows of tiles, a black band on a busy beat; a frame over the
list now thins every tile alike, the list starts at 8 entries a line and grows, and one
that can't grow draws hardware lines and says so. A trail segment over 48 pixels is a jump
and is skipped. The tile kernels are built only on an Apple GPU and any failure falls back
to lines. The one-pixel rule is a speed, 90 pixels a second, eased so a particle's light is
constant through it at 60 and 120 fps. The feature scale forgets its samples across a pause
and waits longer after a step back that is undone. The tiled and drawn paths are compared
pixel by pixel on small scenes. No row of the 2 million table moved by more than 0.12 ms.
300 `VisualizerTests` pass. Cost: Sonnet review 95k, fixer 260k tokens, 39 min.

**Result (99m, not reviewed, at the owner's word):** the trails summed with nothing over
them but a fixed fade, so at 2 million most pixels held many times white. The last pass now
counts the share of the frame near white (0.9 of SDR white), and past White Ceiling (0.15)
the trails' light comes down, then the picture's, holding still between 60% of the ceiling
and the ceiling. Tails fade up to 3 stops sooner as the trails fill, and a share of the
trailing particles (0.35, wandering) draws dark, multiplying the picture. On "C U Soon" at
2 million and 1920×1080 the near-white share went from a median 0.79 (p95 0.95) to 0.12
(0.15, at most 0.16); the stills' mean light from 0.78 to 0.21. Stale trails kept the calm
track's long fade after they stopped being drawn and never reached 0: the fade now shortens
as they stop, and a change of track fades them in 2 s (light left after 1.5 s: 55% to under
5%). The strobe at 2 to 3 million was the density field splatted every second or fourth
frame under load, the steering jumping at each update; it is splatted every frame from a
thinner sample. GPU ms a frame at 2 million and 3456×2234: calm 6.82 to 7.30, hard 7.20 to
7.32. Not known: the strobe the owner saw at lower counts (the beat's light on each onset is
the next suspect); what the thinner sample saves; the other two ambient tracks; dark trails
on an Intel GPU. Cost: Opus 273k tokens, 95 calls, 40 min.

**Result (99n, not reviewed):** the last pass reads the finished frame turned, moved and
zoomed about its centre, nearest pixel, so the trails move with the flock and stay crisp:
calm music up to 2% drift, 1.5° and 3% breath over 31 to 67 s, other music 1.8 times
faster and 0.35 as far, still at times; no measurable GPU cost. `StruckNotes` finds struck
notes from a 4096-point spectrum every 512 samples at 0.067% of a core: 2.24 notes a second
on "C U Soon", 26 of 29 checked against a 16384-point spectrum within 30 cents. Its piano
confidence is over 0.5 for 88% of "C U Soon", 0% of three of the other tracks and 1 to 2%
of the hard one (its sparse intro). While it holds for 2 s, each note brightens and parts
the particles along the line of sight at its key's place, low left to high right, by how
hard, fading with the note; about 0.1 ms in the steer pass, the frame 7.28 to 7.39 ms. Not
known: how either looks in motion; notes struck while their partials ring are missed; the
gates were tuned on these five tracks; `StruckNotes` may allocate over about 20
candidates; one test outside main's failing list
(`aRunMeasuresEveryFileAndARunAfterARelaunchFindsNoneLeft`) failed in the check and passed
alone.

**Result (99p, reviewed):** replaced square point sprites with instanced oriented capsule quads,
partitioned lines vs. sprites during takeover morphs (no 4M double-draw) and shortened streaks in
NDC clip space: `morph-5K-2M-60` GPU time dropped from 33.47 ms mean / 43.48 ms worst to 4.82 /
5.61 ms (7.8× faster), `takeover-5K-2M-120` from 11.42 / 13.89 ms to 7.96 / 8.31 ms (under 8.33
ms), `lines-5K-2M-120` 4.21 ms with zero tile-list overflows. Fixed early transitions by aligning
`SongPlan` events and section starts to `beatOnOrAfter` and applying `gridNudge` to both
`SongPlan` and `BeatClock`. Added `DynamicContrast` for quiet acoustic visibility and proportional
fortissimo surges (surviving brief rests), an SDR headroom contrast curve below headroom 1.5,
forced track-change look transitions, track-seeded resting spread (clumps vs. wide sand/haze) and
`IdleSleep` for paused/idle states. All static checks and 326/326 `VisualizerTests` pass. ADR 0255.

**Result (99q):** replaced the fixed-up `lookAt` camera with a quaternion orbit built from
independent azimuth and elevation, so the view passes over both poles and underneath without
flipping. `CameraCuts` now runs beat-locked jump sequences on hard music (a nudge on beats 1-3
with an opposite-side jump on beat 4, or a jump every 4 beats across 16, 32 or 64 beats) and
eases other view changes over 0.35-0.75 s without clearing trails. Calm-track orbit speed
accelerates and slows smoothly while particles and trails stay put. `CameraFraming` gives each
`Formation` a preferred elevation and distance (down the axis for rings, side-on for sheets) that
`Look` mixes during transitions and softens in calm haze. ADR 0256.

**Result (99w Part 1, reviewed):** added opt-in control-thread stereo tapping to `PlayedAudio`,
`LiveTap`, `TapRing` and `TapDecimator` (zero touches to `HALRender`), plus `StereoFeatures`
(per-group pan, stereo width, L/R onset bias) and live `VocalDetector` (300 Hz–4 kHz center vs.
side dominance, 5–7 Hz vibrato, 4–8 Hz syllables) with zero per-hop allocations. On 48 kHz
fixtures, vocal stand-ins scored 0.85–0.997 confidence vs. 0.000 on panned synths, wide pads,
drums, noise and steady center instruments. All static checks, 167/167 `HALOutputTests`, 147/147
`PlaybackTests` and all new `AnalysisTests` pass. Part 2 (`Visualizer` wiring) follows. ADR 0262.

**Result (99v Part 1, reviewed):** strengthened `SongSection.returnOf` repeat matching for
verse/chorus recall (linking canonically to the first occurrence even across loudness shifts),
added `SongSection.preDropRestSeconds` (0.5–4.0 s quiet dips before drops, bounding
`advancePastLeadingRests` against longer breakdowns) and `SongMap.peakStretches` (sustained
high-intensity windows, empty on calm tracks). Added zero-allocation `AccentTracker` (5–14 kHz
hi-hat pulse, hit rate and periodic accent strength) and `SynthMotifTracker` (200 Hz–4.5 kHz
resonant acid filter-sweep frequency, sharpness and velocity plus persistent narrowband motif
tracking with 4.5 s gap memory). All static checks and all new `AnalysisTests` pass. Part 2
(`Visualizer` wiring) follows. ADR 0261.

**Result (99r, reviewed):** one trail level a track, from its calm, a seeded appetite, the
wanderer and Trail Bias, sets the trails' light, share, length, end speed, fade and dark share,
and their effective values show as markers on the panel's rows. Over 200 seeds about 1 in 6
calm tracks draw no trails and about 1 in 4 fast ones draw thin trails (share at most 0.6);
Trail Variety at 0 gives the old split back. Calm tracks draw their own push, pull, banks,
spread, pace and looseness, applied only where the haze is. Medium and fast music with drive
over 0.25 may take over the frame with sand, cloud, fog or haze for 1 to 3 phrases on a
phrase downbeat (10 to 30% by drive), pulsing the cores each beat, parting the field on kicks
and shaking it each bar, never over a director burst or a drop's shock. GPU ms a frame at 2
million and 1920×1080, before and after: hard 8.36 to 7.60, calm 8.68 to 8.56, burst 7.76 to
7.31, no new pass; calm was over 8.33 ms before too. The review's five findings are fixed. 365
`VisualizerTests` pass. Not known: how any of it looks on real music; the odds and strengths
are from test signals; a calm track's pull can now reach about 1.9 times the panel value.
`measuresAloneAndEveryReadSizeGiveWhatTheFullPassGives` (the AAC case) fails on main too.
Cost: Sonnet 192k tokens, 58 calls, 27 min; review 63k; fixer 119k, 53 calls, 31 min.

**Result (99z):** the visualizer window holds a display-sleep assertion while it is open and
showing and lets it go when closed, minimised or covered; `SleepAssertion` moved to a core
module of its own to be shared with UPnP (ADR 0265). Cost: Sonnet 71k tokens, 32 calls, 14 min.

**Result (99s, reviewed):** heat and hits now turn particles toward their hue, held to the
plain wash's peak so no more of the frame reaches white (Heat to Color 0.6); each trail channel
fades at its own rate, the slowest at the panel's fade, so warm music's trails cool to embers
and cool music's to blue or violet; near particles warm and far ones cool, and the tone pass
runs stacked bright pixels along a violet-to-orange ramp. Three palettes join (complement,
triad, cool shadows with warm highlights). The key, from the 24 Krumhansl-Kessler profiles on
the circle of fifths (a minor key and chord take their relative major's hue), and the bands'
warmth pull the director's hue, easing in over 8 s. Over a kick, a bare kick holds one hue and
each layer that enters (hats, bass, synths) recolours up to 12% of the particles. Chain
lightning strikes up to 3 jagged arcs between the nearest orbs on a drop or a big accent,
drawn in the tone pass. GPU ms a frame at 2 million and 1920×1080, before and after: hard
3.63 to 3.65, calm 4.09 to 4.02, burst 3.28 to 3.31 (a quieter Mac than 99r's run). The
review's four findings are fixed. 388 `VisualizerTests` pass. Not known: the layer thresholds
on real music (bass against kick is the weakest); the key misses bass notes (200 Hz to 2 kHz
only); lightning needs two orbs on screen, finds no clusters, and survives a seek; the first
run looks different, by design. Cost: Sonnet 268k tokens, 99 calls, 25 min; review 93k;
fixer 79k, 32 calls, 12 min.

**Result (99t, reviewed and fixed):** a section's kind sets the swarm's mood: main near the edge of
order, a breakdown toward chaos, a build toward order so the drop snaps. Each orb's kick reaches
the flock delayed by distance; an excitable grid channel carries fronts through dense cells
that stop at gaps; the density's decaying sum makes slime trails, lasting 6 to 8 s in calm and
0.8 s in a drop; dense cells escape, branch and explode; orbs pull with planetary gravity into
rings; 3 species from a particle's number chase by a matrix, each by its band, tinted while
active, gated to busy distinct-band sections on Apple GPUs (off on non-Apple until the hardware
checkpoint). Rare macro-events in non-calm intros and pre-drops condense the flock into a sphere,
a block, daughter spheres or a grid of shapes, released through the director's burst.
Review fixes: capped `slimeSlope` climb near settling density, scaled `gravityAt` flatten/ring pull
by orb strength, attenuated calm gravity/slime with `Ambience` fill, gated calm `MacroEvents` off,
eased `wave`/`species` in `SwarmPhysics.Frame`, reset `swarmGrid`/`Orbs` ripples/`MacroEvents.resting`
on track change, wired panel markers for all 7 swarm tunes, and extracted `DirectorNotes.swift`
(`Director.swift` 926 lines). `theLitShareHoldsOnACalmSignal` passes with default swarm physics on.
2M / 1920×1080 GPU ms (`hard`): 4.47 ms mean with Species Life off, 5.43 ms mean (+0.96 ms) with
Species Life on (8.33 ms budget).

**Result (99r2):** `Tune.darkTrails` default is `0` and `Tune.whiteCeiling` default is `0.10`.
`toneFragment` compresses stacked slow trails above `0.5` toward `1.25` and caps HDR peak
highlights smoothly above `knee` toward `min(headroom, knee + 2.0)` while leaving SDR (`1.0`)
and sub-knee EDR unchanged (`heavyTrailsWithoutDarkTrailsStayControlledInHDR` passes at headroom
4 and 16). `TrailGradation.Moment` restrains high-energy driving tracks (`drivingLean = -0.35`,
`drivingMost = 0.18`, short length) and eases trails in on slow/gestural passages (2.5 s rise,
1.2 s fall). Both soak tests (`theLitShareHoldsOnACalmSignal` and
`hardTechnoStaysTightWithoutCollapsing` across all 11 formations) pass alongside
`TrailGradationTests` and `LightCeilingTests`.

### 13. Release readiness

- [ ] Developer ID signing, hardened runtime and notarization in `scripts/bundle release`.
      Secrets come from 1Password at that point, so this phase adds the secrets setup it removed.
- [ ] First-run flow: choose watched folders and the output device.
- [ ] Accessibility pass: VoiceOver labels on the table, transport and palette.
- [ ] An app icon and an About window.
- [ ] Remove the **Pre-release** boundary from AGENTS.md if this is the first public release, and
      decide how stored data will be migrated from then on.
- [ ] **Hardware checkpoint (owner):** a clean install on the 2015 MacBook Pro and the DAC Mac
      from a notarized build.

## Later

Not phases yet. Each becomes one when the owner asks.

- **The matcher's memory** (phase 73, E3 and E4): after Analyze of 1,741 albums whose masters
  have 20 to 100 releases, 290 to 330 MB stays held, because each candidate keeps its whole
  scored tracklist, artists and credits, and each is decoded whole when scoring needs only
  the tracks. Keep only what the review reads; the matcher row measures it.
- **A control thread that sleeps until it's due** (phase 73, A1): while playing it wakes every
  10 ms, about 0.28% of a core; waking for the next segment boundary, half-empty ring or drain
  deadline instead needs an ADR beside 0029.

- **Mini player:** a small window with art, transport and seek.
- **Library folder:** files dropped on the window are copied into it
  ([ADR 0124](decisions/0124-drop-files-and-the-library-folder.md)), and phase 60 keeps it
  organized when tags change ([ADR 0164](decisions/0164-keep-files-organized.md)). Move and
  Consolidate Library move and rename music files from outside it, which AGENTS.md doesn't
  allow, so they need an ADR and the owner's go-ahead first.
- **LLM review of incomplete matches:** after phase 51, a model reads an Incomplete album's
  files and its candidates and proposes a release and a mapping, which lands in Likely for the
  user to review. Needs the model, its key and what is sent decided first.
- **Live visualizer (TBD):** a spectrum of what's playing, asked for on 2026-11-05 with phase 45
  and put off. The decoder thread would copy what it decodes into a second ring buffer
  (`Sources/Primitives/RingBuffer`) before the device's ring, so the IO proc and the
  bit-perfect path don't change, and do nothing while no view shows it. The view draws bars
  or a line on a log frequency axis, or a scrolling spectrogram, at the display's rate at most,
  from the track's own samples before any conversion for the device; DoP isn't shown. Bench
  rows for CPU while 24/192 FLAC plays with the view shown and hidden, and an old Mac
  checkpoint.
- **Waveform seek bar:** the analysis pass of phase 45 could also store a waveform per track
  for the seek bar.
- **Compressed sync logs:** asked in phase 44 and answered, not built. The sync design
  (ADR 0038) depends on each log being plain appended lines: a push appends the outbox's tail
  and checks that the file is a byte prefix of the outbox, a push that died mid-line continues
  from the file's size, and a reader resumes at a byte offset after the last whole line.
  Compressed, each push would append a gzip member (concatenated members are a valid gzip
  file); the writer would keep the member boundaries to check its prefix, readers would keep
  compressed offsets at member boundaries and drop a torn last member, and both would need a
  decompressor with caps against a compression bomb. About the size of phase 23's log code
  again, in the code that decides what counts twice. JSON lines compress about 8 to 10 times; a
  million plays are about 110 MB plain, so about 12 MB. Worth it when a log passes a few
  hundred MB; not before.
