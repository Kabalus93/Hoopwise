# HoopWise for Mac, native — handover

14 Dec 2026. Branch `claude/mac-native` (also fast-forwarded into
`claude/player-study`, D7). Nothing is pushed and nothing is uploaded: both wait
for Luther.

Read with: PROGRESS.md (what was built, step by step, with what was seen and
what was not), LEDGER.md (every capability of the iPhone/iPad app and where it
is on the Mac), SPEC.md (the design), decisions.md (D1–D15, choices taken
without asking, each reversible), QUESTIONS.md (the batch answered "ok to all").

## What exists

- **HoopwiseMac**, a SwiftUI Mac app (macOS 27, Apple silicon), in
  `HoopwiseMac/`: one folder a place (Today, Calendar, Athletes, Classes,
  Teams, Revenue, Staff, Plays, Drills, Film, Guide, Glossary), plus Session,
  Games, Media, Exports, Settings, Shell, App. Windows of their own for a
  session, a live game, the play editor, the Coach Board, a drill drawing, the
  film cutter, the reel editor, Settings and Keyboard Shortcuts.
- **Shared/** — the models, services, managers, resources and printable pages
  both apps compile (D5, D8, D13). The iPhone/iPad app calls the same code; its
  screens are unchanged. `SharedLayerTests` keeps UIKit/AppKit out of Shared/
  except inside platform branches.
- **Catalyst is gone** from the iPhone target (D15). Tag `catalyst-final`
  (local, 69a7500) is the last commit with it. The App Store's Mac build is now
  meant to be HoopwiseMac (Release bundle id OKTO.SAMp — Universal Purchase,
  the same iCloud container, as before).

## Building and running

- Only through `~/.claude/bin/xcb` (one build at a time on the Mac):
  - Mac, development copy:
    `~/.claude/bin/xcb -project Hoopwise.xcodeproj -scheme HoopwiseMac -configuration Debug -destination 'platform=macOS' build`
  - iOS unit tests:
    `~/.claude/bin/xcb -project Hoopwise.xcodeproj -scheme Hoopwise -destination 'platform=iOS Simulator,id=54392A20-DA69-46EB-901D-97CB56B19FFF' -only-testing:HoopwiseTests test`
- **Debug HoopwiseMac never touches live data (D3)**: bundle OKTO.SAMp.macdev,
  no iCloud, its own sandbox, a COPY of the 11 Dec iPhone backup. Things that
  would reach the coach's real accounts are compiled out of it
  (`HOOPWISE_MACDEV`): writing Photos (roll-call photos, vault imports run
  only in the real app), Apple Calendar (the Settings toggle is disabled),
  session notifications, Spotlight.
- Debug keys (launch environment), the useful ones:
  - `HOOPWISE_MAC_DEMO=1` — the sample season instead of the backup copy;
    `HOOPWISE_MAC_STORE_TAG=<name>` — a demo store of its own (two copies of the
    app launched at once must not share one; they hang).
  - `HOOPWISE_MAC_OPEN=session[:past|gameday|team] | game | board | settings:<tab> | selftest:<name>`
  - `HOOPWISE_MAC_SNAPSHOT=<name>:<seconds>` — the app draws its own windows
    into `~/HoopwiseEvidence/<name>-n.png`. Use this for evidence:
    `screencapture -l` fails while the display sleeps.
  - Per page: `HOOPWISE_MAC_ATHLETE`, `_CLASS`, `_TEAM`, `_DRILL`, `_PLAY`,
    `_GUIDE`, `_SESSION_TAB`, `_SESSION_SHEET`, `_STATION`, `_CLASS_SHEET`,
    `_ATHLETE_SHEET`, `_TEAM_SHEET`, `_NEWGAME_BALANCE`, `_PEEP`, `_WINDOW`,
    `_APPEARANCE` (grep `HOOPWISE_MAC_` for the list).
- Self-tests (`HoopwiseMac/App/MacSelfTest*.swift`) run a screen's write
  path on the demo store and print PASS / FAIL lines to stderr; results for
  every step are in `docs/mac-native/evidence/*selftest*.txt`.

## What was checked, and how

Every row of LEDGER.md is now present on the Mac, built for it, or marked not
applicable with the reason (0 open). Every place was built, run on the
development copy and looked at through the app's own window snapshots (light and dark, English and Chinese where it
mattered); every write path has a self-test; the iOS unit tests (955) pass
after each step that touched Shared/. Screenshots are in
`docs/mac-native/evidence/` (demo season only — no real athletes, D4).

Not checked, by the nature of the setup (PROGRESS.md lists each per step):
- Nothing was clicked with a real mouse or keyboard on the development copy
  (computer use was declined for it): drags, hovers, menus and keys were
  verified through self-tests, debug keys and snapshots, not by hand.
- The Release Mac app (OKTO.SAMp, iCloud on) has not run against Production:
  real sync, real Photos, Calendar and notifications on a Mac with the
  coach's account.
- Anything on paper (cards, sheets, reports).
- The iPhone screens whose code moved to Shared/ in step 5 (Quick Peep
  insights, athlete transfer, evidence sheets, video overlays, the roll-call
  band, the shot-chart breakdown, team practices in Add Session) were checked
  by the iOS build and its 955 unit tests, not by before/after screenshots.
- The real-app-only paths (Photos imports and albums, Calendar, notifications,
  roll-call photo upgrade) compile in the Release build but have not run.

## Left for Luther

1. **First native Mac TestFlight: 3.0 (314), uploaded 14 Dec 2026** at
   Luther's word (clean export of 35fbced, HoopWise.app, bundle OKTO.SAMp).
   313 was archived and stopped mid-export (it was still named HoopwiseMac);
   never reuse it. Installing 314 from TestFlight replaces the Catalyst app on
   his Mac and is the first run of the native app against Production.
2. **Push** `claude/mac-native` / `claude/player-study` when he says.
3. **App Store Connect**: the Mac build of the listing switches from Catalyst
   to this app at the next Mac upload; screenshots for the Mac listing were
   not made.
4. Two small things found on the way, not changed: the iPhone's Evaluate
   Levels footer still says "65 % evaluation / 35 % games" (levels read the
   blended skills now) — an iPhone wording fix; and the Mac menu bar's Session
   menu has no "Add Session Photos to Athletes…" (it is in the session's ⋯).
5. Light mode on the Mac now follows the system for shared colours (D16).
