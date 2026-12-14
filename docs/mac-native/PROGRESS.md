# Progress

Read LEDGER.md, SPEC.md, decisions.md and this file before doing anything after
a restart or a loss of context.

| Step | State |
|---|---|
| 1. Ledger, audit, spec | Written 14 Dec 2026 (LEDGER.md, AUDIT.md, SPEC.md) |
| 2. One batch of questions | QUESTIONS.md, answered 14 Dec 2026: ok to all |
| 3. Shared module + native shell | DONE 14 Dec 2026 (see below) |
| 4. Screens in order | DONE 14 Dec 2026 (every place in Q2's order, exports checked) |
| 5. Whole-app pass, Catalyst removal | DONE 14 Dec 2026: Catalyst removed (tag catalyst-final = 69a7500); every ledger row present, N/A or built (0 open) |
| 6. HANDOVER.md | DONE 14 Dec 2026 (docs/mac-native/HANDOVER.md) |

Branch: `claude/mac-native` (D1). Merged into `claude/player-study` after each
commit that builds and passes (D7).

## Step 3, what exists

- `Shared/`: Models, Services, Managers, Resources, the non-UI Utilities, Assets,
  Design/Theme, the DEBUG store helpers. Compiled by Hoopwise (iPhone/iPad and
  Catalyst) and HoopwiseMac. Pieces lifted out of iOS view files, verbatim
  unless noted: AttendanceMark, ShotChartGeometry, GameStatAction,
  TeamMascotType, GameScoringSettings, OrganizationMovePlan, ProfileImageData,
  VaultFileImport, DrillDrawingMedia (picture via a hook), DrawnFacePNG,
  CoachRoleName, AppNotifications, ConnectorBridgeDocument,
  SessionReminderScheduler, and `saveCoachProfile` (the Edit Profile save,
  now one writer both apps call).
- `SharedLayerTests`: no unguarded UIKit/AppKit import in Shared/. The
  compiler enforces the rest (neither target sees the other's views).
- HoopwiseMac target: Debug = OKTO.SAMp.macdev, iCloud off, a COPY of the
  11 Dec backup (HOOPWISE_MAC_DEMO=1 = the sample season), no Spotlight.
  Release = OKTO.SAMp, iCloud on. macOS 27.0, Apple silicon.
- Shell: main window (NavigationSplitView, Back/Forward, ⌘K palette, Up Next,
  organization picker, sync footer, state restored), any session in a window
  of its own, File/Edit/Go/Help commands, New Tab, Settings (General, Profile,
  Notifications, Coaching, Claude, Sync & Data, About), Mac icon (AppIconMac,
  from the current artwork).
- Ledger lines this step covers: SET-002…016, 018…027, 029, 030; APP shell
  lines for windows, menus and routing. The Settings Keyboard Shortcuts list
  (SET-004) becomes the Help menu's shortcut list in the whole-app pass.
- Checked: iOS, Catalyst and the native Mac build; 954 unit tests pass (one,
  CustomTrackingTests.testADrillsTrackingSurvivesTheLibraryRefresh, fails now
  and then in a full run and passes alone: order-dependent, not from this).
  Evidence: docs/mac-native/evidence/shell-*.png (demo season, light and dark,
  1100×720 and 1500×940).
- DEBUG launch hooks (HoopwiseMac): HOOPWISE_MAC_OPEN=settings:<tab> | session,
  HOOPWISE_MAC_APPEARANCE=light|dark, HOOPWISE_MAC_WINDOW=WxH.

## Step 4 · Session (first commit, 14 Dec 2026)

- Shared (lifted, one rule for both apps): session lifecycle actions
  (complete / skip / reopen, `reopenWouldBeUndone`), `SessionRoster` (who is
  listed, Player of the session choices, what All present marks),
  `SessionPhaseLine`, `SessionTimes.moved`, `AttendanceMark.triState`,
  contract readers (`headlineLine`, `contractLines`), `SessionReminderDue`,
  `GuideSessionContext` (+ headline, step label), plan generation
  (`planContext`, `mergingGenerated`, `generatePlan`) and `planBalance`.
  The iPhone page calls the same functions.
- Mac: SessionPage (header, toolbar tabs Plan · Roll Call · Notes ⌥⌘1–3, ⋯
  menu = menu bar ▸ Session), Roll Call `Table` (P / E / ⌫, ⌘A, context
  menu, remove with RosterImpact's words; marks batched in SessionMarks, one
  undo step each), Notes (notebook autosave 2 s / blur / leave, previous
  session, rating, Player of the session, reminders with @ mentions, due,
  athletes, priority, edit, done list, undo), Plan (blocks as list sections,
  reorder, move between blocks, add from the library sheet with
  multi-select and Space, rate, remove, Generate sheet, rationale, plan
  balance inspector ⌥⌘B with Find Drills), Skip and Edit Details sheets.
  Links and Spotlight go to the main window that was key last.
- Checked: DEBUG self-tests on the demo store (HOOPWISE_MAC_OPEN=selftest:
  rollcall | lifecycle | notes | plan, run the binary and read stderr) — all
  pass; evidence session-*.png. Not driven by keyboard or mouse: the coach
  declined computer-use access to the dev copy, so P/E/⌫, drag to reorder
  and the menus were not pressed by hand.
- Second commit: Add Athletes (this session only / with the class, RosterImpact's
  words, now shared), Use the Class Roster…, Edit Details on ⌘L (spec §6).
  Self-test roster passes (scratch athlete, deleted after).
- Third commit: Plays & Rules (library plays by group, rules: own words,
  common — now shared — or library rule options), Quick Text drills
  (DrillItem.quickNote, shared), reminders on a chosen date and with a note.
  The demo store has no plays until the Plays screen seeds the starters.
- Fourth commit: Guide bar (headline, empty places, Phase Checks checkbox,
  Coach Rating table with undo); Look for under Block 3. Self-test guide
  (follow → toggle checks → rate → clear → stop) passes; seen on screen.
  Evidence launches now use `open -g` so the dev copy never takes the front.
- Fifth commit: Restore Earlier Version (table of versions, restore asks,
  shooting results alone). Self-test versions passes.
- Sixth commit: the make-up offer after a skip (alert on the last key main
  window; its words shared). Self-test makeup passes.
- Seventh commit: coaches on scrimmage / game prep / team practice / game
  sessions (Add Athletes ▸ Coaches, "Coaches playing" line; setSessionCoaches
  shared), the Quick Peep panel (Space, double-click, menu). Self-test
  coaches passes; the peep seen in a self-drawn snapshot.
- EVIDENCE WITHOUT THE FRONT: HOOPWISE_MAC_SNAPSHOT=<name>[:seconds] makes the
  dev build draw its own windows into ~/HoopwiseEvidence/ (dev-only sandbox
  exception). Faithful for sheets; a main window loses its materials there,
  so main windows still use screencapture when the window is on screen.
- Eighth commit: the shooting station (keyboard grid, two numbers a zone for
  made / attempted, rounds, setup, clock), tracker lines on plan rows and
  results that left the plan. Self-test shooting passes; seen in a snapshot.
- Ninth commit: the coach's own tracked drills' station (decimal cells,
  rounds, a stopwatch that fills the next athlete). Self-test tracked passes.
- Tenth commit: Game Prep (a coming game's keys / defense / opponent / plays,
  or a typed opponent) and Assessment (tests as checkboxes, Evaluate Everyone);
  the evaluation save is now one shared writer (saveEvaluation) both apps
  call. Self-test evaluation passes; 955 unit tests pass.
- Eleventh commit: clips on private sessions (Photos / Files / drop) and the
  coaching player (AVPlayerLayer surface; ClipPlayback is now shared) with
  keys, loop, trim and moments. Self-tests clips and player pass — the player
  ran on a generated clip in ~/HoopwiseEvidence, never the coach's Photos.
- Still open on this screen (next commits): Games tab (with the live game,
  Q2 order), roll-call photo, Print Player Cards and the Guide Session
  sheet (the exports pass: shared PDF pages), session photos, the plan's
  special cards (team practice, game plan — with Teams / Game Day — the shot
  chart court map,
  breakdown and share card, the station's sort menu).

## Step 4 · Calendar (14 Dec 2026)

- Mac: the Calendar place (⌘2): Day · Week · Month (⌥⌘1–3), ‹ Today › (⌘← ⌘→,
  ⌥⌘T), a filter pane (mini-month, classes and kinds as checkboxes), events
  in the class colour (struck when they did not happen), drag to move and
  the lower edge to change the length in Day / Week (one undo step each),
  double-click an empty day or hour for New Session, an inspector (⌥⌘I).
  New Session (⌘N from anywhere) goes through `addSessions` — the Add Session
  creation loop, now shared and called by the iPhone flow too.
- Checked: newsession self-test (a weekly run is one series, a repeat never
  doubles a time, undo removes them); both apps build; 955 unit tests pass;
  evidence calendar-*.png. Drag to move / resize not driven by a pointer
  here (no computer use on the dev copy).
- Open: Delete Upcoming in Series, Mark Everyone Present from the event menu,
  drag between classes asking about the class's rule.

## Step 4 · Athletes (14 Dec 2026)

- Mac: the Athletes place (⌘3), Contacts' model. GROUPS: All, Private
  Clients, each class, each team, the levels, smart groups (Not Evaluated,
  Low Balance, No Contract, No Photo), with counts; athletes dragged onto a
  class are enrolled (the class's upcoming sessions follow — the shared
  enrolment writer), onto a team join its roster; one undo step each. LIST:
  A–Z by pinyin with an index rail, searched with ⌘F through the app's one
  name rule (tones and spaces never matter), multi-select, a menu (Open in
  New Window, Evaluate…, Log Contact…, Copy Name, Add to Class ▸, Delete…),
  double-click / ⌥⏎ opens the athlete in a window of its own. CARD: header
  (photo, names Chinese-first in Chinese, classes, grade, level pill, badge
  menu, focus), the medical note in red, a figures row (attendance %,
  sessions left, PPG / RPG / APG with sparklines, games, rating average),
  Contracts (each line with its ring), Skills (the eight ratings, where each
  started, the change; Evaluate…, Focus ▸), Games (latest ten), Attendance
  (every session with its mark, editable, undoable; Show All), Reminders
  (check, add, delete), Contact with the Family (guardians, Log Contact…, the
  log, coach's notes), About (provenance, Version History with Restore).
  EDIT (⌘L) turns the card's fields editable in place — photo (file, Photos,
  drop; background taken out on the Mac when the setting is on), names,
  grade, guardians, second guardian, health, notes, export switch — Done is
  ONE undo step, Esc cancels; Delete Athlete… asks with the iPhone's words.
  New Athlete (⇧⌘N from anywhere) is the same fields in a sheet; ⌘Z removes
  it. Athlete menu: Edit ⌘L, Evaluate…, Log Contact…, Open in New Window ⌥⏎,
  Delete Athlete…; ⌘K finds athletes.
- Lifted to Shared (iPhone calls them; nothing on screen changed):
  AthleteNaming.finalName, Player.setSecondGuardianAndHealth,
  athleteDeletionMessage, logParentContact + medicalNote, the contact kinds'
  words, SkillGrowthRow.
- Checked: self-test athletes (create from a Chinese name alone, guardians,
  health, groups, search without tones, edit + one undo, contact log,
  enrol / leave, reminder tag, delete via undo); both apps build; evidence
  athletes-*.png (demo store).
- Second commit: Why This Graph (blended value against the class, trend,
  the strongest evidence in words — shared readers), Shooting (the ten-zone
  map in court metres from the shared geometry, FT on the line, By % / own
  average, a 3PT · 2PT · FT trend chart), Tracked drills (same-grade
  standings), Guide ratings (latest word, last six), Team workout, the level
  path sheet (level pill), Attendance period + mark filter. Lifted:
  InsightText, the shot chart's band colours. Self-test shotchart renders the
  map (evidence athletes-shotchart-bands.png — the demo season logs no
  tracked shooting, so the card hides the section there).
- Open on this screen: the contract page (with Revenue & Clients), player
  card and progress report (with Exports), Why this graph's evidence sheets
  and All data, the shot chart's full screen and share image, game shooting
  %, media vault, drawn face, Move to another organization.

## Step 4 · Today (14 Dec 2026)

- Mac: the Today place (⌘1, and what a new window opens on): one column ≤ 760
  pt — greeting and date; NOW / NEXT (the live or next session, a countdown,
  "n of N marked", Open ⏎, Open in New Window); today's sessions; NEEDS YOU
  (the shared attention engine's rows with their one action — Take Roll
  Call, Open Athlete, Done — and Snooze / Dismiss in the menu); REMINDERS
  (every open one, Things-style, quick add with @ tags, edit, delete, undo);
  TODAY'S ATHLETES (the next session's roster, given names, health marks,
  double-click opens the athlete); pinned teams with their next session. The
  inspector (⌥⌘I) shows the selected session or athlete.
- Checked: self-test today (a session with no roll call is a row, snooze
  hides it and it returns, a due reminder is a row, Done clears it); evidence
  today-*.png.
- Open: the pinned play card (with Plays), opening a pinned team (with Teams),
  Next cycle's Open Class (with Classes).

## Step 4 · Live Game and Games (14 Dec 2026)

- Mac: the session's GAMES tab (⌥⌘3; Notes is ⌥⌘4; a scrimmage opens on it):
  game tiles (status, each team's score and top performer, the winner;
  double-click opens), New Game ⌃⌘G, the leaderboard as a sortable table
  (this session / month / class, per game / totals), this session against
  their usual. CREATE GAME (sheet): format, game type, quarters (time /
  points), minutes, basket value, shots, bench, player order — each
  remembered as on the iPhone — the roster and the teams as columns (drag a
  player onto starters / bench / roster, or its menu), Add Team, Balance
  Teams (shared TeamBalance) with Undo, a Game Day's "vs <opponent>". THE
  LIVE GAME WINDOW (its own window): scoreboard, the clock (Space), quarter
  badge, +1 / +2 / +3 (⌥1–3), each team's floor as numbered cards (click =
  miss / basket by the scheme, hold fills to a basket, drag to a teammate =
  assist, to an opponent = steal), the stat island (drag a chip), the bench
  (drag onto a player or its menu = sub), the opponent's score pad (+1–3,
  type a score), keys (1–5 / 6–0 select, ⏎ M R A S B T F, Esc), a footer
  saying the typed command or what happened, Undo ⌘Z, History, Next Game
  (who plays next with more teams), End Game, Reset / Delete.
