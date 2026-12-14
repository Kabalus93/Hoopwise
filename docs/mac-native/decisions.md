# Decisions log

Reversible choices taken without the coach, with the reason. Newest last.

**D1 — 14 Dec 2026. The branch starts from `claude/player-study`, not `main`.**
The brief says "new branch off main". `main` is 93 commits behind
`claude/player-study` (Film Study, two organizations, quarters, Game Day and the
rest). A branch from `main` would start without most of today's features, and
the parity ledger would be taken from code the coach no longer runs.
`claude/mac-native` was created at 6b5f5da, which contains `main`. Reversible:
the branch can be rebased onto `main` once `main` catches up.

**D2 — 14 Dec 2026. The branch was created without checking it out.**
Another Claude session was working in this checkout at the time (committing on
`claude/player-study` and archiving TestFlight build 310). Switching branches
under it would have sent its next commit to the wrong branch. Step 1 writes only
documents, so they are written in `docs/mac-native/` and committed onto
`claude/mac-native` without moving HEAD (a separate index and `git commit-tree`).
From step 3 the work needs the branch checked out; that waits for a quiet
checkout and is coordinated, never forced.

**D3 — 14 Dec 2026. Development builds of the native app never touch live data.**
Debug `HoopwiseMac` uses bundle ID `OKTO.SAMp.macdev`, no iCloud entitlement,
its own sandbox, and opens a copy of a full store (the 11 Dec iPhone backup)
with CloudKit off. Same bundle ID would share the live store, the preferences
and the keychain with the coach's own Mac app (CLAUDE.md records a demo copy
overwriting his academy name that way). Release uses OKTO.SAMp.

**D4 — 14 Dec 2026. Real athletes stay out of the evidence screenshots.**
Smoothness and correctness are checked on the full-size copy; the screenshots
saved to docs/mac-native/evidence/ are taken on the demo store (sample season),
because the evidence folder is committed and his athletes are children.

**D5 — 14 Dec 2026. Shared code is a shared source folder, not a framework**
(confirmed, Q 1, 14 Dec 2026). See AUDIT.md §2.

**D6 — 14 Dec 2026. Ink keeps PencilKit's data format.**
macOS has `PKDrawing` and `PKStroke` but no `PKCanvasView`. Stored play ink,
annotations and legacy court diagrams are PKDrawing data, so the Mac draws ink
with its own canvas and reads / writes PKDrawing. Nothing stored changes.

**D7 — 14 Dec 2026. One line of work for every session.**
Q 6 says the file move goes straight into `claude/player-study`. The same holds
for everything after it: each commit on `claude/mac-native` is merged into
`claude/player-study` as soon as both apps build and the tests pass, and the
checkout is left on `claude/player-study` whenever this work pauses. Other
sessions keep working where they always do and get the Mac target with it.
Mac work never changes what the iPhone and iPad show.

**D8 — 14 Dec 2026. Printable pages live in Shared/Documents.**
A page both apps export (a stats sheet, a card sheet, a report) is one SwiftUI
page drawn into a PDF; drawing it twice would let the iPhone's and the Mac's
copies differ. Such pages move to `Shared/Documents/` with platform images
(PlatformImage) and a CoreGraphics PDF writer that works on both; the share
sheets around them stay per app. Shared already held small views (the academy
logo, the team mascot badge), so this extends a precedent rather than breaking
a rule. The iPhone's pages are byte-for-byte the same views.

**D9 — 14 Dec 2026. The Mac's step editor keeps changes as they are made.**
On the iPhone the editor is a full-screen cover with drafts, Cancel and Done.
On the Mac it is a window of its own (SPEC.md §2: "nothing modal"), so each
change is written to the play's step records as it happens (debounced) and Edit
▸ Undo takes it back, one step a change, through the window's undo manager.
There is no Cancel / Done and no "discard your changes" question. The rules
for drawing are the iPhone's; only when they are written differs.

