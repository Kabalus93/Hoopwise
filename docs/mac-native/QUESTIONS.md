# The one batch of questions

**ANSWERED 14 Dec 2026: "ok to all".** Every recommendation below is the decision.

Each has my recommended answer. Reply "ok" to take every recommendation, or
"ok except 3, 7" with your answer for those.

## Structure and delivery

**Q1. How the shared logic is shared.**
Recommended: one `Shared/` source folder that both apps compile (AUDIT.md §2 A).
Same guarantee (logic written once), and a test fails if a shared file imports
UIKit or AppKit or names a view. The alternative, a framework, needs several
thousand `public` keywords and changes every test file for little extra.

**Q2. Screen order.**
Recommended: shell → Session (Plan, Roll Call, Notes) → Calendar → Athletes →
Today → Live Game and Games → Classes → Plays and the play editor → Coach Board
→ Drills → Revenue & Clients → Teams and Game Day → Film → Guide, Glossary,
Staff & Venues → exports checked everywhere → whole-app pass (SPEC.md §10).
The daily core first; the big canvases in the middle; reference pages last.

**Q3. Minimum macOS.**
Recommended: macOS 27.0. The SDK here is macOS 27.2 and this Mac runs 27.3.
Only your Macs run it, and 27 gives the newest SwiftUI pieces this design leans
on (reorderable lists, swipe actions in any container, the current toolbar and
inspector behaviour). The Catalyst app's floor is 26.1; going native at 26
costs workarounds for nothing you'd use.

**Q4. What "delivered" means.**
Recommended: a signed Release build of the native app, uploaded to TestFlight
under the same app record (bundle ID OKTO.SAMp), replacing the Catalyst build
on your Mac. Not notarised for outside distribution, and not submitted for App
Store review (the player-badge art is still a placeholder that must be replaced
before any review). Nothing is uploaded until the whole-app pass is done, and I
ask you before that upload, as your standing rule says.

**Q5. The branch.**
`main` is 93 commits behind `claude/player-study`, so I started
`claude/mac-native` from `claude/player-study` (decisions.md D1). Recommended:
keep that, and merge `claude/player-study` into it regularly so new features
land in the ledger.

**Q6. Moving the shared files.**
Step 3 moves Models, Services, Managers and the shared Utilities into `Shared/`
(paths change, code doesn't; the iPhone and iPad apps are unchanged). Other
Claude sessions edit these files almost daily. Recommended: I do the move at a
moment when no other session is working in this checkout, then merge the move
straight into `claude/player-study`, so every session works on one layout from
then on. The alternative, keeping the move on my branch until the end, means
weeks of painful merges.

**Q7. Development data.**
Recommended: debug builds of the native app run under a separate bundle ID
(OKTO.SAMp.macdev) with iCloud off, on a copy of the 11 Dec iPhone backup
(~/HoopwiseBackups) for size and speed, and on the demo sample season for every
screenshot saved to the repo, because the evidence folder is committed and your
athletes are children. Your Mac's live store, preferences, keychain and CloudKit
are never opened by a development build.

## Design forks

**Q8. Light and dark.**
Recommended: follow the system's appearance, as every Apple app does. Today's
Mac turns white when in front and dark glass when behind (your 2 Dec request);
the native app instead uses the standard window treatment: active windows in
the appearance you chose, inactive windows dimmed by macOS itself.

**Q9. No Hub page on the Mac.**
Recommended: the Hub's contents become sidebar places (Coach Board, Plays,
Drills, Film, Guide, Glossary, Teams, Staff & Venues), private clients join
Revenue as "Revenue & Clients", and the coach board is its own window. A
"Hub" page would repeat the sidebar.

**Q10. Keyboard: ⌘T and the number keys.**
Recommended: ⌘1–⌘9 keep sidebar places (your current habit: ⌘1 Today, ⌘2
Calendar, ⌘3 Athletes), ⌘T becomes New Tab (the macOS standard), and Today in
the Calendar moves to ⌥⌘T. The alternative keeps ⌘T for Today and gives up
window tabs' standard key.

**Q11. Roll call on the Mac.**
Recommended: a Roll Call tab on every session (a dense table you can mark from
the keyboard: P, E, ⌫, ⌘A then P), with no roll-call photo prompt (you asked
for that on 2 Dec). Marking at the desk after a session is a common case; today
the Mac only shows the roster column.