- Lifted to Shared (iPhone calls them): the live game's rules (log, undo,
  quarter end, typed score, reset, end game, finish-for-next, next game,
  suggested next teams, substitution), GameClock, LiveGameWrites,
  CourtGesture, the team display colour.
- Checked: self-test game (clock by wall time, basket + assist, plus-minus,
  a miss of 3 opens Rebound? and the value returns to standard, steal and
  its turnover, undo, a points quarter stops the clock, a sub, written to
  the store, End Game, Next Game); 955 unit tests; evidence games-*.png.
- Second commit: the RECAP (a finished game opens on it; Recap | Board):
  score and session records, records & standouts, each team's leaders, team
  comparison, box score — GameRecapFacts shared; EXPORT STATS SHEET… from the
  window, the Games tab and a tile's menu: the one-page sheet the iPhone
  exports (its pages moved to Shared/Documents — D8 — with a CoreGraphics PDF
  writer both apps use), game toggles, options, preview, Save PDF / Picture,
  Copy, Print, Share. Self-test statssheet: A4, text kept as text, names
  printed (evidence games-stats-sheet.pdf).
- Open: stats by
  quarter, planned subs, who's up, editing a history entry, the leaders card,
  team octagons and the prediction on Create Game.

## Step 4 · Classes (14 Dec 2026)