**D10 — 14 Dec 2026. Revenue has no "classes" breakdown.**
SPEC.md §4.8 lists classes among the month's detail. The app prices only
private contracts: a group balance has no price, so group classes earn nothing
in `coachRevenue` / `revenueEvents` on any device. The Mac shows bundles and
pay as you go, as the iPhone does, and no classes row — a row of zeros would be
a number that means nothing. Pricing group balances is a money decision for
Luther, not part of the rebuild.

**D11 — 14 Dec 2026. A refund on the Mac asks first.**
On the iPhone Refund acts at once. A refund is remembered on the session so
the session never charges that athlete again, which Edit ▸ Undo cannot take
back cleanly; on the Mac the button reads "Refund…" and a dialog says what it
does. Marks, terms, logged sessions and new contracts are undoable instead.

**D12 — 14 Dec 2026. A team opens in place; its sheets are windows' sheets.**
SPEC.md §4.7 asks for a shelf of tiles and a team detail. The team opens in
the place (All Teams goes back), as a play does in Plays; its breakdown, a
player's page and the Game Day form are sheets over it, because each is one
task finished before going back to the team. The play itself still opens in
its own editor window.

**D13 — 14 Dec 2026. The reel editor is one implementation for iPad and Mac.**
The iPad's reel editor (picture, transport, inspector, four-lane timeline,
mark-up, voice, export, send) is already the layout SPEC.md §4.12 asks of the
Mac, written in SwiftUI with four iOS-only calls. Rewriting ~2,300 lines for
the Mac would make two editors that drift. It moved to Shared/Film/ with those
four calls in platform branches (title display mode, the film-room glass, the
audio session, the cutting screen — a window on the Mac); the iPhone and iPad
compile the same views as before. The Mac's own film library, cutting window
and studied-player page are written for the Mac.

**D14 — 14 Dec 2026. Guide: the curriculum is read-only; following it asks, ladders undo.**
The Guide is bundled content, so the Mac's Guide place reads it and never
edits it (as on the iPhone). Age categories are edited there and stay
device-local (UserDefaults, the dev build's own domain), each save and delete
one undo step. On a class, the drill ladders' Back / Next are one undo step
each (a move the other way). Following the Guide, filling again, matching the
phases and stopping are not undoable — they rewrite many sessions' plans — so
following goes through its sheet and match / stop ask first, with the same
words as the iPhone. The printed phase and session sheets are the iPhone's
pages, moved to Shared/Documents (D8); on the Mac they draw into a y-up PDF
context, on iOS through UIGraphicsPDFRenderer as before.

**D15 — 14 Dec 2026. Catalyst comes out of the iPhone target; its look-names stay.**
Step 5 removes the Mac Catalyst build (tag `catalyst-final` = 69a7500 marks the
last state that had it): SUPPORTS_MACCATALYST = NO, the macOS SDK keys gone
from the app target, Views/Mac/, MacGlass, MacPresentation and MacMenus
deleted. The film-room helpers that iPhone and iPad screens call
(`filmCard`, `filmInk`, `heroInk`, `filmGlass`, the materials,
`filmRoomPage`) are kept under their names in
Hoopwise/Views/Components/Surfaces.swift with their iPhone values, so no
iPhone or iPad screen changes; renaming forty call sites buys nothing.
The drag-onto-a-session writer (FilmRoomDrag) was the only data logic in
Views/Mac/; it moved to Shared/Services/PlanDrop.swift, the native Mac's Up
Next uses it, and its test stays. FilmRoomUITests (the Catalyst shell's UI
test) went with the shell. The App Store listing's Mac build becomes the
native HoopwiseMac app (Release bundle OKTO.SAMp, Universal Purchase as
before); the first Mac TestFlight of it is Luther's call.

**D16 — 14 Dec 2026. On the Mac, AppTheme follows the system appearance.**
`AppTheme` (Shared/Design/Theme.swift) chooses its colours from the in-app
theme switch, which defaults to dark and exists only on the iPhone and iPad.
On the Mac the shared views coloured by it drew dark panes in a light window.
`AppTheme.isDark` now reads the Mac's effective appearance; on iOS nothing
changes. Reversible: one `#if os(macOS)` branch.