**Q12. Camera features.**
Recommended: profile photos and roll-call photos on the Mac come from Photos,
Files, drag and drop, or Continuity Camera ("Take Photo with iPhone" in the
menu), then go through the same background removal. No webcam capture screen.

**Q13. Pencil-only features.**
Recommended: Scribble (drawn lines turned into actions), Pencil hover and
double-tap / squeeze stay iPad-only. Annotate (ink over a play or board, kept
or not as today) works with mouse and trackpad on the Mac.

**Q14. Text size.**
Recommended: Settings ▸ General ▸ Text size changes the app's type sizes
directly (so layouts reflow properly), replacing today's whole-window zoom.

**Q15. The in-app language switch.**
Recommended: keep it (English / 中文 inside the app, plus Languages by Area),
as on the iPhone and iPad, rather than following the Mac's system language.

**Q16. App icon.**
The app has one iOS icon (HoopwiseIcon.png). Recommended: I make a macOS icon
from the same artwork in the standard Mac icon shape with Icon Composer,
keeping the design. If you have a Mac-specific icon in mind, send it.

**Q17. Desktop widgets.**
Recommended: not in this rebuild (the Catalyst app has none, so it isn't
parity). They can follow once the app is done.
(Built 24 Dec 2026 — CLAUDE.md, "Mac desktop widgets".)

## Ledger lines to drop or merge

The ledger (LEDGER.md) has 1,169 lines taken from the code: 999 to build on the
Mac as they are, 86 that exist only in today's Catalyst layer and need a native
equivalent, 21 that the Mac needs in a Mac form (a context menu instead of a
swipe, a window instead of a sheet), 38 dead (never shown, not rebuilt) and 31
I propose are not Mac lines.

**Q18. Not on the Mac** (status "not on Mac?" in the ledger). Recommended: drop
all of these for the Mac. Each stays on the iPhone and iPad unchanged.
- iOS system features the Mac lacks: Live Activities and their background
  refresh (SVC-028, SVC-029, APP-007), the widget snapshot (SVC-027), haptics
  and its setting (SVC-031, SET-017).
- Camera capture screens (EXT-007, CMP-114): replaced by Photos, Files,
  drag and drop and Continuity Camera (Q12).
- The roll-call photo prompt before class ends (APP-034): you turned it off on
  the Mac on 2 Dec.
- Apple Pencil: ink on the play page, Scribble, Pencil-draws-finger-moves,
  double-tap / squeeze, two- and three-finger taps (PLY-064, PLY-066, EDT-045,
  EDT-047, EDT-048) — Q13.
- Phone and iPad layouts the Mac replaces with its own (SES-002, SPG-003,
  SPG-029, LIV-014, LIV-015, ATL-002, EDT-022, EDT-026, EDT-044, FLM-090,
  HUB-004 theme switch — Q8).
- The iPhone Duo book spread (SPG-007).
- "Bring over your data" (SVC-005, SET-028): switched off since 17 Nov; the
  native app opens the same store, so there is nothing to bring over.
- The old League live scoring screen (HOM-009, EXT-010, CMP-118): it opens only
  while a League game from the retired League tab is marked live. Your games are
  scored in the session's Games tab now.

**Q19. The player card and progress report on the Mac.**
The Catalyst Mac hides them ("nothing is shared from the Mac"). Recommended:
bring them back, with Print, Export as PDF and Share, because the Mac is where
printing a class's cards and a parent's report is easiest (ATH-002, ATH-005,
ATH-006, CMP-034 are marked "open (Mac form)").

**Q20. Merges.**
Recommended:
- the Hub page's parts become sidebar places, and private clients join Revenue
  (Q9);
- Quick Peep becomes a popover on the Mac (Space on any athlete row), with
  "Open" to go to the full card, rather than a growing sheet (CMP-030);
- the Shooting station, custom tracked-drill station and shot chart pads share
  one Mac station window with the number pad driven from the keyboard (type the
  number, Return logs, Tab moves on).

**Q21. Dead code** (38 lines, status "dead"): never shown today, so not rebuilt.
Recommended: leave them out. One of them is kept on purpose on the iPhone:
SessionNotesBoard, the only reader of your old unsynced board notes; it stays
out of the Mac app.

## Your accounts and devices

**Q22. What I need from you along the way.** Recommended: nothing until the
whole-app pass is done. Then: your OK before the TestFlight upload (your
standing rule), and you installing that build on your Mac. Confirming that a
native app can replace the Catalyst app under the same record happens on that
upload. If App Store Connect refuses it, I stop there and tell you; nothing is
lost.