- Mac: the Classes place (⌘4): the list by weekday (Private lessons, No fixed
  day after; archived behind a switch; search) | the class — header and
  figures (athletes, phases, sessions held, average rating, recent ★),
  SCHEDULE (next session, n ahead · scheduled through, orange within three
  weeks; Add Weeks 4 / 8 / 12; One Session…), PHASES (NOW, Guide; each opens
  its sheet with sessions, focus, objectives), PHASE BALANCE (octagon against
  the target, leans on, neglected), INSIGHTS (group focus, private-session
  candidates, rating against the data with Re-rate…), ROSTER table (level,
  grade, attendance, balance; Add… multi-select; remove with the shared
  words; one undo step), GROUP FIT, objectives. EDIT CLASS in the inspector
  (⌘L) with the iPhone's three questions after Save — weekdays changed,
  archiving with sessions ahead, dates moved.
- Lifted to Shared (iPhone calls them): phase balance, group fit, GroupFit,
  ProgramListGroup, the Edit Class rules (date change, weekday apply,
  archive), the class roster removal words.
- Checked: self-test classes (Add 2 weeks, a weekday added and removed, a
  later end, roster leave / return, group fit, cleaned up); evidence
  classes-*.png.
- Second commit: NEW CLASS (⌃⌘C, File ▸ New Class…, Classes' +): one sheet —
  kind, age, dates (open-ended = 12 weeks), weekly schedule with the count,
  venue, athletes, how it is planned (the Guide with its level and the
  athletes' suggestion, your own phases with a preview, session by session);
  created through ClassCreation (lifted: the iPhone's flow builds the same
  draft). ADD PHASE / EDIT PHASE / DELETE PHASE on the class page (addPhase
  lifted). Self-test newclass: all three plans make 16 sessions on Tue / Thu
  at 18:00, the Guide class follows U10-C with its phases, the cycle makes
  four phases, Add Phase starts today or later for 21 days with its sessions.
- Open: Manage phases (reorder), Plan a
  cycle, the Guide card, Skill Targets, Parent Guide, Print Player Cards,
  Training level, clean up duplicates, move organization.

## Step 4 · Plays (14 Dec 2026)

- Lifted to Shared/Plays (iPhone draws the same views, values unchanged): the
  court renderer (JournalPlayCourt — JournalPlayDiagramView, legend, marks),
  the play tokens (JSpacing … JPalette, JCategory — PlatformColor on the Mac),
  PlayBubble and the courts' environment, PlayInkImages (PKDrawing on both),
  PlayScrub + PlayScrubBar, the contents line, thumbnail and the kind / court
  pickers.
- Mac: the Plays place (⌘7). LIBRARY: Grid (shelves Offense / Defense / Other
  by group with their blurbs, large drawings, hovering a tile plays its
  first step) or List (a column beside the play); the toolbar's menu shows
  one half or one group with counts; search; right-click Open · Move to ▸ ·
  Delete (⌘Z restores parts and steps); View Options (drawing style,
  advantage map, add the starter plays again); New Play (⌃⌘P, File ▸ New
  Play…: name fills "What it does", court). PLAY PAGE: the step player fills
  the page (caption, Step n of m, scrub bar through the whole play, ‹ ▶ ›;
  Space, ← → on the court; Play ▸ menu ⌘↩, ⌥⌘← →), the steps as a strip
  (add, move, delete — undoable), beside it the facts: kind, court, when, the
  idea, this step's caption and words (edited in place), parts (play a
  wrinkle / variation, rename, move, delete — undoable), game footage
  (ClipsList), source; Legend popover; ⋯ Edit Details (⌘L), Show This Step
  on Today, Add a Wrinkle / Variation, Delete Play. Below 720 pt the facts
  fold behind Details.
- Checked: self-test library (new play five out, steps added / moved /
  deleted and back, wrinkle from the set, Move to, court converted, play
  deleted and restored, cleaned up — 14 pass); evidence plays-*.png.
- Second commit: THE PLAY EDITOR WINDOW (⌘E, Edit Steps, double-click a
  step): a window per play part, restored on relaunch on its step. Tool
  palette named with single keys (V C D P F H S X B A E; O K in a drill),
  the court (draw from a player, the ball rule, Move picks up and selects,
  bends, areas; a hover ring on what the pointer would use), scrub bar, ‹ ▶
  › and Add Step, the steps strip (add / move / delete), the inspector:
  this step's caption and words, the selection (player, defender, line
  kind / shape / key action, area owner, delete), offense sets (5v5 … 1v1),
  defense (None / By hand / Man / 2-3 / 3-2, colour, coverage, screens,
  through screens, situation, inbounder, advantage map), the part, Wrinkle /
  Variation from Here, drawing style, lanes. Keys on the court: ⌫, arrows
  (⇧ 0.5 m), Esc, Space. Every change kept as made and undoable (D9).
  Shared: the tool glyphs. Self-test editor (21 pass): a cut, the ball rule
  refusing a pass, a pass, Move + undo / redo, a click only selects, nudge,
  delete a line, steps added / moved, man defense and a scheme on every
  step, no defense, an offense set, lanes, written to the records in order,
  a deleted step's record removed and back on undo.
- Third commit: EXPORT A PLAY SHEET (⇧⌘E, the play's ⋯): the A4 sheet moved
  to Shared/Documents (UIKit drawing behind shims — PrintDrawing: the PDF
  pages y-down on the Mac, fonts, colours as printed, paths), TeamPlayCast
  and the number assignments too. The export: preview, players on the court
  (anyone at a number, remembered per play), For (the play / a player /
  sheets for everyone — a file each into a chosen folder), Numbers | Players,
  photos, Style, Defenders (asked; nothing saves until answered), Save PDF /
  Save Picture / Print / Share. Self-test playsheet: A4 pages, title and
  words as text, two players' files, the 1242 px long picture.
- Open: annotations (with the Coach board), the team cast bar and team sheets
  (with Teams), by-coach arrangement in the chooser.

## Step 4 · Coach Board (14 Dec 2026)

- Mac: its own window (View ▸ Coach Board ⇧⌘B, the sidebar's Tools): the
  shared step editor in drill mode (Player and Cone tools), kept on this Mac
  as it changes (CoachBoardStore, moved to Shared — the same file the iPad's
  board keeps). Board section first in the inspector: Court half / full
  (converts), Lanes, Drawing Style, Save as Play… (the new play keeps the
  board's steps), Save as Drill… (a personal drill, the drawing its first
  visual), Clear… (asks). File ▸ Save Board as Play / Drill.
- Found and fixed: the Mac never drew a drill drawing's picture
  (DrillDrawingMedia.drawPicture is set by each app; only the iPhone set it),
  so a drawing saved on the Mac would have failed. MacPictures sets it, and
  Spotlight's play picture, at launch.
- Checked: self-test board (blank board, kept and read back, court change,
  clear, Save as Drill with its drawing read back, cleaned up); evidence
  coach-board-dark.png.
- Second commit: ANNOTATIONS in every editor (play, board, drill): the
  palette's Annotate — Pen or Highlighter, five colours each (the iPhone's
  device keys), the court takes ink instead of the tools; each stroke is one
  undo step and becomes the step's PencilKit ink (D6, the same data the
  iPad keeps); Keep annotations (this Mac) decides whether it is saved with
  the step; Clear this step's annotations. Self-test ink (5 pass): a stroke
  becomes ink, it draws, not kept / kept, undo.

## Step 4 · Drills (14 Dec 2026)

- Shared: the court artwork and the card's court background (the drill hero).
- Mac: the Drills place: a FILTER COLUMN from 980 pt (the eight skills, Show
  — all, library, personal, favourites, tracked, media, Guide checks —, age,
  block, type, order; Clear all; a toolbar menu below 980 pt), the list (age
  · block · type, the coach's marks, the skill's dots), the DRILL beside it:
  the hero in the block's colour over its court, clips, its drawings played
  step by step (or the bundled diagram), Edit Drawing / Add Drawing (the
  shared editor in drill mode in a window of its own, kept on the drill as it
  changes), About (double-click to edit), What it develops (octagon, Adjust
  — the coach's rating, Go back to Claude's), In my plans (Use more … Never,
  with a reason), Tracked, Series (previous / next level), How it runs and
  Key points (edited in place), photos and videos, source (unverifiable
  flag, Chinese not yet reviewed), tags. Search all drills; Return asks
  Claude (on-device ranking without a key). Space = Quick Look. NEW / EDIT
  DRILL (⇧⌘D, ⌘L): basics, description (Return: Claude fills blank steps,
  key points, skills, suggests tracking), the eight skills, steps, key
  points, tracking (kind sets the rest: measure, amount, unit, better is,
  course, sides, shot-map zones, main / some skills), series. Drill menu.
- Checked: self-test drills (11 pass: filters, a personal drill's skills and
  tracking, preference, favourite, a series of two, cleaned up); evidence
  drills-dark.png, drill-new-light.png.
- SERIES (toolbar Series): yours and the library's (read-only), a series'
  page — name, what it builds, plans into Warm-up | Skills, numbered levels
  (open, move, remove, add from the library), Delete Series (the drills
  stay); New Series. NEW MEDIA DRILL (the + menu): a name and what to look
  for; clips added on its page.
- Open: spreading a series over a phase (with the class's phase page), rule
  options, the age guidance sheet.

## Step 4 · Revenue & Clients (14 Dec 2026)

- Shared (iOS calls them; its screens unchanged): `ContractTerms` +
  `saveContractTerms` (THE writer of a contract's terms — the stored contract
  edited in place) and `contractDeleteMessage`; `PrivateSessionBooking` +
  `bookPrivateSession` / `lastPrivateSession` (default times and lengths,
  what it does to the bundle in one line, SessionCreation then the one
  redemption authority; returns the creation result so it can be undone);
  `contractsToReclassify` / `reclassifyPrivateContracts`.
- Mac: the Revenue & Clients place (⌘6): MONTHS as rows (the last twelve and
  every earlier month with revenue; total, a bar against the best month,
  ▲/▼ vs the month before) | THE MONTH (total, change, the pace for a month
  under way, twelve months as a chart with the average — click a bar to go
  there —, bundles bought · pay-as-you-go sessions, who paid most → athlete
  window, the month's events → their contract) over THE CLIENTS TABLE
  (ringed photo, kind, left, last session, next session, renew flag;
  sortable; double-click opens the athlete; context menu Log Session / Open
  Athlete). The inspector (⌘L) is the CONTRACT PAGE: where it stands, the
  attendance totals, Log Session (⇧⌘L) / Schedule, Documents (statement,
  agreement from the contract or blank — PDF preview, Save PDF, Print,
  Share), Edit Terms, or Add a Prepaid Balance for an enrolment; Not marked
  and Attendance rows with the roster's control (undoable), "1 used ·
  Refund…" (asks first), charges with no session on record, the charging
  rule. The same page opens from an athlete's contracts (Add Contract ▸
  kind there too). EDIT TERMS sheet (kind, price, bundle with its used
  floor, purchase date, group balance and what it counts for, payments,
  travel, notes, Delete with what goes) — undoable. LOG / SCHEDULE SESSION
  sheet (Regular | Bonus shooting, start, length, venue, attended, note) —
  undoable (removes the session and refunds). Reclassify Contracts (toolbar
  ⋯; asks first). Client menu.
- Checked: self-test revenue (19 pass: a bundle through ContractTerms,
  revenue +3000 in its month, listed with the clients, a logged session
  charged, headline and effect line, terms edited in place keeping the
  charge, delete message, bonus not charged, statement and agreement PDFs,
  refund remembered, reclassify's list, a group balance, undo of logged
  sessions, cleaned up, revenue back as it was); evidence revenue-dark.png,
  revenue-light.png, revenue-log-session-dark.png,
  revenue-edit-terms-light.png, selftest-revenue.txt.
- Not seen: the PDF preview sheet on screen, Print, the Reclassify sheet,
  Chinese.

## Step 4 · Teams and Game Day (14 Dec 2026)

- Shared (iOS calls them; its screens unchanged): `TeamRoster`,
  `ActivityType.skills`, `TeamStore`, `PlayBreakdown.starting` / `setting`,
  `teamPractices(of:in:)`, `schedulePositionWorkout`
  (Shared/Services/TeamWriting.swift); `GameDayDraft` + `saveGameDay` — THE
  Game Day writer (Shared/Services/GameDayDraft.swift).
- Mac: the Teams place: a shelf of TEAM TILES (badge, colour wash, faces,
  what is next, the focus plays, the playbook's sections; hover outline),
  then the TEAM (back to All Teams): hero; FOCUS NOW (plays with roles and
  drills, the skills they need; Choose / Change); PLAYBOOK as shelves, one a
  section (plays drawn; click = the breakdown; right-click Move Left / Right,
  Remove; Add Plays; Add a Section; notes saved as typed); STANDARDS; the
  ROSTER as a table (roles, drills; double-click = the player's page;
  Open Athlete; Remove from Team, ⌫); GAME DAY (next game with starters,
  Plan… / Open, other games with results; Schedule a Game…); PRACTICES
  (→ the session); MEDIA (Photos / Files, open, remove — stays in Photos).
  ⋯: Pin to Home, Edit Team, Add Players, Delete Team (asks). File ▸ New
  Team. BREAKDOWN sheet: the play's step player with Numbers | Players and
  Follow a Role, Edit Play (the editor window on the step on screen),
  Export Sheet (the team's, or the followed player's); Break It Down; ROLE
  editor (standard, skills as chips, drills with the skill-filtered picker,
  who plays it). PLAYER page: header with Roles · Plays · Drills · Minutes,
  Schedule a Workout (never billed, undoable), Export Plays (one PDF, their
  role followed: Save PDF, Print, Share), skills needed, roles, workout,
  position workouts. GAME DAY editor: game, quarters, lineup in click order,
  rotation with prompts, defense, plays to run, keys, the opponent and their
  players. Every change undoable except Delete Team / Delete Game (they ask).
- Checked: self-test teams (15 pass: roster, broken down by the play's
  numbers, workout, roles, focus and its skill, standards, the cast on the
  court, a Game Day saved tidy and re-planned in place, never billed, a
  position workout and its undo, the practice record, cleaned up); evidence
  teams-dark.png, team-detail-light.png, team-breakdown-light.png,
  team-player-light.png, team-gameday-dark.png, selftest-teams.txt. DEBUG
  HOOPWISE_MAC_DEMO_TEAM=1|clear (demo store: "Demo Hawks"),
  HOOPWISE_MAC_TEAM=first, HOOPWISE_MAC_TEAM_SHEET=breakdown|player|gameday|focus.
- Not built here: team posts (with the exports step), Move to another
  organization (with the Organizations work), the team practice's Plan card
  on the session page (TEM-073…075 — with the session page's team practice).
- Not seen: media from Photos (the dev copy must not read the real
  library), the export PDF on screen, Chinese.

## Step 4 · Film (14 Dec 2026)

- Shared (one implementation for the iPad's editor and the Mac's window —
  decisions.md D13): Shared/Film/ — ReelEditorViews (the reel editor: picture
  with drawings, transport, the inspector for what is selected, the timeline
  Moments · Draw · Film · Voice, Add clips), ReelMarkup (tools over the
  paused picture, freezes, timed drawings, voice-over recorder — the audio
  session only on iOS), ReelSendViews (send, export; Share on the Mac),
  FilmTagPicker, FilmTagChip, RepeatStepButton, FilmShared (FilmCutTarget,
  the pane / page / sheet-size modifiers, the Mac's picture surface and
  Photos thumbnail); Shared/Design/FilmBars (the whole-film bar and the
  zoomed strip) and FlowLayout. The iPhone keeps the watch screen, the router
  and ReelsSentCard; every iPhone / iPad screen is the same code as before.
- Mac: the Film place: shelves CONTINUE EDITING (reels; New Reel), FILMS
  (frame, length, kind, clips; opens the cutting window), PLAYERS STUDIED
  (→ their page in place), RECENTLY FILED (→ that clip in its film), beside
  WHERE YOUR CLIPS LIVE (athletes → window, plays and drills → their page in
  a sheet). Import Film from Photos or Files. CUTTING WINDOW: picture,
  transport (−5 s, frame steps that repeat, play, +5 s, speed ⅛×–2×, sound),
  Mark In / Out and the keys I O K/Space J L , . ; the whole-film bar and the
  zoomed strip with handles; the inspector — in, out, length, name, filed
  under (the shared picker: plays, athletes, drills, players studied with
  their aspects), result, Add Clip ⌘↩ / Save Changes / New Clip / Delete…,
  an athlete copy's progress and Retry, the clips filtered by where they are
  filed, the film's title and kind, Remove from Film. REEL WINDOW: the shared
  editor sized to the window (cutting a clip opens the film's window).
  STUDIED PLAYER page: portrait, detail, the signature edited in place, an
  aspect a section (skill, clips with the coaching player, cues edited in
  place, reels sent to it; Name and Skill, Move Up / Down, Delete), add an
  aspect from the starters or by name; player form (portrait from Photos or
  a file, starters), aspect form. Undo for every change but the two deletes
  that ask.
- Checked: self-test film (14 pass: a synthetic film, a clip filed under a
  play, a drill and a studied aspect, a re-trim followed, a place untagged,
  recent and counts, a reel of two clips with a freeze and its timing, cues,
  delete unfiles, cleaned up); evidence film-dark.png, film-cut-light.png,
  film-reel-light.png, film-player-light.png, selftest-film.txt. DEBUG
  HOOPWISE_MAC_DEMO_FILM=1|clear (a 12 s film generated in the app's temp
  folder, never Photos), HOOPWISE_MAC_FILM_OPEN=cut|reel|player.
- Not seen: import from Photos or Files and an athlete copy (the dev copy
  must not write to the real Photos library), voice-over recording, an
  export written to disk, Send, Chinese. The reel editor's own iPad layout
  rules decide where its panel sits in the window.
- Tests: 955 iOS tests pass. One run failed once in
  CustomTrackingTests.testADrillsTrackingSurvivesTheLibraryRefresh and
  passed alone and on the rerun — order-dependent, not from this step (it
  touches no drill or tracking code). Noted for the whole-app pass.

## Step 4 · Glossary (14 Dec 2026)

- Mac: the Glossary place, Dictionary-style: the sections (with their term
  counts) | the section's terms grouped with its notes, or every term found
  by the toolbar search | the entry — term, other names, definition, by
  rulebook, "means more than one thing", terms it mentions as links (Back
  returns), sources opening in the browser; the comparison table and every
  source as sheets. Read-only bundled content.
- Checked: in self-test staff (search finds "pick and roll", related terms);
  evidence glossary-light.png.

## Step 4 · Staff & Venues (14 Dec 2026)

- Shared (iOS calls them; its screens unchanged): CoachGameStatsSections
  (Shared/Design/CoachGameStats.swift — the Mac's tile is a quiet pane),
  `sessionsPlayed(byCoach:)` and AccessLevel's localized words
  (Shared/Services/CoachGames.swift).
- Mac: the Staff & Venues place, Contacts-style: Your Organization (opens
  its identity editor) and the groups Coaches · Venues · Schools with counts
  | the group's list, searched from the toolbar (you first, head coaches
  next) | the card — a coach (photo, names, role / position / You / Inactive,
  games by format with advanced numbers, on the floor, classes, age groups,
  specialties, phone and email as links, access, notes), a venue (the map
  from its address, courts, type, capacity, phone, amenities, notes), a
  school. Edit… / Delete… in the card's menu; Add in the toolbar. Forms:
  coach (photo, names, contact, role, access with its meaning, active,
  position and tendencies, age groups, specialties, classes with Reassign,
  notes), venue (address, courts, type, capacity, phone, active,
  amenities, notes), school. Every save and delete undoable.
- Checked: self-test staff (11 pass: a coach's position, tendencies and
  specialties kept apart in the tags, a class reassigned and back, no games
  yet, removed; a venue and a school added and removed; the glossary's
  search and links); evidence staff-coach-dark.png, staff-venue-light.png,
  selftest-staff.txt.
- Not here: Share & Import of a .hoopwise bundle (with the exports step);
  Move to another organization (with the Organizations work). The venue map
  asks Apple Maps for the address, as the iPhone does.

## Step 4 · Guide (14 Dec 2026)

- Shared (iOS calls them; its screens unchanged): the phase and session
  sheets' facts, pages and renderer (Shared/Documents/GuideSheetDocument.swift
  — the iPhone keeps its share screens), the draft badge, the group's standing
  bar, the 8-stage bar and the age-category lookups (Shared/Design/
  GuideShared.swift).
- Mac: the Guide place, Finder columns — Ages | Levels (C · B · A, Skill Map)
  | Phases (or the map's skills by area) | the phase's skills by block — each
  column appearing once the one before has a choice, the ages folding to their
  badges deeper in; the page on the right: an age (which level fits, how a
  season runs, what a session looks like, the rules, the skill map, classes
  following it), a level (the season as a timeline), a phase (one session's
  three blocks in plain words, the end checks), a skill (what the player
  learns, the drill ladder — each drill opens —, the game, sources), the skill
  map (tiles by stage). Toolbar: Phase Sheet…, Edit Age Category…, Add Age
  Category. The age category form (name, short name, ages, ball, rim, colour
  with taken colours named, icon image, mascot, notes, active, Delete),
  undoable.
- Class page: the Guide card (group classes) — Follow the Guide… (age, level,
  start phase, replace plans), the pathway, phase, sessions held, THE DRILL
  LADDERS (Back / Group Has It · Next, each undoable), TEAM SKILLS (standing
  bars), Phase Sheet…, Guide Actions (Change Pathway or Phase…, Fill Upcoming
  Sessions Again, Match the Phases… — asks, Stop Following… — asks), a line
  saying what a fill did; How This Works folds the explanations.
- Session page: the Guide bar gained Session Sheet….
- Sheets open in the document sheet (pages, Share…, Print…, Save PDF…).
- Checked: self-test guidepages (17 pass: age category add / edit / delete and
  both undone, U10 found, its skill map 32 of 32, phase sheet one A4 page with
  its words as text, a class following U10 C, a ladder up and undone, the
  class's phase sheet, a session sheet of 4 pages, stop following); evidence
  guide-age-light.png, guide-skill-dark.png, guide-skillmap-light.png,
  guide-class-card.png, guide-phase-sheet.png, guide-session-sheet.png,
  selftest-guidepages.txt.

## Step 4 · Exports checked (14 Dec 2026)

- Shared (iOS calls them; its screens unchanged): the player card's two sides,
  spread, A4 renderer and print settings (Shared/Documents/
  AthleteCardViews.swift — the renderer now draws on both platforms, iOS
  through UIGraphicsPDFRenderer as before), building one athlete's / a
  session's / a class's cards (Shared/Services/AthleteCards.swift), the
  progress report page, renderer and builder (Shared/Documents/
  ProgressReportDocument.swift — `progressReport(for:…)`, which the iPhone's
  sheet now calls), the athlete and team post templates (Shared/Documents/
  *PostTemplates.swift, PlatformImage), the shot chart map and octagon
  (Shared/Documents), the shooting trend graph (Shared/Design). The Mac's own
  shot chart legend is MacShotChartLegend.
- Mac (HoopwiseMac/Exports/): the athlete page's Share menu and the Athlete
  menu (Player Card… ⇧⌘K, Progress Report…, Make a Post…). PLAYER CARD: the
  two sides as they go, month, photo background (level colour or one of the
  eight), a word from the coach, Save Image…, Share…, Save A4 PDF…, Print A4…
  with copies; the print shop's settings (turned over on, cut lines, lighter,
  backs moved across / up-down, the instructions to copy). PRINT PLAYER CARDS
  (class ⋯ and session actions): month, background, only athletes who…
  (with counts), each athlete ticked or left out with the reason, copies,
  "n of N athletes · cards · sheets of A4", Save PDF… / Print n…. PROGRESS
  REPORT: the page beside its settings (period, up to two focus skills, the
  coach's words), Save PDF…, Save Image…, Share…, Print…; the first that
  leaves is logged in the family contacts. POSTS: athlete (game stats or
  birthday, stats range or age, shape, every template as a strip of small
  posts, the consent line) and team (final score, game day, season; the game;
  shape); the photo from their media (read from Photos), a file, or the
  profile photo; the athlete lifted out on this Mac for the standing
  templates; Save Image… / Share…. SHARE & IMPORT (Staff & Venues): Share
  Organization Data… (counts, private athletes left out, Save… / Share…) and
  Import from a File… (what changes, then Import). CLASS LIST (Athletes
  toolbar): Import Class List… (preview: counts, schedule through, issues,
  each class with its athletes and balances; Import; undoable — Edit ▸ Undo
  or Undo This Import) and Export Class List… (.xlsx).
- Checked: self-test exports (14 pass: the card image, one-card and
  nine-card lighter A4 sheets with their words as text, a class's cards and
  who-gets-one, the progress report as an A4 page and a picture, all 102
  athlete posts (17 templates × 3 ranges × 2 shapes) at size, team posts,
  the bundle written and read back (0 new), the class list written, read and
  planned again (0 new)); evidence export-card-dark.png,
  export-class-cards-light.png, export-report-light.png,
  export-post-dark.png, export-team-post-light.png,
  export-share-import-light.png, selftest-exports.txt.
- Not run: printing on paper, a real class list file from the coach, a
  bundle from another coach's device, Vision on a real photo (the demo
  picture is drawn).

## Step 5 · Whole-app pass, first batch (14 Dec 2026)

- CATALYST REMOVED from the iPhone target (D15): SUPPORTS_MACCATALYST = NO, the
  macOS SDK keys gone, Views/Mac/, MacGlass, MacPresentation, MacMenus deleted;
  the film-room look-names kept with iPhone values in
  Views/Components/Surfaces.swift; the drag-onto-a-session writer moved to
  Shared/Services/PlanDrop.swift (its test kept); FilmRoomUITests removed.
  Tag `catalyst-final` (local) = 69a7500, the last commit with Catalyst.
- iOS unit tests after the removal: 955 executed, 6 skipped, 0 failures
  (evidence/step5-ios-tests-after-catalyst-removal.txt).
- TRIAGE of every ledger row against the native app: present rows marked,
  N/A rows marked; what was missing is being built in batches.
- BATCH 1 · the session's plan by type: a Game Day session's Plan shows the
  game (keys, lineup and rotation, the opponent, Edit Game…, Game Sheet…,
  Team), a team practice's shows what the team works on, the skills, who does
  what, Build Plan from the Team (Rebuild asks); calls grouped by the team
  playbook's situations; a play double-clicked opens its sheet; a media
  drill's row says its clips; the shooting table sorts. The game sheet's facts,
  page and renderer moved to Shared/Documents/GameSheetDocument.swift (iOS
  keeps its share screen in Hoopwise/Views/Hub/GameSheetShareSheet.swift).
- BATCH 2 · routes and app-level states: hoopwise:// links, Spotlight, Siri
  routes and .hoopwise files open in the window (WindowModel.show(route));
  Data Problem and startup-failure alerts; Find Athlete ⌥⌘F; the ⌘K palette
  also finds classes, teams, clients, coaches, plays, drills and glossary
  entries; data refreshes when the app comes back after a minute; coach photos
  are cut out 6 s after launch; Help ▸ Keyboard Shortcuts (⌘/).
- DRAG ONTO A SESSION: drill rows (Drills) and play tiles (Plays) drag onto a
  session in the sidebar's Up Next; it joins the plan (PlanDrop), the row
  lights under the drag and says what happened.
- SEEN: Game Day plan (light), team practice plan (dark)
  (evidence/step5-gameday-plan-light.png, step5-team-practice-plan-dark.png);
  self-test `planwork` 9/9 PASS (drop a drill, again = already there, drop a
  play, a held session refuses, the game sheet one A4 page of text and a
  picture). NOT seen: a mouse drag onto Up Next (no computer use on the dev
  copy), a link opened from another app, Siri.

## Step 5 · Whole-app pass, second batch (14 Dec 2026)

Two helpers took the class page (23 rows) and athletes / media; the lead took
games, roll call, shot charts, plays and drills, Today and organizations.

- CLASS PAGE (helper): Skill Targets, Training level, Share with Parents (the
  shared Parent Guide pages; Save PDF / long image, Share, Print; wording
  sheet), Clean Up Duplicates, "Add the N the Guide needs", one skill across
  the class, Class Insights sheet (also from the Games tab), Plan a Cycle /
  Plan the Next Cycle (one undo step), Manage Phases, Add a Session from a
  phase, Edit Phase's drills (remove, recurring drill, spread a series), Team
  Practice in New Session (shared `addTeamPractices`), No Classes Yet, Delete
  Upcoming in Series. `ClassSnapshot` (Classes/ClassUndo.swift) gives one undo
  step for bulk changes. Self-test `classwork` 34/34 PASS
  (evidence/step5-classes-selftest.txt). Shared: `TrainingLevel.swift`.
- GAMES: a leaderboard row opens the Quick Peep; New Game shows each team's
  octagon over the others' average, Strength and "n of m with data", the
  verdict (even / stronger by / missing roles) and the prediction from past
  results; the live game's team name is "Who's up instead?" before anything
  happens; Game Day planned subs prompt above the bench (make it, skip it,
  orange NOW when due); ⋯ Stats by Quarter…; team animals on New Game, the
  live scoreboard, the recap and the quarters sheet.
- ROLL CALL: a Roll-Call Photo strip under the roster — add from Photos or a
  file, thumbnail → full size (zoom to 5×), Replace, Save with Names… and
  Share (the iPhone's Chinese band: count, when taken, coach · venue, names),
  Remove (stays in Photos). The band and its coach / venue rules moved to
  Shared/Documents/RollCallWatermark.swift (the iPhone calls them).
- SHOT CHART: the shooting station shows the court beside the table for court
  drills (Group or one athlete, By % / Vs own average, Vs last time or the
  round before, the breakdown, Save Chart Image… / Share). The breakdown and
  share card moved to Shared/Documents/ShotChartBreakdown.swift.
- PLAYS AND DRILLS: reels sent to a play or a drill listed on its page;
  "Who's on at N" for a role with several players; rule options and the age's
  guidance (with Include earlier ages) in the drills library; Manage Visuals
  (reorder, rename, delete); photos and videos in the plan's drill Quick
  Look; the clip viewer's Show the Whole Clip for a trimmed clip.
- TODAY: the play card (pinned step / working on / last studied); close-out
  rows offer Mark Completed and Didn't Happen — Skip (each one undo step).
- ORGANIZATIONS (show only with two): tags on athlete, class, calendar and
  team rows; the organization picker in New Athlete, New Class, New Session
  (one-off) and New Team; Move to Another Organization… on an athlete, a class
  and a team (the shared move plans).
- FIRST RUN: a Welcome sheet (photo, name) only while no coach is named.
- REAL MAC APP ONLY (compiled out of the development copy): Calendar re-sync
  after each refresh, "Time to coach" notifications at session start,
  roll-call photos into Photos (8 s after launch), a new roll-call photo into
  Photos › Hoopwise › Roll calls. The Settings Calendar toggle is disabled in
  the development copy. Siri / Shortcuts intents compile into the Mac app and
  open in the window.
- DEV TOOLING: `HOOPWISE_MAC_STORE_TAG=<name>` gives each running copy its own
  demo store (copies launched at once on one store hung with empty logs); the
  self-test dispatcher no longer lets `check` and `log` alias one array (that
  was a "Fatal access conflict" crash).
- SEEN (app snapshots): New Game with octagons, verdict and prediction
  (evidence/step5-newgame-octagons-light.png), the station's court
  (step5-station-court-dark.png), the recap with team animals
  (step5-recap-mascots-light.png), the roll call with its photo strip
  (step5-rollcall-strip-light.png), the roll-call band picture
  (step5-rollcall-band.jpg), the shot chart share picture
  (step5-shotchart-share.png). Self-tests `games5` 8/8, `rollphoto` 7/7,
  `shotshare` 3/3 PASS. The Release Mac app compiles (unsigned).
- NOT SEEN: planned-sub chips on screen (no Game Day with subs in the demo),
  Who's up on screen, Stats by Quarter on screen, a photo in the roll-call
  strip, Manage Visuals, rule options and
  guidance sheets, the Today play card, organization pickers (one
  organization), the Welcome sheet, anything in the Release app at run time.
- ATHLETES AND MEDIA (helper, 34 rows): Athletes ⋯ — Remove Photo
  Backgrounds…, Evaluate Levels and Set Backgrounds…, Export / Import Athletes…
  (undoable); the card — shooting in games, media (grid, photo page with face
  boxes, video page, Make a Post / Make a Video), team practices; the drawn
  face builder and its places; the Quick Peep rebuilt (Edit… ⌘L, Open in
  Window, Done, the card's sections, coach insights); All Data…, skill
  evidence with Re-rate; the class's Advanced Stats table; Add Session Photos
  to Athletes…; the birthday chip on Today; the coach's Teams section. Video
  posts export real .mp4 (1080×1920, 1080×1080). Shared (the iPhone calls
  them): EvidenceBodies, StudentInsights, StudentTransfer, VideoOverlayTemplates
  (PlatformColor; CGPath on the Mac), DrawnFaceView. The development copy
  never writes Photos (`VaultPhotosWrites.allowed`): From Files and filing into
  albums run only in the real app — not verified.
- LIGHT MODE (D16): shared views coloured through `AppTheme` drew dark panes in
  a light Mac; `AppTheme.isDark` now follows the Mac's appearance.
- ALL SELF-TESTS, one fresh demo store: planwork, games5, rollphoto,
  shotshare, classwork, athletemore, videopost — 112 PASS, 0 FAIL
  (evidence/step5-all-selftests.txt). Helper captures:
  evidence/step5-classes-*.png, step5-athletes-*.png.
- KNOWN, NOT CHANGED: the iPhone's Evaluate Levels footer still says 65 %
  evaluation / 35 % games (levels now read the blended skills) — an iPhone
  wording fix, left for Luther (the iPhone is frozen); "Add Session Photos to
  Athletes…" is in the session's ⋯ menu, not the menu bar's Session menu.
