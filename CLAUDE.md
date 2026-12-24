# HoopWise — Project Context

## Start here
- ONE BRANCH: `main` (19 Dec 2026, Luther: "If I validate a work and want
  you to commit it, how do we still have things in the past that need my
  attention?"). What Luther has validated IS the app, and it lives on `main`
  only. Commit validated work straight to `main` and push it. No feature,
  release or `claude/*` branches and no leftover worktrees: if a session needs
  a worktree, it merges into `main` (or is dropped) before it ends. Never ask
  Luther to weigh what an old branch or tag holds against `main`. Everything
  older is kept only as `backup/2026-12-19/*` tags — reference, not work.
  TestFlight / App Store builds are archived from `main`.
- SHARED CODE MOVED (14 Dec 2026, the native Mac rebuild — docs/mac-native/):
  Models, Services, Managers, Resources, the non-UI Utilities, Assets and the
  DEBUG store helpers now live in `Shared/`, compiled by BOTH the iPhone/iPad
  target (Hoopwise) and the new native macOS target (HoopwiseMac, interface in
  `HoopwiseMac/`). Paths below that say `Hoopwise/Models/…`,
  `Hoopwise/Services/…` etc. mean `Shared/…`. Shared/ imports no UIKit outside
  `canImport(UIKit)` branches and names no view type (PlatformImage shims in
  Shared/Utilities/PlatformImage.swift). The HoopwiseMac Debug build is
  OKTO.SAMp.macdev with iCloud OFF, opening a COPY of the 11 Dec backup
  (Shared/Debug/MacDevStore.swift; HOOPWISE_MAC_DEMO=1 = the sample season).
  Catalyst still ships until the rebuild's step 5.
- THE VISION IS ACHIEVED (17 November 2026, Luther: "I'm happy with the
  current state of the app, page design and functioning … consider this as
  having achieved my vision … edits will be building"). Git tag
  `vision-achieved` marks that state. It is the REFERENCE: page designs and
  behaviour as they are there are settled. New work BUILDS ON it — extend,
  refine, fix — and does not redesign a page or replace a working flow
  unless Luther asks for that page by name. When unsure whether a change
  alters a settled page, compare with the tag (`git diff vision-achieved`)
  and ask.
- `RESTRUCTURE.md` — the Phase 2 restructure's end-state and its OPEN LEDGER.
  Read the ledger before touching sessions, programs, phases or contracts.
- "THE SESSION LAYER — canonical" below is the rule for new code in that area.
- BUILD ONLY THROUGH `~/.claude/bin/xcb` (xcodebuild's arguments; one build
  at a time on the Mac, jobs sized to free memory) — parallel builds ran the
  16 GB Mac out of memory on 4 Dec 2026. A hook blocks raw xcodebuild. See
  "Build commands" at the end of this file.

## What this is
Basketball coaching management app. SwiftUI + SwiftData. iOS is the
primary, mature target. The macOS version was retired on 6 November 2026
(tag mac-app-final); the iPad is the next platform. VERSION 3.0 since 17
November 2026 (Luther: "change the app version to 3.0 everywhere" — the app,
the widget and notification extensions and the test targets all read
MARKETING_VERSION 3.0); build numbers come from the archive command line.
VERSION 4.0 BUILD 330 since 19 Dec 2026 (Luther: "set version 4.0 build 330"):
MARKETING_VERSION 4.0 on every target; CURRENT_PROJECT_VERSION 330 on the app,
the Mac app and both extensions. Build numbers keep counting up across 4.0 —
never restart at 1 (iOS and Mac share the counter; the Mac App Store wants a
higher build than any approved one). Pass the next number when archiving.

## Sync architecture
- CloudKit, via SwiftData's built-in integration. ModelConfiguration in
  Hoopwise/Managers/SwiftDataManager.swift sets
  cloudKitDatabase: .private("iCloud.com.hoopwise.Hoopwise").
- There is NO custom sync engine: no CKSyncEngine, no CKRecord
  operations, no NSPersistentCloudKitContainer. Sync is automatic.
- Both targets already have the iCloud capability, CloudKit enabled, and
  the SAME container. Never create a second container.
- Supabase is DEAD. Its SQL files, setup guide and edge functions were
  deleted on 25 Nov 2026; the few Supabase mentions left in Swift only
  recognise dead-host image URLs in old data.

## Sync observability (fixed July 2026)
- CloudSyncMonitor (Hoopwise/Services/, BOTH targets) observes
  NSPersistentCloudKitContainer.eventChangedNotification, which SwiftData's
  CloudKit integration posts for every setup/import/export including
  failures. It publishes account status, activity, last real sync, and a
  readable error, and writes the lastCloudKitSyncDate key. Use it rather
  than adding new ad-hoc status checks.
- Always use CKContainer(identifier: "iCloud.com.hoopwise.Hoopwise").
  CKContainer.default() resolves to iCloud.{bundleID}, which exists for
  neither target.
- The iOS placebo Sync Now / Auto Sync controls are gone. Sync Now became
  "Reload Data" (it only re-reads local caches, which is what it always
  did); the inert Auto Sync toggle was removed. SDCoach.autoSyncEnabled
  remains in the schema, unused, so the schema is unchanged.
- Mac Settings has a Sync tab with account status, activity, last sync,
  errors, and the CloudKit environment.

## Fabricated accessors — the recurring failure mode here
Contract carried legacy compile-time shims for fields the model no longer
had: constants the UI rendered as real data, and setters that silently
discarded writes. Most are now fixed — amountPaid/outstandingBalance/
isFullyPaid derive from the payment ledger (July 2026), and isSigned,
jerseyGiven, ballGiven and isExpired became real in Phase 2.9. What
survives is listed under "Known broken things" below.

When touching any accessor in the legacy-shim block of Contract, assume
it lies until proven otherwise, and check whether a view renders it.
`grep -n "get { \(true\|false\|nil\|0\|\[\]\) }"` finds the family.
Fabricating a value the UI presents as fact is worse than crashing —
it produces confident wrong numbers the coach reconciles books against.

SECOND HALF OF THE SAME LESSON (Phase 2.9): before concluding that a
predicate is why something never appears on screen, CHECK THAT ITS VIEW IS
REACHABLE. Four of `isExpired`'s nine call sites sat in view properties that
were defined and never referenced, so they could not have rendered whatever
the predicate returned. A lie and a dead view look identical from the outside.

## Known broken things (do not mistake these for working)
- Contract shims that still lie, both harmless-by-guard but not honest:
  `jerseyNumber` / `jerseySize` on Contract are always nil (nothing ever wrote
  a jersey number to a CONTRACT — Player.jerseyNumber IS real; the two read
  sites are guarded so nothing renders "Jersey #0"), and `weeklyAttendance` is
  always empty.
- The drill library is seeded locally every launch by syncActivityLibrary()
  from the bundled activity library. Its presence is NOT evidence that
  CloudKit sync works.

## THE SESSION LAYER — canonical, post-restructure (August 2026)
Phase 2 ended here. Every question about a session has exactly one answer,
and it lives in a service. New code CALLS these; it does not re-derive them.

| question | authority |
|---|---|
| how is a session created? | `SessionCreation` + `DataManager.createSession` |
| what is it called? | `SessionNaming` (stored title is a fallback) |
| is it private? | `SessionPrivacy` (the program's TYPE) |
| what state is it in? | `SessionLifecycle` (isAllowed + apply) |
| did it happen? | `SessionLifecycle.didNotHappen` |
| which phase? | `PhaseAssignment` (from the DATE) |
| what do its phase's words say? | `PhaseNaming` (current language) |
| who is expected? | `AttendanceMath.expectedIds` |
| what does it charge? | `redeemPrivateAttendance` — the ONE authority |
| are the pointers sane? | `SessionReconciler` (repairs), `SessionIntegrity` (counts) |
| which organization? | `OrganizationScope` (empty = home; ORGANIZATIONS.md) |

TWO RULES FOR NEW CODE, both greppable:
1. NEVER construct a `SessionEvent` outside `SessionCreation`. Creation
   derives phase, venue, roster, series and name together; a hand-built record
   gets none of it. The only legitimate direct constructions left are
   `SDSessionEvent` model mapping, `#Preview`/`samples` fixtures, and DEBUG
   scratch records that are deleted in the same function.
2. NEVER read `programId == nil` as a proxy for something else. It means ONE
   thing now — a deliberate one-off — and `SessionCreation.Group.unassigned`
   is how a caller says so. It does NOT mean private (ask `SessionPrivacy`),
   does NOT mean standalone-series (ask `SessionSeries`), and does NOT mean
   "no Live Activity" (ask `SessionSeries.allowsLiveActivity`). Reading it to
   ASK "is this a one-off?" is fine and is what the census, the adoption
   planner and `SessionSeries`' legacy fingerprint fallback do.

SKIP SEMANTICS: skipped and cancelled are the same fact — it did not happen
and will not. `SessionLifecycle.didNotHappen` is the only test. It refunds
what it consumed, it leaves every attendance statistic, and it never appears
as live or next-up. It is NOT a visibility rule: the record stays in the
calendar with its "Skipped: <reason>" note.

PLANS MOVE ON (October 2026, Luther): a class that stops happening (cancel or
skip, any caller — the hook is in `updateSessionEvent`) hands its PLAN to the
next scheduled class of its phase (else program); each later plan moves down
one; completed/live/skipped classes are never rewritten
(Services/SessionPlanShift.swift, both targets — pure; the manager writes in
`shiftPlansAfterStatusChange`). The cancelled class keeps its plan as the
record plus the note marker "Plan moved to the next class". The plan left
over is offered as a MAKE-UP class (`makeUpOffer`, alert via
`.makeUpOfferAlert()` on MainTabView, the session page, the attention sheet
and the Mac RootView — only the most recently appeared host presents) on the
program's next usual day after the phase, at the class's time; accepting
creates it through SessionCreation with "Make-up for <date time>" in its notes
and stretches the phase end to it. REOPENING (reset to scheduled) pulls every
plan back; an untouched make-up (scheduled, no marks) is deleted, otherwise
kept, and without one the last class gets a freshly generated plan. Phase
numbering ("Session N of M") skips classes that did not happen, and the
Profile "Session in N minutes" reminder is removed. HOOPWISE_SHOT=makeUpOffer
shows the question. Tests: SessionPlanShiftTests.

SESSIONS FOLLOW THEIR PROGRAM (October 2026, Luther): `updateProgram` and the
enrollment writers pass each edit on to the program's UPCOMING SCHEDULED
sessions that still follow it (Services/ProgramSessionSync.swift, both
targets, pure): time of day (same day, length kept), length, venue (an empty
venue follows), roster (a stored roster equal to the OLD enrollment; empty
rosters already read the program). A session the coach changed on its own
keeps its value; history never changes. Until then every one of these was
copied at creation and never again — a new student was not expected at
already-scheduled classes. Weekday edits (iOS editor dialog): a SWAP offers
"Move <day> sessions to <day>" (`moveSessions` — nearest new day, plan and
roster kept); removing days still deletes those future classes, but their
plans first REFLOW in date order onto the classes that remain
(`reflowPlans`, gaps kept). Notifications and Live Activities re-sync from
the moved times on the monitor's 30 s tick. Tests: ProgramSessionSyncTests.
ROSTERS TAKE THE CHANGE, NOT A MATCH (18 Nov 2026, Luther: athletes on the
program were missing from the session and not in Add Athlete). The roster
rule used to need the stored roster to EQUAL the old enrolment; one drifted
roster (a guest added, someone removed on that class) and no later enrolment
ever reached it. Now an enrolment edit passes its DIFF on: who joined is
appended, who left is removed, the session's own extras stay. Repair:
`ProgramSessionSync.joining` + `addToUpcomingRosters` — the group session
page's Add Athlete now offers every athlete not EXPECTED at this class
(it hid everyone enrolled in the program, so the missing ones could not be
picked); adding them enrols, puts them on this class and every upcoming
class of the program whose roster is stored.

EXPIRY SEMANTICS: `Contract.expiresOn` derives from `validityMonths` +
`effectiveBundlePurchaseDate`; zero months is a term nobody agreed and never
expires. `isExpired` is display only — an expired contract STAYS `.active`, so
redemption and the private-session rule are unchanged. Making expiry stop a
bundle consuming sessions is an open money decision (see RESTRUCTURE.md).

## History — read before touching git
- This repo was created fresh in July 2026 after migrating to a new
  macOS user account. Single-root history is intentional; all pre-v2.2
  history, branches, and worktrees were deliberately discarded.
- NEVER create git worktrees in this repo. Work on branches in this
  checkout only. The previous setup accumulated 12 orphaned worktrees
  from AI agent sessions and it poisoned the repo.

## Targets
- Hoopwise (iOS) — the app. iPhone today; the iPad version is the current
  direction (November 2026).
- HoopwiseTests, HoopwiseUITests, SAMWidgetsExtension, HoopwiseNotifications
- Bundle ID: OKTO.SAMp — legacy name, do not change; provisioning and the
  iCloud container depend on it.
- Signing: automatic, team Beidy Dubhe Franco Parra

## iPad (decided 6 November 2026, Luther)
- The app is UNIVERSAL (TARGETED_DEVICE_FAMILY "1,2" on the app and both
  extensions). Direction: "iPad-first workflows", shipped WITH 1.0 — the 1.0
  resubmission waits for it and needs iPad screenshots.
- The iPhone stays frozen: iPad work happens only in regular width
  (horizontalSizeClass == .regular), so Split View / Stage Manager narrow
  windows fall back to the iPhone layout.
- Plan: (1) shell — Sessions and Hub → Plays as list/detail split views like
  Athletes already is, Home as a card grid; (2) a courtside session page —
  plan, roster and games visible at once; (3) plays on a big canvas with
  Apple Pencil; (4) iPad App Store screenshots.
- State at the start: Athletes already had a NavigationSplitView on iPad
  (StudentIntelligenceListView.shouldUseSplitView) and works; Home and
  Sessions are the iPhone layout stretched; detail pages push full screen.
- TAB BAR AT THE BOTTOM on iPad too (Luther). iPadOS puts a regular-width
  TabView's bar at the top, so MainTabView forces the TabView compact and
  hands each tab's content the window's real size class back
  (`contentSizeClass`) — split views inside the tabs still see .regular.
  `.sidebarAdaptable` (the top bar + sidebar toggle) is gone.
- PHASE 1 DONE (6 November 2026): regular width only —
  the Hub (FlightyHubView) was a NavigationSplitView (since 15 Nov 2026 a
  full page — see HUB LANDING REDESIGNED): their list on the left, and the rows'
  `NavigationLink(destination:)` land in the detail column by themselves
  (the Hub's detail opens on Plays). Athletes already was one. SESSIONS AS A
  SPLIT VIEW WAS TRIED AND REVERTED (Luther: "not looking good") — the
  Sessions tab stays the full-width calendar/programs page that pushes. Home
  (FlightyActionableDashboard) is two columns: the day (live, briefing, live
  games) | what needs doing (attention, today's athletes). Compact width keeps
  each tab's original NavigationStack.
- ATHLETES LIST LIKE CONTACTS (November 2026, Luther: "size and panel
  arrangement, clarity and style … not a total makeover"), regular width only:
  the list column 340–560 pt (ideal 420), a PLAIN list (grade = small section
  header), `contactsRow` — 40 pt avatar, primaryDisplayName at body size,
  secondaryNameLine under it, the format dot — and the open athlete's row in a
  solid accent highlight with white text; title "Athletes"/学员 inline. The
  profile (StudentDetailView) already had Contacts' shape and is unchanged.
  UPRIGHT TOO (16 Nov 2026, Luther: in portrait the page opened on "Select a
  student" with the list hidden behind the sidebar button): the split view
  is `.balanced` with columnVisibility `.all`, so the list stays beside the
  profile in portrait; nothing open = "Choose an athlete · N athletes".
  THE iPAD MINI UPRIGHT (744 pt) still slid the list away — iPadOS overlays
  a split view's sidebar at that width whatever its visibility — so below
  900 pt the page lays the two panes out ITSELF (list ≤ 340 pt | profile,
  `tiledSplitMinWidth`). For that the Athletes tab no longer wraps the page
  in a NavigationStack (it merged both panes' bars into one); the page owns
  its stacks — the phone branch wraps `mainContent` in one. Rows are
  `athletes.row`. Pinned by AthletesPortraitUITests (iPad Air AND mini; on
  the mini the first launch sometimes comes up without the demo store —
  "0 athletes" — rerun).
  iPhone keeps the inset-grouped Student Intelligence list. On the Mac the
  list hides the iOS 26 scroll-edge effect (`scrollEdgeEffectHidden`): the
  soft edge blur got stuck over the rows after scrolling, sometimes resizing.
  In its place the navigation bar (title + search field) has a fixed `.bar`
  material (toolbarBackgroundVisibility .visible), so rows blur only under
  the header — without it rows ran visibly under the title and search.
- TEST iPAD WORK ON THE iPAD MINI SIMULATOR (Luther, 16 Nov 2026: "for
  testing on ipad use an ipad mini simulator") — iPad mini (A17 Pro),
  54392A20-DA69-46EB-901D-97CB56B19FFF, with HOOPWISE_SCREENSHOT_STORE=1 and
  `-hasOnboarded YES`; its screenshots.store holds the full demo data. The
  mini is the iPad he uses and the narrowest regular width. The iPad Air 13
  M4 sim's demo store is nearly empty — data-dependent tests fail there.

## iPhone Duo (12 Dec 2026, Luther: "the duo version of hoopwise … not just an adaptation but a conscious effort to make it the best version")
Apple's foldable iPhone. Test on the `iPhone Duo` simulator 983E03DF-6D44-4441-
A1C4-7F86550236FD (demo-store marker set, sample season seeded); drive the
hinge with the simulator tool's duo_pose / duo_hinge; the app-resizability
skill is in ~/.claude/skills.
- THE DEVICE: folded, the outer screen is 466 × 678 pt — Hoopwise is the
  phone app there, untouched. Open, the inner screen is 951 × 669 pt on its
  side (669 × 951 upright), the idiom is still .phone, the horizontal size
  class is REGULAR, and it folds like a BOOK down the middle (the hinge at the
  screen's middle, x ≈ 476 — the outer screen is half the inner one's width;
  NOT verified on a real device). iOS draws the status bar and the tab bar as
  a COLUMN down the right edge (≈ 84 pt), so the content's middle is ~40 pt
  left of the fold. Half-open draws exactly like open: iOS gives an app no
  hinge angle or posture.
- IDIOM CHECKS GONE (Apple: ask about room, not the device): the Quick Peep,
  the Athletes split view, the Games tab and the live game read
  `horizontalSizeClass == .regular` alone (they also required `.pad`, so the
  open Duo got phone screens). Side effect: a Pro Max on its side gets them
  too, like every other regular-width page already did. The two Scribble
  checks still ask for .pad (a Pencil question, not room).
- THE SPREAD: `BookSpread` (Utilities/BookSpread.swift) — a window ≥ 860 pt
  wide and 600–720 pt tall is an open Duo on its side (no iPad window is
  under 744 pt tall; a phone on its side is under 450), never on the Mac;
  `BookSpreadReader` / `.readingBookSpread($window)` reads the page's own
  window from a UIKit probe (window size, the page's x in it, its width —
  never UIScreen / UIApplication); `Window.isSpread` also needs the page to
  fill ≥ 80 % of the window, so a popup is never a spread; `Window.fold` /
  `rightPage` put the gutter ON the fold. DEBUG HOOPWISE_BOOK_SPREAD=1 forces
  it on any simulator, =0 turns it off. Tests: BookSpreadTests.
- SESSION PAGE (first spread): the Mac workspace (`macWorkspace`) with
  `isWorkspace` true on a spread — the plan / games / notes on the left page,
  the roster (phone list, swipes) on the right page from the fold
  (`session.spread`), under `bookHeader` (`session.spread.header`): the hero's
  class colour and court at ~95 pt (was 200 of the 669): title and where on
  the left page, status / format / date / time on the right. Folding and
  unfolding switch in place, same tab. Seen on the simulator: on its side,
  folded, upright (upright keeps the ordinary wide page).
- THE COLUMN ON THE RIGHT (12 Dec 2026, Luther: "the side bar is annoying and
  gets in the way — any way to use that space?"): it is iOS's, not Hoopwise's —
  a vertical system bar (status bar + tab bar) that the open Duo reserves as a
  TRAILING SAFE AREA INSET of 84 pt for as long as it is open on its side.
  Tested: hiding the status bar removes the clock but the inset stays (r84);
  Apple's guidance says the same. So nothing readable or touchable goes under
  it; BACKGROUNDS do: on the spread the header's class colour and court
  (`.ignoresSafeArea(edges: .trailing)` on its background) and the right
  page's surface (`Color.filmCard`, width = right page + `Window.
  trailingInset`, ignoring trailing/bottom — a fixed width ignoring the safe
  area MOVES rather than widens) run to the screen's edge; the roster's stats
  band is clear there. iOS turns the clock white over the colour by itself.
  Do the same on every later spread. The probe logs the window and insets to
  hoopwise.duo / spread (DEBUG; `log show --info`).
- SUSPENDED (13 Dec 2026, Luther: "suspend iPhone Duo work until I actually
  buy it"). Do not start the spreads below, or raise them, until he says he
  has the Duo. What is built stays (TestFlight 298–301).
- NEXT, once he has it (agreed with Luther, in this order after the session page): Sessions
  (month | day), Athletes (list = left page, profile = right page), the live
  game's bottom bar fitting 669 pt, then Plays / Coach board / Film Study
  (court or video | tools), the Quick Peep on the right page. Upright (fold
  across the middle) is an open idea — top page / bottom page.

## The Mac app IS the iPad app — Mac Catalyst (6 November 2026, Luther)
"Make this a Mac app: everything as it is for the iPad — views, aesthetic,
functionality." The app target has SUPPORTS_MACCATALYST = YES (SUPPORTED_
PLATFORMS adds macosx); no separate Mac code, so it cannot fall behind
again. Kept at the iPad look (Catalyst's default "Scaled to match iPad"
idiom). What differs on the Mac:
- NO LIVE ACTIVITIES (macOS has none): SessionActivityAttributes and the
  real SessionLiveActivityManager compile only for
  `os(iOS) && !targetEnvironment(macCatalyst)`; Catalyst gets a no-op
  manager with the same calls. New ActivityKit code needs the same guard.
- The widget and notification-content extensions are iOS-only
  (platformFilter = ios on their embed + dependency).
- LSSupportsOpeningDocumentsInPlace is YES (Catalyst refuses NO with
  document types); the .hoopwise import already takes security-scoped
  access, so iPhone behaviour is unchanged.
- EVERY POPUP ON THE MAC opens without animation and window-sized (Luther):
  Utilities/MacPresentation.swift swizzles UIViewController.present (and the
  preferredContentSize setter, because SwiftUI resets a sheet to its ~620×680
  form size after presenting) — Catalyst only, installed in SAMApp.init.
  Alerts, menus, popovers, share sheets and full-screen covers are untouched.
  A CLICK OUTSIDE a popup closes it like an iPad swipe-down
  (OutsideClickDismiss): the presentation delegate is asked first, so
  interactiveDismissDisabled sheets stay open; SwiftUI is told via
  presentationControllerDidDismiss. ESC and ⌘W close the top popup through the
  same path (UIKeyCommand on each popup → hw_closePopup → OutsideClickDismiss.
  close) — added after Luther got STUCK: an athlete page opened from the
  revenue sheet covered the whole window (no outside left to click) and had
  no Done. DEBUG HOOPWISE_TEST_POPUP_CLOSE=1 runs that path 2 s after a popup
  opens (verified: "key: dismissed"). Clicks log their point and the popup's
  bounds.
  WHY THE OUTSIDE CLICK NEVER WORKED (found 9 Nov 2026): a Catalyst sheet is
  its OWN window (`_UIBridgedPresentationWindow`, popup-sized) and AppKit
  blocks the main window behind it — clicks on the dimmed area never reach
  the app (the log only ever shows "click inside"), and nothing placed
  outside a popup can be clicked. So PopupDoneButton puts a Done at the
  LEADING end of the popup's own navigation bar, ONLY when that bar has no
  leading item and no Done/Cancel/Close/Save/OK (完成/取消/关闭/保存) among
  its items, on the stack's root (a pushed page has Back). Luther: a second
  Done beside the popup's own is a blunder — a bottom Done bar on every
  popup was tried and removed for that. Re-checked every 0.4 s (SwiftUI
  rebuilds bar items). Popups with no navigation bar get nothing (Esc/⌘W).
  Verified 9 Nov over 12 gallery shots: added on drillDetail and
  studentProfile only. DEBUG HOOPWISE_POPUP_NAVDUMP=1 logs each popup's bar
  items (=exit: the demo copy quits itself after — use it, demo copies
  cannot be killed from here); HOOPWISE_TEST_POPUP_CLOSE=button reports
  whether a popup got a Done.
  Each sheet logs its final size: `/usr/bin/log show --predicate
  'subsystem == "hoopwise.mac"'` (zsh's own `log` shadows /usr/bin/log; and
  NSLog text is <private> on macOS — use Logger with privacy: .public).
  Verified with HOOPWISE_SHOT=quickPeep: 620×680 → 962×1410.
- MAC WINDOW (Luther: "more adapted to the Mac, without drifting too far"):
  only chrome — MacWindow.configure() (MainTabView.onAppear, Catalyst) hides
  the title text and toolbar strip and sets a 900×680 minimum; SAMApp adds a
  View menu with ⌘1–⌘4 for the four tabs (.hoopwiseSelectTab). The screens
  keep the iPad look; Catalyst's "Optimize for Mac" idiom (Mac-drawn controls)
  was deliberately NOT taken — that is the drift he did not want.
- DESCRIBE A DRILL (9 Nov 2026, Luther: drills could only be found by exact
  name inside the right age and type). Mac only, in the drills page's OWN
  search bar (Luther: no special button): typing filters as before; RETURN
  (`onSubmit(of: .search)`) asks Claude and shows "Claude suggests" above the
  list (rows: name, age · block · type or Personal, why; a newer search or a
  changed field drops a slow answer). Services/DrillFinder.swift. CLAUDE (claude-haiku-4-5, raw URLSession —
  Swift has no Anthropic SDK) reads the WHOLE catalog every search: every
  plannable library activity (one line: ref | age · block · type | name /
  中文 | how it runs ≤ 320 chars) — the library half CACHED (cache_control
  ephemeral; ~35k tokens, above Haiku 4.5's 4096 minimum) — plus personal
  drills after the breakpoint; strict JSON (output_config.format
  json_schema): up to 6 {id, why} + note. "why" says what matches and what
  differs ("counts to 20, not 10"). Only drill text is sent. WHY NOT
  ON-DEVICE ALONE: for his example ("pass 10 times to score while the other
  team defends" = "20 Passes, Keeping Off", U7 small games) NLEmbedding,
  NLContextualEmbedding, BM25 and their fusion ranked it 41st at best. The
  fused on-device ranking (lemmas + coaching synonyms + sentence embedding)
  is the FALLBACK with no key / no connection. The key lives in the Mac's
  Keychain (AnthropicKeyStore), set in Profile → "Claude in the app" (under
  Claude Desktop); Configuration.xcconfig's
  ANTHROPIC_API_KEY is empty and unused. The target gained
  ENABLE_OUTGOING_NETWORK_CONNECTIONS = YES (the sandbox had incoming only).
  Tests: DrillFinderTests (catalog, request shape/caching, parsing,
  fallback, Keychain).
  SESSION PLAN PICKER TOO (9 Nov 2026, Luther: "search when adding drills to
  the plan"): SmartDrillPickerSheet (FlightySessionPageView). Typing now
  searches EVERY drill the coach can see (it searched only the suggestions
  while "Smart Suggestions" was on) and matches every typed word anywhere in
  name, Chinese name, description and instructions (`DrillFinder.typedMatch`)
  — all platforms. Mac only: Return asks Claude (same DrillFinder, catalog
  `DrillFinder.entries(for:)`); its picks sit above the typed matches as
  normal rows with the why, a tap adds the drill. HOOPWISE_SHOT=drillPicker
  + HOOPWISE_DRILLPICKER_SEARCH=<text> (+ _ASK=1 on the Mac) logs both to
  hoopwise.mac / drillPicker. Verified live on the demo copy with the
  coach's key: his description → 20 Passes, 20 Passes Keeping Off, ….
  Tests: DrillTypedSearchTests.
  THE PICKER IS THE LIBRARY (11 Nov 2026, Luther: "reflect the drills
  library properly with the same search bar"): SmartDrillPickerSheet is now
  `DrillsLibraryView(pick:)` — the same page (age chips, block segments, type
  chips, Personal, search across the whole library, Claude on Return on the
  Mac) with an add button beside each drill row (a green check once in the
  section; a tap adds and closes, as before); rows still open the drill.
  Title "Add to Warm-up / Skills"; the age starts at the program's library
  age, Warm-up opens on Routine and Skills on Compete; the picker remembers
  its own age (`planPicker.age`) apart from the page's (`library.age`); no +
  New Drill there. The old Smart Suggestions / category chips / level dots
  are deleted. HOOPWISE_SHOT=drillPicker (+ HOOPWISE_DRILLPICKER_SEARCH).
- NEW DRILL: RETURN WRITES THE STEPS (11 Nov 2026, Luther: "after writing
  the description and pressing enter, have Claude interpret it and fill in
  the steps and key points … no visual cues besides a spin wheel next to
  Description"). AddDrillView: Return in the description (the text grew by
  one trailing line break — `DrillWriter.pressedReturn`; the break is
  dropped) sends name + description + players + minutes to Claude
  (Services/DrillWriter.swift — same model, key and raw call as DrillFinder;
  strict JSON {instructions, keyPoints}); a mini ProgressView beside
  "Description" while it works. It fills a list only when blank or still
  exactly its last answer (`mayReplace`) — never over the coach's typing.
  No key / no network / error: nothing changes, quietly. The key exists only
  where Profile → "Claude in the app" can set it — the Mac today. DEBUG
  HOOPWISE_SHOT=newDrill + HOOPWISE_NEWDRILL_DESCRIPTION=<text> types it,
  presses Return and logs hoopwise.mac / drillWriter (verified live on the
  demo copy, ~6 s: five steps, three points). Tests: DrillWriterTests.
  EDIT DRILL IS THE SAME FORM (11 Nov 2026, Luther: "make it work when
  editing … and make the edit drill UI match the create drill one"):
  `AddDrillView(editing:)` — prefilled, title Edit Drill, Save writes onto a
  COPY of the stored drill (updateDrill; never a rebuilt record), the Visual
  section hidden (visuals live on the drill page); Return in the description
  works there too and fills only blank lists. The old card-style
  EditDrillView is deleted; AddEditDrillSheet → AddDrillView(editing:).
  HOOPWISE_SHOT=newDrill + HOOPWISE_EDIT_DRILL=<name> opens it.
- RIGHT-CLICK MENUS + COMMANDS (Luther, November 2026), Catalyst only —
  Views/Components/MacMenus.swift: `.sessionMacMenu(session)` on calendar rows
  (Open → .hoopwiseOpenSessionRequest; Mark Everyone Present, confirmed, via
  setStudentAttendanceStates; Copy Details) and `.athleteMacMenu(student)` on
  athlete rows (Open Profile, Edit → EditStudentView, Copy Name). On iPhone
  and iPad they add NOTHING (no long-press menus — the freeze). File: ⌘N New
  Session (Sessions → calendar → Add Session sheet), ⇧⌘N New Athlete
  (Athletes → Add); Edit: ⌘F Find Athlete (Athletes, search focused via
  .searchFocused). MainTabView.switchThenPost shows the tab, then signals it.
  DEBUG HOOPWISE_MAC_COMMAND=newSession|newAthlete|find fires one at launch
  (verified: both sheets open). ⌘F first did nothing: the system Find group
  owned ⌘F (now `CommandGroup(replacing: .textEditing)`), and `.searchFocused`
  is not enough on Catalyst — MacSearch.focusFirstSearchField makes the
  UISearchTextField first responder (verified via the hook: "search field
  focused true"). Menu commands log "command …" to hoopwise.mac.
- Run a Mac debug shot: `open -n --env HOOPWISE_SCREENSHOT_STORE=1 --env
  HOOPWISE_SHOT=<shot> <Debug-maccatalyst>/Hoopwise.app` (screencapture is not
  permitted here, so check results through that log).
- Build: `xcodebuild -scheme Hoopwise -destination 'platform=macOS,variant=Mac Catalyst'`.
  The Mac build uses the SAME bundle ID as iPhone/iPad, OKTO.SAMp
  (DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER = NO — Luther, 6 November
  2026: one App Store listing, Universal Purchase, same iCloud). Signed with
  "Mac Catalyst Team Provisioning Profile: OKTO.SAMp" (created then, with his
  OK). A debug Mac build reads CloudKit DEVELOPMENT, like the phone's.

## Claude Desktop connector (Mac only, 6 November 2026, Luther)
"A connector for me to tell Claude Desktop to do stuff in the app instead of
clicking through." Services/ClaudeConnector/ (Catalyst only):
- ConnectorServer: an MCP server (JSON-RPC 2.0 over HTTP POST) on
  127.0.0.1:47720 ONLY, started in SAMApp.init. Every request needs the
  per-Mac access key (Bearer; UserDefaults `connector.token`; DEBUG env
  HOOPWISE_CONNECTOR_TOKEN forces one for tests). The app is SANDBOXED, so it
  may listen only through ENABLE_INCOMING_NETWORK_CONNECTIONS, and it cannot
  write where Claude Desktop reads.
- The bridge tools/claude-connector/hoopwise-connector.py (stdio ⇄ HTTP,
  stdlib Python) is installed OUTSIDE the app at ~/Library/Application
  Support/Hoopwise Connector/. Claude Desktop's config passes HOOPWISE_URL and
  HOOPWISE_TOKEN as env; Profile → Claude Desktop → "Copy setup" puts that
  config entry (key included) on the clipboard.
- ConnectorTools: the retired Mac Whistle's tool registry, ported (tag
  mac-app-final). THE RULE stands: tools call the shared business layer only
  (SessionCreation, SessionLifecycle, setStudentEnrollment,
  setStudentAttendanceStates → the one redemption authority,
  updateSessionEvent(keepLiveFields: true), updateContract). New:
  mark_attendance (present / excused / unmarked, or all_present — never
  absent, it is inferred). open_in_app posts the widget deep-link
  notifications. DELETE TOOLS SINCE 8 NOV 2026 (Luther reversed "no delete"
  after Claude Desktop recorded a shared private lesson as two sessions) —
  see "PUTTING THINGS RIGHT" below; athletes, contracts and payments are
  still never deleted from here. Data minimisation ON by default
  (`assistant.minimized`): guardian contacts and money stay in the app.
  Claude Desktop asks before each call; there is no in-app confirmation.
- SHORT REFS (6 Nov 2026, after Claude Desktop's get_session/update_session
  failed on ids list_sessions had just returned — a model mis-copies 36-char
  UUIDs): every id the tools RETURN is the first 8 hex chars; every id they
  TAKE may be a ref (unique prefix ≥ 6), a full id in any case, or for
  sessions `when` (ISO start) + `program`. Failed lookups name what was sent
  and list candidates. Roster tools: add_to_session / remove_from_session
  (ONE session; an empty roster is first filled from AttendanceMath.
  expectedIds so adding one child doesn't make them the only one expected),
  add_to_program (addStudentEnrollment — ADDS; set_enrollment MOVES and says
  so). school_grade on create/update_athlete via Student.setSchoolGrade
  (K1–K3, P1–P6, H1–H6; 初一…高三 accepted). create_athlete takes a Chinese
  name alone (pinyin name) and an optional session_id. 19 tools.
- Verified 6 Nov 2026 on the demo copy: initialize, tools/list (16 tools),
  search/get/list, a write (record_note), a refusal, and a wrong key (401 →
  "access key is wrong").
- PLAYS TOOLS (November 2026, Luther: Claude creates plays and saves them in
  the library, from conversations or concepts he feeds it — "accurate and
  fully use the capabilities"). Services/ClaudeConnector/ConnectorPlayTools.
  swift, thin over Models/JournalPlays/JournalPlayAuthoring.swift (shared,
  pure-ish, tested on the simulator — JournalPlayAuthoringTests):
  get_play_drawing_guide (READ FIRST: court metres + landmarks, the format,
  playback rules — `JournalPlayAuthoring.guide`), list_plays, get_play (the
  SAME format create_play takes, so a play round-trips), create_play (whole
  play: steps + wrinkles + variations), update_play (details; court change
  converts), add_play_part, add_play_step, update_play_step,
  add_play_to_session (curriculum.plays, keepLiveFields); get_session shows
  plan_plays. FORMAT = the drawing model in metres with three conveniences:
  a step CARRIES OVER from the previous step's end; a move's path may be just
  its destination (it starts at the player); a pass names its receiver
  ("to") and a shot nothing — drawn from where players are at that moment,
  as the editor snaps. Validate everything, then write (a bad field names
  itself — "steps[1].actions[0]: …" — and saves nothing); warnings (a pass
  without a ball, crowded players, long notes) save but come back. play_id =
  starter key, else "p" + creation ms in base 36; a name also resolves.
  (Play deletes came later — see PUTTING THINGS RIGHT.) Verified 8 Nov 2026 over HTTP on the Mac demo copy
  (HOOPWISE_SCREENSHOT_STORE=1 + HOOPWISE_CONNECTOR_TOKEN): initialize
  mentions plays, tools/list, guide, create_play, a refused bad pass,
  get_play, list_plays, add_play_to_session twice (second: already_in_plan),
  get_session plan_plays. Verify on a demo copy BESIDE the coach's app:
  `open -n --env HOOPWISE_SCREENSHOT_STORE=1 --env HOOPWISE_CONNECTOR_TOKEN=…
  --env HOOPWISE_CONNECTOR_PORT=47721 <app>` (DEBUG port override) — never
  quit his app for it (he may have an edit open; a quit was refused once).
- FIXES + PUTTING THINGS RIGHT (8 Nov 2026, after the two-sessions /
  notes-in-the-contact-log / inferred-absent mess). Fixes: create_session
  and update_session take `notes` (appended; replace_notes); create_session
  explains a SHARED PRIVATE LESSON = ONE session, every client on the roster
  (each charged from their own bundle — redeemPrivateAttendance is per
  athlete), returns the roster's names and says when it came from program
  enrolment; programs resolve exact-then-unique (findProgram), never "first
  containing"; update_session's move is `new_start` (it read `when` while the
  schema said `starts` — every move was silently ignored); record_note says
  it is the athlete's CONTACT LOG, not session content. New
  (ConnectorCareTools.swift, each through the one authority): list_charges
  (bundleSessionIds with marks; flags a session on two balances),
  list_athlete_notes, delete_session (deleteSessionEvent → refunds),
  skip_session, complete_session (start→complete for a never-run one),
  reopen_session, refund_session (refundSessionToBundle), remove_from_program
  (NEW writer `removeStudentEnrollment` — one roster, primary moves;
  RemoveEnrollmentTests), delete_athlete_note, remove_play_from_session,
  delete_play / delete_play_part (not the concept) / delete_play_step (not a
  part's last). `ConnectorTool.destructive` → MCP destructiveHint. 41 tools.
  All verified over HTTP on the demo copy, 8 Nov 2026.
- DRILLS + PERSONAL (8 Nov 2026, Luther: "a category called Personal …
  where Claude would drop new drills"). The library's "Mine" chip is now
  PERSONAL (个人) — still every non-library drill (`!isLibraryDrill`): the
  coach's own and Claude's (twenty-second sanctioned exception, wording only).
  ConnectorDrillTools.swift: list_drills (personal by default; scope all),
  get_drill, create_drill (owner = the coach, tags visibility:private +
  owner: + `by:claude`; refuses a duplicate personal name), update_drill /
  delete_drill (PERSONAL only — library activities are re-seeded every
  launch, so they are refused with that reason), add_drill_to_session /
  remove_drill_from_session (Warm-up or Skills — the plan tab shows no Game
  section; keepLiveFields). A series of progressions of one exercise is ONE
  drill, one instruction per progression. 48 tools. Verified over HTTP on the
  demo copy with "Game simulation action series: Drive and kick".

## THE MAC APP IS RETIRED (6 November 2026, Luther)
"The Mac version is behind in many aspects … we've failed to make something
remotely close to usable." The HoopwiseMac target, its folder and scheme are
DELETED; its last state is the git tag `mac-app-final` (court/play editor,
Whistle assistant, Mac directory pages, Mac Settings). Consequences:
- There is ONE app target. Shared code no longer needs a second membership,
  and the `membershipExceptions` opt-in list described below no longer
  exists for a Mac target.
- `#if os(macOS)` branches in shared files are now dead code. Remove them
  when touching a file; there is no rush.
- The SwiftData models only the Mac wrote (SDPlay, SDPlayDiagram,
  SDConceptNode, SDConceptLink, SDDirectoryGroup) STAY in the schema:
  CloudKit record types cannot be removed, and dropping a model from the
  schema is a schema change (rule 5).
- Sections below that describe Mac screens, the court editor, the Whistle or
  Mac attendance are HISTORY — they describe code that now lives only at
  `mac-app-final`. Do not build against them.

## Hard rules
1. (Retired with the Mac app.) It said every shared file needed BOTH
   target memberships. One app target now; new files in Hoopwise/ join it
   automatically (synchronized folder). Widget/notification-extension
   membership is still an explicit opt-in list in project.pbxproj.
2. NEVER commit Configuration.xcconfig. It is gitignored and holds AI
   API keys (Anthropic/Gemini/Groq) for the Assistant Coach feature,
   surfaced via INFOPLIST_KEY_* substitutions. If it is missing, the
   build fails with "Unable to open base configuration reference file."
3. iPhone/iPad differences go by size class (horizontalSizeClass), not by
   device checks, so Split View and Stage Manager work. Prefer
   platform-neutral types (Data over UIImage) in models.
4. Do not add .claude/, build/, or xcuserdata to git. Check .gitignore
   before staging.
5. Do not change SwiftData model schemas without explicit approval. The
   schema is already CloudKit-compatible and iOS depends on it.
6. Never replicate a non-functional control to a second layout. Fix it on
   iPhone and iPad or remove it.
7. ADDING A SWIFTDATA MODEL is a five-step operation, in this order.
   Skipping 3 or 4 makes a released build write record types Production
   does not know, which fails silently.
   a. New model in Hoopwise/Models/SwiftData/.
      Every property needs a default or must be optional; no
      @Attribute(.unique); all relationships optional. CloudKit requires
      this and the existing models already follow it.
   b. Register it in the Schema([...]) array in SwiftDataManager.
   c. Run the app once in Debug so SwiftData materializes the
      Development schema.
   d. Deploy Development to Production in CloudKit Console by hand.
      Nothing automates this.
   e. Ship a build carrying the types before relying on them in a release.
   Define new record types in ONE pass and deploy once. Each extra deploy
   costs another iOS release, and TestFlight review time gates it. Empty
   models cost nothing to carry.

## iCloud / CloudKit environment gotchas (written for the Mac; still true)
- The macOS user account is new. A Mac with no system-level iCloud
  account, or one signed into a different Apple ID than the iPhone,
  gets an empty CloudKit private database with no error. Signing into
  an Apple ID in Xcode is a developer credential and does NOT provide
  a system iCloud account.
- CloudKit Development and Production are separate databases with
  separate data. Neither entitlements file sets
  com.apple.developer.icloud-container-environment, so Xcode picks by
  build type: debug to Development, archive/TestFlight/App Store to
  Production. A debug Mac build will never see data written by a
  TestFlight iOS build.
- Setting com.apple.developer.icloud-container-environment to force debug
  builds onto Production is PERMANENTLY DECLINED. It would mix
  development experiments with real student data. Do not propose it
  again.
- THE MOVE TO PRODUCTION (built 15 November 2026, Luther: TestFlight on the
  iPad showed none of his data). Services/ProductionMove.swift. RELEASE
  BUILDS NOW KEEP THEIR STORE IN `production.store`; debug builds keep
  `default.store` (both in the App Group's Application Support, which debug
  and TestFlight builds share on a device — before this a TestFlight build
  installed over a debug build would have opened the Development copy with
  the Production database). Every debug build writes `default.store.
  development` beside its store. A release build that finds that marker
  offers Profile → Sync → "Bring over your data": it sets a flag and quits;
  at the next launch, BEFORE SwiftData opens, a Core Data copy brings every
  attribute and relationship of every entity (SwiftDataManager.modelTypes →
  NSManagedObjectModel.makeManagedObjectModel) from a temporary copy of
  default.store into production.store, with persistent history on so the
  mirroring uploads it to Production. Rows with the same `id` replace what
  the release build seeded first; SDCoach / SDAppSettings are replaced
  outright; then every row is compared attribute by attribute and the
  report shows in Profile (counts, "every field checked"). The source is
  never written. DEBUG rehearsal: HOOPWISE_MOVE_REHEARSAL=demo|real|paths
  (copies into a temp store, checks, opens it with SwiftData — plays' parts
  and steps attached, contracts' charges and payments — logs hoopwise.mac /
  move, quits before any store opens; on the Mac run it as a second
  instance with `open -n --env …`). Rehearsed 15 Nov 2026 on the REAL Mac
  Development copy: 22 entity types, 171 athletes, 406 sessions, 216
  contracts (191 charged sessions), 23 plays / 40 parts / 99 steps, 0
  mismatched rows. SCHEMA COMPLETENESS: CloudKit adds a field only when a
  record carrying it is uploaded, so DEBUG HOOPWISE_INIT_CLOUDKIT_SCHEMA=1
  runs Core Data's initializeCloudKitSchema over the full model (samples of
  every type and field to DEVELOPMENT, then deleted; quits after). Ran 15
  Nov 2026 on the Mac: "initialized in Development — 27 record types" (the
  first try timed out at 30 s; the second passed). Run it again before any
  future deploy that adds fields. CUT-OVER: (1) Luther deploys the schema Dev→Production in
  CloudKit Console; (2) archive + upload a TestFlight build; (3) on the Mac
  (most complete copy) install TestFlight, Profile → Bring over your data,
  reopen, check the report; (4) wait for the upload; (5) TestFlight on the
  iPhone and iPad. The store holds TWO SDCoach and TWO SDAppSettings rows
  (made on two devices) — carried over as they are; worth a clean-up.
  FIRST REAL ATTEMPT FAILED SILENTLY (build 30, 15 Nov 2026, iPhone): the
  request was a UserDefaults bool followed by exit(0); the write never
  reached disk (the app's prefs plist is 33 MB, almost all
  `session_notes_board_v1`), so the next launch did nothing — no report, no
  data. Pulled the phone's prefs with `devicectl device copy from
  --domain-type appDataContainer` to prove it. FIX (build 31): the request
  and the report are FILES beside the store (`production-move.pending`,
  `production-move.report.json`, atomic writes). SECOND BUG FOUND THE SAME
  TIME: external-storage values (athlete / coach / own photos, revision
  snapshots) live in `.default_SUPPORT/_EXTERNAL_DATA`, which the copy did
  not take — both sides read empty, so the check passed. The copy now takes
  the support folder and the report counts them: real Mac rehearsal 795
  files (23 MB), 0 mismatched rows, 0.4 s.
  DONE 16 November 2026: build 31's move ran on the iPhone and the data
  reached Production — Luther confirmed it on the iPhone and iPad. FROM NOW
  ON the TestFlight build is the REAL app on his devices. A debug install to
  his iPhone or iPad REPLACES it (same bundle id) and points that device back
  at the stale Development copy — never install a debug build on his devices
  unless he asks; ship changes as TestFlight builds. The Mac still runs a
  debug Catalyst build (Development): real edits made there no longer reach
  the phone until a Mac TestFlight build replaces it.
  FIRST MAC TESTFLIGHT BUILD: 2.1 (39), 17 Nov 2026 (archive with
  `-destination 'generic/platform=macOS,variant=Mac Catalyst'`, same
  export.plist upload; one build-number counter for both platforms). Once
  the coach runs it, the Mac reads Production like the phone.
  OFFER SWITCHED OFF (17 Nov 2026, before the first Mac TestFlight build):
  `ProductionMove.isOffered` is now always false — the Mac's debug builds left
  a Development copy and its marker, and "Bring over your data" there would
  have replaced rows edited on the phone since with stale ones. The copy code
  and the DEBUG rehearsal stay.
- KNOWN FUTURE TASK, with a data-migration problem inside it: shipping a
  TestFlight or App Store release requires deploying the CloudKit schema
  to Production first (CLAUDE.md rule 7d). Development DATA does not
  transfer — only the schema. All authoring done in debug builds lives in
  Development and will not appear in a released build. Whoever plans that
  release has to decide how real content crosses the boundary; there is
  no supported automatic path, and re-authoring or an export/import round
  trip through HoopwiseBundle are the realistic options.
- Console noise about hapticpatternlibrary.plist and
  UIKBFeedbackGenerator is ignorable iOS haptics logging on macOS.

## Product direction (decided July 2026)
- The iOS UI is FROZEN. The phone is an operations terminal. The only
  permitted iOS changes are contract work and outright bugs (data loss,
  crashes) — not interface work. ONE sanctioned exception (August 2026):
  widget deep-link routing in MainTabView/SAMApp (tap-through to
  session/athlete). It is an explicit approval for that diff only, not
  precedent for general iOS edits.
- SECOND sanctioned exception (October 2026, Luther's request): the
  attendance control became a native iOS switch (present / absent) in place
  of the four-button strip. Superseded the same month by the FIFTH exception
  (three-position switch, roster as a List) — see "Attendance UI".
- THIRD sanctioned exception (October 2026, Luther's request): the iOS
  "Parent Notice" screen (ParentProgramSummaryView) became the Parent Guide
  screen — PDF preview, wording editor, PDF and long-image share. Approval
  covers that diff only. See "Documents → ProgramGuideDocument".
- FOURTH sanctioned exception (October 2026, Luther's request): the program
  page's hero tile (FlightyProgramDetailView.mascotTile) shows the age
  category ("U8") instead of the mascot SF Symbol; a coach-uploaded category
  icon still wins. Approval covers that diff only.
- FIFTH sanctioned exception (October 2026, Luther's request): the
  three-position attendance switch, inferred absence, and the session
  roster as a List so swipes fire. See "Attendance UI".
- SIXTH sanctioned exception (October 2026, Luther's request): the coach's
  class-list spreadsheet (上课名单.xlsx) is importable AND exportable on
  iPhone as well as Mac.
- SEVENTH sanctioned exception (October 2026, Luther's request): the
  profile-photo camera (Views/Components/ProfilePhotoCamera.swift — back
  camera, full screen, the avatar circle as a mask, the photo cropped to that
  circle's square, no edit step; replaces UIImagePickerController on the
  add/edit-student paths) and the edit-student school grade as ONE menu row
  instead of three chip grids. ProfilePhotoCropTests pins the crop; the
  preview→sensor mapping needs a real device. SHARPNESS (October 2026):
  the camera opens the VIRTUAL multi-lens device (triple → dual-wide → dual
  → wide; `bestDevice`) framed at the wide lens's 1× (`wideZoomFactor` = the
  first switch-over factor when an ultra-wide is present), so iOS switches
  lenses itself — ultra-wide macro when the child is too close, which the
  plain wide camera it used could not focus. Continuous focus/exposure on
  the circle's centre, tap to refocus, the shutter waits ≤ 0.6 s for focus,
  capture at .balanced (was .speed — no multi-frame deblur indoors).
  ProfileCameraLensTests pins the lens order and framing; the actual
  sharpness needs a real iPhone (the simulator has no camera).
- EIGHTH sanctioned exception (October 2026, Luther's request): the student
  quick peep (Components/StudentQuickPeepView.swift) has an "Edit Student"
  toolbar button that opens the same EditStudentView as the profile, so a
  coach can fix a record mid-session. The peep re-reads the student from the
  store, so the edit shows at once. Pinned by
  AttendanceSwipeUITests.testQuickPeepFromSessionOffersEdit.
- NINTH sanctioned exception (October 2026, Luther's request): the live
  session screen (LiveSessionView — drill timeline, End Session) is DELETED,
  and there is no Start Session button. Sessions START BY THEMSELVES:
  SessionStatusMonitor (both platforms, 30s tick) applies
  SessionLifecycle .start to any session where
  `SessionLifecycle.shouldAutoStart` holds — scheduled, start reached, end
  not reached, not skipped/cancelled. Status only, never attendance, and
  NEVER auto-complete (completion stays Complete Session, or the marked
  auto-close at end + 12h). The in-app LiveSessionEngine survives as the
  clock for the Lock Screen Live Activity (now gated by
  SessionSeries.allowsLiveActivity), the tab-bar pill and the home card;
  their taps open the SESSION PAGE. Complete Session ends the engine and
  opens RollCallPhotoSheet (Views/Components, reason .completed) unless a
  roll-call photo already exists. A past session that never ran is started
  then completed by "Mark Completed" — `.complete` is only legal from
  in progress, and that button used to save without changing the status.
  Covered by AutoStartTests.
- TENTH sanctioned exception (October 2026, Luther's request): the session
  roster's LEADING swipe is "Photo" — the masked back camera
  (ProfilePhotoCamera) straight to the shutter, no library; the capture
  replaces the student's profileImageData + thumbnail via updateStudent.
  It replaced the Metrics swipe (Quick Measure). StudentAvatarView now
  reloads when thumbnailImageData changes — its cache is keyed by id alone,
  so a retaken photo (here or in Edit Student) used to stay stale until
  relaunch. Pinned by AttendanceSwipeUITests.testLeadingSwipeOpensProfileCamera.
- ELEVENTH sanctioned exception (October 2026, Luther's request): in
  Chinese, a student's CHINESE NAME is the big line and pinyin the small one,
  everywhere (iOS + Mac), as Student Intelligence already did. Views read
  `Student.primaryDisplayName` + `secondaryNameLine`; never hand-pick
  `name`/`chineseName` for a student label. An empty or identical Chinese
  name counts as absent (it used to render a blank name). NOT done: the
  home-screen widgets — the widget process cannot read the app language
  (standard UserDefaults "app_language", not the App Group); fixing it means
  an optional language field in the widget snapshot. Exports, search and
  NameIndex collation are unchanged. Pinned by StudentNameLinesTests.
- The session roster's right-to-left swipe (Clear, Refund) was removed the
  same month at Luther's request — see "Attendance UI".
- TWELFTH sanctioned exception (October 2026, Luther's request, field use
  during games): the iPhone live-game screen (LiveGameScoringView's iPhone
  branch → `liveScoreboard` + `liveEntry` + Views/Coaching/LiveTeamPanel.swift).
  ONE team at a time; the scores are the team switcher (rows slide). Every
  player on screen, no scrolling: photo, pinyin + Chinese name (Chinese first
  in Chinese), stats, points. The ROW is the points target — tap = basket at
  the strip's value (+1 / +2 / +3; the game's STANDARD value, chosen on the
  setup page and stored as `SessionGame.basketValue` inside the games JSON —
  not a schema column, old games read 2 — is preselected and marked, and the
  strip returns to it after each basket; the last choice is remembered in
  UserDefaults `game.standardBasketValue`);
  press and DRAG onto a teammate's row = basket + assist (`AssistDrop`), a
  line follows the finger, release elsewhere = basket only. REB / STL / BLK
  are fixed colour-coded StatPressButtons with icons (tap add, hold removes
  one); REB is the big one because it is the most frequent.
  Points are corrected with Undo (`GameStatAction` log, view-local) — a hold
  on the row would collide with starting a drag. Battle Royal is unchanged.
  REFINED + ON THE iPAD (10 November 2026, Luther: "don't let it look low
  quality … the assist line looks grotesque"): the iPad / Mac (regular
  width, two teams) now use THIS entry, both teams' LiveTeamPanels side by
  side under one value strip (`liveEntryWide`; scores not a switcher there)
  — the old two-column screen (per-player +1/+2/+3, near-invisible on a dark
  team) is no longer reached. The assist line is ONE RED LINE (3 pt) WITH AN
  ARROWHEAD from where the finger went down to where it is now — no snapping
  to photos (Luther: "start where I touch and end where I drag it to"; a
  curve + halo + dots + name pill was "over complicated"); the target row gets an accent ring and a slight lift, the
  source a tint (it was a 4 pt dashed line in the team colour — black for
  the black team — and a 3 pt border). StatPressButton sizes its symbol from
  its own height inside an inset: over the word when tall, BESIDE it when
  short (STL / BLK on the phone), the word alone when tiny. Rows cap at
  150 pt. TEAM COLOUR ON SCREEN is `GameTeam.displayColor(for:)`: a
  near-black team is light grey in dark mode, a near-white team mid-grey in
  light mode (the black team's rows, points and score vanished in dark
  mode). The stat line is ONE line when it fits, else TWO even lines
  (REB · AST / STL · BLK) — never truncated. HOOPWISE_LIVE_BLACK=1 makes the
  gallery's home team black. DEBUG HOOPWISE_LIVE_ASSIST_DEMO=1 freezes a pass for screenshots;
  HOOPWISE_SHOT=liveGame is now a full-screen cover, as in the app. Every stat button goes through
  `StatPressButton` + `StatPressGate`: the old Button + simultaneous long
  press removed on hold and RE-ADDED on release. Tests: StatPressGateTests,
  LiveGameEntryTests, LiveGameStatUITests, LiveGameAssistUITests
  (HOOPWISE_SHOT=liveGame).
  WHO IS UP (19 Nov 2026, Luther): with more than two teams, a team on the
  scoreboard is a MENU ("Who's up instead?" → each waiting team; on the
  phone also "Show <team>'s players") only while `lineupEditable` — clock
  never run (timerSeconds 0, not running), no stat, no basket, no score.
  The chosen team takes that slot in activeTeamIds and the replaced team
  takes its place in the queue (teams swapped). A chevron marks it.
  HOOPWISE_LIVE_TEAMS=3 (liveGame) adds a waiting Yellow. Test:
  LiveGameLineupUITests (iPad mini; the first launch of a run sometimes
  comes up without its environment — rerun).
  GAME SETUP AS SLOTS (20 Nov 2026, Luther, markup on Create Game): a FORMAT
  2v2 · 3v3 · 4v4 · 5v5 (`SessionGame.playersPerSide`, remembered in
  `game.playersPerSide`); each team is a row of photo slots with names —
  STARTER slots (the format's count, solid team ring) | BENCH slots (dashed;
  at least two, always one free); the roster ("Roster", was Unassigned) is a
  grid of photos with names. Drag and drop everywhere: onto a filled slot =
  SWAP (the other goes where the dragged one came from — slot, team or
  roster), onto an empty starter slot = joins the starters, onto a bench
  slot = end of the bench, onto the roster = off the team. A TAP opens a
  popover: Make a starter / Move to the bench, To <team>, Back to the roster.
  `GameTeam.starters` (optional, in the games JSON) = how many leading
  playerIds start, so the bench can hold players while a starter slot is
  open; quick assign fills starters first. The page is a ScrollView of cards
  (`SetupCard`), NOT a Form: inside a List, iOS drags the whole ROW, so a
  single player could not be dragged. A tap uses a popover, not a Menu (a
  Menu swallows the long press a drag needs). The live game still shows
  every player of a team; starters/bench are recorded, not yet used there.
  Test: CreateGameSlotsUITests (iPad mini; slow drag with a hold).
  IN-APP CARRY, NOT SYSTEM DRAG AND DROP (21 Nov 2026, Luther: the drag and
  drop crashed the app on the court; "clean like dragging apps on iOS … no
  hand holding"). `.draggable` / `.dropDestination` are gone (the system
  preview renders outside the page — StudentAvatarView's DataManager is not
  there — and the drop wrote the teams mid-redraw). Now `carryGesture`: a
  LongPress (0.3 s) sequenced before a Drag, as a SIMULTANEOUS gesture on the
  player's Button (tap still opens options; a tap within 0.4 s after a carry
  is ignored). The player lifts (bump), rides above the page (`carriedGhost`,
  ×1.2 with a shadow) — its own spot fades — the slot under it swells, a
  tick on each new target; letting go drops it (player = swap, empty slot or
  team row = join, roster = off; elsewhere = back). Drop targets register
  their frames ON SCREEN (`.dropTarget`, TargetFrameKey, frame(in: .global)
  — re-measured as the page scrolls); players register `p.<id>`. ONE
  page-level gesture (`pageCarryGesture`, simultaneous on the page content):
  a LongPress (0.3 s) sequenced before a Drag in GLOBAL space; at the start
  it finds whose `p.` frame holds the finger. WHAT BROKE ON THE WAY (found
  by driving the iPad mini simulator with real touch paths — the XCUITest
  drag passed throughout and proved nothing): (1) a gesture per player:
  after a swap, the slot's still-running gesture picked up the newcomer;
  (2) `.scrollDisabled(carrying != nil)` CANCELS the touch in progress the
  moment the player lifts — never toggle it during a gesture; (3) frames
  and locations in the page's NAMED space came back 70–1500 pt off (lazy
  grid, popover-wrapped buttons) — screen space is the one that matched;
  (4) the edge auto-scroll must not move the carried point itself (it ran
  away to y ≈ 4700) — targets are re-measured as the page moves. The ghost
  rides an overlay on the scroll view, placed at finger − overlay origin.
 No hint texts (the teams footer
  and the empty-roster sentence went; an empty roster is a dashed icon).
  SAME NIGHT, three follow-ups (Luther, markups):
  · SETTINGS IN ONE CARD ("take unreasonable space — make it smarter"): the
    game type, then four chips — FORMAT · TIME · BASKET · PLAYERS — each a
    tap-to-change menu showing its value (`settingChip`); the explanations
    are gone; "Last game's teams" is a small toggle in the Teams header.
  · THE LIVE SCREEN SHOWS THE FLOOR ONLY: LiveTeamPanel rows = the team's
    first `starters` players (older games without starters: everyone), then
    a dashed BENCH strip (`live.bench`). Sub: DRAG a bench player onto a
    floor player (anywhere across that row's height — `subTarget`), or TAP
    him → "<name> in for…" lists who is on the floor (`live.sub.out`). They
    swap places in playerIds; stats stay with each player.
  · NEXT GAME (the top button; was "Next Round", which reset the same game in
    place): finishes and saves this game (winner, W–L) and opens a NEW game —
    same teams and lineups, same minutes / value / format (`startNextGame`,
    `onNextGame` → the games tab appends it and presents it). Two teams: at
    once. More: a sheet "Who plays next?" (`NextTeamsChooser`) — winner and
    the next waiting team preselected — then Start Game N. The new game opens
    READY (the coach starts the clock).
  Tests: LiveGameBenchUITests (HOOPWISE_LIVE_BENCH=1 on liveGame = 3v3 with
  two on each bench). The gallery's live game keeps its roster in @State —
  its scratch players got new ids on every redraw and the White team vanished.
  LiveGameAssistUITests' "five on screen" / "switching team" expect the
  iPhone layout and fail on the iPad mini (both teams side by side).
  TEAM OCTAGONS + BALANCE TEAMS (26 Nov 2026, Luther, markup on Create
  Game: "give each team an oct diagram to see the balance live … a button
  that balances the teams based on data: their levels, shooting power,
  defense, chemistry"). Services/TeamBalance.swift (pure). A player's
  PROFILE = the eight skills on 0…1: the coach's rating ÷ 10; EVIDENCE as a
  rank among the players of this game mapped to 0.3…0.8 (shooting: points a
  game and the share made in tracked shooting, ≥ 20 shots; passing: assists
  a game; defense: steals + blocks a game; ≥ 3 games); both = 70 % rating,
  30 % evidence; neither = UNKNOWN (left out of a team's average, the
  group's average when balancing). STRENGTH = the known skills' average,
  70 / 30 with the skill level in the session's program; nothing known =
  the middle. Create Game gathers it once on opening (`loadBalanceData`).
  Each team row has `AttributeOctagon` in the team's colour over the OTHER
  teams' average (dashed, only when all eight are known there), "Strength
  6.2" and "N of M with data" (`setup.team.<i>.octagon`; beside the slots in
  regular width, under the team's players on a phone) — redrawn as players
  move. Under the teams a VERDICT line (`setup.balance.verdict`): "Evenly
  matched" (strengths within 0.4, no skill ≥ 1.0 apart) or who is stronger
  and the two widest skill gaps. BALANCE TEAMS (`setup.balance`, beside Add
  Team) splits everyone on a team or in the roster: a snake draft by
  strength, then pair swaps while they make the teams more even on strength
  (×3), the skills (×2; shooting and defense count double) and CHEMISTRY
  (×0.5 — passer → scorer links between teammates, so one team does not
  hold every pair that finds each other); sizes at most one apart, each
  team's strongest first (the starter slots); deterministic. UNDO
  (`setup.balance.undo`) puts the teams back as they were. FOUND WITH IT:
  the page's old "Balance by skill" and its pre-filled teams read
  `skills.overallRating` — the RETIRED six-skill evaluation — so every
  player counted the same; they read the profile's strength now. Tests:
  TeamBalanceTests, CreateGameBalanceUITests (iPad mini).
  THE HIT LIGHTS UP + TEAM COLOURS BEHIND PHOTOS (27 Nov 2026, Luther).
  (1) "Add haptic feedback when adding a stat and a visual cue, like the
  button I hit lighting up (gentle and sophisticated light)": `HitGlow`
  (`.hitGlow(trigger:color:cornerRadius:)`, StatPressButton.swift) — on
  each hit the shape fills with its colour at 30 %, gains a white hairline
  and a soft coloured halo (radius 12), all fading over 0.55 s; nothing
  moves. On every StatPressButton (REB / STL / BLK) and on a player's ROW
  when they score (`basketTicks` per player, the team's colour). Haptics: a
  stat is `.impact(flexibility: .solid, intensity: 0.9)` (it was the
  lightest impact), a basket `.impact(weight: .heavy)`. AN iPAD HAS NO
  HAPTIC MOTOR — there the light is the whole cue. The opponent's score pad
  and a removal (hold) do not glow.
  (2) "The background reflects the team the player is associated to … to
  find the players easily. It does not change anything underneath like the
  level … a toggle": environment `\.photoBackdropOverride` (AvatarView.swift;
  StudentAvatarView and StudentImageView paint it instead of the level
  colour) set to the TEAM'S OWN colour (`GameTeamBackdrop.hex`) on the live
  game's floor and bench (LiveTeamPanel), each team's row on Create Game
  (the roster keeps the level colour) and the recap's photos (by
  `game.participants`). Device setting `game.teamPhotoBackground`, ON by
  default: "Team colours" in Create Game's Teams header
  (`setup.teamBackdrop`) and the live game's ⋯ → "Team colour behind
  photos" (`live.more`). Display only. IT SHOWS ONLY BEHIND A CUT-OUT
  PHOTO — an opaque photo covers it (the row's own team tint is unchanged).
  Battle Royal has no teams and is untouched. Neither was looked at on
  screen (a glow is 0.5 s; the demo photos are opaque).
  THE DASHBOARD USES THE PAGE; SHOOTING ON IT AND ON THE PROFILE (28 Nov
  2026, Luther, marking the empty half under a short game list: "use this
  space too … it feels packed, repetitive too … add shooting percentage to
  the athlete profile and dashboard … tapping on [a disagreement] should
  open the specific slider to re-evaluate"). `GameDashboardView(part:)` —
  .all (phone, one column), .summary, .results. WIDE Games tab: the game
  list | the SUMMARY (tiles, off a pass or self-created, connections,
  SHOOTING), then WHAT THE RESULTS SAY across the whole width under both —
  two columns from 700 pt (who makes their team win | pairs, training,
  disagreements, watch), one when there is nothing to put beside it — then
  Game Insights. IMPACT ROWS are one line: name, "4–0 · 5" (won–lost ·
  games), the number, the bar; one column heading instead of a sentence a
  row. A DISAGREEMENT row is a button (`games.mismatch.row`) → a sheet with
  the athlete's `AthleteSkillsEvaluationCard(startsEditing: true)` (sliders
  out; it does not jump to the one skill). SHOOTING:
  `GameStatsReport.shooting(sessions:)` (made / taken / games per player
  over games that counted misses); the dashboard's SHOOTING card
  (`games.shooting`: the group's %, then each player with a bar, made/taken
  and %; follows the This session | Program switch) and the profile's
  `AthleteGameShootingCard` (`athlete.gameShooting`, above the tracked
  shooting: the %, made of taken over N games, the last five games as bars).
  Both hide without such a game. Seen on the iPad mini simulator: the wide
  layout (summary beside the games, results under) with the waiting note;
  NOT seen: the two-column results on real data, the shooting cards, the
  re-evaluate sheet.
  STORY FIRST, AND THE COACH ARRANGES IT (28 Nov 2026, later; Luther on the
  page above: "still not convinced" — "just lists of numbers, too many
  cards, numbers hard to trust"; wanted "story first … but give me a way to
  change that within the app, reorganize or choose styles").
  Services/GameStory.swift (pure): `takeaways` turns GameImpact.Report, the
  program's shooting lines and GameChemistry into SENTENCES — a headline a
  coach can check against memory ("X's teams have won 6 of 7", never the
  model's number alone; a winner needs a winning record), what it means on
  the court, what it stands on ("From 7 games") and a TRUST mark (Early
  read < 10 games · Firming up · Solid ≥ 20). Kinds: whose teams win / lose
  (worth ±0.3), best / worst pair, one player carrying the scoring, training
  showing up or not, a rating the games disagree with, quiet players,
  shooting (≥ 20 shots), baskets off a pass (≥ 10 logged). `lead` = the
  strongest three, one a section before any speaks twice.
  `GameDashboardSection` (impact, pairs, transfer, mismatch, watch, scoring,
  connections, shooting), `GameDashboardStyle`, `GameDashboardLayout` —
  device settings `games.dashboard.style` / `.order` / `.hidden`.
  GameDashboardView: STORY (default) = one quiet line ("16 games · 6.4
  points a game · 43% of baskets off a pass" — the four tiles are gone
  there), ONE pane of up to three takeaways in large type
  (`games.story`, rows `games.story.takeaway`; a tap opens that section's
  numbers under the sentence), then THE NUMBERS: one pane of folded rows
  (`games.fold.<section>`, a teaser at the row's end; two panes side by side
  from 700 pt with four or more) with the This session | Program switch.
  BRIEF = the sentences alone. DETAILED = the cards as before, in the
  coach's order. The sliders button in the header
  (`games.dashboard.customize`) → GameDashboardCustomizeSheet: the three
  styles (`games.customize.style.<raw>`), every section with an eye to hide
  it (`games.customize.toggle.<section>`) and a handle to drag; a hidden
  section is left out of the story too; Reset. The story always reads the
  WHOLE program. On a wide page the story sits beside the game list and the
  numbers run under both. Game Insights (the older three lines) is unchanged
  under it. Seen on the iPhone simulator (made-up season, two athletes):
  the story with one takeaway, the folded rows, the customize sheet (style
  and eye taps), Detailed; the wide layout on the iPad mini. NOT seen: three
  takeaways on real data, dragging to reorder, an opened takeaway.
  WORDING RULES (after an independent review the same night): a pair is
  said as its record — "1 won, 4 lost in 5 games" (`Pair.losses`; a draw is
  neither, and a pair needs more losses than wins to be a concern) with
  "who else was on the team is not allowed for"; a training sentence
  appears only when the numbers AS PRINTED differ (two decimals) and says
  "earlier games … the latest", never cause; the off-a-pass words follow the
  printed percentage (< 25 · < 40 · ≤ 60 · above); Chinese never says
  他/她; ties (most frequent connection, most accurate shooter) break the
  same way every time. The empty story says "Nothing stands out yet" once
  there are six games (and that sections are hidden, when they are). The
  reading is redone when a rating, a miss or any stat changes
  (`analysisKey`). Tests: GameStoryTests.
  SHOOTING PERCENTAGE, A COMMON BENCH, AND THE SETUP PAGE THAT WOULD NOT
  SCROLL (28 Nov 2026, Luther). Create Game's settings card has a second
  row of chips (team games only):
  · SHOTS — Makes only · Makes + misses (`setup.shots`, device setting
    `game.tracksShots`) → `SessionGame.tracksShots` (games JSON, written only
    when on). The live row is STILL the made shot; a red MISS button sits
    beside REB (`GameStatAction.Kind.miss` → `StatType.miss` →
    `SessionPlayerStats.misses`, written only when > 0; hold removes one,
    Undo works). `SessionGame.shooting(for:)` = made (the basket log's count
    for that scorer, else points ÷ basket value) over made + misses, nil in
    a game that only counts makes. Shown as "FG 3/7 · 43%" leading the live
    stat line (`live.shooting`) and under the name in the recap's box score
    (`recap.shooting`). NOTHING ELSE READS A MISS: points, production,
    levels, evidence and the dashboard are unchanged (a miss does make a
    stat line, so the player counts as having played — they did). Not yet:
    a percentage on the profile / dashboard, or 2- v 3-point attempts.
  · BENCH — Each team's · Common (`setup.bench`, `game.commonBench`). COMMON:
    teams show starter slots only; a "Common bench" card (`setup.bench`,
    drop target "bench", players `setup.bench.player`) holds everyone
    waiting; "Move to the bench" / "To the bench" in a player's options; a
    full team's extra goes to the bench; Balance teams puts each team's
    players past its starters there; switching the chip gathers the teams'
    benches or deals the common one back out in turn. Stored as
    `SessionGame.commonBench` (ids on no team; nil = each team's own bench
    in its playerIds, as before) and carried to the Next Game. LIVE: every
    panel's bench strip shows the common bench; a sub takes the replaced
    player's place on THAT team and the replaced player goes to the common
    bench, remembered in `benchTeams` (player → the team they played for) so
    `participants` still counts them. A Game Day's own game keeps the team's
    bench.
  · THE PAGE WOULD NOT SCROLL: every drop target's on-screen frame, the
    visible rect, the scroll frame and the scrollable height were @State —
    they change on every frame of a scroll, and each change redrew the whole
    page (every slot, photo and, since 26 Nov, every team octagon) several
    times a frame. They live in `CarryGeometry`, a plain object the page
    holds; nothing drawn reads them. Also: a hold must now stay within 6 pt
    for 0.35 s to lift a player (was 10 pt, 0.3 s) — a finger that moves is
    scrolling. NOT REPRODUCED before the fix (the iPad mini simulator was in
    use by another session), and not seen scrolling after it; the cause is
    read from the code.
  Tests: DataLogicAuditTests (misses, the common bench's participants). Not
  looked at on screen: the two chips, the MISS button, the common bench card
  or its live strip. LiveGameBenchUITests is an iPad test (it expects both
  teams' panels) and fails on a phone simulator.
  THE LEADERBOARD + ONE ANALYTICS WINDOW (29 Nov 2026, Luther: "a stats
  leader page … keep the game records and under set a leaderboard with games
  played, minutes played, points, rebounds, assists, steals, blocks, field
  goal percentage. The rest of the data is analytics that should go at the
  bottom of the page in one well designed window that is giving smart
  context"). The Games tab is now ONE column on every width (≤ 1100 pt on a
  wide page): the game records → GameLeaderboardView (`games.leaderboard`) →
  the ANALYTICS window (`games.analytics`). The summary-beside-the-games
  layout is gone. LEADERBOARD (Services/GameLeaderboard.swift, pure): a row a
  PARTICIPANT of a played game (skipped classes out, staff coaches out) —
  GP · MIN · PTS · REB · AST · STL · BLK · FG%; tap a column to sort
  (`games.leaderboard.sort.<col>`, remembered `games.leaderboard.sort`),
  Per game | Totals (`games.leaderboard.mode`, `games.leaderboard.perGame`),
  This session | Program (`games.leaderboard.scope`, starts on this session
  when it has games), top 8 then "Show all". MINUTES ARE NOT TIMED: each
  player is credited the length (`durationMinutes`) of every game they took
  part in — the footer says so. FG% only from games that count misses
  (`tracksShots`): made / made + misses; none → "—" and a footer line saying
  to set Shots to Makes + misses. A column's leader is amber only when
  someone is behind (no leader in a tie for all, or a column of zeros);
  zeros are dim. ANALYTICS WINDOW: one glass card holding the dashboard
  (story, the numbers, or Detailed — the coach's style) and Game Insights;
  env `analyticsWindow` turns their panes into quiet inset blocks
  (`.analyticsPane(radius:)`) and the dashboard's header reads ANALYTICS with
  the sliders button. Tests: GameLeaderboardTests. Seen on the iPad mini
  simulator (demo store, 3 players · 2 games); NOT seen on a phone (the
  numbers scroll beside the fixed names there) or with FG% data.
  COURT TIME, PLUS-MINUS, ANALYTICS REWRITTEN, LEVEL (29 Nov 2026, later;
  Luther: rows "open the player's quick peep"; "MIN … how long the player is
  on the court while the in-game clock is running"; "rewrite analytics from
  the ground up to be strictly useful and insightful. no noise"; "see if the
  above is taken into account when suggesting a player's level").
  · COURT TIME: `SessionGame.secondsOnCourt` and `plusMinus` ([UUID: Int],
    games JSON, optional — older games have none). The live screen
    (LiveGameScoringView) adds a second to every `floorPlayers` (each team on
    court's first `starters`) on each tick of the RUNNING clock, written
    every 15 s and whenever the clock stops, the round ends, the next game
    starts or the screen goes (`flushCourtSeconds`); Reset clears both.
    PLUS-MINUS: `.onChange(of: game.teamScores)` once the game has started
    credits every change to the floor (+ for the scoring team, − for the
    others; Undo takes it back the same way); a round's reset is not read
    (`scoresResetting`). A completed round keeps its own. Leaderboard MIN =
    those minutes in TIMED games only ("—" with none; per game ÷ timed games).
  · ROWS OPEN THE QUICK PEEP (`games.leaderboard.row`); the Games tab hosts
    its own `.quickPeep` (the session page's sits on the Attend tab only).
  · ANALYTICS REWRITTEN: GameDashboardView, GameStory (+ its styles, order,
    customize sheet) and GameInsightsView are DELETED. Services/
    GameAnalytics.swift (pure) → at most FOUR findings, program-wide, each a
    checkable headline, the evidence, ONE action, players, basis + trust:
    rostered and not played (≥ 2 classes with games) · short court time
    (≥ 3 timed games, ≤ half the group's median minutes) · on-court +/- per
    10 min (≥ 30 timed minutes, ≥ 4 such players, ±3) — else whose teams win
    (GameImpact, ≥ 6 games) · rating v games (Re-evaluate opens the sliders)
    · one player ≥ 40 % of baskets · < 25 % of baskets off a pass · shoots a
    lot and misses / makes a lot and rarely shoots (games counting misses)
    · quiet players · training not / showing up · a pair that loses together.
    Nothing crosses a line → one sentence saying what more is needed.
    Views/Coaching/GameAnalyticsView.swift (`games.analytics`, findings
    `games.analytics.finding`, worked out off the draw). GameStatsReport.
    insights stays (tests) but nothing on screen reads it.
  · THE LEVEL: `SkillLevel.courtScale` — in a timed game production is read
    per FULL GAME on court (÷ their share of the running clock, floored at a
    quarter), so less court time is not held against a player; untimed games
    count as before. The level page says so. NOT taken into the level, on
    purpose: plus-minus (noisy with shuffled teams in small samples) and
    missed shots (only some games count them — it would punish the games
    that do).
  Tests: GameLeaderboardTests, GameAnalyticsTests, SessionWideLayoutUITests.
  testGamesTabIsRecordsThenLeaderboardThenAnalytics (iPad mini: order, a row
  opens the peep), GameStatsUITests. NOT seen: a live game being timed on a
  device, a finding from court time or plus-minus on real data.
  WHAT THE RESULTS SAY — THE DASHBOARD REWORKED (28 Nov 2026, Luther, on
  the games dashboard: "is this the best we can do in terms of insight? … a
  better use of collected in-game data, be it to understand the group or
  predict" → "build all 7, and rework the UI"). Services/GameImpact.swift
  (pure) reads RESULTS — every played game between exactly two teams of
  known players (`teamGames`; margin in BASKETS = points ÷ the game's basket
  value; a Game Day opponent without players, a Battle Royal, a 0–0 and a
  skipped class are left out):
  1. IMPACT: `ratings` — ridge regression (λ 0.25, 80 passes, deterministic)
     explaining each margin as (one side's average rating) − (the other's);
     `impact` = per player games, W–L, their teams' average margin and WORTH
     (rating ÷ their usual team size = baskets of margin a game they add).
     Named from 3 games; shown from 6 team games (`minimumGames`).
  2. PREDICTION: `predict(a:b:games:ratings:)` — nil under 6 games or when
     fewer than 60 % of the players have 3 games. Create Game shows "On past
     results: White favoured by about 1.5 baskets · from N games of this
     group" (`setup.prediction`, two filled teams; under half a basket = "too
     close to call"), and Balance teams adds the ratings to its cost
     (`TeamBalance.cost(results:)`, ×1.5 per two baskets) once 6 games exist.
  3. TRANSFER: `transfer(sessions:trained:)` — needs 4 sessions with games;
     the later half (≤ 3) are "since". For skills that took ≥ 18 % of the
     plan time of the classes since (PlanCoverage minutes): passing → share
     of baskets made off a pass (≥ 8 logged baskets each side), defense →
     steals + blocks a player-game, shooting / finishing → baskets a
     player-game (≥ 10 player-games); before → since, up / down at ±10 %.
  4. PAIRS: two players on the SAME team for ≥ 4 games — games, wins, their
     team's average margin; the dashboard names pairs at ±0.75 or beyond.
  5. RATING V GAMES: `mismatches` — a player's place in the group by the
     coach's rating against their place by the game number (shooting:
     baskets a game; passing: assists; defense: steals + blocks), half the
     group apart or more, ≥ 4 players compared, top 3.
  6. WATCH: one player making ≥ 40 % of all baskets (≥ 4 games, ≥ 15
     baskets, ≥ 5 players), and QUIET players — 3 games or more on the floor
     without a single stat.
  7. THRESHOLDS: a connection (passer → scorer) or a playmaker shows only
     from TWO; the "% of X's assisted baskets" line is gone; Game Insights'
     team trend needs 6 games each side (`minimumTrendGames`).
  GameDashboardView: tiles → WHAT THE RESULTS SAY ("From N games between two
  teams"; always the whole program): WHO MAKES THEIR TEAM WIN
  (`games.impact`, a diverging bar, top 3 + bottom 2 with Show all), PAIRS ON
  THE SAME TEAM (`games.pairs`), DID TRAINING SHOW UP (`games.transfer`),
  RATING AND GAMES DISAGREE (`games.mismatch`), WORTH WATCHING
  (`games.watch`); before 6 games a note says how many there are
  (`games.impact.waiting`) → HOW THEY SCORE: Off a pass or self-created,
  CONNECTIONS. The reading is worked out off the draw (`.task(id:)`).
  NOT POSSIBLE with what is recorded: shooting percentage in games (no
  misses), runs / who scores late (basket times are no longer kept),
  minutes, turnovers. Seen on the iPhone simulator with the gallery's
  made-up season (two athletes): tiles, impact, how they score,
  connections. NOT seen: pairs, transfer, mismatch, watch, the prediction
  line — on real data. Tests: GameImpactTests (8).
  WHO PLAYED A GAME (20 Nov 2026, Luther: "when a player participates but
  does not score or attain any stat, the app doesn't count the game"). A game
  counted only for players with a STAT LINE, and a line exists only once a
  stat is recorded — a player who played without one had no game, and a game
  with no stats counted for nobody. Now `SessionGame.participants` (player →
  team) = everyone with a line + the FLOOR of the teams that played (each
  team's first `starters`; everyone on a team set up before starters) +
  `subbedIds` (both players of every substitution made after the start —
  LiveTeamPanel.substitute; before the start it is only a lineup change).
  A bench player who never came on is not a participant. `played(game)`: a
  stat, or the game ran (in progress / paused / completed) — set up and never
  started does not count. GameStatsReport (games per player, playing time,
  leaders' per-game), playerGames (profile, card, grade — an empty line for a
  game without a stat), the recap's box score and the Quick Peep's last games
  read participants (`participantLines`). `withoutPlayers` also strips staff
  coaches from teams and subs. Tests: GameStatsReportTests (who played).
- THIRTEENTH sanctioned exception (October 2026, Luther's request): the
  roll-call photo band (AttendanceWatermarkOverlay, exported to Photos for
  WeChat). Same fields, one left edge: the count leads as present/expected
  ("7/10 到场", expected = AttendanceMath.expectedIds — the session's own
  roster, else program enrollment), then WHEN (weekday · date · time), then
  WHO/WHERE ("<coach>教练 · venue"), then the present names under a hairline.
  Text stays Chinese whatever the app language. HOOPWISE_SHOT=rollCallOverlay
  renders it over a stand-in photo.
  REVISED 19 Nov 2026 (Luther): NO TOTAL — the count is who is present alone
  ("7 到场"); WHEN is the moment the PHOTO WAS TAKEN (the attendance photo
  file's date, `PhotoCaptureManager.attendancePhotoTakenDate`; now if it
  cannot be read), not the session's start; ALWAYS CHINESE — the roll-call
  photo left Languages by Area, the coach's name is their Chinese name
  (profile, else their organization row, else the plain name), students by
  `primaryName(chinese: true)`.
- FOURTEENTH sanctioned exception (October 2026, Luther's request): ADDING an
  athlete opens the SAME page as editing one — `EditStudentView()` (create
  mode, a fresh unsaved record; `isNew`) — photo, name, Chinese name, the one
  School Grade menu, Parent/Guardian, Sharing. The old AddStudentView (date of
  birth / grade toggle, category/coach/program, physical stats, contract
  setup) is DELETED; enrolment happens on the program, contracts on the
  profile. A Chinese name alone is enough — the name becomes its pinyin. The
  profile's pencil also opens EditStudentView now. HOOPWISE_SHOT=addStudent;
  pinned by AddStudentUITests (Athletes → + → Add Student → Save).
- FIFTEENTH sanctioned exception (October 2026, Luther's design): the
  NOTIFICATION LOOK. (a) The Live Activity lock-screen card
  (SAMWidgets/SessionLiveActivityWidget.swift) is a deep gradient per moment
  (`ActivityCardStyle`: starting soon navy → blue → cyan bloom; live court
  green → navy → blue), "HOOPWISE · STARTING SOON / SESSION LIVE" in tracked
  caps, ONE huge countdown, "until <program> starts" / "remaining in
  <program>" bold, the class times bottom-right. The Dynamic Island takes the
  moment's accent. (b) Every standard notification is stamped through
  `NotificationCard.stamp` (Models/NotificationCard.swift — iOS, Mac and the
  extension): a KIND (upcoming / started / completed / reminder / nextCycle →
  category `HW_CARD_<KIND>`), a headline (= banner title) and a detail
  (= body). The collapsed banner is iOS's own and cannot be styled; PRESSING it
  shows the HoopwiseNotifications content extension (new target, bundle
  OKTO.SAMp.HoopwiseNotifications, embedded in the app): the kind's gradient,
  HOOPWISE caps, headline big, detail under it. The extension reads ONLY the
  stamped userInfo (falls back to title/body for older requests). New kinds
  need a case in Kind AND the category in HoopwiseNotifications/Info.plist.
  The "Class in 10 minutes" alert is ActivityKit's AlertConfiguration, not a
  UNNotification — only its words changed ("<program> · HH:mm").
  Pending "Session started" requests from before the design are replaced on
  the next 30s sync (their category is stale). Fixed with it: switching
  Session Reminders OFF used to removeAllPendingNotificationRequests — every
  reminder and the next-cycle reminder went with it; it now removes only its
  own "session-<id>" requests. DEBUG HOOPWISE_NOTIFY_DEMO=<kind> fires one
  stamped notification in 5 s; NotificationCardUITests (env-gated, recipe in
  its header) long-presses the banner found by its headline and attaches the
  expanded card, or pulls down Notification Center for the Live Activity.
  Verified on the simulator: four kinds expanded (upcoming, completed,
  reminder, nextCycle) and the starting-soon card; the extension needed
  ENABLE_DEBUG_DYLIB = NO — with Xcode's debug dylib the stub executable
  does not link UserNotificationsUI and the extension dies at launch
  ("Unable to find NSExtensionContextClass").
- SIXTEENTH sanctioned exception (October 2026, Luther's request): the
  session Games tab ends with GAME INSIGHTS — AT MOST THREE worded insights
  from the program's games (GameInsightsView; rules in
  GameStatsReport.insights, pure, both targets). It went card → sheet →
  unfolded record → curated: Luther found the full record "too much
  information", so do not add numbers back. Rules, each with a threshold so
  noise stays silent and a quiet program shows nothing: rostered players who
  have not played (≥ 2 sessions with games; first), else playing time 3×
  uneven (≥ 6 games); under 0.2 assists per basket (the plan engine's
  passing signal — "upcoming plans add passing"); this session's points per
  game a best (≥ 3 sessions); one player's points per game up ≥ 2 and ≥ 50 %
  over the last 3 sessions; the biggest team stat move ≥ 20 % (last 3
  sessions vs before; never the assist rate twice). The Top scorer / Most
  assists / Closest game chips were removed. Counting rules: a game counts
  once past setup with a stat line; sessions that did not happen are left
  out; baskets = points ÷ that game's basket value. Scope is the session's
  PROGRAM. HOOPWISE_SHOT=gameStats. Tests: GameStatsReportTests,
  GameStatsUITests.
- SEVENTEENTH sanctioned exception (October 2026, Luther's request): the
  athlete profile (StudentDetailView — the screen the Athletes list, widgets,
  dashboard and program roster open; StudentIntelligenceProfileView was never
  constructed) has NO measurements and NO league stats; the quick-stats Height
  became Games. Training Stats (Components/StudentLeagueStatsView.swift —
  the league views in it were deleted) is the one stats section and reads
  `GameStatsReport.player` / `playerGames`: played games (not only ones
  someone ended — it used to count `.completed` only, so an unfinished game
  vanished) in sessions that happened (skipped ones used to count), all five
  stats per game with totals, direction by the last 3 SESSIONS vs before (was
  two single games' points), recent games newest first with game number and
  W/L, bilingual. TrainingSessionStats.calculate (grade, radar, monthly card)
  and the profile card's trends read the same list, so no two surfaces
  disagree. HOOPWISE_SHOT=studentProfile / trainingStats.
- EIGHTEENTH sanctioned exception (October 2026, Luther's request): Profile →
  Notifications → "Add Sessions to Calendar" writes sessions into a
  "Hoopwise" calendar in Apple Calendar (Services/CalendarSync.swift, both
  targets; iOS only calls it). One-way, device setting (UserDefaults
  `calendarSync.enabled`), FULL calendar access (write-only cannot find and
  update its own events; NSCalendarsFullAccessUsageDescription). Window 7 days
  back to 60 ahead; sessions that did not happen are removed. IDENTITY IS THE
  EVENT URL hoopwise://session/<id> — no id table, so a reinstall or a second
  device seeing the same iCloud calendar updates the events instead of
  copying them, and copies/foreign events in that calendar are deleted
  (`plan`, pure, CalendarSyncTests). Runs debounced after every cache refresh
  (both refresh paths). The calendar goes in iCloud when the phone has it,
  else on the phone; switching off REMOVES the calendar. DEBUG
  HOOPWISE_CALENDAR_LOCAL=1 syncs into a phone-only "Hoopwise (test)" calendar
  (the simulators are on Luther's iCloud — never test without it), =remove
  deletes it; verified on the simulator: 18 sessions written, visible in
  Calendar, then removed.
- NINETEENTH sanctioned exception (November 2026, Luther: "take it as is"):
  Hub → PLAYS replaced League (FlightyLeagueView is no longer linked from the
  Hub). It is HoopWise Journal's Plays tab ported whole: library by category
  with thumbnails and search, play page (concept hero, when/idea, wrinkles,
  variations, source), step-by-step study with ▶ playback and legend, the
  step editor (move/cut/dribble/pass/screen/defender/ball/erase, undo/redo),
  new play / details / part sheets, delete with an undo toast, and the
  seven starter plays (Resources/StarterPlays.json, seeded once per device in
  the app language, "Add the starter plays again" in the ⋯ menu).
  Shared (both targets): Models/JournalPlays/ — three NEW SwiftData models
  JournalPlay → JournalPlayPart → JournalPlayStep (registered in the schema;
  RULE 7c–e APPLY: not yet in CloudKit Development until a normal Debug run,
  and Production needs the deploy Luther does by hand). Plays SYNC, which the
  Journal did not, so `removeDuplicateStarters` keeps the oldest copy of each
  starterKey (a reinstall seeds before iCloud returns the library).
  iOS views: Views/Plays/ (J-prefixed copies of the Journal's tokens and
  components — JSpacing, JPalette, JCard… — values unchanged). Every Journal
  type that clashed got a Journal prefix (Play, PlayStep, PlayDiagram,
  PlayCategory already exist here for the Mac court editor).
  STRINGS: the Journal localises by String Catalog + system language;
  Hoopwise has an in-app language and NO catalog, and adding zh-Hans to the
  bundle would change Locale.current app-wide. So Plays text goes through
  `jp(_:)` / `JText(_:)` (Models/JournalPlays/JournalPlayLocalization.swift)
  over JournalPlayStrings (generated from the Journal's catalog — regenerate,
  don't hand-edit). Starter play TEXT is written in the language active when
  it was seeded, as in the Journal. DEBUG: HOOPWISE_SHOT=plays (or =hub),
  HOOPWISE_PLAYS_OPEN=play|study|playback|legend|editor|details|newpart|
  newplay, HOOPWISE_PLAYS_PLAY=<starter key>, _PART, _STEP. Tests:
  SAMpTests/JournalPlays (the Journal's play tests, Swift Testing) and
  SAMpUITests/PlaysUITests (real taps: Hub → Plays → play → steps → editor
  → wrinkle; Coach and Organization open).
  TWO TRAPS FOUND ON THE FIRST PORT (it shipped inert):
  · A `.glassEffect` INSIDE a NavigationLink's label swallows every tap on
    iOS 26. All three Hub cards had it — League, Coach and Organization had
    never opened. Put the glass on the link itself.
  · The Journal's value links (`NavigationLink(value:)` +
    `navigationDestination(for:)`) do not resolve on a screen pushed by the
    Hub's `NavigationLink(destination:)`; the Plays screens use destination
    links. Simulator taps from the agent tool are unreliable on these
    cards (a system gesture claims them) — verify with XCUITest.
- TWENTIETH sanctioned exception (November 2026, Luther's request: drills
  where more than one player has a ball, and plays in the training plan).
  (a) SEVERAL BALLS: `JournalPlayDiagram.balls: [Int]` (one entry per ball);
  `ball` is now the first holder, computed. The JSON keeps writing `ball`
  beside `balls`, so an older build reads the first ball and a drawing it
  saved reads back as that one ball. The editor's Ball tool gives or takes a
  ball per player. Playback (`JournalPlayMath.frame`) moves each pass's
  PASSER'S ball (`ballIndex`; with one ball on the floor any pass moves it, as
  before); passes still fly one at a time. A second ball on one player sits on
  the other shoulder. (b) PLAYS IN THE PLAN: the session Plan tab has a PLAYS
  card under Skills (Views/Plays/SessionPlanPlays.swift — picker by category
  with search, tap opens the play, ⋯ moves/removes). Stored in
  `SessionCurriculum.plays` inside the curriculum JSON (no schema change; old
  plans decode with none; Generate Plan keeps them). JournalPlay has NO stored
  id and adding one is a schema change, so `SessionPlayRef` names a play by
  `starter:<key>` else `created:<ms since 1970>` (matched ±1 ms — CloudKit
  keeps dates to the millisecond) and keeps the name for a play since
  deleted. New Plays strings go in JournalPlayStringsAdded (the generated
  table stays untouched). Tests: JournalPlayBallsTests.
  (c) ONE TAP TO PLAY (Luther: the hero's ▶ opened a second screen where ▶
  then played — "redundant"): the play page's hero IS the step player
  (Views/Plays/JournalPlayStepPlayer.swift, shared with the step screen) —
  caption, Step N of M, diagram, ‹ ▶ ›, the step's text; Legend and the
  pencil (draw this step) are in the play page toolbar, ⋯ → Edit steps pushes
  the step screen for add/move/delete. An undrawn play keeps its Draw hero.
  A wrinkle or variation opens already playing. PlaysUITests pins it.
  The player's court FITS THE WINDOW: the page passes its visible height
  (`viewportHeight`, onGeometryChange) and the court's width is capped so its
  height + caption row + ‹ ▶ › + the floating tab bar (250 pt) fit — a wide
  Mac window used to push the half court off the bottom. Pinned by
  PlayEditorWorkspaceUITests.testPlayPageFitsAWideWindow (iPad landscape).
  (d) STRAIGHT OR CURVED LINES (Luther: lines drawn with a mouse or on a
  small screen came out wobbly — every hand shake became a bend, drawn as a
  curve). `Action.shape` (.straight / .curved; nil = drawn before, still
  curved through its points). The editor's Straight | Curved switch (cut,
  dribble, screen; `plays.lineShape`, device-local) shapes the stroke LIVE
  via `JournalPlayMath.shaped`: straight = one segment, a corner only where
  the hand turned > 1 m (≤ 2); curved = ≤ 2 bends, Catmull-Rom. Move tool:
  tap a line to toggle (`toggledShape` — curved gains a mid bend), drag a
  bend dot (`moving(bend:)`, hit `.actionBend`). Playback and touches follow
  the DRAWN path (`drawnPath`). Tests: JournalPlayShapeTests.
  (e) THE EDITOR WORKSPACE (Luther: "like Pixelmator Pro … most plays will be
  edited from here" — the Mac). Regular width only; the iPhone keeps the
  Journal layout. JournalPlayStepEditor = vertical TOOL RAIL (select | cut
  dribble pass screen | defender ball | erase; pointer icon; tooltips with
  keys) · the court as large as the window · INSPECTOR (This step: caption +
  notes; the tool: hint + Straight|Curved; the SELECTION). No shortcut list
  (Luther removed it); hovering a rail tool shows its NAME beside the rail at
  once (onHover overlay — a system tooltip waits and sits under the pointer).
  Move SELECTS (player: has a ball, erase their lines; defender: the one to
  read, delete; line: kind, shape, delete) — on the phone a tap still
  toggles a line's shape. Keys: V C D P S X B E (SwiftUI shortcuts), ⌘Z ⇧⌘Z,
  ⌘↩ Done; ⌫ Esc and arrows (⇧ = 0.5 m) go through JournalEditorKeys, a
  UIKit first-responder catcher: SwiftUI shortcuts NEVER fire for those keys
  on iPadOS/Catalyst (the system keeps them). All keys stand down while a
  text field is focused. Pointer hit radius is the circle (≥ 12 pt), not a
  finger's 22 pt. XCUITest cannot send Esc/⌫/Return on the simulator (only
  their modifiers arrive) — PlayEditorWorkspaceUITests (iPad) covers letters,
  selection, inspector, arrows, ⌘Z; it skips on a phone.
  (f) SHOTS (November 2026): ActionKind `.shot` — a solid RED line
  (JPalette.shot) from the shooter into the NEAREST RIM
  (`JournalCourtKind.baskets`: half (7.5, 1.575); full (26.425, 7.5) then
  (1.575, 7.5)); tool H, between Pass and Screen (phone grid now 5 + 4). A
  DRIBBLE whose end is within `basketReach` (1.4 m) of a rim is drawn red (a
  drive) — computed at render, never stored. `kind.movesPlayer` (cut, dribble,
  screen) / `kind.throwsBall` (pass, shot) replace every old `!= .pass` test.
  Playback: a shot flies like a late pass and its ball RESTS AT THE RIM for
  the rest of the step; next step it is out of play (`transfer` removes it).
  OLDER BUILDS cannot decode "shot": a step containing one reads as an empty
  drawing there (until they update). Tests: JournalPlayShotTests.
  ARROWHEADS (9 Nov 2026, Luther: a dribble's last tooth ran into the
  triangle's corner, and the Dribble icon read as an oblique stroke):
  `JournalPlayDiagramView.arrowFit` — the line is TRIMMED to end at the
  head's base and the head points the way the drawn curve ARRIVES over its
  own length (it used the last two raw points, which a curve does not head
  straight from). The zigzag has at least ~6 teeth on a short line (step =
  min(0.5 m, length ÷ 7)) and returns to the path for one straight tooth into
  the base — so the tool icon is a zigzag too.
  (g) SEVERAL STEPS PER EDITOR (Luther: edit more than one step without
  Done): JournalPlayStepEditor(step:court:) edits the step's whole PART. The
  title is a menu "Step N of M ▾" (all steps + Add a step); the workspace
  inspector starts with a STEPS list (thumbnails of the drafts, ‹ › with
  ⌘[ ⌘], Add a step). Each step keeps a DRAFT (drawing, caption, text, its
  own undo/redo) while you move between them; Done writes every draft in one
  save; Cancel discards them all AND deletes steps added in the editor. An
  added step starts from the current step's DRAFT end. DELETE STEP (trash in
  the Steps row, and the title menu; asks first; never the last step): a step
  added in this editor goes at once, a saved one is hidden and only deleted
  on Done — Cancel brings it back. The Screen icon is
  upright — a T. PlayEditorWorkspaceUITests.testMovingBetweenSteps (iPad).
  (h) PLAYBACK FOLLOWS THE DRAWING + HAND-OFF (12 November 2026, Luther:
  "the logic behind what happens first is inconsistent … the ball travels
  first and reappears on the target before he got there" — Getafe Wave's
  outlet). Playback was phased (passes drawn before their passer's cut,
  then every move, then the other passes); a pass the editor drew to a
  cutter's END flew before the cutter moved and the ball jumped back to
  them. `JournalPlayMath.schedule` is now a TIMELINE in drawing order, each
  action as soon as it can: a move when its player is free (a dribble also
  needs the ball); a pass when the passer is free and holds the ball — to a
  teammate who moved EARLIER in the drawing it is a LEAD PASS landing as
  they arrive; the passer moves on 0.35 beat after letting go; a receiver
  waits for the catch before a move drawn after it. Independent balls fly
  at once. frame / playBeats / ballsAfter read it. ActionKind `.handoff`
  (tool F, after Pass), 0.6 beat, `hasReceiver` like a pass (snaps, follows
  moved players, removed with the receiver). DRIBBLE HAND-OFF (same day,
  Luther, reference image "#"): the one tool does both — drawn to a teammate
  from more than `handoffGap` (1.9 m) + 0.3 away it adds a DRIBBLE along the
  stroke (straight/curved switch applies) ending 1.9 m short of him, then
  the hand-off (`addingHandoff`); closer, a plain hand-off. Drawn as two
  bars struck through by one ("ǂ" turned along the line) next to the receiver (`handoffMark` 0.62 m), with a line from the giver
  when they stand apart. Connector "handoff" {"to"} adds the dribble the
  same way. Older builds cannot decode "handoff" (the step
  reads empty there, as with shots). Tests: JournalPlayMathTests (outlet,
  catch-and-go, hand-off), JournalPlayBallsTests.
  (i) AUTO DEFENSE (12 November 2026, Luther: "assign a defender to an
  offensive player … the defender follows him in a natural way … awareness
  of screens"; decided: calculated with nudging, matched by NEAREST player,
  SWITCH EVERYTHING, a choice of man / 2-3 / 3-2). Models/JournalPlays/
  JournalPlayDefense.swift. Per step, inside the diagram JSON (no schema
  change): `defenseMode` (.man / .zone23 / .zone32, written only when set)
  and per defender `guards` + `nudge` (optionals — older builds keep the
  defenders at `at`, which is always the calculated start spot). Spots are
  WORKED OUT: man = ball–you–man (1.5 m off the ball toward the rim; off
  the ball sagging toward rim and ball line with distance — continuous, so
  closeouts happen); nudge added on top. DEEPER (same day, Luther: "for
  zone the defense only reacts to the ball … make it really good"): ZONE =
  AREAS — five anchors shift with the ball; every attacker within 9.5 m of
  the rim belongs to the nearest anchor's area (cutters are handed on);
  ball in your area → guard it; one attacker → shade him 60 % (between him
  and the rim, leaning to the ball); two → the one nearer the rim, 45 %;
  none → sink toward ball and paint; the ball outside every area → the
  nearest shows (all the way inside the arc, 40 % beyond); someone always
  within 2.5 m of the front of the rim. MAN TEAM RULES (`manTeamSpots`):
  POST — a man within ~3.8 m of the rim is played three-quarters on the
  ball side; HELP — as the ball gets within 5.5 m of the rim the defender
  nearest the driving line whose man is ≥ 4 m away steps in 1.4 m in front
  of the ball. No defender stands within 1 m of an attacker (`clearOf`). SWITCH: a move
  drawn after a screen passing within `screenReach` (1.5 m) of its spot
  uses it — the two defenders swap men as he goes by, carried to later
  steps (`carriedDefense`, in startOfNextStep). Playback: PlayFrame.defense,
  each spot averaged over the last `reactionBeats` (0.35) so defenders
  follow, and a switch slides. THE TIMELINE also gained: a move using a
  teammate's screen (drawn after it, passing it) leaves 0.4 beat before
  the screen is set — before, the user and the screener moved together.
  Editor: "Defense: By hand · Man · 2-3 · 3-2" — ALWAYS in the workspace
  inspector (under This step, with a line saying what the mode does; it hid
  under the Defender tool and Luther took a By-hand play for a broken zone),
  under the Defender tool on the phone; applied to every step of the part from the first (re-matched);
  `.onChange(of: diagram)` re-places after every edit; dragging or arrow-
  nudging a defender sets his nudge. Defenders show the man's number small
  beside the X. Connector: step "defense_mode" (man | 2-3 | 3-2 | off);
  get_play returns it and "guards". DEBUG HOOPWISE_PLAYS_DEFENSE=man|zone23|
  zone32 (with HOOPWISE_PLAYS_OPEN=editor). Tests: JournalPlayDefenseTests.
  REBUILT (20 Nov 2026, Luther: "a thorough and accurate check … man to man,
  2-3, 3-2 … NBA level of understanding … its own expandable place … explore
  rotations, switches — only if reliable"). JournalPlayDefense.swift now:
  MAN = the shell drill — on the ball an arm's length (1.1 m, looser beyond
  8.5 m), "No middle" shading off the middle third; ONE PASS AWAY gap (a
  third to the ball + a step to the rim) or deny (in the lane); TWO PASSES
  AWAY on the SPLIT LINE between ball depth and his man's (low man in front
  of the rim) — blended by `helpSideness`, never a jump; the POST 3/4 high
  with the ball above the FT line extended, fronted below it (ball side
  only); HELP from penetration (inside the FT line, full at 2.8 m), never
  off the strong-side corner, with a ROTATION (the free defender nearest the
  helper's man splits the two). SCREENS (`DefenseScheme.screens`): switch /
  drop / hedge / trap / chase on BALL screens (user = the holder), off-ball
  screens switch only under Switch (else chased); hedge and trap make the
  low man TAG the roller and the next man split. `screenUses` +
  `activeScreens` time the coverage (builds as the screen is set, fades a
  beat after use); `switches` only under Switch. ZONES = SLIDE CHARTS (top,
  deep, high post, wing, corner, low post, mirrored; 2-3 GL GR FL FR C, 3-2
  P WL WR BL BR) blended by Gaussian weight of the ball's distance (σ 1.3,
  relative — never all zero), the on-ball duty shared the same way, off-ball
  shading of the attacker in the area (≤ 4 m, 40 %), the rim always covered.
  `DefenseScheme` (onBall, offBall, screens, helpRotate) rides in each
  step's JSON as `defenseScheme`, only when not standard; `applyingScheme`
  changes it on every step keeping guards and nudges. UI: the board (and
  drill drawings) have a DEFENSE DOCK between Step and the play bar
  (`plays.editor.defenseDock`, "Man · Drop" / "2-3"), opening upward into
  the controls (mode, then for man: On the ball, One pass away, Ball
  screens, Help and rotate, and a line saying what the coverage does); it
  left the steps popover. The play editor's inspector and the phone's
  Defender tool show the same controls. The connector still sets only
  defense_mode. Tests: JournalPlayDefensePrinciplesTests (each principle,
  coverages, slide charts, smooth swing), BoardDefenseUITests.
  INBOUNDS AND THE FORMAT (22 Nov 2026, Luther, markup on a 3v3 BLOB: "the
  defense engine must understand when defending 1v1 to 5v5, out of bound or
  live — maybe this can be selected"). The live rules assumed the ball in
  FRONT of the rim: with the inbounder behind the baseline the ball's depth
  went negative, the help-side spot collapsed onto the rim (X1 under the
  basket), the post rule fronted toward the baseline, and a ball 2 m from
  the rim read as PENETRATION, pulling a helper. Now `DefenseScheme`
  .situation Auto (inbound when the BALL is beyond a line by 0.15 m —
  `outOfBounds`; half: y < 0 baseline, x < 0 / > 15 side; full: x > 28 the
  attacked baseline, else side) · Live (never) · Inbound (always — the
  holder's `nearestLine`), and .inbounder Pressure the pass (0.8 m inside
  the line opposite the passer, shaded toward the rim) · Protect the rim
  (free safety in front of the rim; at the ball-side elbow on a sideline) —
  both in the step JSON, tolerant, default Auto / Pressure. BASELINE:
  `baselineInboundSpot` — basket-side and ball-side of his man (Deny: in
  the lane of the direct pass in), perimeter men (> 5.8 m from the rim)
  sag into the paint; SIDELINE: the live rules with the men within 7.6 m
  of the ball denied; NO DRIVE HELP while the ball is out (`manTeamSpots`
  inbound). Once the ball is in, the live rules take over by themselves
  (detection follows the ball, also mid-pass). FORMAT: `format` "3v3"
  (attackers v defenders); zones need five attackers (`zonesFit`) — with
  fewer the picker has no 2-3 / 3-2 and says "Zones need five attackers"
  (kept while a zone is on, to turn it off). Dock: "3v3 · Man · Switch",
  falling back to "Man · Switch" when the bar is narrow (ViewThatFits — the
  mini wrapped it on three lines), an inbound shows as the arrow-to-line
  icon (and "Inbound" in the accessibility label); Situation and
  Inbounder's defender rows + a line saying what the coverage does. DEBUG
  HOOPWISE_BOARD_DEMO=blob|blobRim|slob opens the board on a 3v3 inbound
  (with HOOPWISE_SHOT=coachBoard). Tests: JournalPlayInboundDefenseTests,
  BoardDefenseUITests.testAnInboundIsReadAndZonesNeedFive.
- TWENTY-FIRST sanctioned exception (8 November 2026, Luther's request):
  on a PRIVATE session (SessionPrivacy), the session page's Add Athlete adds
  to THAT SESSION ONLY — `addStudentsToSessionOnly` (roster = who was
  expected + them, then present through setStudentAttendanceStates, so each
  is charged from their OWN private bundle). It used to enrol them in the
  program (the group-class behaviour, unchanged for group sessions), which
  put 大波 on Starbucks dude's private program: expected, and inferred
  absent, at every later lesson there. Private wording: "Add someone to this
  session only" / banner "This Session Only"; the picker offers anyone not
  already expected. PrivateAddToSessionTests (charge, roster, program
  untouched, later lessons). HOOPWISE_SHOT=privateSession; its UI test skips
  when the demo store has no private program (the iPhone one has none).
  SAME DAY, the session page's ROSTER ROWS: `enrolledStudents` (rows, the
  Expected stat, games, plan, All Present) read the PROGRAM's enrolment, not
  `AttendanceMath.expectedIds` — after 大波 left Starbucks dude's program, that
  session (roster: both, both present) counted 2 and listed 1. It is now
  expectedIds ∪ everyone marked, so a marked athlete never vanishes.
  (AttendanceSwipeUITests.testQuickPeepFromSessionOffersEdit fails on the
  previous commit too — pre-existing, not from this; the iPhone 17 Pro sim's
  demo store has no program sessions, so run attendance UI tests on the
  Pro Max sim.)
- TWENTY-THIRD sanctioned exception (9 November 2026, Luther's request,
  iPhone + iPad + Mac): the drills page (DrillsLibraryView). (a) No gaps:
  age chips, the block segments and the type chips are ONE compact filter
  row block (`filterSection`) with `.listSectionSpacing(.compact)` — they
  were three List sections with a section gap between each. (b) SEARCH IS
  THE WHOLE LIBRARY ("Search all drills"): while text is typed the filters
  step aside and results come from every age and block, every typed word
  anywhere in name / Chinese name / how it runs / instructions
  (`DrillFinder.typedMatch`), grouped Personal, then by age (rows say block ·
  type), then rule options. Browsing lists no longer filter by the search.
  The Mac's Return → Claude section still sits above. DEBUG
  HOOPWISE_LIBRARY_SEARCH=<text> opens with a search typed. Pinned by
  ActivityLibraryUITests.testSearchCoversTheWholeLibrary.
- APPLE PENCIL IN THE PLAY EDITOR (15 November 2026, Luther: "add pencil
  support for iPad, focus here is how to take advantage of it in the play
  editor"). The court's input is no longer a SwiftUI DragGesture (it cannot
  tell a Pencil from a finger): Views/Plays/CourtInputLayer.swift, a UIKit
  view that tracks ONE touch and says whether it is the Pencil (precise
  location). The editor's begin/update/finish rules are unchanged
  (`handle(_:size:)`, `cancelDrag`). What the Pencil adds:
  · PENCIL DRAWS, FINGER MOVES: once a Pencil touches the court, the Pencil
    uses the tool and a finger is Move (pick up, drag, select) whatever the
    tool — no switching to Move between strokes (`gestureTool`; AppStorage
    `plays.pencilDraws`, on; an "Apple Pencil" inspector section appears
    once one is seen). A Pencil landing while a finger is down takes over;
    fingers while the Pencil draws are ignored (a resting hand).
  · HOVER (Pencil hover on supported iPads, and the Mac pointer): a ring on
    what the stroke would use — the player a line starts from (dashed), or
    what Move / Erase / Ball / Defender would hit.
  · DOUBLE-TAP / SQUEEZE (UIPencilInteraction, not on Catalyst) follow the
    system Pencil setting: switch to Erase and back, the previous tool, or a
    tool palette (glass capsule of the tools) at the tip.
  · Two-finger tap = undo, three-finger tap = redo (a second finger cancels
    the first finger's gesture first, so a tap tool adds nothing).
  Mouse / trackpad on the Mac arrive as ordinary touches — unchanged.
  MARK-UP ON THE PLAY PAGE (16 Nov 2026, Luther: "using the Apple Pencil
  here should annotate"): JournalPlayStepPlayer (play page, step screen,
  drill drawings) lays Views/Plays/PlayInkLayer.swift over each step — a
  PencilKit canvas, `.pencilOnly`, red pen, Pencil double-tap / squeeze =
  eraser. A telestrator: ink belongs to its step while the page is open,
  NEVER saved; "Clear ink" appears on the court once a step has ink. The
  scroll views around it pan with fingers only (`PlayInkCanvas`), so the
  Pencil draws instead of paging and a finger still swipes steps
  (PlaysUITests.testFingerSwipeStillPagesUnderTheInkLayer).
  SCRIBBLE (16 Nov 2026, Luther: "the iPad would interpret what has been
  drawn … and have the player involved move or pass"; decided: move after
  the Pencil rests 2 s, SWAP the ink for the clean line, dribbles too).
  iPad only (not the Mac): a "Scribble" switch at the court's top left. The
  court shows the step's formation (its own lines hidden); 2 s after the
  last stroke the new strokes go through Models/JournalPlays/
  JournalPlayScribble.swift (pure, court metres, drawing order): a line
  must START ON A PLAYER (`lineStart`, 1.4 m) or it stays red ink; ≥ 3
  short collinear strokes = dashes = PASS to the teammate nearest the end;
  a zigzag (≥ 4 swings over 0.12 m around its running average) = DRIBBLE
  along the middle; a short stroke ACROSS the end = SCREEN; a V (separate
  strokes, or the line doubling back at its tip — trimmed) or nothing =
  CUT. Actions are built with the editor's `adding` (curved), so they play
  exactly like drawn ones. Each reading is a BATCH starting where the last
  left everyone (`startOfNextStep`); the read strokes leave the ink, the
  clean lines show 0.6 s, then the players move. ▶ replays every batch;
  "Reset ink" clears ink and batches. Never saved. DEBUG
  HOOPWISE_PLAYS_SCRIBBLE=1 | ink | demo (draws a cut + a dashed pass as
  Pencil strokes; demo reads them) with HOOPWISE_SHOT=plays
  HOOPWISE_PLAYS_OPEN=play. Tests: JournalPlayScribbleTests. Real Pencil
  handwriting needs the iPad — thresholds may want tuning.
  Verified on the iPad Air 13 simulator: a finger-drawn cut, two-finger
  undo; PlayEditorWorkspaceUITests, PlaysUITests, PlayDefenseUITests pass.
  Pencil touches, hover, double-tap and squeeze cannot be simulated — they
  need a real iPad.
- DRILLS PAGE FILTERS REDONE (16 November 2026, Luther: "I still need to
  know which are ball handling, passing or shooting … then optionally if I
  need to go by age group"; age must be removable; "a way to order drills by
  different criteria"; all platforms). DrillsLibraryView: SKILL CHIPS first
  (All skills + the octagon's eight DrillAttributes; a skill keeps drills
  scoring ≥ 2 — worked/main — with ●●○ dots on each row); then a row of
  removable FILTER PILLS (menu + ✕): Age (`library.ageFilter`, "" = any —
  the old required `library.age` is no longer read), Block, Type (types left
  by the other filters, with counts; Rule options), Source (All / Library /
  Personal — "Personal" is no longer an age chip; personal drills have no age
  or block so those filters drop them), and SORT (`DrillSort`: Suggested =
  library order or, with a skill, strongest first · Name · Age (sections per
  age when no age is set) · Duration); "Clear all". The page opens on every
  drill. The plan picker keeps its own keys (`planPicker.age/.skill/.sort`),
  starts on the program's age and the section's block (both removable), and
  "Find drills" for a neglected axis now just selects that skill (any block)
  — strongOnSection is gone. TRAP for UI tests: a `-key value` launch
  argument PINS that default (the argument domain wins over the app's
  writes) — testSkillFilterWithOptionalAge relaunches without them. Tests:
  ActivityLibraryUITests.
- DRILL VISUALS ARE DRAWN IN THE PLAYS EDITOR (9 November 2026, Luther's
  request: "the same editor that's in plays … remove the popup"). The drill
  page's "Add a visual" (and the carousel's + tile) opens
  JournalPlayStepEditor(drawing:onSave:) directly; the Add Visual menu
  (photo / camera / video / YouTube / Instagram / PencilKit sketch —
  DrillMediaPicker.swift) is DELETED. Existing photos, videos and links still
  show and open in the viewer; a legacy PencilKit diagram still edits in
  CourtDiagramEditor. The editor now keeps its steps as VALUES (pages) and
  writes the store only on Done — for a play it inserts/deletes/reorders the
  part's JournalPlayStep records there (Cancel has nothing to undo). DRILL
  MODE adds a Player tool (key O; any number of players, numbered past the
  highest; Erase / ⌫ removes one with its lines, passes to them and ball —
  `JournalPlayMath.removing(player:)`) and a Cone tool (key K;
  `JournalPlayDiagram.cones`, written only when non-empty so plays' JSON is
  unchanged; hit/move/erase/nudge like a defender). Plays keep their five and
  get neither tool. Storage (no schema change): a `.courtDiagram` DrillMedia
  whose strokesPath holds `DrillDrawing` JSON (Models/DrillDrawing.swift;
  `<id>.drawing.json`) beside a JPEG of step 1 (DrillDrawingMedia) that the
  carousel, viewer and bundles show; told from a .pkdrawing by CONTENT, since
  a bundle import names every strokes file .pkdrawing. DRAWINGS SYNC (9 Nov
  2026, Luther: "visible on all devices"): drill media FILES never reach
  CloudKit, so the drawing also rides in its synced SDDrillMedia row —
  `DrillDrawing.syncPayload` ("hoopwise-drawing:" + base64 JSON, ≤ 400 KB) in
  the `remoteURL` column a court diagram never used (no schema change).
  `DrillDrawingMedia.drawing(for:)` reads the payload first;
  `syncDrillDrawings` (both refresh paths) stamps the payload on drawings
  made before (on the device holding the file) and, on a receiving device,
  writes the drawing + JPEG + thumbnail to the row's paths
  (`restoreFiles`, also when an edit elsewhere made the file stale).
  `deduplicateDrills` now MOVES the visuals of a deleted duplicate to the
  survivor — library drills are seeded on every device, and a drawing on the
  losing copy used to go with it. Photos and videos still do not sync.
  Tests: DrillDrawingSyncTests. DRAWINGS PLAY WHERE THEY ARE READ (Luther: a
  three-step drawing showed only step 1): JournalPlayStepPlayer takes value
  steps too (`init(drawing:)`), the drill page shows each drawing as that
  player (DrillDrawingCard: caption, Step N of M, ‹ ▶ ›, Edit, ⋯ Delete) with
  photos/videos left in the carousel, the full-screen viewer (session plan
  taps open it) plays a drawing instead of its JPEG, and a multi-step
  drawing's thumbnail says "3 steps". Refined the same day (Luther: two Edit
  buttons, and the viewer blacked out the window): the drill page header
  has "+ Add" and, with two or more visuals, "Reorder" — the drawing's own
  Edit is the only Edit; the session plan opens a drawing in a popup
  (DrillDrawingSheet: drill name, player, Done) and the full-screen viewer
  pages photos/videos only (`DrillDrawingMedia.viewerMedia`); drawing
  thumbnails are drawn LIVE from the drawing so they follow dark mode.
  BIGGER CONTROLS (16 Nov 2026, Luther: "these buttons are way too small and
  not easy to find"): + Add, Reorder and each drawing's Edit are glass
  capsules, body text, ≥ 44 pt (`visualControlLabel()`, DrillDrawingMedia.
  swift); the drawing's ⋯ is a 44 pt glass circle.
  HOOPWISE_SHOT=drillDrawing / drillDetail. Tests:
  DrillDrawingTests, DrillVisualUITests (demo store, cleans up after itself).
- DRAW WHILE CREATING + PHONE STEPS BAR (9 November 2026, Luther's
  request). (a) New Drill (AddDrillView) ends with a VISUAL section: "Draw
  on the court" opens the same editor (JournalPlayStepEditor(drawing:));
  the drawing plays in the form with Edit / Remove and is saved on Create as
  the drill's first visual (DrillDrawingMedia.save with the new drill's id).
  (b) The editor's title menu never showed on the iPhone (no room beside
  Cancel / undo / redo / Done), so steps could not be added, moved or
  deleted there. Compact width now has a STEPS BAR under the caption:
  ‹ "Step N of M ▾" › and "+ Add a step"; the menu lists every step, Add,
  MOVE EARLIER / LATER (new — `moveStep`, also in the workspace's Steps row)
  and Delete. The principal title menu is workspace-only, and the phone's
  title is empty (the bar says which step). On the iPhone a coach's own drill
  has no Delete (only quick-note drills do) — UI tests clean up through DEBUG
  HOOPWISE_DELETE_DRILLS_NAMED=<name> (demo store only). Pinned by
  DrillVisualUITests.testNewDrillCanBeDrawnWithStepsOrganisedOnThePhone.
- EDITOR INSPECTOR FOLLOWS THE WINDOW (9 November 2026, Luther: on the iPad
  mini and the Mac "Add a step" wrapped letter by letter, and the right
  column ate the court). The workspace measures itself: TALLER THAN WIDE
  (iPad mini upright, a narrow Mac window) puts the inspector UNDER the court
  (`bottomInspector`, ≤ 300 pt / 36 %): Steps as a row of small drawings with
  ‹ › ⇅ 🗑 + "Add a step" on one line, then This step | the tool and the
  selection side by side; wider keeps the 290 pt column. The layout does not
  switch while a text field is focused (`inspectorBelow`) — the on-screen
  keyboard makes an upright window wider than tall and the switch took the
  caption field and its focus away. Step controls are icon buttons, Add a
  step its own prominent button. Pinned by
  PlayEditorWorkspaceUITests.testInspectorFollowsTheWindowShape (iPad mini).
- DRILL PAGE HERO (14 November 2026, Luther: the header "is awkward … make
  the page more fitting to the app and designed with purpose"). The drill
  page's header is the session page's language: a rounded card in the
  drill's BLOCK colour (routine teal-blue, small games violet, compete
  orange-red, game green; a personal drill its category colour) over
  CardCourtBackground with the block's court (routine = test spots, small
  games = tactics board, compete = half court, game = full court), then
  "U10 · ROUTINE" (or "PERSONAL DRILL") caps, the name, the Chinese name,
  and glass pills: type, minutes, players (+ difficulty and visibility for
  a personal drill). A library drill's legacy category and difficulty are
  guesses and are NOT shown (the old banner said "Shooting · Intermediate"
  on a U10 lay-up routine). The rows under it that repeated age/block/
  type/minutes/players are gone; Source stays; a quick note keeps its
  completion count. NOTE: a gallery shot of the drill page in light
  appearance looks half dark — AppTheme follows the in-app theme, applied
  by MainTabView's preferredColorScheme, which a gallery shot bypasses.
- SEVERAL DRAWINGS ON ONE DRILL (9 November 2026, Luther: two drawings sat
  one under the other). DrillDrawingsView (DrillDrawingMedia.swift) lays a
  drill's drawings out SIDE BY SIDE (two columns) when the drawings area is
  ≥ 900 pt wide (a Mac window, iPad landscape), else ONE AT A TIME under a
  TOGGLE of their names (segmented ≤ 4, a menu beyond), the card's own title
  hidden there. A drawing's NAME is its media caption ("Corner shot",
  "Option: 1v2" — options/wrinkles of the drill), else "Drawing N"; ⋯ →
  Rename sets it (updateDrillMedia; captions sync). HOOPWISE_SHOT=
  drillDrawings (+ HOOPWISE_DRAWINGS_WIDE=1 lays it out 1000 pt wide).
- ORGANIZATION PAGE REDESIGNED (9 November 2026, Luther: "the weakest page
  of the app … it feels like it's not from the app", all platforms).
  OrganizationView was two cards of numbers, a segmented control (Coaches /
  Locations / Schools / Categories) and a card per row. Now: title
  "Organization" (it said "Coaching Staff"), a strip of four tiles (coaches,
  venues, schools, age categories — a tap scrolls to the section), then ONE
  inset-grouped List: Coaches (you first, head coaches next; avatar, Chinese
  name first in Chinese, role · programs), Venues, Schools, Age categories,
  each with its Add row (AGE CATEGORIES MOVED to the Hub, 2 Dec 2026 — see
  the Guide section), then Share & import (two rows; what leaves the
  device in the subtitle, private athletes in the footer). One `.searchable`
  filters every section. Wide windows read as a centred ≤ 860 pt column
  (contentMargins; ≥ 20 pt on the phone). Rows are Views/Hub/
  OrganizationRows.swift; the editors/profiles are unchanged. The old
  CoachesListSection / LocationsListSection / SchoolsListSection /
  CategoriesListSection and their row cards are deleted. HOOPWISE_SHOT=
  organization. Pinned by OrganizationUITests.
- YOUR ORGANIZATION (4 Dec 2026, Luther: "a place to add assets for the
  organisation … organisation name, logo (PNG that the app can reuse in other
  places like stat cards, posters etc) and other details"). The Organization
  page opens on a YOUR ORGANIZATION card (`organization.identity`, Views/Hub/
  OrganizationIdentityViews.swift) → OrganizationIdentitySheet: logo (Photos
  or Files; kept as a PNG, transparency kept, long side ≤ 1024 px, ≤ 300 KB —
  `OrganizationIdentity.preparedLogo`), name, Chinese name, short name,
  tagline, brand colour, address, city, phone, email, website, WeChat, notes.
  Models/OrganizationIdentity.swift. SYNCED WITH NO SCHEMA CHANGE: ONE
  SDDrillMedia row with a FIXED id (`OrganizationStore.recordId`) and no drill
  — identity JSON in `caption` ("hoopwise-org:" + base64), the PNG in
  `remoteURL` ("hoopwise-logo:" + base64); media rows are only read through
  their drill, so no screen (this build or older) lists it. THE writer
  `saveOrganization`; `loadOrganization` at launch and after every sync
  refresh fills `OrganizationStore` (static, read by off-screen renderers);
  two rows with the id (written on two devices before syncing) — the newest
  is read, a save updates all. `ProgramGuideStore.academyName` now reads the
  organization's name first (its setter renames the organization); the
  device-local name typed for the Parent Guide seeds it once
  (`legacyAcademyName`). THE LOGO stands beside that name wherever it is drawn
  (`.withAcademyLogo(height)` / `AcademyLogo`): the player card's back, the
  progress report and game sheet footers, the shot-chart share cards, the
  Guide sheets' footer, the 15 athlete / team post templates and the Mac
  sidebar. The brand colour is stored, not yet used by any design. Seen on
  the iPad mini simulator: the card and the editor. NOT seen: a logo on any
  card, poster or sheet. Tests: OrganizationIdentityTests.
- TODAY'S ATHLETES AS THE WIDGET'S CLUSTER (10 November 2026, Luther's
  request, all platforms): the Home card's right side was the hero's photo
  alone; it is now `TodaysRosterCluster` (Views/Dashboard/) — the Next Up
  widget's RosterClusterView brought into the app: the same 8 slots, three
  sizes and id-seeded jitter (never reshuffles), scaled ×1.3 compact / ×1.6
  regular. Hero = the big accent-ringed bubble, steady attenders
  (AttentionRules.steadyPercent over ≥ attendanceMinSessions) the small
  ones, everyone else between; each bubble opens that athlete, "+N" the
  list. The left side (name — now shrinks before truncating — reason chip,
  grade, focus) still opens the hero. The "See all N players" bar lost its
  duplicate mini photos. Pinned by TodaysAthletesUITests.
- COACHES ON A SCRIMMAGE / GAME PREP (10 November 2026, Luther: "add
  coaches from organization to a scrimmage session or game prep … they'd
  appear as coaches alongside other students"). `SessionType.
  takesCoachesAsPlayers` (scrimmage, gamePrep). `SessionCurriculum.coachIds`
  (inside the curriculum JSON — no schema change; older plans decode with
  none). The session page's Add Athlete sheet lists active organization
  coaches FIRST under "Coaches" with a Coach tag (AthletePickerSheet
  `coaches:`) — only on those two types; a program-less scrimmage shows the
  button for coaches alone. Added coaches are rows under the athlete roster
  (photo, names, Coach tag, ⋯ Remove from session) with NO attendance mark:
  never charged, never expected, never inferred absent. Games: they join
  the team pool (`SessionGamesTabView.guestPlayers`, as display-only
  `StaffCoach.asGuestPlayer` Student values — never saved) and are scored
  like anyone, but every staff coach's lines are stripped from the Games
  tab's report and insights (`GameStatsReport.withoutPlayers` /
  `make(excluding:)`); athlete profiles read only their own lines anyway.
  HOOPWISE_SHOT=scrimmageSession (+ HOOPWISE_SCRIMMAGE_RESET=1 puts the
  demo session back). Tests: SessionCoachesTests, SessionCoachesUITests.
- COACH PROFILE + FORM REDESIGNED (10 November 2026, Luther: "very messy …
  make it look better and intentional … game stats, last attended practice,
  position when playing 5v5, tendencies"). Views/Hub/CoachProfileViews.swift
  replaces the old CoachProfileDetailView / AddEditCoachView (deleted from
  OrganizationView.swift; ReassignProgramSheet stays there). PROFILE: header
  (photo, names Chinese-first in Chinese, role / position / You / Inactive
  tags), four tiles when they have games (Games, PTS · REB · AST per game),
  On the floor (position, tendency chips, last played, W–L), Recent games
  (5), Coaching (programs, age groups, specialties), Contact (tap to call /
  mail), Notes. A coach's games = scrimmage / game prep sessions they played
  in (`DataManager.sessionsPlayed(byCoach:)` → GameStatsReport.player).
  FORM: a native Form editing a DRAFT of the stored coach (photo via
  PhotosPicker, names, contact, role / access / active with the access
  description as footer, On the floor: position segmented — PG SG SF PF C —
  and tendency chips, Coaching: age-group chips + specialties, programs with
  Reassign, notes, Delete). FIXED: the old form rebuilt the record and
  ERASED the coach's photo on every save, and `updateStaffCoach` never wrote
  accessLevel. PLAYER DATA (Models/CoachPlayerProfile.swift, no schema
  change): `playerPosition` / `playerTendencies` are tagged entries
  ("player.position:pg", "player.tendency:shooter") in the synced
  `specializations`; `coachingSpecializations` is the list without them —
  what every screen shows, and what the profile→staff sync writes (it used to
  overwrite the whole list). Tendencies: shooter, high IQ, rebounder,
  all-around, defender, playmaker, slasher. TRAP: a `Label` inside a Form row
  rendered icon-only as a tall pill in a FlowLayout — chips use an explicit
  HStack. HOOPWISE_SHOT=coachProfile / coachEdit. Tests:
  CoachPlayerProfileTests, CoachProfileUITests.
- HUB → TEAMS (10 November 2026, Luther: "teams I coach … the athletes in
  it and their profiles … the plays we practice and run — base offense,
  BLOB, SLOB, transition, against zone, defense philosophy and schemes").
  A team is the EXISTING SDTeam record (the retired League's: name, short
  name, colour, coach, home venue, `playerIds`) — the roster holds athlete
  AND organization-coach ids (TeamRoster resolves both). SCHEMA CHANGE,
  APPROVED by Luther the same day: SDTeam gained `playbookData: Data?`
  (optional, additive) — Team.playbook ⇄ TeamPlaybook JSON (Models/
  TeamPlaybook.swift): sections base offense, transition, against zone,
  BLOB, SLOB, press break, defense, other — each plays (SessionPlayRef, as
  session plans) + notes; an emptied section is not stored. It RIDES THE
  PENDING Dev→Production deploy (rule 7d/7e) — debug builds write it to
  Development today. Views/Hub/TeamsViews.swift: TeamsScreen (list, + New
  Team, empty state), TeamDetailView (badge header; Roster — tap an athlete
  → StudentDetailView, a coach → CoachProfileDetailView, swipe to remove,
  Add Players = AthletePickerSheet with coaches; one section per playbook
  kind — plays with thumbnails open JournalPlayScreen, swipe/move, Add plays
  = SessionPlayPicker, notes saved 0.7 s after typing and on leaving),
  TeamEditorSheet (name, short name, colour swatches, home venue, head
  coach). Delete Team goes through deleteTeam (also removes that team's old
  League games). Hub card "Teams" between Plays and Coach | Organization.
  HOOPWISE_SHOT=teams. Tests: TeamPlaybookTests, TeamsUITests.
  STANDARDS + TEAM PRACTICE (10 November 2026, Luther: "break down the
  standards … what skill each player needs per position or action … assign
  skill workouts … the Team view should be blocks, meant to be
  contemplated"; then: "never billed but a record of their attendance …
  numbered roles, show on profile, one team set"). The team page
  (Views/Hub/TeamScreens.swift; TeamsViews.swift keeps TeamBadge +
  TeamEditorSheet) is BLOCKS: a colour hero with the roster cluster, FOCUS NOW
  (see below), Playbook tiles (filled sections + "Add a section"),
  Standards, Roster, Practices; two columns in regular width. ROSTER IS ONE
  BLOCK (11 Nov 2026, Luther: Workouts and Roster were redundant): each row
  = photo, name, Coach tag, the roles they play, drill count; the row opens
  the player's workout, ⋯ = View profile / Remove from team. A
  section's play opens PlayBreakdownView: the play's step player, then
  NUMBERED ROLES ("Break it down" takes the numbers of the play's step-1
  offense, else 1–5). A role (RoleEditorSheet) = a standard line, skills
  (the library's ActivityTypes minus warm-up/games/rules), drills
  (SkillDrillPicker: library drills tagged `type:<skill>` + personal),
  and who plays it (team roster). All in TeamPlaybook.breakdowns (keyed by
  SessionPlayRef.key) inside playbookData — no further schema change.
  `workout(for:)` = a player's drills over every role they play (a drill
  shared by two roles once, with both sources); `skillDemands` = skills by
  how many roles need them. SessionType gained `.teamPractice` (enum case
  in the stored raw string, no schema change): Add Session → Team Practice
  → "Which team?" (replaces the program step) creates through
  SessionCreation with group .unassigned (no program, no auto program),
  roster = the team's athletes, curriculum.teamId + coachIds = the team's
  coaches, title "<team> Practice", one series when recurring. NEVER
  BILLED: redeemPrivateAttendance skips `.teamPractice` and SessionPrivacy
  says not private. The session page OPENS ON PLAN for a team practice, with
  SessionTeamFocusCard on top (identity, objectives, workout-drill count,
  "Team" opens the team). The attendance RECORD (`teamPractices(of:)`):
  athlete profile → TeamPracticeRecordRow inside the Contracts card +
  TeamWorkoutProfileSection under it; coach profile → a Teams section.
  FOCUS → PLAN (11 Nov 2026, Luther: the identity/objectives block was
  "useless"; "a relationship between the team's composition and settings in
  the hub and the plan appearing in session"). `TeamPlaybook.focus` = the
  play keys practice works on now (in playbookData; identity/objectives stay
  in the JSON, no longer shown). Team page FOCUS NOW block: the focus plays
  (roles · drills, or "Not broken down yet"; tap → breakdown) + the skills
  they need; TeamFocusSheet picks them from the playbook. A team practice's
  Plan top is SessionTeamPlanCard (replaces the age · level · phase Generate
  Plan there): WORKING ON (focus plays, skills), "Build the plan from the
  team" (`practicePlan`: Skills = the focus plays' role drills once each in
  play order; Warm-up = ≤ 2 routine library drills of the needed skills,
  oldest age first; the plays added, existing ones kept; minutes 15 + half
  the rest; Rebuild asks first) and WHO DOES WHAT (each expected person's
  roles in the focus plays with the standard; "No role in these plays").
  COMPACT (13 Nov 2026, Luther: "how can this be compressed?"): one header
  row — badge, team name, "Working on: <plays>" as its subtitle, a small
  Build plan / Rebuild button (the wand alone on a phone) and Team; skills
  on one line; each person ONE line (role number, 24 pt photo, name, the
  standard), two columns in regular width with more than two people.
  Tests: TeamPlaybookTests (workout, demands, round trip, never billed,
  focus → plan),
  TeamsUITests (section → breakdown → role → workout on the team page).
- HOME: TEAM + PLAY CARDS (11 November 2026, Luther: "a Teams card — the
  team pinned on the home screen, bubbles of players and a couple of useful
  team stats … a card for a play I am working on or just finished; each card
  its own design, same language"). Views/Dashboard/HomeTeamPlayCards.swift.
  TEAM (right column on iPad, after Today's athletes): one per PINNED team —
  team page ⋯ → Pin to Home / Unpin (`HomePins`, device-local UserDefaults
  `home.pinnedTeams`). Glass card with a team-colour wash: badge, name,
  players, the roster cluster (≤ 34 % of the card), next practice and focus
  laid out like Today's athletes' performance / focus area (value over
  caption, no boxes — Luther removed the tiles and attendance) — and one
  nudge line (no focus
  plays yet, or who has no role in them). Tap → the team. PLAY (left
  column, after the briefing): `PlayActivity` (Models/JournalPlays/
  PlayActivity.swift, device-local — JournalPlay has no edit date and adding
  one is a schema change) remembers the last play EDITED (step editor Done)
  and OPENED (play page); Home shows one edited in 7 days ("WORKING ON"),
  else opened in 3 ("LAST STUDIED"). The court across the top, then name,
  category, steps · wrinkles · variations, "In N upcoming plans · <team>
  runs it". Tap → the play. TRAP: an @AppStorage on Home redrew it FOREVER
  (Home writes UserDefaults while it draws — attention state) and so did a
  @Query (Home's work saves the store): both are notifications
  (.hoopwiseHomePins / .hoopwisePlayActivity) and an on-demand fetch.
  HOOPWISE_SHOT=homeCards (pins the demo team, marks its play edited).
  Tests: HomeTeamPlayUITests.
  A PINNED STEP (19 Nov 2026, Luther: step 1 "almost never says anything
  useful"): the play page's ⋯ → "Show this step on Home" pins the step on
  screen (`PlayActivity.pin`, device-local `home.play.pinned`, ONE pin); the
  pinned play wins over recent activity until "Remove from Home"; the card
  draws that step, captioned "PINNED · STEP N OF M"; the play page opens on
  it. HOOPWISE_HOME_PIN_STEP=<n> with homeCards. Tests: HomePinnedStepUITests.
  THE BRIEFING (same day, Luther): opens by default in regular width (iPad,
  Mac; a tap still folds it), shut on the iPhone; its "Handled
  automatically" list is GONE (auto-close still runs; reopen from the
  session's ⋯ → Mark Scheduled; `AttentionEngine.ledger` stays for the
  DEBUG report).
- SESSION HEADER CLEARS THE BACK BUTTON (12 November 2026, Luther: the
  Scheduled tag sat under Back on the iPhone and was tight on the Mac). The
  status is now the FIRST pill of the meta row (status · format · date ·
  time, a FlowLayout that wraps instead of running off a phone), and the
  hero's content starts below the floating Back / ⋯ (safe area + 82) with the
  card growing to fit (minHeight 200 + safe area) instead of a fixed height
  that pushed the content up under the buttons.
  PUSHED PAGE (same day, Luther: the blue was cut by a grey bar beside the
  Dynamic Island, Back / ⋯ in the status bar): the page's GeometryReader sits
  inside ignoresSafeArea and read a top inset of 0, and iOS 26's scroll-edge
  bar drew over the hero. The real inset is read outside (`windowSafeTop`;
  0 in a sheet), the buttons sit at inset + 4 (30 in a sheet) and
  `.scrollEdgeEffectHidden(true, for: .top)` lets the blue run to the top.
- HEADER COURTS PER SESSION TYPE (12 November 2026, Luther: the header court
  was "inaccurate … the lines are messy" — lane, circle and arc were each
  scaled to the card's width or height, so it stretched). Views/Components/
  CourtArtwork.swift draws a FIBA court in METRES (lane 4.9 × 5.8, arc 6.75
  with 0.9 m corners, no-charge 1.25, circles 1.8, rim 1.575 from the
  baseline) through one projection, hairlines fading toward the text side.
  `CourtArtStyle(sessionType)`: training = half court from above; scrimmage
  = full court; game prep = tactics board (basket at the top, a set drawn:
  O's, pass, cut, X's); recovery = centre circle with calm rings;
  assessment = half court with shooting-test spots and lane marks; team
  practice = a true pinhole camera over the top of the key (broadcast).
  CardCourtBackground(color:style:) — athlete headers keep .halfCourt.
  HOOPWISE_SHOT=courtArt shows all six.
- GAME CHEMISTRY + WIDE SESSION PAGE (14 November 2026, Luther: "when a
  player gets most of their shots from assists or generates their own …
  who one player assists the most or receives from the most … the game page
  beside the record of games should have a ready dashboard"; "on mac and ipad
  … a double row list with larger player name and pictures"; "increase the
  height of the navigation bar in sessions (mac only)").
  (a) BASKET LOG: `SessionGame.baskets: [GameBasket]` (scorer, assister?,
  points, team, time) inside the games JSON — no schema change, older games
  decode with none. The live entry (`GameStatAction.apply`) appends one per
  basket and Undo removes exactly it (`basketId`). Stat lines still hold
  only counts, so CHEMISTRY ONLY KNOWS GAMES SCORED SINCE THIS BUILD. The
  old per-player +1/+2/+3 screen in FlightySessionPageView writes no log
  (no longer reached on any layout).
  (b) Services/GameChemistry.swift (pure): `summary` (creation per player —
  off a pass vs self-created —, passer→scorer duos, playmakers with their
  favourite target), `player` + `readings` behind thresholds (≥ 5 baskets
  and ≥ 70 % for finisher / creates own shot; ≥ 3 links, ≥ 2 with one
  teammate and ≥ 50 % for "looks for" / "fed by"). Same scope rules as
  GameStatsReport: skipped sessions out, staff coaches stripped.
  (c) Quick peep Coach Insights add those readings (StudentQuickPeepView
  `chemistryInsights`, neutral wording, bilingual).
  (d) GameDashboardView (Views/Coaching/): the Games tab is two columns in
  regular width — games | dashboard + GAME INSIGHTS — and stacked on the
  phone. Tiles (games, points/game, boards/game, % off a pass), HOW THEY
  SCORE split bars, CHEMISTRY duos, PLAYMAKERS; This session | Program
  (starts on this session when it has games). Empty: how to drag an assist.
  GAME ROW (same day, Luther: "Game 1 and completed, a bit awkward" — in
  the narrower games column the old row broke its words letter by letter):
  regular width uses `wideGameRow` — "Game N" + FINAL (or the live status
  pill), "Regular · 3 min" on one line, the score with team dots and the
  winner bright, a ⋯ menu (Game Recap / Keep Scoring, Delete) in place of
  the two buttons; the row opens the game. The phone keeps its row, but its
  scores now use `GameTeam.displayColor` (the black team's score vanished
  in dark mode). Dashboard tile captions and chemistry lines wrap to two
  lines instead of truncating. HOOPWISE_SESSION_TODAY=1 (sessionPage) opens
  today's session that has games.
  (e) Attendance in regular width = two columns of cards (`attendanceGrid`:
  56 pt photo, name title3, second name, mark caption, the same segmented
  control, Photo in the card menu — no swipes there); compact keeps the List.
  (f) Mac only: the Plan / Attend / Games / Notes selector is a 44 pt capsule
  with a sliding pill (`macTabSelector`); iPhone/iPad keep the system picker.
  DEBUG: HOOPWISE_SHOT=gameDashboard; HOOPWISE_GALLERY_FULL=1 shows any shot
  full screen (an iPad page at regular width — a form sheet is compact);
  HOOPWISE_SESSION_TAB=<0–3> on sessionPage / pastSession. Tests:
  GameChemistryTests, SessionWideLayoutUITests (iPad mini — its demo store
  was re-seeded with sessions on 14 Nov 2026).
- GAME RECAP REDESIGNED (14 November 2026, Luther: "another page that's a
  weak point of our design. make it match the vision", all platforms — his
  request, so a sanctioned iPhone change). Views/Coaching/GameRecapView.swift
  (moved out of FlightySessionPageView): a HERO over CardCourtBackground
  (.fullCourt) — "GAME N · FINAL · M MIN", both teams' scores in big rounded
  type, a WIN pill, "Black won by 10" (a Battle Royal shows a podium); then
  glass cards under caps headers: PLAYER OF THE GAME (still picked by the
  contribution formula, which is no longer shown; five stats, zeros dimmed,
  ↑/↓ against their previous game today), HOW THEY SCORED (the basket log —
  % off a pass, split bar, the strongest passer → scorer; hidden without a
  log, `GameChemistry.summary(games:)`), AWARDS (award over player, value +
  unit; a tie is nobody's award; "Most Improved" never fired and is gone),
  BOX SCORE by team (team display colour + score, PTS REB AST STL BLK, the
  player of the game's row tinted with a crown on the photo). The random tip
  line and the CTR column are deleted. ≤ 720 pt wide. HOOPWISE_SHOT=gameRecap
  (a scratch Black v White game with a basket log).
  REMODELLED (8 Dec 2026, Luther, with a sports app's pages as the guide for
  design and disposition: "a total remodel … not redundant … the highlight
  should be each team's stat leader … aware of record-breaking performances
  … consulted live by athletes right after the game, or I read it out").
  Dark page always, condensed heavy figures, gold = a lead, orange = a
  record. SCOREBOARD "28 ◀ 22" with each team's record today and a strip of
  the session's games; RECORDS & STANDOUTS (milestone cards, ≤ 6, most
  remarkable first): class records (a single-game PTS/REB/AST/STL/BLK above
  every earlier game of the class, ≥ 5 earlier games, floors 6 pts / 3
  others), triple- and double-doubles, team records (points, biggest win,
  team assists), career highs (≥ 3 earlier games; not where a class record
  says it), perfect shooting (≥ 3, none missed), first points, a filled stat
  sheet, everyone scored, the best connection (≥ 3); each TEAM'S LEADERS —
  ONE card per player whatever they lead ("LEADS IN PTS · AST"), a tie goes
  to the better game overall and says "(TIED)", the player of the game
  crowned (added when they lead nothing), every number with its place in
  the game ("#1"); TEAM COMPARISON (paired bars: FG%, REB, AST, STL, BLK,
  TO, PF, baskets off a pass); the BOX SCORE as a standings table (a phone
  keeps five columns, FG · TO · PF under the name). From 900 pt: score +
  comparison | records, then each team's leaders and box score in its own
  column. History = the class's earlier played games (SwiftDataManager.
  shared, skipped sessions out, staff coaches stripped). Services/
  GameRecapFacts.swift (pure); tests GameRecapFactsTests. DEBUG
  HOOPWISE_RECAP=class (gameRecap) opens the newest real class game of the
  demo store. Seen on the iPad mini (both ways) and iPhone 17 Pro. Not seen
  with real photos.
  THE GAMES TAB IN THE SAME LANGUAGE (8 Dec 2026, Luther: "absolutely love
  what you've done! bring that philosophy to the game page"). Views/Coaching/
  GamesTabDesign.swift (`GamesInk` = the recap's palette and type; dark panes
  that stay dark in a light theme). GAMES: orange title, "N games · N final",
  an orange New Game capsule; each game a `GameTile` (status column FINAL /
  LIVE / READY + G1 + ⋯ — `games.row`, `games.row.menu` — each team on a line
  with its top performer "Name: 8 PTS · 1 REB · 5 AST", score, ▸ on the
  winner), two across from 690 pt. LEADERS (GameLeaderboardView): the
  leaders card — scope ("THIS SESSION" / month / "THE CLASS") and the
  category huge ("POINTS PER GAME") beside its ranked top five with photos
  (given name small, family name bold; tied places share the number and the
  gold), category chips (`games.leaderboard.category.<col>`) that also sort
  the FULL TABLE folded under it ("Full table · N players",
  `games.leaderboard.table`, remembered `games.leaderboard.table`; its rows
  are `games.leaderboard.tableRow`, the ranked rows `games.leaderboard.row`);
  scope and Per game | Totals as dark pills. AGAINST THEIR USUAL
  (SessionGamesSummaryView): no second table (the leaderboard already lists
  the session) — only players whose game stood out, as cards (ABOVE USUAL
  first, then BELOW; the moved numbers big, gold when better — fewer is
  better for TO / PF — with "usual 1.9" under), then one line each for "In
  line with their usual" and "Not enough earlier games for a usual"; the
  not-played and class-insights chips stay. Seen on the iPad mini and the
  iPhone 17 Pro (light theme); InsightsUITests pass.
- SESSION NOTES TAB REDONE (14 November 2026, Luther: "the weakest point of
  the session. have lines like a notebook. change the reflection tab for
  reminders. redo this notes section to be more aligned with the app", all
  platforms — his request). Reminders | Notes — Reminders first and the
  default (Luther, same day); the Reflection tab is gone. WIDE (15 Nov
  2026, Luther: the Mac "not taking advantage of the window size"): from
  1100 pt the switch goes and both show side by side — Reminders on the
  left (≤ 560 pt, 40 %), the notebook column on the right; narrower keeps
  the switch in an ≤ 860 pt column. DEBUG HOOPWISE_NOTES_WIDE_AT=<pt> moves
  the threshold (check on the iPad mini in landscape with 900).
  NOTES: the session's notes in a ruled card (Views/Components/
  RuledNotebookEditor.swift — rules at the body line height + 8 pt spacing
  from the text view's 8 pt inset, a programme-colour margin line; the
  editor GROWS with its text, scrollDisabled, so the rules never drift); an
  older coach reflection (coachNotes) keeps its own ruled card only while it
  has text — nothing new is written there; previous class's notes as a
  card; then HOW DID IT GO (stars, a word for the rating, tap the same star
  to clear) and PLAYER OF THE SESSION (was "Man of the Match" — same stored
  manOfTheMatchId) as cards, side by side in regular width. REMINDERS:
  `dataManager.reminders` with this sessionId — one-line quick add (Return
  saves; due "Before next class · <day>" = the program's next class after
  now − 1 h, else tomorrow 09:00; Tomorrow / In a week), the slider button
  opens the full AddReminderSheet, rows (circle toggles done, due in its
  status colour, tagged athletes), tap = edit, context menu Delete, a
  folded DONE list. Due reminders still surface in Home's attention
  (rule 5). The old SessionReminderSection component stays unused.
  SAME DAY, second pass (Luther: options next to the date, not a sheet; "@
  should tag the student and attach the reminder to their profile … no
  collab with other coaches, remove tagging coaches … make tagging work
  well throughout the app so reminders and alerts are smart and carry
  context"): the sliders button is gone — chips under the field: due
  (Before next class / Tomorrow / In a week / Choose a date… → compact
  DatePicker), Athlete (multi-select menu of the session's athletes),
  priority, Note (a field appears). "@" in the field suggests athletes (the
  session's first, then everyone, NameIndex matching — pinyin, initials,
  Chinese), a tap writes the name and tags them. Services/
  ReminderContext.swift: `ReminderMentions` (activeQuery — "@" at the start
  or after a space, so emails are not mentions —, inserting, matches) and
  DataManager `openReminders(taggedWith:)`, `reminderSource` ("from <program>
  · <day>"), `reminderAthleteNames`, `reminderContext`. Tagged reminders show
  on the athlete: StudentRemindersCard (Views/Components) on the profile
  (always, with a one-line add that tags them, due tomorrow 09:00) and the
  quick peep (only when there are some). Home's reminder alert subtitle is
  now "<athletes> · from <program> · <day> · Due …"; the briefing row adds
  the source. COACH TAGGING removed from the UI (quick add and
  AddReminderSheet); stored coach tags are untouched.
  CALMER (20 Nov 2026, Luther: the box was "kind of intimidating to interact
  with"): the quick add is ONE QUIET LINE — "+ Add a reminder", no box, no
  chips, no explanation line; the options appear only while writing
  (`reminderComposing`, on focus; folds 0.4 s after leaving an empty
  reminder so a chip's menu cannot close it) — due keeps its words, athlete
  / priority / note are icon-only until set; "Type @ to tag an athlete"
  shows until the coach has used @ or saved one (`reminders.mentionTipSeen`);
  Return saves and folds (keyboard down). Rows: the due date small and grey,
  red only when overdue. The pane is an accessibility CONTAINER — its
  identifier used to override the field's and rows'. Test:
  SessionRemindersUITests.
  FIXED: `refreshAllCaches` (the launch path) never called loadReminders —
  reminders appeared only after something ran the synchronous refresh (a
  write, an iCloud change), so on reopening a session its reminders looked
  gone. Tests: ReminderMentionsTests.
  CRASH FIXED (15 Nov 2026, Mac): tapping a reminder in the quick peep's
  Reminders card trapped in AddReminderSheet's @EnvironmentObject getter —
  the peep is itself a sheet and the store did not reach the nested sheet.
  Both AddReminderSheet presentations pass `.environmentObject(dataManager)`
  explicitly; do the same for any sheet opened from inside a sheet.
- HUB LANDING REDESIGNED (15 November 2026, Luther: "the command center
  bar should be more like a header that occupies the upper half … change
  Coach to Drills … a better set of icons, preferably bespoke … the private
  class tracker deserves to be better presented", all platforms — his
  request; refined the same day). FlightyHubView: a FULL PAGE on every
  platform (the iPad's sidebar split is gone — Luther: "the full page rather
  than a side bar"; tiles push their pages). A full-bleed court HERO (blue,
  CardCourtBackground .fullCourt, rounded bottom, under the status bar):
  phone — "COMMAND CENTER · Hub" with the theme switch on its line, the
  tracker under; wide — switch top right, title bottom left, tracker
  beside it (≤ 560 pt, hero ≥ 300 pt). PRIVATE LESSONS (second version —
  month total + six bars was rejected: bundle sales arrive in lumps): one
  line "November CN¥… · October CN¥…", then each private client with an
  active bundle as their photo in a RING of the bundle left (orange at
  ≤ 2, nearest renewal first, five + "+N"), "N bundles · N sessions left";
  the money line, "+N" and the footer open Revenue — PUSHED as a full page
  (`MonthlyRevenueHistoryView(pushed: true)`: no stack of its own, no Done;
  it was a popup) — and each client bubble opens their contract card
  (PrivateClientDetailSheet: history, sessions, Schedule) as a popup. On
  the Revenue page "Active bundles" and the empty-month "Active private
  contracts" (which listed every private contract, used-up ones too, and
  opened the profile) are ONE "Private clients" section: bundles with
  sessions left, active pay-per-session clients (rate, sessions this month),
  bundles used up in the last 30 days (dimmed, "Renew?"); every row opens
  the contract card; a past empty month says "No revenue". Tiles: LIBRARY — Plays, Drills (was
  "Coach"), Lexicon (three across when wide, Lexicon wide on a phone) —
  and PEOPLE — Teams, Organization. Icons are DRAWN (Views/Hub/
  HubGlyphs.swift: play diagram, cone, open book, jersey "23", org chart)
  in the ink colour on a neutral tile — the cone too (Luther).
  REDRAWN TO THE EDITOR TOOLS' STANDARD (18 Nov 2026, Luther: "give these
  icons the same treatment as the tools icon"): one stroke weight (1/12 of
  the side, ≥ 1.5 pt), round caps, no tinted fills, the tools' dart
  arrowhead, the offensive O's ring in blue (Plays, Coach board); Lexicon is
  an open book with text lines; the tile gained a 0.5 pt hairline edge.
  Identifiers hub.plays / hub.drills / hub.lexicon / hub.teams /
  hub.organization / hub.revenue. Tests: PlaysUITests (Drills,
  Organization open), TeamsUITests, LexiconUITests, OrganizationUITests.
- THE HUB FROM LUTHER'S MOCKUP (11 Dec 2026, his iPad mockup: "redesign the
  hub from this mockup … use our established design language"). REPLACES the
  quiet list below. FlightyHubView: large "Hub" title, the theme switch and a
  SEARCH button (`hub.search`, ⌘K — Home's HomeSearchView over the page, its
  results opened from the Hub's own stack). Then: the COACH BOARD as the
  page's one hero — the board's last step drawn (thumbnail scale, so it reads
  in Classic), "CONTINUE · COACH BOARD / Drawing in progress" with Resume
  (`hub.board`) and New board (`hub.board.new`, asks, then clears and opens),
  or "A blank court" with Open board; STUDY — three glass cards with a
  picture: Film Study (`hub.study`: the newest film's frame dimmed, a play
  button, its cuts as blue stretches on a timeline), Plays (`hub.plays`: the
  pinned / last edited / last opened play's first step, else the first drawn
  play — fetched on appear, never a @Query), Drills (`hub.drills`: a drill
  diagram since 12 Dec — below); CLIENTS — header "N active bundles ›" opens Revenue
  (`hub.revenue`); a row per running bundle (nearest renewal first, then used
  up in 30 days dimmed with "Renew?"), photo, name, "N sessions left" (orange
  at ≤ 2), ONE DASH A SESSION of the bundle (a RING round the photo since
  12 Dec — below), STATEMENT
  (`hub.client.statement` → AttendanceStatementDocument PDF share) and LOG
  SESSION (`hub.client.log` → SchedulePrivateSessionSheet(logging: true):
  today, starting an hour ago on the quarter hour, marked attended — its
  footer already says what it redeems); the row opens the contract card
  (`hub.client`); five then "Show all"; REFERENCE — Glossary, Guide, Teams,
  Staff & venues as a quiet 2×2 glass grid (one column on a phone). Phone:
  the hero stacks, Study stays three across, client buttons under the name.
  Private lessons' month figures left the page (they are on Revenue). The
  Hub glyph tiles are no longer used here. Seen on the iPad mini (light,
  Classic; blank and in-progress board; Log Session sheet) and iPhone 17 Pro
  (dark, demo store). NOT seen: Chinese, the search on the Hub, Statement's
  share sheet, the Mac (the film room shows no Hub page).
  THREE MARKUPS (12 Dec 2026, Luther, iPad): (1) the Drills card's drawn
  cone drill was "Ugly" — it now draws a REAL DRILL DIAGRAM on the framed
  court in the play theme, like the Plays card (`HubDrillPreview`): the
  coach's most recently drawn drill (its newest `.courtDiagram` visual with
  players on it), else the first half-court library drill whose diagram has
  4–6 players and 3–6 lines in step 1 (Four Corners today); read on appear,
  never a @Query. (2) The dash strip is gone: the bundle is a RING ROUND THE
  CLIENT'S PHOTO (`BundleRing` — a segment a session from the top,
  clockwise, those left in colour, orange at ≤ 2, one continuous arc beyond
  24; a used-up bundle's ring is all faint), "N sessions left" beside the
  name (under it when the column is too narrow). (3) In regular width the
  clients sit TWO ACROSS in one glass card, like Reference — each cell the
  ringed photo and name, then Statement and Log session sharing the cell's
  width; an odd last cell is empty. The phone keeps one column. DEBUG
  HOOPWISE_DEMO_CLIENTS=1 | clear (demo store with the sample season) gives
  three sample athletes private bundles (3 of 10, 2 of 8, 22 of 30 left).
  Seen on the iPad mini (dark, upright) and iPhone 17 Pro (dark). NOT seen:
  light mode, landscape, a coach-drawn drill on the card, Chinese.
  THE CLIENT ROW AND THE CONTRACT CARD (12 Dec 2026, Luther: "private
  contract is too busy with unnecessary stuff … simple and clear"; "clicking
  on a client in the hub should open the client's profile"; "the two buttons
  … contracts and log session. remove statement. improve the log session
  page"). A client row opens the PROFILE (StudentDetailView, the Hub's
  existing profile sheet); its buttons are CONTRACT (`hub.client.contract`)
  and Log session — Statement left the Hub (`hub.client.statement` is gone).
  PrivateClientDetailSheet (also opened from Revenue, Home search and the
  `client` route) is REWRITTEN: a BUNDLE = the BALANCE (`contract.balance`:
  the BundleRing with the number left inside, "N sessions left", "N of M
  used", orange at ≤ 2), SCHEDULE A SESSION (`contract.schedule`, the next
  booked session under it) and SHARE STATEMENT (`contract.statement`),
  ATTENDANCE NOT MARKED (`contract.unmarked`: private sessions that ended,
  the client expected, no mark at all; a MARK menu `contract.mark` — Present
  / Excused through setStudentAttendanceState, so the one redemption
  authority charges it — and Open session; the footer says which uses a
  session) and ATTENDANCE HISTORY (`contract.history`: a bundle's charged
  sessions = the statement's rows, a red "Absent" on a charged absence; a
  row opens the session). PAY AS YOU GO = the same without the balance; its
  history is `AttendanceStatementDocument.paygSessions` (private sessions
  that happened, marked present). No price, purchase date or kind label.
  THE STATEMENT FOR PAY AS YOU GO: `Input.payPerSession` — its rows are those
  sessions, the summary one figure (已上课 Attended), the closing line says
  how many were attended (a PAYG statement used to print an empty table and
  Purchased / Remaining 0). LOG SESSION (SchedulePrivateSessionSheet, also
  the card's Schedule) REWRITTEN: the client and ONE line saying what it
  does ("Uses 1 session · 3 left → 2", orange when ≤ 2 will remain; pay as
  you go "Counts as a paid session"), WHEN = one date-and-time row
  (`logSession.start`) + the length as a segmented 30 · 45 · 60 · 75 · 90 ·
  120 (`logSession.length`) with "Saturday, Dec 12 · 12:45 – 1:45 PM · 60
  min" under it, WHERE = a venue menu (`logSession.venue`, Other place… adds
  a field), a note; no title field (SessionNaming names it). Defaults come
  from the client's LAST private session (length, venue; when booking its
  time of day); logging starts at now − length on the quarter hour and moves
  with the length until the coach sets the start. Logging marks present; a
  booking in the past offers Attended. Toolbar Log / Schedule
  (`logSession.save`). DEBUG HOOPWISE_SHOT=privateContract | logSession
  (+ HOOPWISE_GALLERY_FULL=1); HOOPWISE_DEMO_CLIENTS=1 also gives the second
  sample client one charged private session and one unmarked. Seen on the
  iPad mini: the card (balance, Mark → Present charging it, the history row
  opening its session, Share statement's share sheet), Log session; the
  iPhone 17 Pro: Log session. NOT seen: a pay-as-you-go card or statement,
  the profile opening from a Hub row, Chinese, light mode.
  BONUS SHOOTING SESSIONS (12 Dec 2026, Luther: "bonus shooting sessions
  that last an hour or an hour and a half … aren't deducted from the total
  contract bundle … the bonus tag in the session page … preloaded in the
  plan with 3pts, 2pts and free throws tracked drills"). Log / Schedule
  opens with Regular session | Bonus shooting (`logSession.kind`); Bonus
  offers 60 · 90 only, the line reads "Bonus · not deducted · N left", the
  footer says what the plan holds. NO SCHEMA CHANGE: `SessionCurriculum.
  bonus` (its own key, written only when true; tolerant decode;
  StoredJSON's optional keys). `SessionCurriculum.bonusShooting(minutes:)`
  = Skills [5-Spot Threes, 5-Spot Twos, Free Throws] (ShootingDrill
  drillIds), the whole length as Skills. NEVER CHARGED: `sessionIsBilled`
  is false for a bonus session, so the one redemption authority skips it
  (present, inferred or marked absence alike); pay-as-you-go revenue
  (coachRevenue, revenueEvents, revenueMonthsWithActivity) and
  `AttendanceStatementDocument.paygSessions` leave it out. It STAYS BONUS:
  whole-session saves keep the stored flag (keepLiveFields), the page
  refresh copies it, Regenerate keeps it, a plan that moves on (either
  way) leaves each session its own flag. ON SCREEN: `BonusBadge` (gift,
  "Bonus" / 赠送, pink; FormatBadge.swift, `session.bonus`) beside the
  format pill in the session header (both layouts); the contract card's
  history adds bonus sessions attended, tagged, footer "Bonus sessions are
  not deducted"; unmarked rows carry the tag too. An OLDER BUILD ignores the
  flag and would charge a mark made there. Seen on the iPad mini: the
  choice and lengths, the card's tagged row (balance unchanged), the
  session header's tag and the preloaded plan. NOT seen: a real Log tap
  creating one (the gallery sheet does not close; covered by
  BonusSessionTests), Chinese. DEBUG HOOPWISE_DEMO_CLIENTS=1 now also writes
  a 90-minute bonus session for the second sample client. Tests:
  BonusSessionTests.
- (HISTORY, replaced 11 Dec) THE HUB AS A QUIET LIST (8 Dec 2026, Luther, picking direction A of two
  canvas mockups — claude.ai/artifact/B7Kb8dDVmJK6HBJs2nkveZ — after calling
  the icons "absolutely tasteless", the header "massive" and the
  private-lessons card a hero). REPLACES the court hero and the tiles above:
  a plain large "Hub" title (nav bar hidden; the theme switch stays, top
  right), then three groups named for what they are for — TACTICS (Plays,
  Coach board — a Resume pill while a drawing waits), TRAINING (Drills,
  Glossary, Guide across with the ages' colours) and CLUB (Teams, Staff &
  venues, then PRIVATE LESSONS as its own block: the top line opens Revenue —
  bundles, this month, last month (wide only) — and under it each client with
  a ring of the bundle left, nearest renewal first, "Renew soon" at ≤ 2, then
  bundles used up in the last 30 days dimmed with "Renew?"
  (`DataManager.recentlyUsedUpPrivateBundles`, also the Revenue page's), five
  shown then "Show all N"; a row opens the contract card). Rows are 78 pt glass
  cards, two a row in regular width, one a row on a phone. RENAMES, tile AND
  page title AND Mac sidebar / Go menu: Lexicon → Glossary (术语词典),
  Organization → Staff & venues (教练与场馆), Age categories → Guide (训练指南).
  ICONS (HubGlyphs.swift, rewritten — "inspired by the Notion pack"): a
  24-point grid, one 1.6 stroke, round caps and joins, each glyph in its own
  Notion colour (darker shade in light, lighter in dark) on a 17 % tint of it
  (`HubGlyphTile`): a play (O, cut, X), the coach board, a cone, a book with a
  ribbon, a path to a flag, a jersey, the club house, a session pass.
  Identifiers unchanged (hub.plays, hub.board, hub.drills, hub.lexicon,
  hub.ages, hub.teams, hub.organization, hub.revenue, hub.client). Seen on the
  iPad mini (dark) and the iPhone (light gallery sheet); PlaysUITests.
  testHubCardsOpen and AgeCategoryGuideUITests' Hub tile test pass. Not seen:
  the Mac, Chinese, more than one client.
- DELETE AN ATHLETE (15 November 2026, Luther: "I have no ability to
  delete students"). It existed only behind Athletes → + → Select Multiple.
  Edit Athlete (EditStudentView, existing athletes) ends with a red DELETE
  ATHLETE; the confirmation says what goes — profile, photo, guardian; N
  contracts AND THEIR PAYMENTS (so past revenue from them leaves the Revenue
  page); out of programs, teams, upcoming rosters and reminders; past
  classes keep their attendance. There is no archive (it would be a schema
  field). `deleteStudent` now also removes the id from program enrolment,
  team rosters, scheduled upcoming sessions' attendeeIds and reminder tags
  (they stayed behind and counted as expected players) before deleting
  contracts / player / student in one save. `.hoopwiseStudentDeleted`
  (object: id) closes the profile and clears the Athletes selection.
  Tests: DeleteStudentTests.
- THE PLAYER CARD (16 November 2026, Luther: the shareable student cards
  were "too much to take on so far … finish this once and for all"; decided:
  ONE collectible card for the child and parents, any time, labelled with the
  month; WeChat image AND A3 print sheets; the back shows what their classes
  trained; all platforms — his request, so a sanctioned iPhone change).
  BEFORE: four overlapping systems (~7,000 lines) — the Quick Peep flip card
  snapshotted into a 2-page PDF (imperial height, a default "HAND R", an
  empty grade, EFRT, a radar with +2.0 added to coach ratings, front and back
  of different heights), a Parent Preview that previewed one design and
  shared another (and said "Basketball Academy"), an unreachable monthly
  collectible system, UnifiedStudentCard and StudentIntelligenceProfileView
  (never constructed); the session's A3 export read `attendeeIds` (empty on
  real classes → "No players to export"). NOW:
  · Services/AthleteCardFacts.swift (pure, `AthleteCardFacts.make`): names
    (primaryDisplayName / secondaryNameLine), photo, program (+ age group
    only when the name lacks it), jersey ONLY when set, accent = program
    colour else age category; THIS MONTH: classes where attendance was TAKEN
    (present / excused / absent — unmarked is not absent) and present at,
    games this month; per game (PTS REB AST STL BLK) over every game
    (GameStatsReport); the OCTAGON = PlanCoverage of the plans of classes
    they ATTENDED this month, else every class attended, else none (never a
    guess); a coach's line typed when sharing (never stored); coach name and
    ProgramGuideStore.academyName.
  · Views/Components/AthleteCardViews.swift: AthleteCardFront / Back (360 ×
    504 pt, 5 : 7, always light), AthleteCardSpread (side by side = the
    WeChat image), AthleteCardRenderer (SwiftUI ImageRenderer — the old path
    hosted a view in an off-screen UIHostingController): `shareImage`, and
    `printSheet` = A3 landscape, 2.5 × 3.5 in cards, fronts page then backs
    page mirrored for long-edge duplex, crop marks.
  · AthleteCardShareSheet (Views/Components/): the spread as it will be
    sent, "A word from the coach", Share image (PNG) / A3 print sheet (PDF).
    Opened from the athlete profile's toolbar (`athlete.shareCard` — it had
    no share at all) and the Quick Peep (`peep.shareCard`, replacing "Share
    Card (PDF)" + "Parent Preview"). Session ⋯ and program ⋯ "Print Player
    Cards (A3)" use `athleteCards(forSession:)` (AttendanceMath.expectedIds +
    anyone marked) / `athleteCards(forProgram:)`.
  · DELETED: PlayerCardPDFExporter, MonthlyStudentCardExportService,
    MonthlyStudentCardPrintViews, UnifiedStudentCard, StudentParentReportView
    / ParentReportSheet / StudentReportImageGenerator / ReportLocalization /
    the old radar views, StudentIntelligenceProfileView and the sheets only it
    opened (≈ 5,500 lines). StudentParentReport.swift keeps
    ProgramStatsContext, PerformanceRadarMetrics (the in-app flip card) and
    ShareSheet. (The Quick Peep's old flip card went the next day — see
    below.)
  THE A3 SHEET, FIXED FOR THE PRINT SHOP (27 Nov 2026, Luther printed a
  class's cards: "a bit of a disaster" — the backs sat "on the opposite end
  of the back page, making it impossible to cut the cards", and the colours
  "came out absolutely dark"). THE CAUSE of the first: the grid started at
  the left and top margins (five cards = 956 pt of a 1190 pt page, two rows
  = 518 of 842), so turning the sheet put every back 57 mm (or 89 mm) from
  its front. Now the grid is CENTRED (`AthleteCardRenderer.gridOrigin`) and
  `frame(index:back:flip:)` puts each back BEHIND its front: SHORT-EDGE flip
  (the default, the usual one for a landscape sheet) swaps the columns, back
  upright; LONG-EDGE swaps the rows and prints the back head down, so the
  cut card still turns like a page. On every page, outside the cards: FRONT
  / BACK · sheet n of m, one line saying how to print it
  (`CardPrint.oneLine`), and the same CROSS top and bottom centre — held to
  the light, front and back must coincide; on the fronts a GREY BAR (11
  steps white → black) and six colour patches for the shop. `CardPrint`
  (AthleteCardViews.swift): `flip` and `lighten` (Off · A little · Lighter =
  gamma 0.85 / 0.72 on the card pictures, for a machine that prints dark) —
  device settings `cards.print.flip` / `cards.print.lighten` —, and
  `instructions(flip:chinese:)`, seven lines for the print shop (paper,
  100 % never "fit to page", double-sided and which edge, one sheet first,
  sRGB / photo mode with toner-save and vivid off, what to do when dark,
  cutting). `CardPrintOptions` shows the two choices and the instructions
  with COPY (`cardPrint.flip` / `.lighten` / `.copy`; the copied text is in
  the Player card language) inside the class / program print sheet
  (CardBackdropSheet, now full height) and from the single card's share
  sheet (`athleteCard.printOptions`). The PDF is still device RGB with no
  embedded output intent. Seen: a rendered front and back page from the
  demo store (short edge). NOT seen: a long-edge sheet, a lightened one,
  anything on paper. Test: AthleteCardFactsTests (each back behind its
  front, both flips).
  THE ORIGINAL LOOK, AND ONE CARD IN THE APP TOO (17 Nov 2026, Luther: "not
  entirely satisfied … make improvements based on the card I had originally
  … make the in app card match what is going to be exported"). The two
  sides are drawn in the ORIGINAL card's style (`AthleteCardStyle`): cream
  stock, saddle-brown frame, the name in CAPITALS over the court header,
  the photo overlapping the header's edge, a DIAMOND (now the program's age
  group — it was a coach-facing A/B/C grade), the school GRADE only (AGE,
  HT and HAND removed — Luther, same day; a Chinese card shows the grade
  as "二年级", no label — `SchoolGrade.shortName(chinese:)`, 19 Nov 2026), the MONTH pill (was "SINCE
  <year>"), the header a RADIAL gradient centred on the photo: clear at the
  photo → at the far corners the PHOTO'S OWN BACKGROUND colour
  (`AthleteCardFacts.backgroundHex(ofPhoto:)` — the average of the photo's
  four corners on a 32 px thumbnail, i.e. the background-removal swatch),
  else the program colour; court lines over it; a pale colour (luminance
  > 0.72) takes dark name type and no shade,
  and the six-cell grid PPG APG RPG / STL BLK GAMES (GAMES replaces EFRT).
  Back (Luther's markup, same day): "<MONTH>" over the name, centred
  "WHAT WE WORKED ON" (no icon, no scope suffix) over the octagon, centred
  "THIS MONTH" (classes taken, games), the coach's line, and the ACADEMY
  alone at the foot — no coach name, no HoopWise credit. The Quick Peep shows
  `AthleteCardFlip` — these same two sides, tap to flip, scaled to the
  column — so the in-app card IS the exported one. THE ATHLETE PROFILE too (same day, Luther:
  "change this to the player card"): StudentDetailView opens on
  AthleteCardFlip (≤ 420 pt) in place of its identity header (avatar, names,
  format tag, program schedule pills), and its Training Stats section is
  GONE ("already in the card") — CollapsibleTrainingStatsSection survives
  only in the gallery. StudentProfileCardView
  and StudentProfileHeaderView are DELETED; CardCourtBackground moved to
  Components/CardCourtBackground.swift.
  DEBUG HOOPWISE_SHOT=athleteCard (the sheet) / athleteCardExport (writes
  athlete-card.png + athlete-cards-a3.pdf to the App Group Library/Caches).
  Tests: AthleteCardFactsTests (incl. both sides the same size, 2-page A3),
  AthleteCardUITests (profile and peep).
- HOME SEARCH (16 November 2026, Luther: "a Spotlight-like search bar that
  only appears on the home screen upon dragging down the page … students,
  drills, plays, lexicon, private students, coaches, sessions, programs and
  teams", all platforms — his request, so a sanctioned iPhone change).
  Pulling Home down brings the search in WITH THE FINGER, as on the
  iPhone's home screen (Luther, same day: the first version — pull 80 pt,
  "Release to search", open after the bounce — was "awkwardly slow"): while
  the scroll phase is `.interacting` the overlay's field slides down and the
  blur fades in by `searchPull / revealDistance` (70 pt); letting go
  (`onScrollPhaseChange` leaving .interacting) past `commitDistance` (28 pt
  of overscroll) opens it — no hint capsule, no haptic.
  Views/Dashboard/HomeSearchView.swift opens OVER Home (material, field
  focused, Cancel / Esc). ⌘K toggles it (iPad keyboard, Mac). Groups in
  order Athletes (NameIndex), Private clients (active private contract of a
  matching athlete), Sessions (name, program, venue; upcoming soonest, then
  latest), Programs, Teams, Coaches (NameIndex), Plays (name, concept,
  situation — fetched once on open, NOT a @Query: see the Home redraw trap),
  Drills (name first), Lexicon (`Lexicon.search`); 5 each, "+N more"
  expands; Return opens the top hit. A tap closes the search and Home routes
  the target: athlete → profile sheet, private client → contract card,
  coach → profile, drill / lexicon / session / program / team / play →
  pushed. The pull is read with onScrollGeometryChange (offset + top inset).
  TRAP: an accessibilityIdentifier on the search's container overrode the
  field's own. Tests: HomeSearchUITests (iPhone and iPad).
  SMOOTHNESS (18 Nov 2026, Luther: "somewhat slow and stutters a bit
  compared to the one on Apple's home screen"): the pull lived in Home's own
  @State, so every frame of the drag redrew every Home card. It is now
  `HomePull` (@Observable: distance, dragging), written by the scroll
  callbacks and read ONLY by `HomeSearchOverlay` — Home's body never reads
  it. Searching no longer re-folds every session, drill and play per
  keystroke: `HomeSearchIndex` folds them once when the search is OPEN
  (after the field is in, `.task(id: live)` — the plays fetch used to run at
  the first pixel of the drag, a hitch), and a keystroke checks prepared
  text. Athletes/coaches still match through NameIndex (cached).
- HUB → LEXICON (11 November 2026, Luther: "a lexicon in the Hub for
  basketball terms — names of plays and their definitions, actions, rules,
  defenses", from his researched Claude Docs "Basketball Lexicon",
  claude.ai/artifact/6RDG4J5RsYhqReZzi6mVem). Resources/Lexicon.json is
  GENERATED from that doc's markdown export (16 sections → groups → 601
  entries: term, also called, definition, source numbers; group kinds terms /
  compare — FIBA·NBA·NCAA values per rule / history / disputed; 77 sources)
  — regenerate, don't hand-edit. Models/Lexicon.swift: load, `search` (every
  word in term / other names / definition; name matches first), `related`
  (terms a definition names, whole words, longest first), `dispute` (the
  disputed-terms entry for a term; "a / b", "a vs b", "… origin" split).
  Views/Hub/LexiconViews.swift: LexiconScreen (section tiles + search all),
  LexiconSectionView (grouped list, notes, search within), LexiconEntryView
  (definition, By rulebook values, "means more than one thing", Terms it
  mentions, Sources as links), LexiconCompareView (the rule grid),
  LexiconSourcesView. Read-only, not stored or synced. Content is ENGLISH as
  researched; chrome is bilingual. Hub card under Teams. HOOPWISE_SHOT=
  lexicon (+ HOOPWISE_LEXICON_TERM=<term> opens an entry). Tests:
  LexiconTests, LexiconUITests.
- TWENTY-FOURTH sanctioned exception (14 November 2026, Luther's request,
  iPhone + iPad + Mac): PROFILE PHOTO BACKGROUND REMOVAL. After the shutter
  in ProfilePhotoCamera (Add/Edit Student, the roster's Photo swipe) the shot
  goes to ProfileBackgroundPicker (Views/Components/): the subject is cut out
  ON THE DEVICE (Services/ProfileBackgroundRemoval.swift — Apple Vision's
  VNGenerateForegroundInstanceMaskRequest only; no network, no third-party
  model), swatches recolour at once (9 colours + "Original"; the last one is
  preselected, UserDefaults `profilePhoto.backgroundColor`), Retake / Use
  Photo; the result saves through the existing profileImageData + thumbnail
  path. Decided (Luther): NO original kept (no schema change), colour PICKED
  at capture, ON by default with Profile → Preferences → "Remove Photo
  Backgrounds" (device setting `profilePhoto.removeBackground`), and Edit
  Student has "Remove Background" for the photo already there (stored only on
  Save, like every edit on that page). Rules: the instance under the circle's
  centre wins, else the nearest; a touching instance under 40 % of its area
  joins (a ball Vision returned on its own), a second person beside stays out
  (`chooseInstances`, pure); the mask is feathered (Gaussian, 0.2 % of the
  side). From the camera, no subject / Vision error = the plain photo goes
  through unchanged — never blocks or loses a capture. VISION'S FOREGROUND
  MODEL DOES NOT RUN ON THE SIMULATOR (the cut-out returns nil there, so the
  simulator always takes the plain-photo path); it runs in the Mac Catalyst
  build (verified: ~0.7 s cold, ~0.2 s warm on the drawn stills). Test
  images are DRAWN (ProfileBackgroundDebug.swift, ProfileBackgroundTestScene)
  and exported to SAMpTests/Resources/BackgroundRemoval — no real photos.
  HOOPWISE_SHOT=backgroundRemoval (+ HOOPWISE_BG_SCENE=single|twoPeople|
  empty) shows the picker in Edit Student mode and logs "bg <scene> found|
  none <s>" to hoopwise.mac / background, writing results to the App Group
  Library/Caches/background-<scene>.png. Tests: ProfileBackgroundRemovalTests
  (the three Vision tests skip on the simulator; the Catalyst test runner does
  not launch — "Could not launch HoopwiseTests" — so check Vision with the
  Mac shot). Edge quality, gym light and A15 speed need a real device.
  THE COLOUR IS THE SKILL LEVEL (20 Nov 2026, Luther: "the background should
  represent their skill level compared to the group they are enrolled in";
  decided: five levels, in-app only, ask when sharing/printing, 65/35,
  colour drawn live). Models/SkillTier.swift: `SkillTier` Best (red, could
  move up) · Better (yellow) · Average (green) · Below average (blue) ·
  Bottom of the group (purple, candidate to move down) — words for the
  COACH only, never on anything a child or parent sees; colours =
  `PhotoPalette` (the Photos logo's petals, sampled; also the 8 swatches when
  a colour is picked by hand; `unranked` light grey). SCORE per GROUP
  program (`SkillLevel.tiers(in:)`, pure): evaluation = average of the rated
  octagon skills (≥ 4 of 8) as points from the group's average, 65 %; games
  = production per game (PTS + REB + 1.5 AST + 2 STL+BLK) in THAT program's
  games of the last 42 days (≥ 3 games) as a percentile mapped to −2…+2,
  35 %; one input alone decides alone; < 3 ranked members ranks nobody
  (private clients have no level). Bands from the group average,
  symmetric: ≥ +1.5 Best, ≥ +0.5 Better, > −0.5 Average, > −1.5 Below,
  else Bottom — a level group is all green. `SkillTierMap` (byProgram +
  primary = student.programId else the first group that ranks them) is
  rebuilt on the main thread 0.5 s after every cache refresh
  (`scheduleSkillTiers`, both refresh paths) and published ONLY when a
  level moves (`DataManager.skillTiers`, `skillTier(for:program:)`,
  `photoBackdropHex`). One pass over each program's games
  (`SkillLevel.gameScores`): 10 ms for 200 athletes / 600 sessions in a
  debug build (SkillLevelTests.testTheRebuildIsCheapAtFullSize; it was 36 ms
  calling playerGames per athlete). PHOTOS ARE STORED TRANSPARENT: the cut-out
  (`ProfileBackgroundRemoval.transparent`) saves as HEIC with alpha, its
  thumbnail too (`ProfilePhotoEncoding`, `UIImage.profilePhotoData`,
  `makeProfileThumbnailData`) — plain Data, no schema change; an opaque
  photo stays JPEG. Measured on the demo cut-outs: photo 23–31 KB (JPEG was
  33–44), thumbnail 18–24 KB (JPEG 25–32; a PNG thumbnail was 160–206 KB —
  never use PNG there). HEIC decodes in ~2 ms vs JPEG ~0.3, so the launch
  warm-up decodes ahead (`decodedProfileImage` → preparingForDisplay, off
  the main thread); `isTransparent(data:)` reads the file header only (a
  HEIC is written only for a cut-out). StudentAvatarView / StudentImageView paint the level
  colour behind (env `\.skillLevelProgram`: the session page = its program,
  the program page = it, else primary). The capture review shows the cut-out
  over the level colour with Cut out | Original (the swatches are gone).
  Cards: in the app the level colour; AthleteCardShareSheet has "Photo
  background" (Keep level colour · the 8 petals, `CardBackdropPicker`), and
  session / program "Print Player Cards (A3)" first opens CardBackdropSheet
  (`CardBackdrop` .level / .color; each card's level in THAT program).
  Widget photo files flatten a cut-out over its level colour (part of the
  re-encode hash). PHOTOS TAKEN BEFORE THIS have the old colour burned in
  and show no level until re-cut (Edit Student → Remove Background).
  THE LEVEL COLOURS ARE LUTHER'S OWN (26 Nov 2026, "use these"), no longer
  the Photos petals: Best #E5484D red · Better #F0B429 amber · Average
  #2FA58C teal · Below average #3D9BE9 blue · Bottom #8E7CE0 purple · no
  level #5B6577 slate (`SkillTier.hex`, `PhotoPalette.unranked`). The eight
  petals stay as the hand-picked swatches when sharing or printing a card.
  Widget photo files re-encode by themselves (the colour is in their hash).
  TWO BUTTONS IN ATHLETES → + (same day; first "a button to auto remove
  background from all photos and fill backgrounds", then: "that's too high
  risk, I still want to be able to undo … make it two buttons").
  (1) "Remove Photo Backgrounds…" (`athletes.photoBatch`) →
  PhotoBackgroundBatchSheet (Services/ProfileBackgroundBatch.swift): counts
  the photos that still have a background (`candidates` — not transparent),
  cuts each out on the device one by one (`cutOut`, off the main thread) and
  writes photo + thumbnail through updateStudent. IT CAN BE UNDONE: each
  ORIGINAL is first put aside as a file (Application Support/PhotoOriginals/
  <id>.original + a SHA-256 of the cut-out in <id>.cutout); a photo whose
  original could not be kept is NOT replaced. "Put N original photos back"
  (`photoBatch.undo`) restores an original only while the athlete's photo is
  still that cut-out (`restorable`) — a photo retaken since is never
  overwritten — then forgets it. The originals are DEVICE-LOCAL, not synced
  (a synced original is a schema field): undo works on the device that ran
  it, and not after the app is deleted. Edit Student's single Remove
  Background still keeps no original.
  (2) "Evaluate Levels and Set Backgrounds…" (`athletes.levels`) →
  LevelEvaluationSheet: rebuilds the levels now (`rebuildSkillTiers`) and
  shows how many athletes are at each level in its colour, how many have
  none, and how many photos are cut out / still have a background. Nothing
  is written into photos: the colour behind a cut-out IS the level, drawn
  live — so there is nothing to undo there.
  Vision does not run on the simulator (every photo comes back "left as it
  was"). The cut-out half ran once on the Mac demo copy through DEBUG
  HOOPWISE_PHOTO_BATCH=1 (=undo puts originals back; demo store only) BEFORE
  the originals were kept: 1 photo of 1. Keeping and restoring is pinned by
  PhotoBatchUndoTests; the full round trip on real photos, and both sheets,
  were NOT run. DrillPreferenceTests.testTheEngineFollowsTheCoach was made
  deterministic the same day (it picked its drill out of a dictionary).
  THE LEVEL MARK ON iPHONE AND iPAD (26 Nov 2026, Luther, pointing at the
  Mac header's "● Below average" pill): Views/Components/SkillLevelMark.swift
  (`athlete.levelMark`) — the level's colour as a dot and its name in a small
  pill UNDER the player card on the profile and in the Quick Peep; beside
  the card, never on it (the card is shared). Nothing for an unranked
  athlete. Seen on the iPad mini simulator's profile.
  THE PATH TO THE NEXT LEVEL (27 Nov 2026, Luther: a motivated kid asked
  how much he must improve to go up; the level sat "hidden perfectly behind
  the system"). The pill is a BUTTON (chevron; `athlete.levelMark`) →
  `LevelPathSheet` (`level.sheet`, SkillLevelMark.swift): the level and the
  group ("N athletes ranked"), a five-band bar with their place on it
  ("+0.32 from the group's average"), WHAT THE LEVEL IS MADE OF (ratings:
  their average · the group's · 65 %; games: production a game · the
  group's · 35 %, with the production formula in words), TO REACH <next>
  ("0.18 to go", `level.gap`): ON RATINGS — the rating average from x to y
  = about N rating points in all across the rated skills, and their two
  lowest skills; ON GAMES — production from x to y a game = so many more
  baskets, or assists, or steals/blocks a game; "about half of each" when
  both routes exist; the cushion above the level below. At the top: how far
  above Best's line. An athlete in a group that does not rank them gets a
  quiet "No level yet" pill → what is missing (`level.missing`: four rated
  skills or three games in the group, three athletes with data).
  `SkillLevel.Standing` + `standings(evaluation:games:)` (pure) is where
  the numbers come from and `tiers` now DERIVES from it, so the level and
  its explanation cannot disagree; `ratingNeeded` counts that their own rise
  lifts the group's average (÷ (1 − 1/n)) and is nil past 10;
  `productionNeeded` is nil when games alone cannot carry it (the game half
  stops at two spreads). `DataManager.levelProgram(for:preferred:)` /
  `levelStanding(for:in:)` — worked out when the sheet opens. The level
  NAMES stay coach-only; the numbers are what to tell the athlete. Seen on
  the iPhone simulator: the pill and the "No level yet" page; a RANKED
  athlete's page was not seen (the demo store ranks nobody). Tests:
  SkillLevelTests (the standing's numbers really reach the next level),
  LevelPathUITests.
  DEBUG HOOPWISE_DEMO_CUTOUTS=<folder of <athlete id>.heic> (+
  HOOPWISE_DEMO_EVALUATIONS=1) loads Mac-made cut-outs (the simulator cannot
  run Vision) into the DEMO store and logs "bg level <name> <tier>". Tests:
  SkillLevelTests, ProfileBackgroundRemovalTests (transparent storage),
  AthleteCardUITests.testTheShareSheetAsksForThePhotoBackground.
- LIVE ACTIVITY — ONLY TWO MOMENTS (October 2026, Luther): an activity is
  on screen for a class that is LIVE (counts down the time left) or that
  starts within 10 minutes (counts down to the start). Nothing else.
  `SessionLiveActivityManager.reconcile(targets:)` is THE writer: the
  monitor's 30s tick passes `SessionStatusMonitor.liveActivityTargets`
  (scheduled/in-progress, not skipped, not over, allowed by
  SessionSeries.allowsLiveActivity, within 12h, max 4) and every other
  activity is ended with .immediate dismissal — including one an older
  build armed hours early (that was the frozen "1:30:00"). Later classes are
  SCHEDULED with iOS 26's `Activity.request(…, start:)` at T−10, so they
  appear with the app closed (verified in the simulator: active at exactly
  T−10). The upcoming → live flip is the stale-date redraw at the start
  (ActivityClock in the widget decides by render time; verified on time).
  iOS gives no way to END an activity at a set time without a push server:
  at the class end it holds 0:00 until a BGAppRefresh
  (`com.hoopwise.liveactivity.cleanup`, earliest = the class end, runs
  `endFinished`, which needs no data) or the next app run removes it. iOS
  decides when that refresh runs; it is usually minutes, not guaranteed.
  Simulated launch via lldb `_simulateLaunchForTaskWithIdentifier` removed
  it. Completing the class in the app removes it at once. Scheduled starts
  carry an alert ("Class in 10 minutes"). DEBUG
  HOOPWISE_LIVE_ACTIVITY_DEMO=<seconds> runs a scratch 5-min class through
  the same reconcile (1 = 60s; 660 shows the scheduled T−10 appearance).
  Covered by LiveActivityTargetsTests. The floating in-app pill is gone: iOS
  never shows an app's own activity while it is in front.
- WHAT THE FREEZE PROTECTS (clarified August 2026, not a new exception):
  the iOS UI SURFACE — what renders and reads on screen. Rewiring the
  plumbing BEHIND that interface to a shared service is permitted, because
  the coach's screen is unchanged by it. The bar is evidence, not
  assertion: a plumbing diff carries before/after screenshots of every
  touched sheet, pixel-identical. SheetGalleryDebug + HOOPWISE_SHOT is the
  harness that makes that cheap (it constructs the real sheet directly, so
  two runs cannot differ in how they navigated there); scratchpad
  `pixdiff` does the comparison. Phase 2.5 is the worked example: four
  createSession() bodies replaced, four sheets identical to the pixel.
- iOS/Mac feature parity is CANCELLED as a goal. (Superseded 6 November
  2026: the Mac app is retired — see "THE MAC APP IS RETIRED".)
- (History) The Mac app was to become an authoring tool: court/play editor,
  PDF play sheets, animation export, knowledge base. Retired with it.

## Current state (August 2026, restructure complete)
- CloudKit sync works. Both apps see the same private-database data.
- HoopwiseMac builds and runs; Settings has General / Profile / Sync /
  Data.
- THE PHASE 2 RESTRUCTURE IS DONE — see RESTRUCTURE.md for the one-page
  summary: store end-state, per-phase commits, the invariants the reconciler
  enforces, and the OPEN LEDGER. Read the ledger before starting anything in
  the session/contract area; it is what is deliberately unfinished.
- Store, 2026-08-11: 201 sessions · 21 phases · 17 programs · 176 contracts ·
  134 athletes. BROKEN 0, duplicate groups 0, phase-window violations 0,
  5 standalone sessions (the triage list in RESTRUCTURE.md).
- A SCHEMA DEPLOY IS OWED before any released build: seriesId, signedDate,
  jerseyGivenDate, ballGivenDate, SDTeam.playbookData (rule 7d/7e). They are written and working in
  Development; Production does not know them yet.
- Roadmap: (0) DONE documents — PDF layer, attendance statement, training
  agreement, export on both platforms; (1) DONE contracts — payments ledger + travel fee, (2) DONE
  persist Play, four new record types defined and registered,
  (3) deploy schema Dev→Production — only needed ahead of a released
  build; debug-to-debug authoring runs entirely in Development,
  (4) ship one iOS build carrying the new types — a debug install to the
  device is sufficient while working in Development, (5) Mac court editor
  UI, (6) PDF then PNG then ProRes export, (7) knowledge base, (8) bundle
  import/export via HoopwiseBundle.swift, (9) Mac-idiomatic UI polish,
  (10) delete dead Supabase code and SQL.
- SDCourtScheme was considered and DECLINED. CloudKit Production schemas
  are additive only — a record type cannot be removed once deployed, so
  persisting the legacy frame-based CourtScheme would be permanent schema
  debt plus a migration, and what it preserves is in the wrong coordinate
  convention (0-1, not court-feet) and the wrong time model (frames, not
  tracks). Do not author in the Basketball Lab until the step 5 editor
  exists; that work is discarded at quit.
- MacCoachResourcesView.swift is iOS-membership-only and is NOT a simple
  membership flip: it pulls in BasketballCourtLabView, CourtLinesView,
  MiniCourtPreview, FlatEndMarker, ScreenEndMarker, AddEditDrillSheet,
  FlowLayout, ArrowHead, and an AddEditPlaySheet that does not exist
  under that name. Port it as part of the step 5 court editor. Its body
  also exceeds the type-checker's budget at line 560 ("unable to
  type-check this expression in reasonable time") — decompose it during
  the port rather than working around it.

## School grades promote themselves (October 2026)
- The stored `schoolGrade` is what the coach PICKED; `Student.currentSchoolGrade()`
  is what every reader shows — it advances one grade each 1 September. No
  schema change: picking a grade writes `birthdate` as 1 September of the
  matching birth year (`SchoolGrade.estimatedBirthdate(asOf:)`, counted from
  the running SCHOOL year — it used the calendar year, so a grade entered in
  spring was a year off), and that anchor is what promotion reads.
- `Student.setSchoolGrade` is THE writer (grade + anchor together): iOS add/
  edit, Mac add sheet and athlete card. A grade written without its anchor
  is read back as whatever the old birthdate says. Mac card re-anchors only
  when the picker actually changed. Past H6 → no grade.
- Student Intelligence peers (`effectiveGradeKey`) use the promoted grade, or
  the grade the AGE puts a child in, on ONE scale (it used to mix H1 and an
  invented "M1"). Its birthday milestone skips grade-anchored birthdates —
  1 September is an estimate, not a birthday. Covered by
  SchoolGradePromotionTests.

## Activity library — the drill library (October 2026)
- Luther's "Activity Library: U6 to U16" (Claude Docs, sourced FIBA / Jr. NBA /
  USA Basketball …) REPLACED the 121 bundled sample drills. It is embedded as
  JSON in Models/ActivityLibraryData.swift (generated — regenerate, don't
  hand-edit) and modelled in Models/ActivityLibrary.swift (both targets):
  476 items = 7 ages (U6, U7, U8, U10, U12, U14, U16) × 4 blocks (routine,
  small games, compete, game) × 15 types (the doc's 55 sub-headings folded).
- Activities and games (422) are seeded as SDDrill records with
  DETERMINISTIC ids (SHA-256 of "age|block|name") so every device seeds the
  same record and plans resolve everywhere. Tags carry `library`,
  `library:<key>`, the planner age tag (U7 → `u8`; DrillProfile has no U7),
  `block:`, `type:`, `kind:`. No schema change.
- RULE OPTIONS (54) are NOT drills: read from the library only, shown under
  the Game block, never in session planning.
- `syncActivityLibrary()` (every launch, idempotent): deletes the old samples
  — only records with no coach owner whose name is in
  `DrillItem.legacySampleNames` (an older build elsewhere can re-seed them);
  inserts missing library drills; refreshes a library drill's text unless a
  coach edited it (`lastModifiedAt`). `deduplicateDrills` keys library drills
  by ID — the same name at two ages is legitimate.
- iOS drills page (sanctioned, Luther): age chips + "Mine" (coach-created),
  block segments, type chips; guidance and "Include earlier ages" (default
  off; each age adds to the ones before) behind ⓘ. Detail shows age/block/
  type, the source (linked) and "How it runs". HOOPWISE_SHOT=drillsLibrary.
  Tests: ActivityLibraryTests, ActivityLibraryUITests.
- Mac gets the same drills through the shared seeding; its page is unchanged.
- CHINESE (October 2026, Luther: "useless to Chinese-only coaches if not
  localised"): every item carries `nameZh` + `howItRunsZh` and every age
  `titleZh` + `guidanceZh`, translated to natural coaching Chinese against a
  shared glossary (7 parallel translators + one consistency review across
  ages: terms, cross-references, block/tab labels, misleading titles).
  `fibaNameZh` keeps FIBA's Chinese-edition name where the new title replaced
  it (shown under the source as "FIBA 中文版：…"). Library drills read their
  name/description from the library (`localizedName`/`localizedDescription`)
  and NEVER from the legacy DrillContentLocalization name table; a coach's
  edit wins. Sources stay as cited. Regenerate data with the merge step, never
  hand-edit ActivityLibraryData.swift. Pinned by ActivityLibraryChineseTests.
- Guidance and "Include earlier ages" live behind the ⓘ toolbar button
  (read 2 in 10 visits — not worth the top of the list); while the switch
  is on, a one-line note under the age chips says so.
- THE PLAN ENGINE (Services/DrillPlanGenerator.swift, October 2026 rewrite)
  plans from the library: slots follow its blocks (warm-up ← routine + a
  closing small game, skills ← compete, game ← game), rule options never.
  It reads AGE (program age group → library age), LEVEL 1–5 (the program
  page's Training level slider, stored as `ProgramSkillTargets.level` in the
  existing skillTargets JSON — no schema change; unset → player evaluations
  suggest one only when ≥ half the roster is rated; else 3), which sets the
  AGE WINDOW (3 = this age + the one below; 4–5 borrow older; 1–2 younger),
  FOCUS (phase focus, weakest evaluated area, and with ≥ 3 games a low
  assists-per-basket signal → passing), and HISTORY (every earlier plan of
  the program: nothing from the last session repeats; review vs new is 30/70
  in a phase's first two sessions, 60/40 after). `PlanRationale.summary` is
  shown under the plan. GENERATE ASKS FIRST (19 Nov 2026, Luther: "make it a
  custom generate with coach input — different parameters that would make
  the plan perfect"): Generate Plan and Regenerate open PlanGenerateSheet
  (Views/Coaching/) — BUILD IT AROUND (the eight skills as chips; preselected
  = the phase's gaps ≥ 0.4, top two), TIME (warm-up / skills minutes), LEVEL
  1–5 (starts on the engine's pick, which the footer names), MIX (Auto / All
  new / Half / Mostly review), "Don't repeat last class", and on a planned
  session "Keep what's planned, fill the rest". `DrillPlanGenerator.Options`
  (all defaults = the engine as before): chosen skills weigh as a gap of 1.5
  and the rationale says "your focus: …"; `History.forgetLastSession`.
  Tests: PlanGeneratorTests.testCoachOptionsShapeThePlan, PlanGenerateUITests
  (also the iPad games list's status word — `statusBadge` is fixedSize, it
  read "Re…"; DEBUG HOOPWISE_DEMO_READY_GAMES=1|clear on sessionPage writes
  three unstarted games to the demo store, once per launch).
  THE COACH'S WAY (19 Nov 2026, Luther: "rate drills so the engine knows to
  use more often or never … too easy, boring, not challenging, no kids at
  that stage … the engine learns my way of coaching"): every drill has a
  PREFERENCE — Use more · Normal · Use less · Never — and for less / never a
  reason (Too easy · Too hard · Boring · No one at that stage yet).
  Models/DrillPreference.swift; stored in the drill's synced TAGS
  (`pref:use=…`, `pref:why=…`, normal writes nothing) — no schema change;
  `setDrillPreference` writes only the tags (no revision, no
  lastModifiedAt, so a library drill still refreshes its text) and
  syncActivityLibrary keeps `pref:` tags like `attr:`. ENGINE: never = not a
  candidate; more = score + 2.5; less = score × 0.25. Set on the drill page
  ("In my plans" card under What it develops) or from a plan row (open it →
  Rate: the four, or "Never use, and take it out"); rated drills carry a
  small mark in the plan and the library. Reasons are recorded for the
  coach; the engine does not read them yet. Tests: DrillPreferenceTests,
  DrillPreferenceUITests.
  `ProgramSkillTargets.hasTargets` (lastUpdatedDate
  set) gates skill-target comparisons, so a level-only blob never shows
  default 5s as targets. Tests: PlanGeneratorTests, PlanGeneratorUITests.

## The library cleaned, extended and illustrated (from 30 Nov 2026, Luther)
"These drills are used with real children, so accuracy comes before volume."
Audit every library drill against its source, add federation drills, draw
diagrams only where the source shows or states the setup, Chinese for all
(unreviewed until he checks), and let Claude in chat review it through MCP.
Plan and batch reports: the side-session notes folder (drill-library-plan.md).
- SOURCE OF TRUTH is now tools/library/: tabs.json + items/<type>.json;
  `python3 tools/library/gen.py` writes ActivityLibraryData.swift (`--check`
  validates). NEVER change an item's `key` (the drill id is its hash) — clean
  `name`. A new item has no `seq` (the generator gives it one). Diagrams may be
  written in shorthand (points as [x, y]); the generator fills the lists and
  stable step ids. The Claude Doc is history now.
- NEW FIELDS (all optional, no schema change): steps / stepsZh, points /
  pointsZh (→ the drill's instructions / keyPoints, re-seeded), sourceTitle /
  sourcePage, verification (verified · corrected · unverifiable · unchecked) +
  checkNote, zhReviewed, diagram (a DrillDrawing) or notDrawn, series {name,
  nameZh, level, block, summary}, removed (hidden everywhere through
  `isHiddenFromLibrary`, the record kept so old plans resolve).
- DRILL PAGE: the bundled diagram (LibraryDiagramCard, `drill.libraryDiagram`)
  until the coach draws his own; the source line; an unverifiable source is
  flagged in orange (`drill.source.unverifiable`); in Chinese "中文译文尚未审核"
  until zhReviewed (`drill.zh.unreviewed`).
- LIBRARY SERIES: `ActivityLibrary.series` builds series records (id = hash of
  "series|<name>") from items sharing a series name, seeded by
  syncActivityLibrary; read-only in DrillSeriesView; `DrillSeries.displayName`.
- REVIEWED EDITS: `LibraryEdit` (Models/LibraryEdit.swift) kept in ONE synced
  tag `libedit:<base64 JSON>` beside the bundled text; every reader goes
  through `DrillItem.libraryEntry` (the row with the edit laid over it); THE
  writer is `setLibraryEdit` (tags only — the library refresh keeps reaching
  the drill). Rewriting an English list without Chinese drops that list's
  Chinese; Chinese in an edit is unreviewed.
- CONNECTOR (ConnectorLibraryTools.swift): list_library (flags, filters),
  get_drill's `library` block (source, verdict, EN + ZH, diagram in the play
  format, series, edit), edit_library_drill (note required), revert_library_edit,
  list_library_edits. Verified over HTTP on the Mac demo copy, 30 Nov 2026
  (list, edit with a diagram and cones, get_drill, list edits, a refused
  mismatched Chinese list, revert, update_drill refusing a library drill).
- CHECKING DIAGRAMS: LibraryAuditTests.testEveryDiagramRenders writes a PNG per
  step with TEST_RUNNER_HOOPWISE_RENDER_LIBRARY=1 (prints the folder).
- BATCHES: tools/library/audit/WRITER.md and CHECKER.md are the two briefs;
  each batch folder holds proposal.json, writer-report.md, check.json,
  checker-report.md and applied.md; `scripts/apply_batch.py <NN-type> <type>`
  applies only what the checker accepted. Sources are cached in
  build/library-sources/ (`scripts/fetch_jrnba.py`, `scripts/pdfpages.swift`).
  tools/library/glossary.json = Chinese terms with where each was found. New
  drills need octagon ratings: HOOPWISE_SHOT=rateLibrary +
  HOOPWISE_RATE_MISSING=1 + HOOPWISE_RATE_BATCH=1 on the Mac demo copy (a
  batch of two came back empty), the log line into tools/attributes/logs/,
  then merge.py with the existing ratings. DEBUG HOOPWISE_DRILL_KEY=<key> on
  drillDetail opens a library drill. Batch 01 dribbling done 30 Nov 2026.
Tests: LibraryAuditTests.

## The HoopWise Guide (from 1 Dec 2026, Luther)
A curriculum: a skill LADDER (8 areas × 8 stages, USA Basketball), age rules
with three TRACKS per age (C / B / A), and per age and track a PATHWAY — four
phases of 20 held sessions. A phase names RUNGS ("passing.3"), never drills;
the age's SLOTS (rung map) say which technical work and which game teach a
rung; library items tagged for the rung are what a session shows, and an
empty slot is shown empty, never guessed. Documents: docs/guide/ (HANDOFF.md
first). Architecture chosen (Luther's go, 1 Dec 2026): BUNDLED content + synced
overlays riding existing JSON — no schema change.
- PHASE 0 DONE: tools/guide/ is the source of truth (sources, ladder, ages,
  checks, slots/<AGE>.json, pathways/<AGE>-<T>.json); `python3 tools/guide/
  gen.py` validates and writes Hoopwise/Models/Guide/GuideData.swift (`--check`,
  `--report` = slots filled / to write). Models/Guide/Guide.swift decodes it
  (`Guide.shared`, `slot(for:age:)`, `pathway(age:track:)`, `closedTactic`,
  `libraryItems(for:age:role:in:)`). Library items gained optional `rungs`,
  `role` (technical | game), `suits` (Guide ages), `status` (draft | piloted |
  confirmed — not `verification`) and `dose` (GuideDose), checked by
  tools/library/gen.py against the ladder. Where a program's words took reading
  into rungs, the pathway entry says so in `reading`. U10 C/B/A loaded.
- PHASE 1, U10 C phase 1 (Luther chose C): library batch 16
  (tools/library/audit/16-guide-u10c/<type>/ — one folder per item type, since
  apply_batch.py works per type; writer → independent checker: 25 accept, 3
  fix): 16 new items filed U8 / suits U8+U10 / status draft (DBB Minileitfaden
  2022 — cached build/library-sources/pdf/dbb-mini2022; its CONTENTS page = PDF
  page − 2, items cite both — and USA Basketball Part 2) and 12 existing USA
  Basketball items tagged. Five series (ball handling 1–2 in 7 levels, stops and
  pivots, passing and catching, shooting form, floor and spots). The five slots
  phase 1 uses name their items (`libraryKeys`, `libraryKey`): 5 of 32 U10
  slots filled. No doses yet (the sources give none; Luther's call). Nothing
  drawn (the mini guide shows photographs).
- THE FILLER (pure, no UI yet): Services/GuideFill.swift — `plan(pathway:
  phase:session:state:library:)` → three blocks: Block 1 the routine rungs'
  slot SERIES at the class's level (`ClassState.seriesLevel`, rung id → level;
  "from top" starts at the last level) + the coach's small game; Block 2 the
  targets rotating one a session (technical at the class's level, then the
  game; a games-again entry gives each rung in turn, game only); Block 3 the
  forms with team rungs / teaching points as what to look for. A slot naming
  nothing in the library comes back `.empty(reason)`. Tests: GuideFillTests.
- PHASES 2–3, A CLASS FOLLOWS THE GUIDE + THE SHEETS (1 Dec 2026, Luther: "go
  with your suggestions"). Decisions taken: words on screen "Guide" (训练指南),
  "U10 · C · Beginner" (C级 · 初级) — Pathway / track stay code names; Guide
  classes do NOT get Generate Plan (the Guide card stands in its place); no
  dose is invented — until a phase sets one the session sheet says "the coach
  sets it"; group programs only (private lessons are outside the Guide).
  STORAGE, no schema change: `ProgramSkillTargets.guide: GuideClass` (age,
  track, phase, seriesLevel rung → level) and `SessionCurriculum.guide:
  GuideSessionRef` (pathway "U10-C", phase, session 1–20, the keys it put in
  per block) — both written only when set (Models/Guide/GuideClass.swift).
  `GuideCurriculum`: `applying` (the three blocks as library drill ids, block
  minutes, Block 3 rules once, the ref), `isUntouched` (the coach has not
  changed it), `assign` (upcoming scheduled, not skipped, in date order,
  numbered from the held count + 1, ≤ 20), `heldCount`. WRITERS
  (Managers/SwiftDataManager+Guide.swift): `followGuide` (sets the pathway /
  phase, then fills), `fillGuideSessions` (refills untouched Guide sessions and
  empty ones; a planned or coach-changed session is kept unless
  replacePlanned), `moveGuideSeries` (the group is ready: the slot's series up
  or down, the untouched upcoming sessions follow), `stopGuide` (plans stay).
  Plans that move on (SessionPlanShift) carry the ref, so a phase counts held
  sessions. SCREENS (Views/Guide/GuideViews.swift): `GuideProgramCard` on the
  program page above Training level (`program.guide`: Follow the Guide →
  `GuideFollowSheet` age · track · phase · replace toggle; following: pathway,
  phase, n of 20 held, WHERE THE GROUP IS — each series with − / + —, Phase
  sheet, ⋯ change / fill again / stop); `GuideSessionCard` at the top of a
  Guide session's Plan tab in place of Generate Plan (`session.guide`: the
  three blocks with rung, series level, empty places in orange, "you changed
  this session", ↑ next level, Session sheet). SHEETS (Views/Guide/
  GuideSheets.swift), A4, English with Chinese under it, vector (SwiftUI pages
  through ImageRenderer into the PDF context, text stays text): PHASE SHEET one
  page — purpose, the age's format, then rows Goal | Items | Details (new
  targets, routine — "the series above" when it repeats a target —, game), then
  the phase checks; SESSION SHEET — the session at a glance (blocks, activity,
  one-line detail, dose, minutes, look-for), then one page per activity (how it
  runs, steps and key points side by side EN | 中文, harder versions, the
  diagram when the library has one). Chinese of the Guide's own words (ladder
  stages 1–5, blocks, tracks, U10 C phases and checks) was added UNREVIEWED
  (`zhReviewed: false`; every sheet's footer says so). The 16 batch-16 items
  were rated on the octagon (HOOPWISE_SHOT=rateLibrary on the Mac demo copy →
  tools/attributes/logs/2026-12-01-guide-u10c.txt). DEBUG
  HOOPWISE_DEMO_GUIDE=U10-C (demo store only) on programDetail / sessionPage /
  upcomingSession makes the gallery class follow it. Tests: GuideClassTests
  (storage, fill order, coach's change kept, level up, held count, rule once,
  both sheets render as A4 with text, both cards draw; TEST_RUNNER_HOOPWISE_
  RENDER_GUIDE=1 writes the PDFs and card PNGs). Seen: both sheets rendered,
  the program card on the iPhone simulator, both cards as renders. NOT seen:
  the follow sheet on screen, the session card inside the real Plan tab (the
  demo stores' gallery came up without upcoming classes), anything on paper.
- PHASE 4, THE PHASE CHECKS (1 Dec 2026): the handoff's measured checks are
  FOUR BUILT-IN TRACKED DRILLS (Models/Guide/GuideCheck.swift — ball handling:
  time to finish, right / left hand; footwork: made of 10; passing: passes in
  20 s; shooting: made of 10), fixed ids, the definition in the `track:` tag,
  seeded by syncActivityLibrary beside the tracked shooting drills, text from
  checks.json (+ unreviewed `whatZh`), "HoopWise original", the borrowed parts
  credited, NO PASS MARK anywhere. Rebounding's check is a coach rating — no
  drill. Results use everything CustomTracking already does (station on the
  plan row, athlete profile, same-grade standing). `GuideCheck.rungs(for:)` =
  one rung per measured area the phase works on, at its highest stage. A
  pathway's entry / exit test session gets them first in Skills
  (`GuideFill.Plan.checks`); the coach can add or remove them on ANY Guide
  session (Guide card → "Add the phase checks" / Remove,
  `setGuideChecks` → `GuideCurriculum.settingChecks`); `GuideSessionRef.
  checkAreas` records them, so isUntouched still holds and a refill keeps
  them. The session sheet opens with a "Phase checks" block. Library: a
  "Guide checks" section (`library.guideCheck`); kept out of Personal, My
  tracked drills and the plan engine. NOTE: what a check is run WITH is the
  rung's (its dribbles, its shot) — results under one definition compare
  across rungs. Tests: GuideClassTests. Seen: the session card as a render.
  NOT seen: the checks on the real Plan tab, logging a result.
- PHASE 5, THE CONNECTOR (1 Dec 2026, the handoff's step 8: "so Claude in
  chat can review the content independently"). Services/ClaudeConnector/
  ConnectorGuideTools.swift (Mac). READ (the Guide is bundled — corrections go
  back into tools/guide/ by hand, nothing edits it here): get_guide (part
  overview | ladder | ages | checks; overview = sources, tracks, blocks,
  pathways, each age's rung-map report), get_guide_pathway (phases with every
  rung resolved — label, what it learns, closed tactics; `reading` notes),
  get_guide_slots (an age's slots: technical text + cited pages, the library
  items named with status / verification / drill_id, the game with its source
  page, gaps, `tagged_not_named`; filters rung, only_empty),
  get_guide_session_plan (GuideFill for one session 1–20, optional
  series_levels), get_guide_class (a program's pathway, phase, held, series,
  upcoming sessions with their Guide number / changed / empty places / checks).
  WRITE, through the writers the screens use, group programs only (a private
  program is refused): follow_guide, fill_guide_sessions, move_guide_series
  (± 1, refused past the series' ends), set_guide_checks, stop_guide.
  get_drill now also takes a library KEY. 64 tools. Verified over HTTP on the
  Mac demo copy: tools/list, every read tool, the refusals (private program,
  unknown pathway, session 25), get_drill by key. NOT run over HTTP: the five
  writes (the Mac demo store has only private programs and no tool creates a
  group program); the writers themselves are covered by GuideClassTests.
- THE COACH'S RATING (2 Dec 2026, the handoff's second kind of check: "in
  the Block 3 game the coach rates each player on the phase's team rung: not
  yet, sometimes, most of the time"). Models/Guide/GuideRating.swift:
  `GuideRatings.rungs(for:age:)` = the phase's team rungs, then rebounding at
  the highest stage the phase works on (its check is a coach rating, no
  measure); rungs one slot teaches together are rated ONCE at the higher stage
  (U10 C phase 2 = teamDefence.2 + rebounding.2). Stored on the SESSION:
  `SessionCurriculum.guideRatings` (athlete, rung, value; its own key, written
  only when there are some — no schema change). THE writer is
  `setGuideRatings` (no revision — one tap; the ten revisions are for games
  and attendance); whole-session saves (keepLiveFields), the page refresh,
  Regenerate and a Guide refill keep the stored ratings; rating does not make
  the plan "changed by the coach". Who is rated: present once roll call
  started, else expected. Session's Guide card → "Coach rating" (rungs, "n of
  N athletes rated", `guide.rating.open`) → GuideRatingSheet (per rung, each
  athlete, three words; tap the chosen word again to clear;
  `guide.rating.<notYet|sometimes|mostOfTheTime>`). Athlete profile →
  GuideRatingsProfileSection (`athlete.guideRatings`: per rung the latest
  word, date, dots of the last six; skipped classes out). No pass mark. The
  card's "Look for" line no longer repeats a slot's label. Tests:
  GuideClassTests (rungs, set/clear, storage, stale save + refill, profile
  history, renders). Seen as renders only.
- THE U10 RUNG MAP IS FILLED (2 Dec 2026, library batch 17 —
  tools/library/audit/17-guide-u10/, one folder per GROUP of slots:
  ballHandling, footwork, passing, shooting, rebounding, teamDefence,
  teamOffence; BRIEF.md = the writer brief on top of WRITER.md). Source: the
  WHOLE USA Basketball guidebook, second edition (cached build/library-sources/
  pdf/usab-ltad/, text/usab-ltad; PDF page n = printed 2n−4 and 2n−3; Intro
  63–104, Foundational 105–204, Advanced 205–308) + the DBB mini guide. Seven
  writers and seven independent checkers (never more than two agents at once):
  ~120 items, every one accepted or fixed by its checker, none of the new ones
  rejected; a Jr. NBA tag for rebounding.5's game was rejected (it does not
  isolate the skill), so that slot keeps NO game, as the rung map says. All 32
  U10 slots name their technical work and game (`gen.py --report`: 32 filled);
  GuideTests.testTheU10RungMapIsFilledAndEverySessionFills fills every session
  of U10 C, B and A with nothing empty but that honest gap. Many USA Basketball
  items are skill DESCRIPTIONS without a drill set-up (the book gives none) —
  said in their checkNotes. Nothing drawn (photographs only). Octagon ratings:
  tools/attributes/logs/0000-base-2026-12-02.txt holds every rating before this
  batch (the earlier logs were not kept), so `merge.py $(ls logs/*.txt | sort)`
  reproduces the file; then 2026-12-02-guide-u10-a/b/c. Tools:
  tools/guide/scripts/wire_slots.py <batch> <AGE> writes each group's checked
  slots.json into the rung map (only keys that exist after apply); apply_batch
  now drops only `rejectFields` when a checker rejects a TAG on an existing item
  (it used to mark the whole item unchecked).
  A SLOT'S LADDER: GuideFill.ladder = every item the slot names, in the slot's
  order, is what a class climbs one level at a time ("Ball handling and
  dribbling 3 · level 4 of 12"; a slot of one library series is named after it).
  It used to show only the first item's series.
  CLOSED TACTICS: "Half-court spacing and motion with screens" (Advanced) is NOT
  in teamOffence.5 — screens are closed before U14; its Guide tags were taken
  off. teamOffence.4 / .5 carry a `technical.gap` note: two drills mention
  screening in passing; at U10 play them without screens (Luther's review).
  TESTS FOLLOW THE CALENDAR (handoff): `fillGuideSessions` gives the phase
  checks to the first session at least `testEveryWeeks` (10) after the class's
  last test (a held session with checks, else GuideClass.startedAt), then every
  10 weeks from it (`GuideCurriculum.calendarTests` / `lastTest`). A pathway's
  own test day and checks the coach put in restart the clock.
  `GuideSessionRef.calendarTest`: true = put in by the calendar (a refill works
  it out again); false = the coach took them out (never put back; the test
  falls to the next class); the card says "Test week: every 10 weeks …"
  (`guide.checks.calendar`), the connector `test_week`.
  FIXED ON THE WAY: the library sync deleted the library's own series record
  "Stationary dribbling" as an old sample (same name) and re-created it on
  every sync — it now never deletes a record tagged `library`; the tracking tag
  encodes with sorted keys, so the four check drills are no longer rewritten
  on every launch.
  Open for Luther (writer/checker reports): long ladders (passing.4 has 11
  steps), skill-only items, the Chinese (all unreviewed; two renderings noted
  in the glossary for "gate" and the DBB basket substitutes), Cutthroat's
  Chinese name, whether to add the drills the rung map does not name
  (Eggbeater, weak-side lay-up, free-throw rebounding …).
- AGE CATEGORIES HOLD THE GUIDE (2 Dec 2026, Luther, two iPad markups: "put
  the Guide, the path and phase into the Age category so it can be navigated,
  edited from here" and, on the Hub, "Move Age category here"). Age categories
  LEFT Organization (its section and its "Ages" tile are gone) for their own
  Hub tile, a GUIDE section under PEOPLE (`hub.ages`, glyph `.ages` — steps
  with an O on top; a wide tile on the phone). Views/Guide/
  AgeCategoryGuideViews.swift: AgeCategoriesScreen (rows say how many
  pathways the age has; Add) → AgeCategoryScreen (header, Edit → the same
  AddEditCategoryView; GUIDE · <age> PATHWAYS: C · B · A with stages and the
  pathway, "not written yet" when none; AGE RULES; the RUNG MAP; classes
  following it) → GuidePathwayScreen (summary, phases with tests and targets)
  → GuidePhaseScreen (Block 2 targets, Block 1 routine, Block 3 game, phase
  checks; toolbar Phase sheet — `GuidePhaseSheetShare(pathway:phase:)`, no
  class) → GuideRungScreen (what the player learns, closed tactics, the
  slot's technical work with citations and library items — tap opens the
  drill —, the game, other tagged items, what is still empty).
  `Guide.ageId(for: CustomAgeCategory)` = short name, else "Under N", else the
  same ages; U18 / Adult have none. READ-ONLY: what "edit" should cover was
  asked of Luther, not built. HOOPWISE_SHOT=ageCategories. Tests:
  AgeCategoryGuideUITests (iPad mini). OrganizationUITests fails on the
  mini's demo store at "Main Court" (no such venue there — data, not this).
- EACH AGE HAS ITS OWN COLOUR (3 Dec 2026, Luther, iPad markup on the age
  list: the badges of U10 and older read "…" — "Truncated" — and "make age
  category colors identifiers"; U6 and U12 were both yellow). `AgePalette`
  (Models/Organization.swift): U6 amber #F2B705 · U8 pink #EC6FA8 · U10 orange
  #F5821F · U12 teal #12B5B0 · U14 green #3FAE5A · U16 blue #3B7DED · U18
  violet #8B5CF6 · 18+ slate #6B7785 — the defaults, and what every reader of
  `categoryColor` shows (program rows, avatars' fallback, the card's accent).
  Age categories are DEVICE-LOCAL (UserDefaults `age_categories_data`), so on
  load each device moves a stored category to its age's colour ONLY while it
  still carries the old default (`AgePalette.refreshed`); a colour the coach
  picked stays. The editor's swatches are the eight + two spares, and a swatch
  another age wears shows that age's short name. AgeBadge: `.medium` is
  subheadline bold with 6 pt padding and every size shrinks to fit (never
  "…"); a filled badge's type is near-black on a pale colour (`AgeBadge.ink`).
  Seen on the iPad mini simulator. Tests: AgePaletteTests.
Tests: GuideTests.
- THE OTHER AGE GROUPS, DRAFTED (2 Dec 2026, Luther before going to bed:
  "Do the other age groups too" → "Yes, draft them"). U6, U8, U12, U14 and U16
  now have programs C / B / A (tools/guide/pathways/<AGE>-<T>.json) and a rung
  map (tools/guide/slots/<AGE>.json), each carrying `"draft": true` — the app
  shows `GuideDraftBadge` ("Draft · not yet reviewed", `guide.draft`) on the
  class's Guide card, the follow sheet and the age category's pathway page;
  `Pathway.isDraft`; U10 stays Luther's. Each age: a designer agent following
  tools/guide/drafts/BRIEF.md (U10's method, the framework, the age rules, only
  listed sources), an independent reviewer (tools/guide/drafts/<AGE>-review.md),
  the designer applying it; the write-up for Luther is docs/guide/<AGE>_PROGRAMS
  .md, ending with "Choices made for Luther to review" (every game–rung pairing,
  every phase-order decision, the questions). Existing items reused are listed
  in tools/guide/drafts/<AGE>-reuse.json and tagged by tools/guide/scripts/
  apply_reuse.py (adds the age to `suits`). Library batch 18
  (tools/library/audit/18-guide-ages/<AGE>-<group>/, brief BRIEF.md there)
  wrote what the drafts still needed — U12 stage 6, U14 stage 7 / screening /
  team offence 6, U16 stage 8 and team slots — writer and independent checker
  per group as in batch 17; wire_slots.py takes only that age's groups.
  Decisions taken while Luther slept (all in the docs): rebounding 5 keeps no
  game at every age (Chaos Rebounding rejected twice); U8 keeps King ball (on
  Luther's own U8 list); U14 and U16 C merge footwork / passing / shooting 1–2
  (an exception, with U10's ball handling 1–2 as precedent); U16 splits team
  defence 7–8 so the 1-2-1-1 press has a full-court game; U6 A is a HoopWise
  original STRUCTURE (activities still sourced). docs/guide/TERMS.md defines
  every word (linked from HANDOFF.md).
  FIXED WITH IT: a slot that names no library item yet may leave
  `libraryKeys` out — Guide.Technical decodes it as none (it failed the whole
  Guide: a crash in debug, an EMPTY Guide in release); gen.py also writes [].
  GuideTests.testEveryAgeGroupsSessionsFill fills every session of all 18
  pathways (strict for the ages whose libraries are complete).

- LUTHER'S iPAD MARKUPS ON THE GUIDE (2 Dec 2026, six points; "even a coach
  who is not trained would come to understand"):
  · SESSION: the Guide list above the plan is GONE (it repeated the plan).
    GuideSessionCard is a slim bar — "Following the Guide · U8 B · Phase 3 ·
    Session 1 of 20", Session sheet, a line saying Warm-up = Block 1, Skills =
    Block 2, Game = Block 3, "you changed this session", places not in the
    library, phase checks, coach rating. `GuideSessionContext` (plan drill id →
    the Guide place). The plan's sections read "WARM-UP · BLOCK 1" / "SKILLS ·
    BLOCK 2" and a GAME · BLOCK 3 section (gameDrillIds, `plan.add.game`) shows
    for Guide sessions, with "Look for: …"; each technical drill row says its
    ladder step ("Ball handling and dribbling 3 · step 1 of 12", `guide.step`)
    and, opened, explains the ladder with "Group has it · next step"
    (`guide.ladder`, `guide.ladder.next`) — the bare ↑ arrows are gone.
  · COACH RATING: one row per child, the skills side by side (it repeated the
    whole list per skill); "What this is for"; the group's standing per skill
    (`GuideStandingBar`, `GuideRatings.standing` — each child's latest word over
    the program's held sessions; READY when two thirds of the rated group, at
    least half the group rated, are at most of the time). The class's Guide card
    shows TEAM SKILLS · YOUR RATINGS (`guide.teamSkills`).
  · CLASS CARD: "Where the group is" → THE DRILL LADDERS, explained: step N of
    M, a tick track, Now: <drill>, Next: <drill>, Back / "Group has it · Next".
  · PHASES FOLLOW THE GUIDE: `GuidePhaseAlignment` (pure) + `alignGuidePhases`
    — run by followGuide and by the card's ⋯ "Match the phases to the Guide"
    (confirmation says what changes). Phases holding a held session stay as
    they are (the one in progress ends on its last held session's day);
    upcoming phases with nothing held are removed (records only — sessions
    move into the new windows); the Guide's phases from the class's phase to 4
    are created over the upcoming sessions, 20 a phase, titled with the Guide's
    purpose, focus mapped from their rungs, checks as objectives; no sessions
    yet = no dates. `GuideClass.phaseIds` remembers them, so aligning again
    re-uses them (the current Guide phase keeps its start and held sessions).
    `fillGuideSessions` now fills across phases (GuidePhaseAlignment.schedule)
    and moves the class to its next phase once 20 of the current were held.
    Never deletes a session, attendance, game or note (GuideClassTests).
  · AGE CATEGORIES REDESIGNED (AgeCategoryGuideViews.swift): each page answers
    one question — the list (which age? cards with each level's span drawn),
    a category (which level fits your group? C · B · A cards on the 8-stage
    bar `GuideStageBar`; how a season runs `GuideStructureStrip`; what a
    session looks like `GuideSessionShape`; the rules; the skill map; your
    classes), a level (the season as a numbered timeline), a phase (one
    session's three blocks in order, in plain words, then the end checks), a
    skill (what the player learns, the drill ladder numbered, the game, sources
    last), the skill map (tiles per stage). On screen: "level" for a track,
    "skill" for a rung, "skill map" for the rung map. Seen on the iPad mini:
    the list, a category, a level, a phase, a skill. The session plan and the
    class card were seen only as test renders (the mini's demo store held no
    class that day).

## Tracked shooting drills (20 Nov 2026, Luther)
"Drills that are part of Hoopwise — added to a session they appear as an
add-on in the plan with a functioning mechanism … made vs miss or made in a
set amount of time … add to athletes and make it part of the student eval."
Decided: five spots for 2PT and 3PT, free throws one number; one clock per
spot; twos at Short / Mid; numbers BESIDE the rating only; in groups the
athletes SELF-REPORT, so entering a number must be one tap.
- Models/ShootingTest.swift: `ShootingDrill` (twos, freeThrows, threes —
  fixed ids, tag `tracked:<raw>`, seeded by syncActivityLibrary with
  `attr:shooting=3`; names/descriptions bilingual via localizedName),
  `ShootingSetup` (mode attempts | timed, shots or seconds a spot, range for
  twos; `key` = the comparison key; the coach's last setup per drill is
  remembered in UserDefaults `shooting.setup.<drill>`), `ShootingRun` (one per
  tracked drill in a plan: entries = per athlete, makes per spot, nil = not
  reported), `ShootingResult` (attempts → share over the spots reported;
  timed → makes a minute). Stored in `SessionCurriculum.shooting` (curriculum
  JSON, no schema change).
- Library: a "Tracked shooting" section at the top of the drills page and
  the plan picker (`library.tracked`); not listed under Personal.
- Plan: tracked drills in Warm-up/Skills show ADD-ONS under Skills
  (Views/Coaching/ShootingAddOnCard.swift): setup menu (locked once a result
  exists), a per-spot clock for timed (buzzer; when it ends, the pencil opens
  the pad on that spot), one row per athlete (present ones once roll call
  started, else expected) with a cell per spot, result, "Last …" and ↑/↓ vs
  last time, a group line. THE PAD (`ShootingEntryPad`): number buttons
  0…shots (timed 0…20+); a tap writes and moves on — made-of-N walks athlete
  by athlete through the spots, timed walks the athletes at the clock's spot;
  closes after the last empty cell; ‹ › and Clear.
- Private sessions: the Plan tab has no Plan Balance and no Plays.
- Athlete: Services/ShootingHistory.swift (series per key oldest first,
  previous, evidence); profile → ShootingProfileSection (latest, best, last
  3, sessions, a trend chart, five spot dots hot/cold vs their own average);
  Quick Peep → under the SHOOTING rating, up to three lines "FT · 10 shots:
  64% (last 3) · up from 48% · 2nd of 9 same grade" (peers = same current
  school grade). Never sets the rating.
- Plan engine: `shootingSignal` — the roster's latest made-of-N results
  average < 35 % over ≥ 3 athletes → shooting focus, "low shooting-drill
  results" in the rationale.
DEBUG HOOPWISE_DEMO_SHOOTING=1|clear on sessionPage (HOOPWISE_SESSION_TAB=0).
Tests: ShootingTestTests, ShootingAddOnUITests (iPad mini).
SEVEN DRILLS + THE GROUP CARD (21 Nov 2026, Luther: "add other types … actual
real ones … midrange in general (one rebounds, the other shoots) … the UI
could use improvement — 12 athletes, data visibility, interactivity, ease of
use"; and the athlete's Shooting section in the Quick Peep too):
- Drills, close to far: Free Throws, Lay-Ups Both Hands (right / left hand),
  Mikan Drill (under the rim, default timed 1 min), 5-Spot Twos, Mid-Range
  Shooting (partner rebounds, any mid-range spot, one total, default 20
  shots), Pull-Up Jumpers (going right / going left), 5-Spot Threes. Spots
  are table-driven per drill (`spots`); ids 1–3 unchanged (results keep
  their drill), 4–7 new. Lay-ups and Mikan rate as FINISHING (3), pull-ups
  add ball handling. The library section filters by the chosen skill.
- The card: header (drill symbol, title, setup + Change before any result,
  LOG MAKES, fold); a SUMMARY readable folded (Logged n/N with a bar, Group
  vs the same athletes last time with ↑/↓, Best today); the per-spot clock
  (timed); a TABLE — spot column heads once, cells tinted by value (heat),
  result with ↑/↓ and "last …", sort menu (roster / best first / still to
  log first, `shooting.sort`), a SPOT AVERAGE footer.
- The pad (`ShootingEntryPad`, full sheet): spot chips, EVERY ATHLETE AS A
  PHOTO (green badge = their number at this spot, dimmed once in) — the
  athletes self-report in any order, so tap whoever walked up — then the
  numbers. Made of N: next empty spot of that athlete, then the next
  athlete; timed: the next athlete at the clock's spot; closes when nothing
  is left.
- Quick Peep: ShootingProfileSection under the skills (both layouts); its
  spot dots now carry the spot labels.
THE SHOT CHART (21 Nov 2026, Luther: "this type of map … tap on a zone,
enter numbers, the app calculates the percentage per student … useful to
show athletes"; decided: 10 zones, made + attempted per zone, other drills
fill the athlete's map, absolute bands by default with "own average"):
- The eighth tracked drill `.shotChart` (id 8): ten zones = its spots — at
  the rim (2.5 m from the rim centre), left baseline / left elbow / right
  elbow / right baseline mid-range (rays at 45° · 90° · 135° from the rim),
  left corner / left wing / top / right wing / right corner three (corners
  outside 6.6 m below where the arc meets them; rays at 60° · 120°). A new
  mode `.chart`: MADE AND ATTEMPTED per zone (`ShootingEntry.attempts`,
  optional — older entries decode without it; `setAttempts`;
  `ShootingResult.shots(at:)` is the one place a spot becomes made/attempted);
  or the drill's .attempts mode = the same shots in every zone.
  `ShootingMode.isShare` replaces "== .attempts" wherever a share is meant.
- Views/Components/ShotChartMap.swift: the zones are CGPath boolean ops in
  court METRES (FIBA: arc 6.75, corners 6.6, lane 4.9 × 5.8), basket at the
  BOTTOM like a broadcast chart (plays draw it at the top); each zone a
  tappable shape, % and made/att on it, ↑/↓ deltas, the court lines over
  it; colour `ShotChartColour` bands (<25 / 25 / 35 / 45 / 55+ %, legend) or
  ownAverage (±15 % hot/cold); `forImage` = light for sharing. A zone
  element's accessibility frame is its bounding box (L-shaped zones: the
  centre may lie in a neighbour — UI tests tap inside, after scrolling).
- In the plan: ShotChartAddOnCard — athletes as photos (+ Group pooled,
  each with today's % badge), the map, By % | Vs own average, Vs last time,
  a summary line. Tap a zone → ShotZonePad: athletes, a small map (tap
  another zone), made then attempted (made…made+20), then the athlete's
  next empty zone.
- The athlete's map (ShootingHistory.zoneMap / zones(of:student:)): the
  Shot Chart zone = zone; 5-Spot Threes → the five three-point zones;
  5-Spot Twos at MID (not short) → corners to baseline mid, wings to the
  elbows, the top split between the elbows; lay-ups and Mikan → at the rim;
  timed results never (no attempts); free throws BESIDE the map
  (`freeThrows`). Profile and Quick Peep: AthleteShotChartCard leads the
  Shooting section (All sessions | Last session; ↑/↓ = all vs before the
  latest session); tap → AthleteShotChartScreen (zone list, colour, SHARE —
  a light 600 pt card rendered at 3× via ImageRenderer: name, month, map,
  legend, free throws, academy).
THE WHEEL (21 Nov 2026, Luther: "a scrolling wheel would be elegant and
practical"): Views/Components/NumberWheel.swift — a horizontal ruler of
numbers snapping to the middle (scrollPosition + viewAligned), a haptic
tick per number, tap a number to jump, VoiceOver adjustable; numbers are
`<identifier>.<n>` (lazy — only those near the middle exist). The shooting
pad uses it when there are MORE THAN TEN numbers (≤ 10 shots keeps the
one-tap grid): it starts on what is in, else that athlete's number at this
spot LAST TIME, else half the shots (timed: the others' median here); quick
chips save at once (0 · half · all; timed: 0 · last time); LOG n saves and
moves on. The shot chart pad: MADE and ATTEMPTED wheels side by side (start:
what is in, else their last chart's zone, else 4/10), the live %, one LOG
(refused while made > attempted); fixed shots per zone keeps the grid.
DEBUG HOOPWISE_DEMO_SHOOTING=chart puts the Shot Chart in the demo plan.
THE LOG POPUP IS A NUMBER PAD, NOTHING ELSE (23 Nov 2026, Luther, two
markups: a phone-style keypad floating over a field — "I prefer this floating
number pad … especially the trackable drills" — then: "the log pad should be as
clean as in the screenshot, just a number pad. everything else is noise there.
the spots already appear on the drill screen, and the athletes too … other
drills still use different views and methods"). Views/Components/
FloatingNumberPad.swift: `FloatingNumberPad` (1–9, then [✓ / → / .] 0 ⌫; keys
"<id>.key.<digit>", ".key.confirm", ".key.next", ".key.dot", ".key.delete";
`chrome: false` inside a popover) and `NumberPadEntry` (pure typing rules: the
FIRST key replaces what is in the cell, later keys append, past the top starts
again from the key, no leading zeros, decimals only when asked —
NumberPadEntryTests). EVERY tracked drill logs the same way: tap a cell in the
station's table (or Log / Log makes = the next empty cell) → the keys pop out
of THAT cell (`.cellNumberPad`, `PadCell`); what is typed shows in the cell
(orange ring); ✓ logs and the next cell opens (made of N: the athlete's next
spot, then the next athlete; timed / one spot: the next athlete at that spot;
custom drills: next empty spot); ⌫ to empty + ✓ clears; a tap outside keeps
what was typed. The next popup opens only when the previous one has GONE
(`onClosed` = the content's onDisappear) — opening it while the last one is
still closing is refused by iOS and nothing appears. The SHOT CHART: the keys
pop out of the tapped ZONE (`ShotChartMap.pad`, anchored on the zone's bounding
box), with made / attempted as two small boxes (→ moves on; made > attempted
refuses ✓) and the athlete's next empty zone after ✓. The coach's own
TIME-TO-FINISH drills: seconds with tenths on the same pad, and a STOPWATCH on
the station page that drops each stopped time into the next athlete's cell
("Next: <name>"). Gone: the big pad sheets (ShootingEntryPad, ShotZonePad,
CustomTrackPad — athlete photos, spot chips, prompts, quick chips), the ≤ 10
one-tap grid, the wheel (NumberWheel) and the second paired pad. Number FORM
fields open the same pad as a popover (`NumberPadField` / `NumberPadTextField`):
the contract sheet's price per session, payment amount and travel fee, and
SalesView's price, amount paid and jersey number. Tests: ShootingAddOnUITests,
CustomTrackingUITests (keys by identifier; a tap near the bottom-left corner
closes the popup).
RESULTS ARE LIVE DATA (21 Nov 2026, Luther: add-ons with recorded results
vanished from a session hours later). Causes: (1) Regenerate rebuilt the
curriculum keeping only notes and plays — results and tracked drills went;
(2) every whole-session save (auto-close at end + 12 h, auto-start, Home /
attention actions, another device whose copy predated the results) wrote
its curriculum back, and SDSessionEvent.apply assigned EVERY column, so
the stale plan was changed and uploaded too. Fixes: `setSessionShooting`
is THE writer of `curriculum.shooting` (field-level, a revision first; the
add-on binding calls it, never saveSession); `updateSessionEvent(keepLive
Fields: true)` keeps the STORED shooting like games and marks; `apply`
assigns only fields that DIFFER (a status change no longer rewrites the
plan); the page refresh always takes the stored shooting; Regenerate keeps
tracked drills and results; an add-on with results shows even when its
drill left the plan. Restore Earlier Version lists shooting results per
version and offers "Bring back the shooting results only". Sync: results
live in `curriculumData` (an existing synced column) — no schema change.
Tests: ShootingPersistenceTests.
DRIBBLE OUT & SHOOT (21 Nov 2026, Luther): `.dribbleShoot` (id 9) —
dribble to half court or the far baseline and back, shoot, own rebound,
repeat; one total; default makes in 1 min at half court; `CourtLength`
(`ShootingSetup.court`, optional — in the key, so half and full compare
apart); rated shooting / ball handling / footwork 2; not on the map.
Tests: ShootingTestTests (chart maths, map feeding, deltas, zone geometry),
ShootingAddOnUITests.testShotChartLogsAZoneFromTheMap.
BIG NUMBERS ON THE SHOT CHART (23 Nov 2026, Luther: a client's target was 60
made a spot and the pad "wouldn't let me log such high numbers"). The zone
pad capped made at 40 and attempted at 50 — a value past the cap restarts
from the key pressed, so "60" became "0". Both now take up to
`ShotChartAddOnCard.mostShots` (999). The setup's shots a spot / zone and a
custom made-of drill's amount go to 500 (were 100). Test:
ShootingAddOnUITests.testShotChartLogsAZoneFromTheMap logs 60 of 100.
THE CHART'S NUMBERS, LARGE, AND SHARE (23 Nov 2026, Luther, markup on the
one footnote line under the session's shot chart: "make these bigger and
more detailed — I'd like to share this with my client").
Views/Components/ShotChartBreakdown.swift: `ShotChartTotals` (pure: total,
threes = zones 5–9, mid = 1–4, rim = 0, best / weakest zone when two differ)
and `ShotChartBreakdown` under the map — the total at 52 pt
(`shotchart.total`), "N made of M shots", ↑/↓ against last time or the round
before, tiles by range (only with two or more ranges), Best / To work on,
and every logged zone as name · band-colour bar · made/att · %. "Share this
chart" (`shotchart.share`) = `SessionShotChartShareCard` — light, 600 pt at
3×: name, date, map, legend, the same numbers, academy — through ShareSheet.
Group works the same (pooled). The share picture was not looked at on screen.
TRACKER ON THE ROW, STATION AS A PAGE (23 Nov 2026, Luther: "annoying to set
up … the time could only be set up to 3 minutes, they took too much space and
collapsing them … was popping back up"). The ADD-ONS section of big cards
under Skills is GONE (its fold was @State, reset on every redraw). A tracked
drill's own plan row (drillRow) carries ONE tracker line
(Views/Coaching/ShootingStation.swift `ShootingTrackerLine`,
`shooting.tracker.<drill>`): setup, n/N logged with a bar, the group result
with ↑/↓ against last time, and Log (Results when read-only). The line opens
the SHOOTING STATION (`ShootingStationSheet`, page-sized, Done): the same
cards with `station: true` — no fold, no card frame. SETUP IS A SHEET
(ShootingSetupSheet, from "Change" in the card header, `shooting.setup`;
locked once results exist, as before): the summary on top, scoring
segmented, shots 1–100 (stepper + chips), time on minute / second wheels
5 s…20 min (chips 30 s…10 min), range / dribble-to; remembered per drill.
`ShootingSetup.time` prints 1:30 (1分30秒) for odd minutes. Tracked drills
with results that LEFT the plan show under Skills as "Shooting results" rows
with the same tracker line. HOOPWISE_DEMO_SHOOTING now clears results through
setSessionShooting (whole-session saves keep them). Tests:
ShootingAddOnUITests (all four through the tracker → station, plus
testSetupSheetTakesLongTimes).
THE COACH'S OWN TRACKED DRILLS (23 Nov 2026, Luther: "be able to create my
own trackable drill … control the variables … what the result would mean on
the player's oct evaluation"; decided: all four measures, ONE number per
drill, compared with own history + same-grade peers, the octagon SUGGESTS a
rating taken with one tap). Models/CustomTracking.swift (pure):
`TrackMeasure` madeOf (makes of N → share) · inTime (how many in N s, unit
default "makes") · timeToFinish (stopwatch, lower better) · count (unit,
higher or lower better); `TrackDefinition` (amount, optional named spots,
unit, direction, linked octagon skills; `key` = measure|amount|spots —
results compare only under the same key). DEFINITION = ONE drill tag
`track:<base64 JSON>` (no schema change; syncs; kept by syncActivityLibrary;
hidden from the tag chips) — New / Edit Drill → "Tracking" (toggle, measure,
amount, unit / direction, "Log by spot or side", skill chips, footer saying
what happens); writer for tag-only changes `setDrillTracking`. RESULTS =
`SessionCurriculum.tracked: [TrackedRun]` (its own JSON key; a run keeps the
definition it was taken with; entries athlete → one value a spot), THE writer
`setSessionTracking`, kept by keepLiveFields saves, Regenerate keeps tracked
drills and results. SESSION: the drill's plan row carries `CustomTrackerLine`
(`track.line`) → `CustomTrackStationSheet` (summary, table, Log `track.log`)
→ `CustomTrackPad` (athlete photos, spot chips; grid ≤ 10 shots, else the
number control; a stopwatch Start/Stop + seconds.tenths wheels for a time;
starts on what is in, else last time, else the others' median today).
Results of a drill that left the plan show under "Shooting results".
ATHLETE: `CustomTrackHistory.standings` (last-3 average, sessions, trend,
rank and percentile among same-grade peers — ≥ 3 with results for a
percentile; skipped sessions out); profile + Quick Peep "Tracked drills"
(CustomTrackProfileSection: last 3, best, sessions, same-grade rank, chart —
reversed for lower-is-better, linked skills); Quick Peep evaluation: the
lines under each linked skill and "Results suggest N · Use"
(`suggestion` = linked percentiles averaged → 2…9; Use writes the rating at
once, or into the draft while editing) — never set automatically. Drill page:
DrillTrackingCard. PLAN ENGINE: `trackedSignals` — a made-of drill the roster
makes under 35 % (≥ 3 athletes, latest each) puts its linked skills in focus,
rationale "low tracked-drill results: <skill>". DEBUG HOOPWISE_DEMO_TRACKED=
1|clear on sessionPage (demo drill "Wall Passes", 30 s, passes, Passing).
HOOPWISE_DEMO_SHOOTING also resets remembered shooting setups. Tests:
CustomTrackingTests, CustomTrackingUITests (iPad mini).
THE TYPE DRIVES IT (24 Nov 2026, Luther: "the kind of tracking should
determine the setup … shooting: how it's measured, what it impacts in the
eval — how much of Shooting plus how much of athleticism — needs a shot map?
… conditioning: laps in how long, sprints on a distance … not an incomplete
pain point"). `TrackKind` (shooting · finishing · ballHandling · passing ·
conditioning · defense · other) is chosen FIRST in New / Edit Drill →
Tracking; `kind.preset(measure:)` fills the measure (each kind lists only its
own, in its words — "Time over a distance"), amount, unit, sides and the
skills; picking another kind re-applies its preset, changing the measure
keeps the coach's skills / zones / sides. Definitions from before kinds read
as `.other` and their JSON, tag and comparison key are unchanged (new fields
are written only when set).
· MAIN / SOME: `TrackDefinition.some` ⊂ `skills`; a skill chip cycles off →
  Main → Some → off; `weight(for:)` 1 / 0.5. `suggestion` = percentiles
  weighted, and NIL unless the links add up to ≥ 1 (a lone "some" link never
  moves a rating). The plan engine reads MAIN skills only.
· SHOT MAP (shooting): `zones` = the ten ShotChart zones the drill is shot
  from, picked on `ShotZonePicker` (ShotChartMap.swift; numbered in logging
  order); spots ARE the zones (`onShotMap`, names `zoneShort`). Made-of
  results join the athlete's shot chart — `ShootingHistory.zones(of:
  TrackedRun…)` in `zoneMap` / `latestMapSession`; a FINISHING made-of drill
  lands at the rim (zone 0, both hands pooled); timed results have no
  attempts and stay off. The station shows the court for such a drill
  (Group | each athlete; the drill's other zones dimmed — ShotChartMap
  `dimmed`); a zone opens that cell's pad. On a phone a table with > 3 spots
  scrolls sideways.
· COURSE (conditioning, ball handling; not for a plain count): `TrackCourse`
  halfCourt · fullCourt · downAndBack · lineDrill · seventeens · lap — in the
  comparison key, so a time compares only over the same distance. No court
  map for conditioning (decided: the place is not the data, the distance is).
· PLAN ENGINE: `trackedSignals(runs oldest first)` — the < 35 % made-of
  signal, plus "trackedDown:<skill>:<percent>" for ANY measure: ≥ 3 athletes
  with a latest and a previous result under the same key, the group ≥ 10 %
  worse (slower / fewer / lower).
· CLAUDE PRE-FILLS (Mac — the key lives there): DrillWriter's answer gained
  `tracking` {kind | none, measure, amount (PER ZONE when split), unit, main,
  some, zones, course | none}; the form shows "Claude suggests tracking:
  <kind> — Use" and switching Track results on starts from it; never applied
  by itself. VERIFIED LIVE 24 Nov 2026 on the Mac demo copy: corners threes →
  shooting, 10 a zone, zones [5, 9]; suicides → conditioning, timed, Line
  drill; 45 s weak-hand lengths → full court, ball handling main; Mikan 30 s
  → finishing, makes in a time; a walkthrough → none. (A wrong strict schema
  would break Return-writes-the-steps too — rerun HOOPWISE_SHOT=newDrill +
  HOOPWISE_NEWDRILL_DESCRIPTION after touching it; the log line is
  "drillWriter tracking:".)
· CONNECTOR: create_drill / update_drill take `tracking` (same shape, plus
  sides, higher_is_better, {"off": true}); `TrackDefinition.parsed` names a
  bad field; get_drill returns it, list_drills says "tracked". NOT verified
  over HTTP.
· LIBRARY: "My tracked drills" section under Tracked shooting; the drill
  page's Tracked card shows kind, zones, main / some.
DEBUG HOOPWISE_DEMO_TRACKED=zones (a shooting drill on corners + top);
clear now deletes the demo drills. Tests: CustomTrackingTests (14),
CustomTrackingUITests (form driven by the type; logging on the shot map).
ActivityLibraryUITests had been failing on the mini since the Tracked
shooting rows pushed the lazy library rows out of reach — they scroll now.
DrillPreferenceTests.testTheEngineFollowsTheCoach is order-dependent (picks
from an unordered set): fails now and then in a full run, passes alone.
ROUNDS (23 Nov 2026, Luther: "what happens if I want multiple 5-Spot Threes?
… sometimes I run the same drill more than once, to see how they improve
within the session or after correcting something"; decided: pool for
percentages, best for the rest). A tracked drill is run again as a ROUND, not
added twice. `ShootingRun.more` / `TrackedRun.more` = rounds 2…n (optional
JSON key inside the curriculum, written only when present — no schema
change; `entries` stays round 1). `round(i)` is one round as a run of its
own — what the station's cards EDIT (a binding per round; the cards are
unchanged apart from `previousRound`, `previousRoundNumber`, `lockSetup`).
EVERYTHING ELSE reads `result(for:)`, which is the SESSION's: made-of-shots
(and the shot chart) POOL every round spot by spot (the pooled entry carries
its own attempts — `ShootingResult.shots(at:)` honours them in .attempts
mode), so the profile, shot map, "vs last time", ranks and the plan engine
see every shot; timed / time-to-finish / count take the BEST round. Station:
`RoundBar` (ShootingStation.swift — Round 1 | Round 2 | + New round, shown
once a round has results; ⋯ deletes the round on screen; ids `round.<n>`,
`round.add`, `round.more`); in a later round every "last time" compares with
the round BEFORE ("round 1 40%"); the setup is locked once any round has a
result; a round nobody logged in is dropped when the station closes. Plan
line: "Round 2 · 1/2 logged · Group 40% → 80% ↑", and the button reads
"Round N" once everyone is logged in the latest round (opens a new round).
Tests: ShootingTestTests / CustomTrackingTests (rounds),
ShootingAddOnUITests.testASecondRoundComparesWithTheFirst.
THE PLAN'S + (23 Nov 2026, Luther: "let the app open the library straight
after tapping on the plus … select more than one drill at a time … within the
drill detail view, show next to edit and favorite the add to the session
button"). Warm-up / Skills + is a plain button that opens the library picker
(`plan.add.warmup` / `plan.add.skills`); the "From Library / Quick Text" menu
is gone — Quick Text is a LONG PRESS on the +. The picker
(SmartDrillPickerSheet) no longer closes on an add: each tap adds at once, the
button reads "Done · N added" (`drillPicker.done`), and a drill added in THIS
visit can be taken back with a second tap (`Pick.canRemove` / `remove`;
drills already in the plan stay a disabled check). A drill page opened from
the picker gets `drill.addToSession` beside Edit and Favourite (env
`drillSessionPick`). The series and phase pickers still close on one pick.
TRAP: the tracked rows' `library.tracked` identifier overrides the add
button's — find those by label. Test: PlanPickerMultiAddUITests.
ONE EDITOR EVERYWHERE (23 Nov 2026, Luther, markup on a play's step editor:
"use the editor everywhere, it's more complete"). `JournalPlayStepEditor(step:
court:)` — a PLAY's steps — now opens in the BOARD layout too (regular width):
tool rail with the steps tile at its foot (panel: filmstrip, this step's
words, the tool's options, the selection), Offense and Defense docks, ‹ ▶ › +,
Lanes and Annotate in the top bar; Cancel and Done as before; NO court switch
and no Save menu (`BoardActions.showsCourt = false` — the court is the
play's). The inspector layout (side column / under the court) is no longer
reached; its code stays. The phone keeps its layout. Team breakdown page:
"Open in Plays" became "Edit play" (`team.play.edit` — straight into the
editor on the step on screen) + a smaller "Play page" (`team.play.open`).
PLAY SHEET PHOTOS (same day, markup "with photos"): "Players" on the share
sheet shows PHOTOS for everyone who has one (Include photos, on by default);
media consent no longer gates it — the footer says how many have no consent
on record ("fine for the team itself, not for a public post"). REVERSES the
23 Nov "photos only with media consent" rule for play sheets, at his request.
Tests: PlayEditorWorkspaceUITests (rewritten for the board layout),
PlayDefenseUITests (defense dock).
GAME DAY (23 Nov 2026, Luther, markup on the team page: "add a game day card
where I can plan and schedule a game"; decided: the plan holds LINEUP, PLAYS
TO RUN, KEYS TO THE GAME and OPPONENT NOTES; a game is a SESSION — calendar
and Home, attendance never billed, scored live against the opponent).
Models/GamePlan.swift: `SessionType.game` (a new case in the stored raw
string — no schema change), `SessionCurriculum.gamePlan: GamePlan?`
(opponent, isHome, starters in order, keys, opponentNotes — curriculum JSON,
tolerant), the plays in `curriculum.plays`. Created through SessionCreation
like a team practice (group .unassigned, roster = the team's athletes,
curriculum.teamId, title "<team> vs|@ <opponent>"); NEVER BILLED
(redeemPrivateAttendance skips `.game`, SessionPrivacy says not private); not
offered in Add Session's type list (a game is scheduled from its team).
Views/Hub/TeamGameDay.swift: `GameDaySheet` (schedule AND edit: opponent,
home/away, tip-off, length, venue; lineup = tap a player to start, in tap
order; plays from the team's playbook; keys; opponent notes; Delete this
game) — an edit writes onto the STORED session through updateSessionEvent.
Team page GAME DAY block (TeamScreens.gameDayBlock, above Practices, which no
longer lists games): NEXT GAME (vs, when, where, starters' photos, counts,
Plan | Open), other upcoming and played games with their result, "Schedule a
game". Session page: opens on Plan with `SessionGamePlanCard` on top (score,
starters with names, bench count, keys, opponent, Edit); the Games tab's
button is "Start the game" / "Next period" and makes a two-team game —
OUR team (id = the Team's id; the plan's starters who are present first, then
the bench; `starters` set) against THE OPPONENT (`GamePlan.opponentTeamId`,
a fixed id, no players). LiveTeamPanel shows a team with no players as a
SCORE PAD (+1 +2 +3, Take 1 back — writes teamScores directly, not in the
Undo log). `GameDay.score(of:)` adds every period played (clock ran, or
anyone scored): "W 34–28" once every period is ended. Ours are scored as in
any game, so the athletes' game stats and chemistry include it.
ON THE CALENDAR (same day, Luther, markup: "game icon and color should be
different" — the row read Group, blue, two people): `SessionFormat.game`
(checkered flag, gold `AppTheme.amber`, "Game" / 比赛), answered first by
`SessionPrivacy.format` for a `.game` session, so the day row's icon, bar
and badge, the day dots and every FormatBadge follow; the Game Day block and
Home's type tint use the same gold (red is a cancelled class).
NOT YET: the live screen's own button still says "Next Game"; no
quarter/foul/time-out tracking; the plan is not on a printable sheet.
Tests: GameDayTests, GameDayUITests (iPad mini; creates and deletes its team).
THE GAME'S PLAN PAGE (24 Nov 2026, Luther, markup on a game's Plan tab: "how
can we make the plan page for games actually useful? Plan balance, warmup and
skills is actually useless here"; decided: lineup and rotation with PLANNED
SUBS, calls by situation, opponent and matchups, a short pre-game warm-up
routine, a printable game sheet now; form / after-the-game review not chosen).
On a `.game` session the Plan tab has NO Plan Balance and NO Skills block. In
order: the game card (opponent, score, Game sheet, Edit, KEYS large) →
LINEUP AND ROTATION (`game.lineup`: starters and bench with photos and names,
"Not here" once roll call started and they are not present, planned subs
`game.sub`) beside THE OPPONENT (`game.opponent`: notes, their players with
number, note and who guards them — `game.threat`; side by side from 700 pt)
→ CALLS (the plays card in `calls:` mode — SessionPlanPlaysSection.Calls:
the defense line `game.calls.defense`, plays grouped by the team playbook's
situations via `GameCalls.groups`, plays outside the playbook under "Other
plays"; no move up/down there) → PRE-GAME WARM-UP (curriculum.warmupDrillIds,
no minutes chip). GamePlan gained `subs: [PlannedSub]` (in, out or nil =
whoever needs a rest, when as the coach's words), `defense: GameDefense?`
(man, 2-3, 3-2, press, mixed) + `defenseNote`, `threats: [OpponentPlayer]`
(number, note, guardedBy) — curriculum JSON, written only when used, an
unknown defense reads as unset; `validSubs(roster:)` drops a sub whose player
now starts or left. All edited in GameDaySheet (Rotation, Our defense, Their
players and matchups). THE LIVE SCREEN PROMPTS THE PLANNED SUBS (same day,
Luther): LiveTeamPanel(plannedSubs:period:elapsedSeconds:) lists the open
ones above the bench (`live.planned`, chip `live.planned.sub`: tap makes the
sub — asks "in for…" when no one is named or that player is off the floor —
✕ `live.planned.skip` drops it). `PlannedSub.period` / `.minute` (optional,
set in the editor's "Prompt" pickers): with a minute the chip turns ORANGE
"NOW" and the panel buzzes when that period's clock (counting up) gets
there; a period alone is due from its start; an earlier period's unmade sub
is overdue; neither = listed, never "due". `PlannedSubPrompts.pending`
(pure): not done, this period's, the player still on the bench, due first.
Done / skipped ids ride in `SessionGame.plannedSubsDone` (games JSON,
optional) and carry to the next period (startTeamGamePeriod, Next Game); any
substitution that brings the player on answers their planned subs. Period =
the game's place in the session's games. On a PHONE the prompt is on our
team's panel only (one team on screen at a time). GAME SHEET (Views/Hub/GameSheetDocument.swift,
`gameDay.sheet` → GameSheetShareSheet: preview, PDF / Image / Print): one A4
page, names only, a SwiftUI page drawn by ImageRenderer into the PDF context
(text stays text) — starters, bench, planned subs, warm-up | keys, defense,
calls, opponent and matchups, then ruled NOTES; language = Exported PDFs.
Tests: GameDayTests, GameDayUITests (iPad mini).
A PLAYER ON A TEAM (23 Nov 2026, Luther, markup on the roster's player page:
"make this page better — useful, complete, expressive … add a scheduler, for
example a session to have the athlete work on the skills he'll need for his
position. Also a way to export plays focused on him"). `TeamWorkoutView`
moved to Views/Hub/TeamPlayerPage.swift and is rebuilt: a team-colour header
(photo, names, tiles Roles · Plays · Drills · Minutes), Schedule a workout |
Export plays, SKILLS NEEDED (chips, ×n when several roles ask), ROLES (the
play's thumbnail, role number, its standard, its skills → the breakdown),
WORKOUT (numbered drills with minutes and the roles they are for → the drill),
POSITION WORKOUTS already scheduled. `TeamPlaybook.playerRoles(of:)` /
`skills(of:)`. SCHEDULE (`PositionWorkoutSheet`): when, length, venue, which
of the drills, "Include the plays" → a TEAM session (type .teamPractice,
curriculum.teamId — NEVER BILLED) with ONLY that athlete on its roster, the
drills as Skills, the plays in the plan, titled "<name> · Position workout";
found again as teamId + attendeeIds == [player]. Athletes only (a coach on
the team gets no schedule button). EXPORT (`PlayerPlaysShareSheet`): every
play the player has a role in as a PLAYER SHEET followed from that role, in
ONE PDF / long image / print (PlaySheetDocument.pdf with one sheet a play;
the player is forced onto their role in the cast); Faces on the court;
Defenders asked each time. App wording there is NEUTRAL (no he / his — the
first draft said "his" on a girl's page). FIXED with it: a FULL-COURT play
sheet laid three 75 mm courts across A4 — wider than the page, the outer two
cut off; `PlaySheetDocument.columns` now takes as many as fit (two on A4).
Tests: TeamsUITests (the page, export preview, schedule and delete).
THE EVALUATION READS CALMLY (24 Nov 2026, Luther, markup on the Quick Peep:
the evidence lines between the bars "create chaos"). The eight ratings are an
even column with NOTHING between the rows; a suggested rating is a short
orange tick across its bar. Every game stat, tracked-shooting line,
custom-drill standing and "Results suggest N · Use" sits in ONE block under
the ratings, "FROM GAMES AND DRILLS": skill (short name, once) | icon | text,
aligned (`evidenceRows` / `evidenceBlock`). Also fixed: the Coach Insights
title was white on its yellow card in dark mode. DEBUG HOOPWISE_PEEP=games
(the athlete with the most games) and HOOPWISE_PEEP_SAMPLE_EVIDENCE=1 (sample
lines — the demo store has nobody with three games) on quickPeep.
THE PEEP GROWS (24 Nov 2026, Luther: "holding the handle and pulling upwards
extend the page into a full screen"; then "extend into full screen … the
empty side left and right could be used to show more … pulled down to a peep,
and pull down to disappear"). `.quickPeep(item:)` (StudentQuickPeepView.swift)
on both places that open it (session roster, Home). COMPACT (iPhone): the
system sheet, detents 62 % / large, handle visible, content scrolls without
resizing (`quickPeepPresentation`). REGULAR (iPad, Mac): a system sheet can
grow taller but never wider, so `QuickPeepStage` over a clear fullScreenCover
(presented without the cover's slide; the stage animates itself): a centred
peep ≤ 720 pt wide, 62 % high, with a handle (`peep.handle`); dragging it
interpolates width and height up to the WHOLE screen (`peep.stage.full`);
release above halfway = full, else peep, below 55 % of the peep = gone; a tap
on the handle toggles; tap outside, Done (env `peepClose`) or the drag down
closes it. The page's layout follows its OWN width (onGeometryChange): < 700
one column, ≥ 700 card | the rest, ≥ 1100 three columns (card | evaluation +
results | notes, insights, reminders, contract). TWO COLUMNS (same day,
Luther, markup "use this space too"): left = card, Skills Evaluation, coach
notes, About; right = shooting, tracked drills, insights, reminders, contract.
SMOOTH (23 Nov 2026, Luther on build 71: opening, growing and a slow drag
"lagging behind my finger"): the stage resized the page with the finger, so
the whole heavy page re-laid out (and its body re-ran — the width was @State)
every frame, crossed column layouts mid-drag, and on opening was built twice
(two columns, then one once measured). Now the page has TWO layouts only —
peep width or screen width (`pageFull`, handed down as env `peepLayoutWidth`,
so the first draw is the right one) — and a drag only moves, clips and SCALES
it (full layout shrinking: scaled; peep growing: margins); it reflows ONCE on
release, unanimated, and the panel glides from the next run-loop pass. The
page stores a column COUNT, not its width. Never size the peep's page from a
drag again. Tests: QuickPeepSheetUITests
(iPad mini, sessionPage Attend tab; skips on a phone). Not checked on the Mac.

IPAD MARKUPS (25 Nov 2026, Luther, four screenshots; builds 97/98).
· THE PEEP'S HEADER IS THE HANDLE: a drag that STARTS on the grabber or the
  bar (Edit Student / title / Done — the top 84 pt under the grabber) grows
  or shrinks the stage (`dragGesture(onlyAbove:)`, a simultaneous gesture on
  the page, so the buttons still tap). FULL SCREEN: pulling the page down
  from its top anywhere (`PeepPullDown`: the scroll view's overscroll, let go
  past 56 pt; env `peepPullDown`, set only while full) settles back to the
  small form — it triggers on release, it does not follow the finger.
· THE CARD FLIPS IN THE PEEP AGAIN: the stage's `.transaction { animation =
  nil }` (there so a drag never animates the page) had taken the flip with
  it; AthleteCardFlip now sets its own `.animation(value: degrees)`.
· ATTENDANCE CARDS: under ~420 pt a card (an iPad upright) the names get the
  card's width and status · focus · control sit on a line under them
  (`attendanceCardsStacked`, measured on the grid) — "Liú Chén…" was cut by
  the control beside it. AthleteFocusLine is small orange CHIPS, one a
  skill, with the skill's own icon (was a crosshair + "Create · D…").
· NOTES TAB from 600 pt to the wide threshold (an iPad upright): no
  Reminders | Notes switch — the notebook first, the reminders under it.
  The phone keeps the switch; ≥ 1100 pt keeps side by side.
· THE PLAN (same night, markup on the Plan tab). DRAG TO REORDER: the grip
  (≡) on a plan row carries the drill up or down its block
  (`planReorderGesture`, a high-priority drag on the grip: the row follows
  the finger, swaps with a neighbour past 55 % of its height, the order is
  saved once on release; within a block only — not between Warm-up and
  Skills). Seen on the iPad mini simulator with a slow drag (one row down);
  a fast flick did not take there before the gesture was made high-priority
  and was not retried. THE + ADDED TO THE WRONG BLOCK: the library picker was
  `sheet(isPresented:)` plus a separate "which block" state set in the same
  tap, so the sheet could be built with the previous block (Warm-up's +
  adding to Skills, now and then). It is `sheet(item: DrillPickerRequest)` —
  the block travels with the request. Not reproduced before the fix (it was
  intermittent); fixed by construction.
Seen on the iPad mini simulator: the Attend and Notes tabs. NOT seen: either
peep gesture, the flip, a long pinyin name. The UI tests for these had not
finished when 97/98 were archived at Luther's word.

IPAD MARKUPS, 26–27 Nov 2026 (Luther, seven screenshots).
· CALENDAR (FlightySessionsCalendarView): the week strip SCROLLS — a paged
  horizontal ScrollView of weeks (±520 around this week, `scrolledWeek`,
  `calendar.weekScroll`), same look; swiping a week moves the selected day by
  a week (the old drag nudged half a finger and jumped). "Today" shows
  whenever another day is selected (it hid for the whole current month). A
  class with notes the coach wrote shows `note.text` on its row
  (`SessionEvent.hasCoachNotes` — the app's own markers don't count).
· THE PROFILE HAS THE SLIDERS: the Quick Peep's Skills Evaluation is now
  `AthleteSkillsEvaluationCard` (Components/), used by the peep AND the
  athlete profile (above Contracts, `athlete.evaluation`) — one save path.
· CLASS PHOTOS: the session ⋯ item is "Add Class Photos to Athletes" (was
  "Photos from this class" — Luther asked what it meant); the sheet says what
  it does and has "Choose from Library" (`classPhotos.library`) — photos
  outside the class window, or when none were shot on this device.
· PROGRESS REPORT: the athlete's photo (64 pt circle, the level colour behind
  a cut-out) top right over the dates (`ProgressReportFacts.photo`).
· GAME RULES IN THE PLAN: the Plays card is "PLAYS & RULES" on every non-game
  session; its + is a menu (Add Plays / Add a Rule — `plan.plays.add.play`,
  `.rule`). SessionRuleSheet: type one, the common ones ("3-second offense",
  "No dribble", "No steals" …), or a library RULE OPTION (this age first —
  its key is kept, so it reads in the app's language with its how-it-runs).
  `SessionCurriculum.rules: [SessionRule]` (curriculum JSON, written only
  when non-empty — no schema change); Regenerate keeps them. Test:
  PlanRulesUITests.
· DRILL PAGE: + Add, Reorder and Edit are subheadline and ~40 pt with the
  glass (Luther: "way too big" — 16 Nov they were "way too small" at 44 pt
  + glass).

## Drill attributes, the plan dashboard and phase balance (11 Nov 2026, Luther)
"Give drills an attribute … a hex graph in each drill … the session plan
becomes a dashboard … feeds back into the program." Decided: 8 axes, ship
Claude's ratings without review, target = BOTH phase focus and program goals.
- Models/DrillAttributes.swift: `DrillAttribute` (ballHandling, passing,
  shooting, finishing, playmaking, gameIQ — vision merged in —, defense,
  footwork & athleticism) and `AttributeProfile` (0–3 per axis: none ·
  touched · worked · main). `DrillItem.attributes` resolves: the drill's own
  `attr:<axis>=<n>` tags (coach override, marked `attr:by:coach`, or Claude's
  rating of a personal drill) → the library rating → a guess from type /
  category. No schema change (tags sync). syncActivityLibrary keeps attr:
  tags when it refreshes a library drill. Mappings put TrainingFocus,
  ActivityType skills and ProgramSkillTargets on the same axes.
- LIBRARY RATINGS: Models/ActivityLibraryAttributes.swift is GENERATED —
  all 422 plannable activities rated by claude-sonnet-5 (Services/
  DrillRater.swift, rubric `DrillAttribute.rubric`) through DEBUG
  HOOPWISE_SHOT=rateLibrary on the Mac demo copy (Keychain key; logs "rate
  <key>|<scores>" to hoopwise.mac / rater; HOOPWISE_RATE_MISSING=1,
  _BATCH=n, _ONLY=n) and tools/attributes/merge.py. Large batches sometimes
  come back unusable — re-run MISSING with small batches. Don't hand-edit.
- PERSONAL DRILLS: DrillWriter's Return answer now includes `attributes`;
  New/Edit Drill saves them as attr: tags unless the coach rated the drill.
- IN THE FORM (25 Nov 2026, Luther: "the category can be more than just
  one … the oct attribute should appear"): New / Edit Drill has a WHAT IT
  DEVELOPS section after the description — the octagon and the eight skills
  as None · Touched · Worked · Main rows (`newDrill.skill.<axis>`). Return in
  the description fills it from Claude's answer (verified live on the Mac
  demo copy) unless the coach set a row; a row the coach sets marks the
  rating his (`attr:by:coach`). Saved only when changed in that visit, so an
  untouched edit never rewrites a rating. The single Category stays (it
  colours the drill page).
- DRILL PAGE: DrillAttributesCard (Views/Components/AttributeOctagon.swift)
  after the description — octagon, main axes as ●●○, "Also:", source
  (Rated by Claude / Adjusted by you / Estimated); Adjust = 8 segmented
  rows (None · Touched · Worked · Main), Save writes coach tags, "Go back to
  Claude's rating" removes them.
- PLAN DASHBOARD: SessionPlanDashboard (Views/Coaching/) at the top of every
  session's Plan: `PlanCoverage.minutes` (Services/PlanCoverage.swift, pure)
  weighs each drill's scores by its share of its block's minutes (plays = a
  10-minute item shaped by their team breakdown skills, else IQ/create/pass);
  octagon = emphasis (scaled to the top axis) against a TARGET
  (`PlanCoverage.target`: phase focus + program skill targets when set; a
  team practice: its focus plays' skills); "Leans on" (≥ 0.6, with
  minutes); "Neglected" = target ≥ 0.6 and target − plan ≥ 0.4, each with
  Find drills → the library picker (`Pick.attribute`) opening on "Strong on
  <axis>" (score ≥ 2 at the chosen ages, any block, strongest first).
- PROGRAM: PhaseCoverageCard on the program page (under the phases) — one
  phase at a time (current first, menu to switch): all its sessions' plans
  vs the same target, "N of M sessions planned", neglected axes. Generate
  Plan reads the same gap: `DrillPlanGenerator.phaseGaps` (target − what the
  phase's other plans cover) adds 2 × gap × score/3 to each candidate; the
  rationale says "fills the phase's gaps: …".
- THE LOOK (12 Nov 2026, Luther: the first chart "looks more like a bug
  than a chart"): hairline grid (0.5 pt) on a faint base, the plan as ONE
  1.75 pt stroke with a soft gradient fill and 5 pt vertex dots, every shape
  floored at a 0.12 ring (a zero pulled the outline into the centre and
  drew spikes), the TARGET as a short rounded TICK across each spoke it
  asks for (≥ 0.45; orange when neglected) — a dashed outline of a sparse
  target drew a star — and corner labels anchored outward so the outline
  never runs into them.
- LAYOUT: every octagon card goes through `OctagonCardLayout` — words
  beside the chart from 520 pt wide, UNDER it when narrower (on a phone the
  side column broke words mid-word: "De-fense", Luther 12 Nov 2026).
  LABEL ROOM (14 Nov 2026, Luther: "Defend" clipped at the card edge): a
  labelled octagon leaves 48 pt each side and 22 pt top/bottom INSIDE its
  frame for the corner labels, and is no longer forced square — frames are
  wider than tall (plan 240×190, drill 250×190, phase 230×170). An EMPTY plan
  shows a small centred chart (240×150) with its line under it, not the
  side-by-side layout.
- DEBUG: HOOPWISE_SHOT=planDashboard (a generated plan in memory, Plan tab;
  + HOOPWISE_PLAN_TARGET=1 shows the dashboard alone against Defense +
  Passing). Tests: DrillAttributesTests (all 422 rated, tags, guesses,
  minutes, neglect, both targets), DrillAttributesUITests (drill page Adjust
  → back; program phase balance — it launches twice: the first launch of a
  UI test run has come up without its environment on the iPad mini sim).

## Evaluation · plan balance · games — one system (17 Nov 2026, Luther)
"Make sure the student oct evaluation, the session's oct planning balance,
and the game stats can work together." Decided: keep 1–10, START FRESH.
- THE EVALUATION IS THE EIGHT OCTAGON SKILLS: `SkillsEvaluation.axes`
  ([DrillAttribute.rawValue: 1–10] inside the existing skillsData JSON — no
  schema change); `rating` / `setRating` (clamped) / `isEvaluated` /
  `axisAverage` / `axisShares`. The old six fields (scoring…intangibles)
  still decode and round-trip but NOTHING reads them — an old evaluation
  reads as "not evaluated". Quick Peep's Skills Evaluation = 8 rows, "—"
  unrated, Evaluate / Edit (unrated start at 5) / Save (`peep.evaluate`).
- GAME EVIDENCE beside each skill (Services/SkillEvidence.swift, pure):
  games never SET a rating. ≥ 3 games; shooting = PTS/game, finishing =
  share of own baskets off a pass, playmaking = assists per own basket (both
  need ≥ 5 logged baskets), passing = AST/game, defense = STL+BLK/game,
  ranked among program-mates ("1.4 AST/game · 2nd of 12"). Ball handling,
  Game IQ and Footwork have no stat; rebounds claim no skill.
- PLAN BALANCE FIX: `PlanCoverage.minutes` no longer counts the Game block —
  the Plan tab shows no Game section, so the dashboard's minutes exceeded
  the visible plan. SECOND HALF (18 Nov 2026, Luther: "still got wrong
  numbers here" — "Ball handling ~50 min" on blocks reading 24 + 10 min):
  each drill now counts for ITS OWN durationMinutes, the very numbers each
  block's header adds up (`sectionDuration`); the stored warmupMinutes /
  skillsMinutes (set at generation, never shown) are no longer shared out.
  No axis can exceed the visible plan (+ 10 per play). Test:
  SkillIntegrationTests.testMinutesNeverExceedWhatThePlanShows. THIRD TIME
  (26 Nov 2026, Luther: "the math still does not add up" — a 35 + 38 = 73
  minute plan read ~46 min footwork, ~40 finishing, ~40 game IQ): a drill
  counted its whole length for EACH skill by score/3, so the skills summed to
  far more than the plan. Now a drill's minutes are SHARED among its skills
  in proportion to their scores (`minutes × score ÷ the drill's scores`), so
  the eight skills ADD UP to the plan's minutes (+ 10 per play). Every reader
  of `PlanCoverage.minutes` follows: the dashboard, phase balance, the plan
  engine's gaps, the player card and the progress report. The TARGET now adds the GROUP'S WEAK SKILLS
  (`groupRatings` = per-skill average of the expected athletes who were
  rated; average ≤ 5 → target 0.6 + (5 − avg) × 0.08, `groupWeakness`); the
  dashboard says "Group's weakest: Shooting (avg 4.1)" (`plan.groupWeakest`).
- PLAN ENGINE: the level suggestion and the weakest-area focus read the
  eight skills (`groupRatings`, `activityTypes(for:)`); `phaseGaps` uses the
  same target; a DEFENSE signal joins passing — under one steal/block per
  three player-games over ≥ 3 games and ≥ 15 lines (`defenseSignal`). The
  rationale line now SHOWS its notes (`PlanRationale.readable` — before,
  notes, including "fills the phase's gaps", were computed and never shown).
- THE CARD'S SECOND LINE: the player card's back octagon draws the
  evaluation (`AthleteCardFacts.evaluation` = axisShares) as a dashed black
  line over "what we worked on", legend "Worked on / Where they stand"; only
  rated skills. In the app, the shared image and the A3 sheets alike.
  (Asked Luther whether parents should see it; shown until he says.)
  THE BACK COMPARES THE ATHLETE WITH THE GROUP (27 Nov 2026, Luther, markup
  on the card's back: "make this a comparison against other players in the
  group — dots is the group and blue is the athlete"). Once the athlete is
  rated, the back's octagon is THEIR RATINGS (the filled shape, header
  "Skills" / 技能) over THE GROUP'S AVERAGE as the dashed line
  (`AthleteCardFacts.groupEvaluation`: per skill, the average rating of the
  athlete's program-mates, the athlete included, where two or more are
  rated; empty for a private client); legend = the athlete's name / "Group
  average" (本组平均). "What we worked on" is no longer on a rated
  athlete's card (the progress report still says it); an athlete not rated
  yet keeps the worked-on octagon alone. In the app, the shared image and
  the A3 sheets alike — so a parent sees the group's average too. Not seen
  on screen (the demo store has no rated group). Test: AthleteCardFactsTests.
Tests: SkillIntegrationTests, PlanGeneratorTests.

## The card's back: a visible octagon, and strengths in words (1 Dec 2026, Luther)
Holding the printed cards: "every session seems to have a pretty similar
balanced oct diagram … the variation is imperceptible", and of the empty
lower half: "can it automatically say something about the student's actual
strength … backed by the data … seen from numbers and on the oct".
- WHY THEY ALL LOOKED ALIKE: the octagon drew rating ÷ 10 on the whole 0–10
  scale. A coach's ratings sit in a narrow band (5–7), so one rating point
  was a tenth of the radius — under a millimetre on the 2.5 in card — and
  the group's average, by construction, is a smooth shape in the same band.
  The octagon is the coach's RATINGS only; game stats never enter it.
- NOW (`AthleteCardFacts.comparison`): the group's average is the even
  MIDDLE RING on every skill and the athlete is drawn by their distance from
  it — outside where above the group, inside where below. The edge is
  `groupSpread` rating points away: the widest any rated athlete of the
  group stands from its average, held to 1.5…3 (`spreadRange`), the SAME for
  every card of a group. Used only when the group has an average on every
  skill the athlete is rated on; otherwise (a private client, one rated
  athlete) the ratings are drawn as before. `evaluation` / `groupEvaluation`
  are unchanged. An athlete below the group everywhere now SHOWS as a small
  shape inside the ring — said to Luther, his call.
- STRENGTHS (Services/AthleteStrengths.swift, pure; `AthleteCardFacts.
  strengths`, strongest first, one a family). AGAINST THE GROUP IT IS A
  PERCENTILE (same day, Luther: "in the top whatever percentile of x
  category"): `topPercent(level:of:)` = the share of the group level with or
  ahead of the athlete, rounded UP to the next 5 (1st of 9 = 11 % → "TOP
  15%"), and a line needs the TOP QUARTER of four or more — a tie wider than
  a quarter is nobody's strength. GAMES against program-mates (≥ 3 games
  each): Scorer (ranked on baskets), Strong rebounder, Court vision
  (assists), Rim protector / Quick hands / Defensive presence; on their own —
  Efficient scorer (≥ 12 shots, ≥ 50 %, games counting misses), Consistent
  scorer (scored in ≥ 75 % of ≥ 5 games), Looks for the pass (≥ 4 assists,
  more than baskets); RATINGS — "<skill> stands out" (top quarter of the
  group's rated athletes on that skill; the octagon's bulge), else "Best
  skill" (one or two skills clear of their own average), "Most improved"
  (≥ 2 points since the first evaluation); Player of the session (≥ 2);
  attendance (≥ 90 % of ≥ 8 marked classes). Each line = title, the fact
  behind it (`detail`), a `figure` ("TOP 15%" / 前15%, "58%", "5/6", "+3",
  "×3", "9/9") with its `figureLabel` ("GROUP · REBOUNDS" / 本组 · 篮板), and
  `short` (the whole line in a few words). Nothing negative, nothing without
  its threshold; an athlete with no line gets none. Bilingual by the Player
  card language; no level names.
- ON THE CARD, SET LIKE PRINT (same day, Luther: the first version — a
  rounded white panel with coloured bars — "look[s] like it's destined for
  digital UI not a printed card"): "STRENGTHS" / 亮点 under This month is a
  RULED TABLE in the frame's brown — a 1.5 pt rule above and below, a
  hairline between the two lines; each line = title (14 pt heavy) over the
  fact at the left, the figure (18 pt rounded, like the front's stats) over
  its label at the right. No panel, no rounded corners, no accent colour.
  Two lines (`AthleteStrengths.lead`: the strongest, then the strongest from
  the other side of the card when there is one, so a games line sits with an
  octagon line); with a coach's line typed, ONE line of running text above
  it (title + `short`). TRAP: the table needs `.fixedSize(vertical)` — the
  back's VStack otherwise offers it less than its height and every line with
  a minimumScaleFactor shrinks to 70 % with room to spare below.
- THE CORNER NUMBER IS THE MONTH (same day, Luther: "since this is shared
  once a month, it should be the number of the month"): `monthNumber` — 12
  on December's card, on EVERY card. It was the jersey number, on the few
  cards that had one; the jersey is no longer on the card (`jersey` stays in
  the facts, unread by the card).
- A CARD MADE IN A MONTH'S FIRST WEEK IS LAST MONTH'S (same day, Luther:
  "fix the empty 'this month' on cards made early in the month" — cards
  printed on 1 December said December with "—" and 0). `AthleteCardFacts.
  cardMonth(for:)`: through the 7th (`previousMonthThroughDay` — one full
  week, so every weekly class has met) the card is the month just ended: the
  month pill, the back's header, the corner number and "This month" all say
  that month; from the 8th the current month. One rule by DATE for every
  card, so a class printed together is one month. The in-app card follows.
Tests: AthleteStrengthsTests (TEST_RUNNER_HOOPWISE_RENDER_CARDS=1 writes
sample spreads and prints the folder). Seen as renders only (made-up group);
not on his data, not printed.

## The card sheet is print-ready on A4 (1 Dec 2026, the print shop's review)
Luther passed on the shop's five points after the first run (cut cards showed
the brown border on two sides and a white sliver on the others): square
corners; A4, the only paper they stock; each back exactly behind its own
front; bleed; no thin border at the edge. THIS REPLACES THE A3 SHEET.
- THE SCREEN CARD MATCHES THE PRINTED ONE (same day, Luther: "make the
  screen card match the printed one"; for a few hours the app's card and the
  WeChat image kept the rounded corners and the brown frame): SQUARE, NO
  frame, everywhere — the profile, the Quick Peep, the share sheet's
  preview, the WeChat image. The saddle-brown frame is gone from the card
  for good (the photo's ring and the strengths table's rules keep the
  brown). `AthleteCardEdge` (.screen | .print(bleed:)) on AthleteCardFront /
  AthleteCardBack differs only in the BLEED now; `.cardOutline` clips the
  screen card to its rectangle. `AthleteCardLayout.corner` is deleted.
- THE PRINTED CARD: SQUARE corners, NO frame, and every background runs
  3 mm (`AthleteCardRenderer.bleed`) past the cut line on all four sides —
  the cream stock, the header's gradient and shade (its centre and reach
  unmoved; the court lines stop at the cut), the stats grid's rules. Nothing
  that must be read is closer than 3 mm to the cut (the corner number's ring
  is the nearest, 3.2 mm; the back's academy line 2.8 mm from the foot).
  `AthleteCardRenderer.printPicture(_:back:)`.
- THE SHEET: A4 LANDSCAPE, EIGHT cards (4 × 2), cut size still 2.5 × 3.5 in.
  Cut lines of neighbours are 6 mm apart (each card's own bleed between), so
  there are two cuts between cards. The grid is centred, so `frame` /
  `bleedFrame(index:back:flip:)` put each back behind its own front for both
  flips (short edge = columns swap; long edge = rows swap, back head down).
  CUT MARKS only in the margins, in line with every cut (`cutLines`, 8 × 4),
  3 pt outside the bleed, 10 pt long, never on a card — the guillotine runs
  straight across. Margins beyond the bleed are ~27 pt: the sheet's words
  are two 6.5 pt lines between the marks (which side and sheet over card 1;
  A4 · 100 % and double-sided · which flip under cards 1 and 2), the
  hold-to-the-light cross top and bottom at the sheet's middle, and the grey
  and colour patches (8 pt) under the last card, fronts only.
  `CardPrint.sheetLines`, `instructions` (now eight lines: A4, the two cuts
  6 mm apart, what bleed is). Labels and file names say A4.
- TRAP FOUND ON THE WAY: moving the header's gradient into a `.background`
  left the header ZStack only as tall as its words, and `.frame(height:)`
  centres — the name and corner number slid 60 pt down the card, on screen
  too. The frame is `alignment: .top`; AthleteCardPrintTests pins the ring's
  place. Same family as the back's name: it needed `.fixedSize(vertical)`.
- CHECKED (renders from AthleteCardPrintTests, made-up group): the PDF's
  pages are A4; ink reaches every corner of each bleed; the colour carries
  on across all four cut lines, front and back; the back page mirrored over
  the front puts every back on its own front; a card cut 1 mm off shows no
  border and no white. TEST_RUNNER_HOOPWISE_RENDER_CARDS=1 writes the PDF,
  each page, the two sides laid on each other and a card cut 1 mm off, and
  prints the folder. NOT checked: on paper, on the shop's machine, with real
  photos, the long-edge flip as a picture.
- THE CONTENT IS CENTRED IN THE CUT (same day: Luther measured the back in
  one of the sample pictures and found more room on the right than the
  left — that picture was the DELIBERATE 1 mm mis-cut, sent without saying
  so clearly enough). AthleteCardPrintTests.testTheContentIsCentredInTheCut
  measures the back's table rules: 20 card points of room each side. The
  render now writes each sample card twice, named for what it is:
  `…-cut-on-the-marks.png` and `…-MISCUT-1mm-on-purpose.png`. When sending a
  picture that is wrong on purpose, say so in its name.

## The card sheet: edge to edge, one dashed cut line (2 Dec 2026, Luther)
After the first A4 run: "there was still a bit of an offset between front and
back. check accurate a4 measurements" and "the double bleed lines / marks were
not appreciated by the printer employee … cards be one next to the other with
one single cut line in between each. maybe try dashed lines that run edge to
edge … make sure that offsets are avoided with the back side." THIS REPLACES
the 6 mm gutter, the two cuts between cards and the short margin marks of the
section above; the rest of it (square, unframed, A4, eight a sheet) stands.
- MEASUREMENTS CHECKED: the PDF's page box was 841.89 × 595.28 pt (A4 to
  0.005 pt) and each back's place is its front's mirrored about the sheet's
  middle. `pageSize` is now exact (297 × 210 mm in points). What is left is
  the MACHINE's own duplex shift, which no layout removes — so the sheet is
  made to tolerate it and the coach can cancel it (below).
- THE CARDS TOUCH: grid 720 × 504 pt centred (21.5 mm left / right, 16.1 mm
  top / bottom), no gutter. `cutLines(count:back:flip:)` = each occupied
  place's edges ONCE: five down, three across on a full sheet. BLEED (3 mm)
  only round the OUTSIDE of the block and beside an empty place
  (`printedFrame(index:count:back:flip:)` clips each card's bleed picture;
  `bleedFrame` is the whole picture).
- THE SECOND ROW IS HEAD DOWN (`isHeadDown` = odd row, on fronts AND backs,
  both flips — worked out so a cut card still turns like a page): the cut
  between the rows runs foot to foot through the same stock on both cards. It
  was one card's cream foot against the next one's coloured header.
- DASHED CUT LINES (`cutGuides`, 0.4 pt, dash 4-4) from one edge of the sheet
  to the other. On the FRONT they cross the cards (white in the gaps of the
  black dashes so they read on the header too); on the BACK they stop 3 pt
  short of the cards — a back is always a little off its front, and a line
  there would land INSIDE a card. `CardPrint.cutGuide` (.dashed | .marks =
  margins only on both sides; device setting `cards.print.cutGuide`,
  `cardPrint.cutGuide` in the print options). TRAP: taking the cards out of
  the clip with ONE even-odd path let the lines through exactly where two
  neighbours' rectangles overlap — the cut lines; they are taken out one at a
  time.
- IN THE MARGINS, each between two cut lines: which side and sheet (and
  "Backs moved: …" when they are), a rule that must measure 50 mm
  (`scaleRule` — "fit to page" shows at once), three short lines under the
  cards (`CardPrint.sheetLines` is now an ARRAY of three), the grey and colour
  patches (fronts), and FOUR crosses in the sheet's corners
  (`registrationCrosses`, the same places whichever way the sheet turns)
  instead of the two that stood on what is now the middle cut line.
- MOVE THE BACKS: `CardPrint.backShift` (mm, right / down as the BACK page is
  looked at; half-millimetre steps to ± 5; `cards.print.backShiftX` / `Y`)
  moves everything on the back pages. `CardPrintBackShift` in the print
  options (`cardPrint.shift`, `.x.less` / `.x.more` / `.y.less` / `.y.more`,
  `.reset`): print one sheet, hold it to the light with the back facing you,
  move the backs by what the corner crosses are off.
- THE BACK KEEPS MORE ROOM: its content is 26 points (4.6 mm) inside the cut
  at the sides (`AthleteCardLayout.backInset`) and 24 top and bottom — it was
  20 / 20 / 16 — on screen too. FOUND WITH IT: a back with two strengths ran
  16 points past its margins (the stack's spacer and its two gaps) and sat
  higher than its neighbours; the academy line is now an overlay at the foot,
  not the stack's last line (testTheBackKeepsItsMarginsWhateverItHolds).
- `CardPrint.instructions` is nine lines (the 50 mm rule, one cut per dashed
  line, the head-down row, Move the backs).
- CHECKED on rendered sheets (made-up group): page is A4; every cut line
  drawn in the margins on both sides, across the cards on the front, nothing
  but stock on the back; the same colour above and below the middle cut;
  bleed round the outside; the back mirrored over the front puts each back on
  its own front and the crosses on each other; a 2 mm shift moves the back
  pages only. NOT checked: on paper, the long-edge flip as a picture, a class
  whose cards have DIFFERENT header colours (two such neighbours share a cut
  line with no bleed — a cut that lands off shows a sliver of the other's
  colour in the header), the print options sheet on screen.
- AthleteCardUITests could not run: both simulators' demo stores came up
  empty that day ("studentProfile: no enrolled student").
Tests: AthleteCardPrintTests.

## A private session's clips (3 Dec 2026, Luther)
"My private sessions should be a bit different in the planning. I want to be
able to have a media vault for the session … add video clips that are stored
in my photo (like student media vault). it syncs everywhere too since it's
from photos … short videos and footage that I found, saved or screen recorded
… add while planning my private session and can check easily while coaching."
- STORAGE (no schema change): `SessionCurriculum.clips: [SessionClip]`
  (Models/SessionClips.swift — a VaultPhoto, i.e. the device's Photos id +
  iCloud Photos' id, and an optional `note`), its own key in the curriculum
  JSON, written only when there are some, in the coach's order. The footage
  stays in Photos; nothing is copied. THE writer is `setSessionClips(sessionId:
  _ change:)` — it edits the STORED list (a clip added on another device is
  never dropped), field-level, no revision. Whole-session saves
  (keepLiveFields), the page refresh, Regenerate and a Guide refill keep the
  stored clips. A plan that MOVES ON (skip / reopen — SessionPlanShift) hands
  its clips on with it (movePlansForward / Back call the writer; the skipped
  session keeps its own as the record). `SessionClips.adding` never files the
  same asset twice (either identifier); `moving` reorders.
- ON SCREEN (Views/Coaching/SessionClipsViews.swift), PRIVATE sessions only
  (SessionPrivacy), on the Plan tab where a group session has Plays & Rules:
  the clips card (`ClipsCard`, `session.clips`) — CLIPS · N, + (`session.clips.add`:
  videos and photos from Photos; From Files on the Mac), a strip of numbered
  thumbnails with the video's length and the note under it
  (`session.clips.clip`), "N not in Photos on this device yet" when iCloud
  Photos has not brought one (`session.clips.missing`). A tap opens
  the clip viewer (`ClipViewer`, page-sized sheet): the clip large — a video
  starts by itself and LOOPS, in the coaching player below —, "What to look for"
  (`session.clips.note`, saved on leaving the field, on Return, on changing
  clip and on Done), ‹ › and a thumbnail strip to move between clips
  (`session.clips.previous` / `.next`), ⋯ Move earlier / Move later / Remove
  from this session (stays in Photos).
- Group sessions, team practices and games do not show the card (he asked for
  private sessions); the storage would serve them unchanged.
- THE COACHING PLAYER (same day, Luther: "since this is for coaching purpose,
  make the viewer have a scrub bar where I can slow the video down and scrub
  in more than one direction"). Views/Components/CoachingVideoPlayer.swift
  replaces the system VideoPlayer in the clip viewer: `ClipPlayback`
  (@Observable — an AVPlayer, exact seeks with zero tolerance, the newest
  seek replacing a waiting one so a fast drag never queues, loops at the
  speed it runs) and `CoachingVideoPlayer` — the picture (tap = play / pause),
  a wide SCRUB BAR (`ClipScrubBar`, `<id>.player.scrub`: touch or drag
  anywhere, forwards or back; scrubbing stops the clip on that frame), time
  to the tenth ("0:03.4 / 0:12.0"), FRAME BACK / FRAME ON (`.back` /
  `.forward`, keys , and .; held = repeats), play (`.play`, Space), SPEED ¼× ·
  ½× · 1× (`.speed.25|50|100`; a badge on the picture when slowed; sound
  keeps its pitch), and a DRAG ACROSS THE PICTURE that moves through four
  seconds a screen width (the whole clip when shorter) and holds the frame.
  The arithmetic is pure (`clamped`, `stepped`, `dragged`, `label`).
- MEDIA DRILLS (same day: "In the drills library add a new section for media.
  where those drills can be stored. a media drill should have a description,
  a name, the option to have a diagram too"). Models/MediaDrill.swift — NO
  schema change: a PERSONAL drill tagged `kind:media` whose clips ([SessionClip],
  the same type) ride in ONE synced tag `clips:<base64 JSON>` (sorted keys;
  hidden from the tag chips). THE writer is `setDrillClips` (tags only, on the
  stored drill); `ClipOwner` (.session | .drill) + `clips(of:)` /
  `setClips(of:)` let one card and one viewer serve both — `ClipsCard(owner:)`
  and `ClipViewer(owner:)` (they were SessionClipsCard / SessionClipViewer;
  ids `session.clips.*` or `drill.clips.*`). LIBRARY: a MEDIA DRILLS section
  at the TOP of the drills page and the plan picker (`library.media` rows —
  the first clip small, name, "N clips · description"; "New media drill"
  `library.media.new` on the library page only). MediaDrillForm (Views/Drills/
  MediaDrillViews.swift): name (`mediaDrill.name`), description, clips from
  Photos (+, remove), an optional DIAGRAM drawn in the drill-drawing editor,
  Create — 5 minutes, category Skills. THE DRILL'S PAGE is the ordinary drill
  page with "MEDIA DRILL" over the name and its ClipsCard first; Edit is the
  ordinary Edit Drill (the clips tag survives it), a diagram is added there
  like any drill's visual. IN A SESSION'S PLAN it is added like any drill and
  its row carries `MediaClipsLine` (`plan.media`: "N clips" + thumbnails → the
  coaching player, read-only). A session's clip → the viewer's ⋯ "Save as a
  media drill…" opens the form with that clip (its note as the description).
- DEBUG HOOPWISE_DEMO_CLIPS=1 on sessionClips also makes "Demo: hesitation
  footage" (a media drill from the newest video) and puts it in Skills.
- Seen on the iPad mini simulator: the player on the test video (scrubbed
  back to 1.0 s, ¼×, one frame back = the clip's own frame 29), the plan row's
  clips line, the library section, the drill page, the form. NOT seen: the
  drag across the picture, a real clip from Photos / iCloud, sound in slow
  motion, a diagram on a media drill, "Save as a media drill", the Mac, a
  phone, the keys. UI tests were not run (two more rows now sit above the
  library's Tracked shooting — tests that scroll the library already scroll).
- DEBUG HOOPWISE_SHOT=sessionClips (demo store only: makes a "Demo Client"
  private session when the store has none) + HOOPWISE_DEMO_CLIPS=1 files the
  newest library videos and photos as its clips. The iPad mini simulator's
  Photos now holds a 4-second test video (added with `simctl addmedia`).
- Seen on the iPad mini simulator: the card, the viewer on a photo and on the
  test video (playing). NOT seen: adding from the Photos picker, the note
  being typed, a second device resolving the same clip, the Mac, a phone.
Tests: SessionClipsTests, MediaDrillTests.

## New Class flow reworked; the class page audited (4 Dec 2026, Luther)
"When creating a class there is a splash screen walking the coach through the
creation. Review it and improve it. When the moment to choose whether or not
to use phases, suggest if Guide should be used." and "give the class page a
good audit … not overwhelming but clear … look at training level for example,
does it still make sense when using the guide? Dive into phases and sessions
too … a robust engine that wastes no data or exposes redundant buttons."
- NEW CLASS (AddProgramOnboardingView, rewritten). What was wrong: every kind
  of class was asked every question; no weekday picked meant A SESSION EVERY
  DAY for twelve weeks; "Use phases" made N empty phases with no dates and NO
  sessions; days, time and length were three screens; titles were English
  only. Now the STEPS FOLLOW THE KIND (`steps`): group / school = kind → age →
  dates → weekly schedule → venue → athletes → HOW WILL YOU PLAN IT → review;
  private = kind → who → age → regular slot (optional; none = no sessions,
  lessons are booked one by one, no time of day stored) → venue → review;
  camp or clinic (`.clinic`, new in the flow) = two dates, no days = every
  day, no plan step; coach workshop = no age (Adult), no plan step. A group
  class must pick a day (`blockedReason` says why Continue is off). The
  WEEKLY SCHEDULE is one screen (day chips `newClass.day.<n>`, time, length
  chips) with what it puts on the calendar (`newClass.count`). A row of the
  review jumps to its step and Continue ("Done") comes straight back.
  PLAN STEP (`PlanChoice`): FOLLOW THE HOOPWISE GUIDE — offered and
  preselected ("Recommended") when the age has a programme (`guideAge`), with
  its three levels (stage span, summary, draft badge; `newClass.track.C|B|A`)
  and the level the CHOSEN ATHLETES' evaluations point at (`suggestedTrack`:
  training level 1–2 → C, 3 → B, 4–5 → A — my mapping, a suggestion only,
  shown with its evidence); YOUR OWN PHASES — the cycle planner
  (CyclePlanner.plan / apply: template phases over the dates, their sessions
  and a first plan each; the phase list is previewed); SESSION BY SESSION.
  Creating with the Guide = sessions, then `followGuide` (phases matched,
  sessions filled). ≤ 640 pt column on wide screens. Bilingual. DEBUG
  HOOPWISE_NEWCLASS_STEP=schedule|plan|review (+ HOOPWISE_NEWCLASS_AGE) on
  shot addProgram; HOOPWISE_PROGRAM=<name> picks the class on programDetail
  (it prefers a group class now).
- THE CLASS PAGE, what the audit found and what changed:
  · PHASE NUMBERS 1, 3, 5, 6, 6, 7, 7: the Guide's alignment kept the old
    phases' numbers and numbered its own after their COUNT.
    `normalizePhaseNumbers` (oldest first — `ClassSchedule.chronological`,
    a dateless phase by its earliest session; idempotent) runs at the end of
    `alignGuidePhases` and when a Guide class's page opens (repairs his).
  · SCHEDULE card (Views/Coaching/ClassScheduleCard.swift, `program.schedule`)
    first on the page: the NEXT SESSION in one tap (`program.schedule.next`;
    its Guide place or phase and whether it has a plan), "N ahead · scheduled
    through <date>" (orange within three weeks of the end), All sessions (the
    list now OPENS ON the next session — it opened a year back), and ADD
    WEEKS 4 / 8 / 12 (`program.schedule.addWeeks`) for a class on the Guide
    or with no phases; on the Guide also "the remaining phases need N more
    sessions — Add the N" (`program.schedule.addGuide`). Writer
    `extendSchedule(programId:weeks:sessions:)` (Managers/SwiftDataManager+
    ClassSchedule.swift; pure dates in Services/ClassSchedule.swift): the
    class's weekdays after its last session, through SessionCreation, one
    series, never a day twice, never the past; a Guide class is then
    re-matched and filled. Before this an open-ended class got twelve weeks
    and nothing said they were ending, and "the phase needs N more sessions"
    had no way to add them. A class with its OWN phases adds sessions by
    planning its next cycle (no second way here).
  · A CLASS ON THE GUIDE (`followsGuide`) shows NO second control for what
    the Guide sets: no Training level card (the level is C · B · A on the
    Guide card — the slider said "5 · Elite" under "A · Elite" and steered
    only Generate Plan, which a Guide session does not have), no Generate
    sessions / Manage / Add on Phases, no Plan the next cycle. "Generate
    sessions" there was UNSAFE: it materialises any phase with no linked
    session from dates worked out off the class's start, which the alignment
    no longer keeps. Phase rows carry NOW and "Guide phase n"; a Guide phase
    with no session yet reads "not scheduled" (it read "2w").
  · Phase balance: a Guide phase is held only against the coach's own skill
    targets (its focus areas are a rough mapping made at alignment — it said
    "Neglected: Shooting" for a phase teaching lay-ups) and never says
    "Generate Plan leans toward these"; a phase with no plans says so instead
    of listing every skill as neglected.
  · Header: no "· 8 wks" (`program.durationWeeks`, fixed at creation; the
    Parent Guide PDF printed it too — it prints the phases' weeks now).
  · ⋯ menu: Manage Phases removed (the Phases card has the button). The
    phases' swipe-to-delete was inert (not a List) and is gone, with the dead
    `generatePhasesFromTemplate`.
  · Phase page: session titles were BLACK (unreadable in the dark); the
    "Eagle" mascot label is the class's name.
  · `SessionCreation` files a new session by the class's PHASES, not its
    `usesPhases` flag (stale once phases were added later).
  · Attention rule 6 on a Guide class reads "Add sessions · <class> — the
    calendar runs out in N days" (it said Plan the next cycle).
- FOUND, NOT CHANGED (told to Luther; his call): a private client's class
  page still shows Training level, Phases and Plan the next cycle; Intensity
  and Volume on a phase are set in Add Phase and read by nothing; Skill
  Targets sheet is English only; the Guide card repeats its two explanations
  on every visit; a class with no phases and no Guide gets no reminder when
  its calendar runs out (a new attention rule needs his OK); Manage Phases'
  reorder moves HELD sessions' dates with their phase; "Generate sessions" on
  a class with its own phases can create sessions in a past window;
  `Program.mascot` / `stars` / `usesPhases` / `durationWeeks` are stored and
  now read by nothing on screen.
- Seen on the iPad mini simulator (demo store): the kind, plan and review
  steps; a class created through the flow on the Guide, its Schedule card,
  phases and balance. NOT seen: the schedule step, a private or camp run,
  Add weeks being tapped, his real class after the renumbering, the Mac,
  a phone, Chinese. UI tests not run.
Tests: ClassScheduleTests, SessionCreationTests.

## Class and session audit, second pass (4 Dec 2026, Luther: "do all 8 then audit the rest … be thorough")
THE EIGHT (his go on my list):
- A PRIVATE CLIENT'S CLASS PAGE (`isPrivateClass`) shows no Training level, no
  Phases (unless it already has some), no Plan the next cycle; its header and
  Schedule card say lessons are booked one at a time.
- ATTENTION RULE 6, SECOND HALF (his OK): a weekly class with NO phases, no
  end date, not private, whose last session is within 14 days → "Add sessions
  · <class> — the calendar runs out in N days" (key `scheduleEnds:`).
- REORDERING PHASES NEVER MOVES A HELD SESSION (Services/PhaseReorder.swift,
  pure; `reorderPhases` only writes): phases with a held session stay, in
  their own order, first; the others take the coach's order after them,
  chained from the day after the last held phase (else from the phases' own
  earliest start — not the class's start); only UPCOMING sessions move, by
  whole weeks, never to before now; windows are inclusive (3 weeks = 21 days).
  Manage Phases disables the drag on a held phase and says so.
- GENERATE SESSIONS creates nothing in the past (`materializeSessions(for:
  includePast:now:)`; `materializeMissingSessions` passes false).
- INTENSITY AND VOLUME are gone from Add Phase and the phase page (asked,
  stored, shown, read by nothing). The phase page shows Weeks · Sessions ·
  Held · Planned. The columns stay in the store.
- The Guide card's two explanations fold behind "How this works" (`guide.how`,
  device setting `guide.card.explains`, open until folded once).
- Skill Targets sheet is bilingual.
- The class page's roster shows six and folds the rest (`program.roster.toggle`,
  `program.roster.showAll`, when more than eight).
THE AUDIT (two read-only reviewers, then each finding checked in the code).
Fixed:
- EDIT DETAILS (EditSessionDetailsView, rewritten): "Date" changed `date`
  alone while Start and End kept their old DAY — a session moved to Wednesday
  still started, auto-closed and charged absences on Monday. Now a draft with
  one day for all three (`moved(_:to:)`), Save commits, Cancel cancels; a
  title only for a session with no class; no second notes editor; bilingual.
- CALENDAR DELETES ASK, AND A SERIES DELETE SPARES WHAT WAS HELD: every
  generated run stamps one series id, so "Delete Series" on a class session
  deleted months of sessions with their attendance and games, at one tap.
  `upcomingInSeries(of:)` / `deleteRecurringSeries` now take only scheduled
  sessions that have not started; both deletes confirm and say what goes.
- EDIT CLASS: setting a time on a class that had none (a private client)
  moved EVERY upcoming lesson to it (`ProgramSessionSync.follow` now moves only
  sessions still at the old time); the Skill Targets row is gone (its Save
  wrote the whole unsaved form past Cancel and past the weekday question);
  Kind is bilingual and a class WITH sessions cannot cross private ↔ group;
  Age is locked on a Guide class; Status is Active | Archived and ARCHIVING
  with sessions ahead asks — remove them or keep them (they kept starting and
  raising "attendance not taken"); restoring an archived class makes it
  Active (it came back Draft, outside every reminder); "Do both" in the
  weekday dialog no longer hands every other plan to nobody
  (`reflowPlans(fresh:)`); a new weekday on a class with NO phases now adds
  sessions (`addDaySessions`); any weekday change on a Guide class re-matches
  and refills (`guideFollowsScheduleChange`).
- NOTHING WRITTEN INTO THE PAST: Plan a cycle opens on today at the earliest
  and `CyclePlanner.apply(includePast:)` (default false; the New Class flow
  passes true) creates no past session and plans only sessions still ahead;
  `backfillSessions` and Add Phase likewise; a hand-added phase starts the day
  after the latest phase ends, never before today, numbered max + 1.
- Manage Phases' empty state on a search with no match no longer offers
  "Generate N phases" (it stamped the whole template chain over the existing
  phases); deleting phases renumbers the rest. Add Phase stores no "suggested
  drills" (every drill of a matching legacy category; the Parent Guide printed
  the first four).
- The "Plan the next cycle" notification is cancelled when the class is
  deleted, archived or starts following the Guide (`CyclePlanner.cancelReminder`).
- The class page writes its roster through the enrolment writers
  (`setClassRoster`); the session page's Add Athlete enrols through
  `addStudentEnrollment`.
- A GUIDE PHASE IS READ-ONLY on the phase page (`phase.fromGuide`): no Edit
  Phase (the next match erased the edits), no +; "Guide phase n" in its pill.
- ADD A SESSION (`AddClassSessionSheet`, ClassScheduleCard.swift): day, start,
  length, on the class's own time and next free class day; phase from the
  date, said in the footer; a Guide class is refilled. From the phase page's +
  and Schedule → Add weeks → "One session…". FlightyCreateSessionView.swift
  (a title nobody saw, Team Practice / Game as types — never charged —, a
  second older drill picker) is DELETED.
- SESSION PAGE: the refresh guard compares the STORE'S STAMP as last taken
  (`storeStamp`) instead of "store newer than my copy" (every save pushed the
  copy's clock forward, so another device's slightly older edit was ignored
  and written back over); leaving the Notes tab writes notes only; Cancel
  Session is offered only where the lifecycle allows it; the header says
  "Guide phase n"; Plan Balance on a Guide session is not held against the
  mapped phase focus; a session is a Guide session only while its class
  follows the Guide (`GuideSessionContext.make`) — after Stop following it has
  Generate Plan again; Generate keeps the coaches, team and game plan; the
  Game block's + opens "Add to Game"; a plan that moves on (SessionPlanShift)
  leaves each session its own coaches, team and game plan, and the last
  session of a reopened chain keeps its plays / rules (a Guide class gets the
  Guide's session, not an engine plan); Add Session's steps are bilingual, a
  repeating run never doubles a session the class already has, and a session
  added to a Guide class is filled.
- MANAGE STUDENTS (session ⋯): opens on who is expected (it opened on "0
  selected" for a session that reads its class's roster, and one tick made
  that athlete the only one expected), edits a draft (Cancel cancels), and
  "Select All" — which put EVERY athlete in the app on the roster, each then
  inferred absent and charged — is replaced by "Back to the class roster".
- DEAD CODE, 3,256 lines, each proved unreferenced before it went: the old
  class cards (OpenedProgramCard, ProgramDetailContent, PhaseRowCard,
  ProgramPosterCard, WalletStyleCard, AmexCardTier, CompactProgramRow,
  SwipeableProgramRow), the calendar's old cells and lists, the session
  page's quick picks / schedule bar / duration bar / notes studio / quick
  create drill sheet and its inert plan-row swipe, the old DrillPickerView,
  Add Phase's never-used editing path, EditEnrolledStudentsView,
  setSessionHeaderImageURL, SessionAttendee. Left on purpose: the session
  notes' floating bar and its "@" / "#" pickers (still shown; its "+" does
  nothing) — a design call.
- The class list, the archived classes sheet and the calendar's NOW / SKIPPED
  / CANCELLED read in Chinese too.
FOUND, NOT CHANGED — they change who is expected or charged, or are design
calls (told to Luther):
- Add Athlete on a group session marks the newcomer PRESENT even on an
  upcoming session (charged now; every classmate then reads Absent there).
- "Mark Scheduled" on a past session does not stick (auto-close re-closes it
  after 12 h); Skip is offered only when scheduled, Cancel only when
  scheduled or under way — a completed session that did not happen cannot be
  corrected to "did not happen" except by deleting it.
- The Game block is generated and stored on every session but shown only on
  Guide sessions, while the Parent Guide's typical session and the Live
  Activity read it; the stored block minutes are shown nowhere.
- Add Session: repeating with no class silently creates a group class; a
  venue is required before the class is asked; a past date is accepted.
- Session notes' "@" and "#" do nothing; "Mark all present" warns of a charge
  on sessions that are never billed; Player of the session lists absent
  athletes; Print Player Cards is offered with nobody on the roster; the
  calendar row shows the class name twice; several English-only strings.
- Edit Class: changing Start / End dates of a class with sessions only
  changes the stored dates. Plan a cycle can start inside an existing phase.
Tests: SessionAuditTests, ClassScheduleTests, CyclePlannerTests.

## Roster changes, game data across classes, the last audit items (4 Dec 2026, Luther)
"If I remove or add a student at the session level, then it should only add /
remove them to that particular session. If I remove or add them at the class
level then they would be added / removed from all sessions going forward …
make me aware whether their game data is carried or deleted (preferably never
automatically delete)" and "how is a student's game data handled when they
attend more than one class? (I prefer that it all should be taken into account)".
- THE RULES live in Services/RosterImpact.swift (pure: what a change touches,
  so the screens say it first) and the writers in Managers/
  SwiftDataManager+Roster.swift:
  · SESSION LEVEL (session page: Add Athlete, Manage Students): that one
    session. `addStudentsToSessionOnly` (roster = who is expected + them;
    MARKED PRESENT ONLY ONCE THE SESSION HAS STARTED — `RosterImpact.
    hasStarted`; it marked a newcomer present, and charged them, on a session
    days away, and every classmate then read Absent), `setSessionRoster`,
    `removeStudentsFromSessionOnly`.
  · CLASS LEVEL (class page roster; or "The class" in the session page's
    question): `setClassRoster` through add/removeStudentEnrollment, so the
    UPCOMING sessions follow (ProgramSessionSync); `addStudentsToClassAndSession`.
    Held / under-way sessions keep who was expected and marked.
  · GAME DATA IS NEVER DELETED by any roster change. A removed athlete's MARK
    on the session(s) they leave is cleared AND refunded (`clearMarks` —
    unmarking alone never refunds; taking someone off a session does, like
    deleting a session).
  · THE SCREENS SAY IT: a group session's Add Athlete asks "This session
    only" / "The class (this session and every upcoming one)"
    (`addAthlete.sessionOnly` / `addAthlete.class`; a private session adds to
    the session only, as before); Manage Students asks before taking anyone
    off (`sessionRoster.confirmRemove`: mark cleared, charge returned, N games
    kept); the class page's roster asks before a removal
    (`program.roster.confirmRemove`: upcoming sessions left, held sessions
    kept, games kept, nothing deleted) and says what changed after
    (`program.roster.message`).
- GAME DATA ACROSS CLASSES: an athlete's games count wherever they were
  played. Profile, player card, game evidence, strengths, chemistry, the
  progress report and posts already read every session. THE SKILL LEVEL now
  does too: `SkillLevel.gameScores` reads the athlete's games of the last 42
  days in EVERY class (it read only that class's games), still compared with
  the group they are enrolled in; the level page says "in every class". The
  leaderboard and game analytics stay tables of ONE class (or this session /
  this month) by design — they compare the players of that group.
- THE LAST AUDIT ITEMS: Skip is allowed from COMPLETED (a session marked
  completed or closed by itself that never happened: "Didn't Happen — Skip";
  refunds, leaves the statistics); Cancel Session is gone from the menu and the
  past-session bar (it was the same fact as Skip); "Mark Scheduled" is hidden
  where the auto-close would undo it; "All present" warns of a charge only on
  billed sessions (`sessionIsBilled`); Player of the session lists who was
  there (present once roll call started) and hides with one athlete; Print
  Player Cards hides with nobody on the roster; the notes' floating bar (a +
  that did nothing, @ / # that tagged nothing) is gone; the GAME BLOCK is no
  longer generated for non-Guide sessions (the engine returns none; the Parent
  Guide's typical session and the Live Activity read it only on a Guide
  session; minutes = the drills' own); ADD SESSION asks the CLASS second
  (type → class → when → length → venue → repeat → review), a class fills its
  time, length, venue, weekdays and next class day, the venue step offers the
  class's (or team's) venue, a repeating run with no class stays without one
  (one series — it used to make a group class silently), a past date is said
  in orange (`addSession.pastNote`), not refused; the calendar row names the
  class only when the title does not already; EDIT CLASS asks after a date
  move — sessions now outside the dates (remove / keep) and, for a weekly
  class on the Guide or with no own phases whose end moved later, "Add
  sessions up to <end>" (`extendSchedule(until:)`); a private client's class
  with no slot shows "Add a regular weekly slot" (`editClass.addSlot`) instead
  of seven weekday rows; PLAN A CYCLE warns when its start is inside an
  existing phase, with "Start after the last phase" (`cycle.overlap`);
  Chinese for the session status, game status, session types, focus areas,
  weekday headers and plan-row minutes (`.title` on SessionEventStatus,
  SessionGameStatus, SessionType, TrainingFocus, Weekday); the Mac class
  workspace's selected tab is drawn in the room's ink (it was white on the
  light panes).
- Seen on the iPad mini simulator: Add Session's first step only (taps did not
  reach the sheet). NOT seen: the add / remove questions, Edit Class's date
  question, the cycle warning, the Mac tab.
- REMOVING FROM A SESSION, SECOND PASS (same day, Luther: "what's the path to
  remove a student? unticking … did not do a thing"). On builds up to 198,
  Manage Students changed only who was EXPECTED; the roster shows expected ∪
  everyone MARKED, so an athlete with a mark (present, excused, absent) stayed.
  Build 200 clears the mark; now also: a direct REMOVE on each roster row —
  phone: trailing swipe (`attendance.remove`) and the long-press menu; iPad /
  Mac cards: the card's menu "Remove from This Session" — with the same
  question (`attendance.confirmRemove`, words from
  `RosterImpact.sessionRemovalMessage`); marks tapped and not yet written for
  the removed athlete are DROPPED before the removal (written after it they
  marked — and charged — them again; `settlePendingMarks`); Done in Manage
  Students is off when unticking everyone on a class session (an empty stored
  roster means the class's roster — everyone would come back). Seen on the
  iPad mini by SessionRosterRemoveUITests (tick to add, all present, untick,
  confirm, the athlete leaves the list). Not seen: the swipe and the card menu.
Tests: RosterImpactTests, SkillLevelTests, SessionRosterRemoveUITests.

## Ending a class (19 Dec 2026, Luther)
"Some classes eventually end … just end it and it is archived in classes and
they no longer appear in the calendar moving forward." The class page's ⋯ →
END CLASS… (`program.endClass`, iPhone/iPad and Mac; hidden on an archived
class) asks once — how many sessions ahead leave the calendar, how many held
stay — then `endClass(programId:)` (Shared/Managers/
SwiftDataManager+ClassSchedule.swift): every session not yet started
(scheduled, or skipped / cancelled ahead of time) is deleted through
deleteSessionEvent (anything consumed is returned), the class is ARCHIVED,
its end date becomes today when later or open, the cycle reminder goes.
Held sessions, attendance, games, enrolment and contracts stay. Restore in
Archived Classes brings it back Active with no sessions ahead (Schedule →
Add weeks). The Edit Class Status picker still archives too. iPhone/iPad
dismiss to the class list; the Mac shows a note. No Undo. Test:
ClassScheduleTests.testEndingAClassArchivesItAndClearsOnlyWhatIsAhead.

## Kinds of session DO different things (4 Dec 2026, Luther)
"What's the difference between the types of sessions … most of them seem to
be doing the same thing. make it mean something … their differences should
be in their functions." Before: Training, Scrimmage, Game Prep, Recovery and
Assessment differed only by icon, header court, Home tint and (scrimmage /
game prep) coaches playing; the plan engine never read the type; the type
could not be changed after creation. Now (`SessionType.purpose` says it in
Add Session and Edit Details; `ownTypes` = the five):
- TRAINING — as before.
- SCRIMMAGE — opens on the GAMES tab (`FlightySessionPageView.openingTab`);
  Generate makes a warm-up of at most 20 min and no Skills (`TypeShape`);
  no Skills block or plan balance on the Plan tab (`hasSkillsBlock`, unless
  the session already holds skills drills); coaches can play.
- GAME PREP — opens on Plan with `GamePrepCard` (Views/Coaching/
  SessionTypeCards.swift, `session.gamePrep`): pick a coming team GAME (its
  keys, our defense, opponent notes and players, and "Add them to this plan"
  for its plays — read live from that game's plan) or type an opponent with
  keys and notes. Stored as `SessionCurriculum.prep: GamePrep` (own key,
  written only when set; kept by Generate and when plans move on). Generate
  leans to game IQ, defense and playmaking (gap 1.2) and says so.
- RECOVERY — Add Session sets 45 min; Generate plans the WHOLE length as
  "LIGHT WORK" from routine-block warm-up / footwork / ball-movement drills
  (a coach's own: warm-up or cool-down category); no Skills, no balance, NO
  GAMES TAB (unless it already holds a game — `showsGamesTab`); NOT a step
  of its phase: named "<phase> · Recovery" and skipped by "Session N of M"
  (`countsInPhase`, SessionNaming).
- ASSESSMENT — opens on Plan with `AssessmentCard` (`session.assessment`):
  the TESTS to tick (Guide phase checks, tracked shooting drills, the coach's
  tracked drills — `DrillItem.isTest`), which go into Skills where each row
  records results as before; Generate makes a ≤ 15 min warm-up and keeps only
  tests in Skills; EVALUATE EVERYONE (`assessment.evaluate`) →
  `EvaluateEveryoneSheet`: the roster one athlete after another with the
  eight sliders out (AthleteSkillsEvaluationCard, its own Save), Previous /
  Next; "n of N evaluated today".
- EDIT DETAILS has a Type row (`editSession.type`) for the five; a team
  practice and a game stay what they are.
- Add Session: the step list no longer scrolls up under the progress bar.
- Billing is unchanged: a class's session is charged whatever its kind.
Tests: SessionTypeTests. Seen on the iPad mini: a scrimmage opening on its Games tab. Not seen: the Game Prep and Assessment cards, the evaluate sheet, the type row.

## Words on screen: CLASS and SESSION (3 Dec 2026, Luther)
iPad markup on the Sessions tab's "Programs" button: "Class? or Session?" —
then: "go with Classes and Session, 训练班 everywhere".
- A CLASS (训练班) is the recurring group — what the code calls a Program
  (`Program`, `programId`, identifiers `program.…`, the connector's tool and
  parameter names: ALL UNCHANGED; no schema change, nothing stored changed).
  A SESSION is one meeting on one day. The app used "class" for both.
- English: every on-screen "Program(s)" is "Class(es)" (Sessions tab's
  Classes | Calendar, New / Edit / Delete Class, the leaderboard's This
  session | This month | Class, "The whole class · N games over M sessions",
  search, coach and organization pages, Add Session's "Part of a class?",
  Mac menus), and "class" meaning ONE meeting is "session" (Next Session,
  Session in 10 minutes, make-up session, Add Session Photos to Athletes,
  Recent sessions, Don't repeat last session, Before next session, the
  player card's "At every session" and SESSIONS, the print setup's "Came to
  a session in <month>"). "Class" that already meant the group stays (class
  roster on a contract, "Your classes following it", the class list
  spreadsheet).
- Chinese: 训练班 replaces 训练计划 / 项目 / 计划 / 班级 wherever they meant
  the group. 训练计划 where it means a PLAN stays (make-up alert, Claude's
  access text, calendar notes).
- `ProgramType.displayName`: Team Class / School Class (raw values — stored —
  keep "Team Program" / "School Program").
- THE PARENT GUIDE PDF follows: "训练班指南 · Class Guide", About this class,
  Class goals, How the class builds.
- LEFT ALONE on purpose: the notes marker "Plan moved to the next class"
  (stored in session notes and matched as written), the training agreement
  (verbatim), the Claude connector's descriptions, library and Guide content,
  logs and DEBUG reports.
- NEW WORDING: say "class" for the group and "session" for one meeting; in
  Chinese 训练班 and 课 / 课程.
Seen on the iPad mini simulator: Classes | Calendar and "No Classes Yet"
(the demo store was empty). Not seen: any Chinese screen, the Parent Guide.

## The card's month follows the athlete; leaderboard month and MIN (3 Dec 2026, Luther)
Two iPad markups. On a Quick Peep card: "this player already played 3 games
in December. why is the date still showing November and why still 0 games?";
on the Games tab leaderboard: "This month" beside This session | Program, and
on MIN "should not be total minutes but average minutes played per game".
- THE CARD IN THE APP (`AthleteCardFacts.Period.live`, the default of `make`
  and `DataManager.athleteCard`): THIS month as soon as the athlete has
  anything in it — a class where they were marked, or a game — and the month
  just ended only while this one is still empty for them, through the 7th.
  The 1 Dec rule (first week = last month) alone showed November with 0 games
  for a child with December games.
- A SHEET IS ONE MONTH: `athleteCards(forSession:/forProgram: month:)` use
  `.month(date)` when the coach chose, else `.byDate` (the first-week rule for
  everyone). `CardMonthPicker` (`cardPrint.month`, AthleteCardShareSheet.swift)
  — the month just ended | this month (`AthleteCardFacts.monthChoices`) — sits
  at the top of the class print setup (starts on the by-date month; the "who"
  counts follow it; it travels in `CardPrint.Selection.month`) and under the
  preview of one athlete's share sheet (starts on the month the app shows).
- LEADERBOARD: `Scope.month` — This session | This month | Program (the
  SESSION's own month; named "November" for a class of another month); the
  default scope is unchanged. MIN is ALWAYS the average a timed game, in
  Totals too (`Row.value(.minutes)`); the footer says so. The two pickers
  stack on a narrow width.
- NOT seen on screen: both simulators' demo stores were empty again (no
  class, no enrolled athlete). Tests: AthleteCardFactsTests
  (testTheCardMovesToThisMonthOnceTheAthleteHasSomethingInIt),
  GameLeaderboardTests (testMinutesAreAnAverageInTotalsToo).

## A private client's card: workout front, shot chart back (12 Dec 2026, Luther)
Two iPad markups on a private client's Quick Peep card: "for private sessions
client, their cards should carry their workout stats, like their shooting
stats, 3pts/2pts and relevant things related to their performance", and on
the back "here the shot chart with the trend"; then "the chart is too small.
it should be the hero". A client with no group class plays no games (the
front read — — — 0) and the octagon stood against nobody.
- `AthleteCardFacts.isPrivateClient` = no comparison class (no group class)
  and on a private program → `facts.workout` (`AthleteCardFacts.Workout`):
  threes / twos / free throws as the shooting trend splits them
  (`ShootingHistory.trend`), the ten-zone map (`zoneMap`), the trend, sessions
  present at (all time), shots in the card's month. Anyone in a group class
  keeps the game card.
- FRONT: 3PT · 2PT · FT / FG% · SHOTS · SESSIONS (课时), over every session.
- BACK, once there is a shot: the SHOT CHART across the card's width (the
  hero, free throws on the line, counts under each %), then 3PT · 2PT · FT
  figures with ↑/↓ (latest session against the ones before) and the three
  lines session by session from two sessions (`AthleteCardShooting`); "This
  month" is one line (sessions, shots); a strength is one line; a coach's word
  takes the graph's place. No shots yet = the old back.
- `ShotChartMap(chineseLabels:)` follows the Player card language.
- Not built: the coach's own tracked drills (non-shooting) on the card.
Seen as renders (made-up client, English and Chinese, with a strength and
with a coach's word). NOT seen in the app, on paper, or with Frank's data.
Tests: AthleteCardWorkoutTests (TEST_RUNNER_HOOPWISE_RENDER_CARDS=1 writes
the samples).

## The card's back as a feel-good place: Progress | Class comparison (15 Dec 2026, Luther)
"I want the back of the card to be a feel good place. I realize that kids
compare to each other … the option to have the current state at the back of
the card or showing the kid's improvements and something particular about them
that stood out." He took every recommendation ("go with recommendations").
- TWO BACKS: `CardBackStyle` (Services/AthleteProgress.swift) .progress (THE
  DEFAULT) | .comparison (the back as it was: the class-average octagon, "top
  N%" strengths). ONE PER ORGANIZATION, on the home identity record like the
  rating preset (`OrganizationIdentity.cardBack`, "" = progress; no schema
  change; an older build that saves the organization drops the key → back to
  Progress). Writer `setCardBackStyle`. Settings: Profile → Coaching → Player
  Card Back (`profile.cardBack` → CardBackSettingsView, rows `cardBack.<raw>`);
  Mac Settings → Coaching (`settings.cardBack`). Changed for ONE print: the
  class print setup (`CardBackPicker`, `cardPrint.back` — one back for the
  whole sheet, `CardPrint.Selection.back`) and one athlete's share sheet (both
  apps). The card in the app follows the organization's choice.
- THE PROGRESS BACK (AthleteCardBack.progressContent), top to bottom: THIS
  MONTH'S HIGHLIGHT (one ruled line, the figure large in the class colour);
  SKILLS · THEN AND NOW (the first evaluation dashed, today filled — zoomed so a
  point shows; until there are two evaluations with four shared skills, "What
  we worked on"); PROGRESS (two ruled lines; one running line beside a coach's
  word); the coach's word; the academy. A private client's shot-chart back is
  unchanged in both styles (it was always against their own past).
- WHAT IT SAYS (`AthleteProgress.make`, pure): a NEW BEST in a game this month
  (≥ 3 earlier games; floors pts 4 · reb 3 · ast/stl/blk 2), a FIRST (points,
  assist, games), a GUIDE rung now "most of the time" or starting to, a TRACKED
  drill first → latest (shares +10 points, others +10 %), a SKILL rating that
  rose since the first evaluation (top two), a game number on the rise (this
  month vs before: +0.5 and +25 %), Player of the session this month, every
  session this month (≥ 4), and the strengths that compare with nobody
  (`AthleteStrengths.Strength.ranked` = false). Nothing yet → "N sessions this
  month". THE HIGHLIGHT = the strongest item from the card's month; the coach
  can pick another on the share sheet (`CardHighlightPicker`,
  `athleteCard.highlight`, `AthleteCardFacts.highlightId`; never stored).
- RULES: nothing compared with anyone (no percentile, no class average, no
  level name); nothing that went down is printed — a skill rated lower than at
  the first evaluation draws at today's value on both lines, so the shape never
  shrinks; a fallen result is simply not said.
- THE PHOTO'S COLOUR: on a Progress card the automatic backdrop behind a
  cut-out is the CLASS'S colour, not the skill level's (kids learn which colour
  means "best") — `automaticBackdropHex`; the picker says "Class colour".
- KNOWN: evaluation history began 25 Nov 2026, so most athletes have one
  evaluation and get "What we worked on" until the next round.
- THE CLASS PRINT SETUP REORGANISED (16 Dec 2026, Luther, iPad screenshots:
  "give me control over [the back] here … improve this page so that it doesn't
  get messy with the option we add"). CardBackdropSheet is three sections
  (`PrintSetupSection`: caps heading over a quiet panel, ≤ 680 pt): THE CARD —
  a live PREVIEW of the cards that will print (front | back, ‹ name n / N ›,
  `cardPrint.preview`, `.previous` / `.next`; the photo colour picked is laid
  on at once), Card month, CARD BACK as two tiles (`CardBackChoice`,
  `cardPrint.back.progress` / `.comparison`; "for this print only" when it
  differs from Settings), Photo background; WHO GETS A CARD (CardPrintWho
  `titled: false`); PRINTING — ONE row (`cardPrint.printing`: "Short edge ·
  Dashed … · backs not moved") that opens the printer settings and the print
  shop's notes on their own page. New per-print choices go under The card,
  printer settings on the Printing page. The roster is read again when the
  month or the back changes (`cards: (Date, CardBackStyle)`).
Tests: AthleteProgressTests (TEST_RUNNER_HOOPWISE_RENDER_CARDS=1 writes sample
backs, both styles, with and without a coach's word).

## Who gets a card: the class print setup (1 Dec 2026, Luther)
"On the printing setup page let me select things like: only print for student
that have game data, or that attended at least a session this month, or a
couple more option relevant to convenience when printing."
- The class / program print setup (CardBackdropSheet — session ⋯ and program ⋯
  → Print Player Cards (A4)) now OPENS on `CardPrintWho` (`cardPrint.who`),
  above the photo background and the print options:
  · ONLY ATHLETES WHO (`CardPrint.Only`, tick rows `cardPrint.only.<raw>`,
    each with how many of the roster meet it): have played a game
    (`gamesPlayed > 0` — the front's numbers are not dashes) · came to a
    class in the CARD'S month (`classesAttended > 0`; the row names the
    month) · have a photo · have been evaluated (the back has the octagon).
    An athlete must meet EVERY condition that is on. REMEMBERED on the device
    (`cards.print.only`) — the summary always says what that leaves.
  · CHOOSE BY NAME (`cardPrint.names`, folded): every athlete with a tick
    (`cardPrint.athlete`); one a condition leaves out is dimmed and says why
    ("No games yet"); Tick all / Untick all. For that print only.
  · COPIES OF EACH CARD 1–4 (`cardPrint.copies`, `.less` / `.more`), laid
    side by side. For that print only.
  · THE SUMMARY (`cardPrint.summary`): "9 of 11 athletes · 18 cards · 3
    sheets of A4" (a sheet = eight cards, front and back), red "No one of N
    meets this" when empty; the Print button reads "Print 18" and is off at
    zero.
- `CardPrint.Selection` (ids + copies; `make`, `apply(to:)`, `cardCount`)
  travels from the sheet to both export paths, which filter the roster's
  cards with it; `CardPrint.leftOut(_:by:)` = the first condition failed.
  The single card's own share sheet is unchanged (it prints that card).
- The block is drawn without system switches or steppers so a test can
  render it (AthleteCardPrintTests.testTheWhoBlockDraws).
- PHOTOS BESIDE THE NAMES (3 Dec 2026, Luther, iPad markup on Choose by
  name: "add photos next to names"): each name row has `CardPrintFace` — the
  card's own photo as a 34 pt circle over the colour the card paints behind a
  cut-out, else initials (a Chinese name's last character) on the card's
  colour; dimmed with the row. Decoded ONCE at thumbnail size (ImageIO,
  144 px, an NSCache) — never the full photo per row. Not StudentAvatarView:
  the block must draw without a DataManager. Seen as a render (one made-up
  photo, initials); not in the sheet on a device.
Tests: AthleteCardPrintTests (testWhoGetsACard), AthleteCardUITests.
testThePrintSetupChoosesWhoGetsACard — which SKIPPED on both simulators:
neither demo store had a class to open that day ("sessionPage: no program
session in the store", the iPad mini too). Seen: the block as a rendered
picture. NOT seen: the sheet itself in the app.

## The Mac is a film room (25 Nov 2026, Luther)
"HoopWise on the Mac (not iPad, not iOS) should feel like a quiet, well-lit
film room rather than a dashboard … the court is already there, a deep blue
wash with faint lines running behind everything, and the controls float over
it on thin panes of frosted glass … The sidebar sits on the left like a
clipboard you never put down … colour appears only where a team, a status or
a decision needs it … rows that light up under the cursor, things you can
drag where they belong, and a second window when you want the board beside
the plan." This SUPERSEDES, on the Mac only, "the Mac app is the iPad app",
"tab bar at the bottom" and "MAC WINDOW: only chrome". iPhone and iPad are
untouched. FIRST PASS — Views/Mac/FilmRoom.swift; `FilmRoom.isOn` is the one
switch (Mac Catalyst; DEBUG HOOPWISE_FILM_ROOM=1 shows the shell on an iPad
simulator, the only way it can be LOOKED AT from here — the computer-use
tool only sees the coach's real app's window, never a demo copy's).
- SHELL: on the Mac MainTabView shows `FilmRoomShell` instead of the TabView:
  the court (`FilmRoomBackdrop` — deep blue gradient, a soft light from the
  top left, CourtArtwork .fullCourt at 8.5 %) behind everything; the glass
  SIDEBAR on the left (`filmRoom.sidebar`, 236 pt, edge highlight, always in
  dark type colours): Home · Sessions · Athletes · Hub (⌘1–⌘4, as before),
  LIBRARY Plays · Drills · Lexicon (⌘5–⌘7), PEOPLE Teams · Organization
  (⌘8 ⌘9) — each its own page (`FilmRoomPlace`; the raw values ARE the tab
  numbers, rows `filmRoom.place.<n>`), TOOLS Coach board (⇧⌘B, its own
  window), TODAY's classes (time, name, a dot only when live or done — a
  click opens the session) and the date. Pages opened stay alive behind the
  one on screen. The sidebar is drawn ABOVE the work area and the work area
  is clipped: a page holding a NavigationSplitView (Athletes) otherwise took
  the sidebar's clicks.
- NO COURT — THE WINDOW IS FROSTED GLASS (same day, Luther, after seeing
  the first pass: "I like the direction so far but not so much having the
  basketball court in the background. How about nothing? Just a frosted
  glass? Also let other layers adopt the new look. Thoughtfully"). Nothing is
  painted behind the app. Utilities/MacGlass.swift (`MacGlass.install()`,
  SAMApp.init, only when FilmRoom.isOn): every AppKit window of the app —
  the main one, the board, and each POPUP (a window of its own on the Mac) —
  gets an NSVisualEffectView under its content (material hudWindow, behind
  the window, always active), reached by name (NSApplication → windows;
  public AppKit classes addressed dynamically, Catalyst cannot import
  AppKit); it logs "glass frosted <class>" to hoopwise.mac. Above the glass
  every layer is CLEAR: UIWindow, hosting / navigation / split controllers'
  views (a `viewWillLayoutSubviews` hook), navigation bars (transparent
  appearance), List backgrounds (UICollectionView / UITableView appearance),
  `FilmRoomPageBackground` (clear on the Mac), `AppTheme.background` and
  `JPalette.background`. PUSHED PAGES: SwiftUI paints an opaque background
  behind every pushed destination unless it says `containerBackground(.clear,
  for: .navigation)` — so the app's `NavigationLink` is a thin WRAPPER around
  SwiftUI's on the Mac and in simulator DEBUG builds (Views/Mac/
  FilmRoomNavigation.swift; it marks destinations clear when the film room
  is on; iPhone / iPad RELEASE builds use SwiftUI's own type), and pages
  call `.filmRoomPage()` (background + the same mark) in place of the old
  grouped background. Pushes do not slide on the Mac (two clear pages
  sliding over each other show through): push / pop are un-animated there.
  `FilmRoomBackdrop` is now a faint cool tint on the Mac and a plain dark
  gradient standing in for the glass in the simulator preview. CARDS stay
  `Color.filmCard` / `AppTheme.cardBackground` (7.5 % white panes). The
  selected athlete row is a neutral pane on the Mac, not the accent colour.
  Destinations opened through `.navigationDestination(…)` (13 places) are
  clear only when the page itself calls `.filmRoomPage()`.
- ALWAYS DARK on the Mac: the theme switch is hidden there and the mode is
  set to dark at launch.
- HOVER: `.filmRoomHover()` (nothing off the Mac) on calendar session rows,
  program rows, athlete rows, Hub tiles, the sidebar and its Today rows.
- SECOND WINDOW: `WindowGroup(id: "coachBoard")` → CoachBoardWindow. The Mac
  build had NO scene manifest (the generation key was set for the iOS SDKs
  only) — `INFOPLIST_KEY_UIApplicationSceneManifest_Generation[sdk=macosx*]`
  is now YES, which is what lets a second window open.
- DRAG ONTO A CLASS (same night). The sidebar's clipboard lists UP NEXT —
  the next six classes that can still be planned, today's first (weekday +
  time; a click opens the class) — and each is a DROP TARGET: a drill row
  (Drills library) or a play row (Plays) dragged onto it joins that class's
  plan (Views/Mac/FilmRoomDrag.swift — `.filmRoomDraggable`, payload string
  "hoopwise-drag:…", `SwiftDataManager.drop(_:onSession:)` onto the STORED
  session: a drill the library files as a routine goes to Warm-up, any
  other to Skills, a play to the plan's plays; never twice; not on a
  completed or cancelled class). The row lights up under the drag and says
  what happened for 2.5 s ("Added to Skills", "Already in the plan",
  `filmRoom.dropNote`). ATHLETES ARE NOT DRAGGABLE on purpose: dropping one
  on a class would mark them present and charge a session. All 13
  `.navigationDestination` routes now mark their pages clear too. Tests:
  AthleteSafetyTests.testADroppedDrillOrPlay…, FilmRoomUITests (drags a
  play onto a class in the simulator; the Mac's mouse drag was not seen).
- SECOND AND THIRD PASS (25 Nov 2026, overnight; Luther on build 86: "the
  direction is good. we still struggle at the arrangement of pages as it
  still screams iPad app" — then "list all pages and windows and treat them
  one by one … every button, animations, even the student card"). Mac only.
  · ONE PANE: Views/Mac/FilmGlass.swift — `.filmGlass(...)` replaces every
    `.glassEffect(...)` in the app (white 7 % fill + a light edge on the
    Mac, the system glass elsewhere); `.filmMaterial` / `.filmThinMaterial`
    / `.filmUltraThinMaterial` / `.filmBar` replace SwiftUI's materials and
    `.bar` (a Material blurs what is behind it INSIDE the window — a
    transparent window has nothing there, so each came out a black slab).
    New code uses these, never `.glassEffect` or a raw Material.
  · LIST ROWS: MacGlass hooks `UICollectionViewListCell` layout — each
    grouped row is a pane that lights up under the pointer.
  · PUSHED PAGES: only the top page of a navigation stack is shown
    (`hw_showOnlyTheTopPage` — clear pages showed the page beneath).
  · POPUPS: a popup's own window (class plain `NSWindow`) gets a dark tint
    view over its glass (0.05/0.055/0.075 at 80 %) — a form whose page is
    clear came up pale grey. Every window is forced dark.
  · A CLASS OPENS IN THE WINDOW as a WORKSPACE (FlightySessionPageView
    `macWorkspace`, width ≥ 860): compact header, Plan | Games | Notes
    (`session.workspace.tab.0|2|3`) beside a fixed ROSTER column
    (`session.workspace.roster`) — not a popup, no Attend tab.
  · HOME: its own header (`macHeader`: greeting 30 pt light, the date, a
    Search field-button with ⌘K `home.search.button`, the coach) — the
    navigation bar is hidden there. SESSIONS: `macHeader` — "Sessions", a
    quiet Calendar | Programs switch (`sessions.part.*`), New Session / New
    Program (`sessions.new`); the calendar is a MONTH beside the day's
    classes from 820 pt (`calendar.macLayout`; arrows step by month); the
    Add Session row is hidden there. PROGRAM PAGE: plan (phases, balance,
    level) | people (athletes one column, group fit) from 860 pt
    (`program.macLayout`). TEAM PAGE: a glass header with the team colour as
    a wash (`team.macHeader`) instead of the colour slab. ATHLETES: the two
    panes laid out by the page (never the system split view on the Mac);
    the profile opens on Views/Mac/MacAthleteHeader.swift, a glass header,
    not the trading card (nothing is shared from the Mac — the share-card
    and report buttons are hidden there). "Hub" in the sidebar is REVENUE
    (⌘4, the revenue page). Attention and team cards on Home are quiet
    panes; a tracked drill's plan line is quiet (orange text, no fill).
  · DRILLS: Views/Mac/MacDrillsBrowser.swift — the library (≤ 430 pt)
    beside the drill from 900 pt (`drills.macLayout`, "Choose a drill"
    when none); a row SELECTS instead of pushing because the browser sets
    the environment values `macDrillSelect` / `macDrillSelectedId` — the
    library is otherwise unchanged (the plan picker and iPhone / iPad never
    set them).
  · FULL-SCREEN COVERS (Create Game, the live game, the recap) share the
    main window with the page that opened them, which stays drawn — a clear
    cover showed it through. The layout hook paints a full-screen cover and
    its container `MacGlass.coverColor` (solid dark). THE QUICK PEEP is the
    one cover meant to float: QuickPeepHost sets `MacGlass.clearCover`
    while it is up, the peep's panel has `coverColor` as its backing (the
    theme background is clear on the Mac), it opens on MacAthleteHeader and
    has no Player card / Progress report buttons there.
  · THE BOARD WINDOW has the room's backdrop and is dark.
  · DEBUG: HOOPWISE_FILM_OPEN=drill|team|program|coach|lexicon|session|board
    opens that page at launch on the Mac (the page stays over the sidebar's
    places until relaunch — a debug artefact).
  · LOOKING AT IT: scratch script `mac.sh [build] [KEY=VALUE…]` = pkill the
    demo copy by its build/dd-mac path, build Catalyst into build/dd-mac,
    `open -n` with HOOPWISE_SCREENSHOT_STORE=1 and connector port 47729;
    then the computer-use `app_screenshot` / `app_menu` (View menu) /
    `app_batch` on bundle OKTO.SAMp. A capture taken straight after a click
    shows the page mid-change (dark, shifted) — take a second one. Clicks
    are refused while the screen is locked; the menus still work. The Mac
    demo store was seeded by hand (a class, five Demo athletes, a "Demo
    Hawks" team, three private programs).
- DETAIL PASS (25 Nov 2026, evening, builds 89/90 + after; Luther: "clean up
  the details"). A `macos-redesign` branch (opaque court gradient, system
  sidebar) was started from a pasted brief and DELETED at his word the same
  day — the frosted-glass room stays. Fixed: the sidebar pane starts BELOW
  the window's close / minimise / zoom buttons, left edges aligned (the red
  button straddled the pane's corner); the academy name wraps to two lines
  and is hidden when empty; Up Next's time column is 46 pt ("20:0" clipped);
  the attention row says "Today · 08:00" (`AttentionEngine.readableDay`, all
  platforms — it showed the key's 2026-11-25); the Games tab is two columns
  only from 620 pt of its OWN width (in the class workspace the dashboard
  tiles broke letter by letter); Drills is titled "Drills", Revenue has a
  large title; Organization and Lexicon start under their titles (they were
  centred), Lexicon tiles show three lines; "See all N players" is a quiet
  pane; "Click + to add drills"; athletes without a grade sit under "No
  grade" (iPad too). DEBUG HOOPWISE_FILM_PLACE=<0–8> opens on a sidebar
  place. LOOKING AT IT NOW: `screencapture -x -o -l <window id>` works on the
  demo copy's window (id from CGWindowList by pid — scratch `win.swift`), so
  the coach's own app can stay open; computer-use still only sees HIS app —
  never click there.
- THE DEMO COPY SHARES THE REAL APP'S PREFERENCES ON THE MAC (same bundle
  id, same sandbox container). The demo store used to WRITE
  `programGuide.academyName` = "Riverside Basketball Academy", which replaced
  the coach's real academy name in his own Mac app (he saw it in the sidebar,
  25 Nov 2026; his old value could not be read back). Now the demo store
  answers from its own key (`….demo`) and writes nothing to the real one, and
  the real app reads that leaked literal as "not set". RULE: a DEBUG hook on
  the Mac must never write a UserDefaults key the real app reads — other
  demo hooks (remembered shooting setups, Home pins, play activity) have the
  same exposure and were NOT audited.
- THE MENU BAR (25 Nov 2026, Luther: "a proper menu bar with actual useful
  and relevant stuff"). SAMApp `.commands`: Hoopwise ▸ Settings… ⌘, · File ▸
  New Session ⌘N, New Athlete ⇧⌘N, New Program ⌥⌘N, New Drill ⇧⌘D, New Play
  ⇧⌘P, New Team, Reload Data ⌘R · Edit ▸ Search Everything ⌘K (Home's
  search; the hidden ⌘K button is iPad-only now), Find Athlete ⌘F · View ▸
  Coach Board Window ⇧⌘B · GO ▸ Today ⌘T, Next Class ⇧⌘T (the class on now,
  else the next to start), the nine sidebar places ⌘1–⌘9 · Help ▸ Set Up
  Claude…. `MacMenuAction` (MacMenus.swift): SAMApp shows the action's place
  (.hoopwiseSelectTab, which also closes an open class) then posts
  `.hoopwiseMenuAction`; a page answers with `.onMacMenu(.newDrill) { … }`.
  DEBUG HOOPWISE_MAC_COMMAND=<action> fires one at launch. Seen that way:
  newPlay, newDrill, newTeam, newProgram (popups open), settings. NOT seen:
  search, today, Next Class, and the menus themselves in the menu bar.
- SETTINGS ON THE MAC (same day: "set font size … tailored to quality of
  life and ease of use on a Mac"). FlightyCoachProfileView `macSettings`:
  categories on the left (General · Profile · Notifications · Claude ·
  Coaching · Sync and Data · Keyboard Shortcuts · About), the category's
  sections in a ≤ 680 pt column; the phone / iPad keep the one long list.
  No Haptic Feedback row on the Mac. TEXT SIZE (General): Small 0.9 · Default
  · Large 1.1 · Larger 1.2 · Largest 1.3 — Views/Mac/MacTextSize.swift
  (`mac.textScale`, this Mac). It is a ZOOM, not Dynamic Type (most type is
  in fixed points): MacGlass's layout hook gives the root view of every
  window, popup and cover a scale transform (`hw_applyTextScale`), and UIKit
  then lays the page out at frame ÷ scale. Alerts, menus, popovers and
  system pickers are left alone. DEBUG HOOPWISE_TEXT_SCALE=<n> shows a scale
  WITHOUT writing the setting (a demo copy shares the real app's
  preferences). Seen at 1.3 on Sessions (the calendar falls back to its week
  layout — less room); NOT seen: a popup or cover at a scale, changing the
  size live from the picker, the board window.
- SETTINGS IS ITS OWN WINDOW (25 Nov 2026, later; Luther on build 96: "why
  is it just a port of iPad?"). `WindowGroup(id: "settings", for:
  String.self)` → `MacSettingsWindow` (FilmRoom.swift): fixed 960 × 700 app
  points (≈ 740 × 540 on screen; `SceneReader` sets min = max and a visible
  "Settings" title — MacWindow.configure skips that scene), no Done, the
  bar's title is the category. ⌘, , Help and Home's coach button post
  `.hoopwiseOpenSettingsWindow`; the shell opens it with a value so a second
  ⌘, brings the same window forward. HAND-DRAWN ROWS (26 Nov 2026, Luther:
  "yes, hand-draw the Mac-style rows for Settings"): Views/Mac/
  MacSettingsForm.swift — a container that takes the SAME `Section`s as the
  phone's Form (`ForEach(sections:)` / `ForEach(subviews:)`) and draws a
  caption over a quiet 9 pt box, 40 pt rows split by hairlines, the footnote
  under it; `MacSwitchToggleStyle` (a 38 × 22 switch, the switch alone is
  the target), `MacSettingsLabelStyle`, `SettingsPickerRow` (words left,
  pop-up menu right — a Picker outside a List shows only its value) and
  `.macSettingsLinkLabel()` (chevron; a NavigationLink outside a List draws
  none). New rows added to a Settings section need those two helpers for a
  picker or a link. The stepper is still the system's. DEBUG
  HOOPWISE_SETTINGS_PANE=<pane> opens on a category. Seen on the Mac demo
  copy: General, Profile, Notifications, Claude, Sync and Data. Not seen:
  Coaching, Keyboard Shortcuts, About, a pushed page (Languages by Area),
  clicking a switch.
- DRILLS IN THREE PANES (25 Nov 2026, later; Luther: "still feels like it's
  trying to work with a tiny tablet screen"). From 1000 pt the Mac browser
  sets env `macDrillFilterPanel` and DrillsLibraryView draws its filters as a
  240 pt PANEL beside the list (`macFilterPanel`: every skill a row, Age ·
  Block · Type · Source · Order as labelled menus, Clear all filters) and
  leaves the chip rows out of the list; the list is 360–480 pt, the drill
  takes the rest. Narrower windows, the plan picker, iPhone and iPad keep
  the chips. Seen on the Mac demo copy. The search field and + still float
  in the library's own bar above the panel.
- IN FRONT / BEHIND (26 Nov 2026, Luther, with captures of macOS's desktop
  widgets solid and coloured in front, drained and translucent behind a
  window: "bring that into Hoopwise on the Mac"). Views/Mac/
  MacActiveExpression.swift. THE WINDOW: `.filmWindowExpression()` on the
  shell, the board window and the Settings window reads
  `@Environment(\.appearsActive)`; behind another app or window the content
  goes to 80 % and a grey `.blendMode(.saturation)` overlay drains every
  colour (photos, accent, status, the attention card's red), 0.3 s. The
  overlay exists ONLY while the window is behind — a window-wide
  `.saturation()` filter would cost an offscreen pass on every frame while in
  use. Seen on the demo copy (in front, then with Finder brought forward):
  it drains; the empty glass also turns a flat lighter grey (the overlay
  paints grey where the window is transparent), so the desktop's tint comes
  through LESS than in the widgets — not judged over a bright wallpaper.
  Popups do not drain (a popup is its own window and is in front while open).
  THE ITEM: `.filmItemExpression(selected:anySelected:)` on Athletes rows and
  the Mac Drills rows — with a row open beside the list, that row keeps its
  colour on a firmer pane (`FilmGlass.fillSelected`) and the others go to
  25 % saturation, 70 % opacity; with nothing open all rows are full. NOT
  seen on screen (no way to click the demo copy while his own app is open).
- THE DARK BAR ACROSS THE TOP (26 Nov 2026, Luther: "the black bar at the top
  when the mouse hovers"; it also showed while the window was behind
  another). It was iOS 26's SCROLL EDGE EFFECT: every scroll view lays a
  dimming backdrop over its top, under the title bar. MacGlass now hides it
  for every scroll view on the Mac — `topEdgeEffect.isHidden` when the
  scroll view joins a window AND the effect's own backdrop view (class
  `UIKit.ScrollEdgeEffectView.BackdropView`, reached by name; hiding the
  effect alone left it painting). The window's title bar is also set
  transparent with no separator. DEBUG HOOPWISE_TOPBAR_DUMP=<seconds> logs
  every view near the top of each window ("TOPDUMP", hoopwise.mac) — how it
  was found. Verified by that dump (nothing left) and a capture of Home;
  the pointer hovering was not reproduced.
- IN FRONT, WHITE; BEHIND, GLASS (2 Dec 2026, Luther, showing macOS's
  Calendar widget: "I want the main cards of the mac app to behave like the
  calendar widget on mac. white background when in focus and transparent when
  not"). The Mac is no longer always dark: `MacFocus` (FilmGlass.swift) sets
  ThemeManager.isDarkMode = !(Hoopwise is the app in front) — read from
  NSApplication.isActive on MacGlass's 0.5 s tick and the didBecomeActive /
  willResignActive notifications (the APP's focus, not the window's, so a
  popup does not flip the room). MainTabView's preferredColorScheme and every
  window's overrideUserInterfaceStyle follow it; the window glass switches
  material (hudWindow + darkAqua behind, underWindowBackground + aqua in
  front) and the popup tint and cover colour follow. FilmGlass.fill / edge /
  fillActive, FilmRoom.pane, FilmRoomBackdrop and the sidebar shadow are
  DYNAMIC colours: solid white panes with a grey hairline and a soft shadow
  in front, the 7 % veil behind. `Color.filmInk` (white in the dark room,
  black in the light) replaced the hard-coded white type and quiet fills in
  Views/Mac/ and the Mac-only branches; the sidebar, the board window and the
  Settings window no longer force dark. NEW Mac-only code: never `.white` on
  the glass — use `.primary` or `Color.filmInk`. Seen on the demo copy: in
  front (Sessions, Home, a class) and behind (drained dark glass). The
  window-drain overlay (filmWindowExpression) is unchanged.
- AGE CATEGORIES IN THE SIDEBAR (same day: "on mac I do not see the age
  category anywhere"): `FilmRoomPlace.ageCategories` (raw 9) under LIBRARY
  after Lexicon, ⌘0 (Go menu), opens AgeCategoriesScreen in its own stack.
- THE GAME SCREENS ON THE MAC (same day: "the game engine … still a spitting
  image of the ipad app"). CREATE GAME from 1000 pt on the Mac
  (`macLayout`, `setup.macLayout`): settings, common bench, roster and the
  blocking line in a 430 pt column on the left; the teams SIDE BY SIDE as
  columns on the right (`teamColumn`: header, STARTERS, BENCH, octagon, a
  tinted frame in the team colour; 2 teams = 2 columns, 3 = 3, 4+ = 2 a row),
  the verdict, prediction and Add Team / Balance under them. One scroll view
  still, so the carry gesture is unchanged. teamsHeader / teamsButtons /
  teamHeader were factored out of teamsSection / teamRow. GAMES TAB from
  1000 pt on the Mac: the game records in a column BESIDE the leaderboard,
  the analytics window under both (same reading order). Seen: Create Game on
  the demo copy. NOT seen: the Games tab with games (the Mac demo store has
  none), the live game and recap in the light room.
- MAC AUDIT, FIRST ROUND (2 Dec 2026, Luther, four markups: drill filters
  invisible, the class page would not scroll, Home's "See all" bar and the
  team cards blank — and "do an audit of the mac app design wise … it is
  where I'll be spending the most time"). FOUND: type drawn WHITE on what is
  a coloured card on iPhone/iPad but a pane on the Mac — invisible once the
  room went light. `Color.heroInk` (white off the Mac, the room's ink on it)
  now draws the attention card, the See-all bar and the team list cards; the
  drills filter panel, the Athletes selected row, Settings' categories and
  the Mac calendar divider use filmInk / .primary. RULE: a Mac branch that
  swaps a coloured background for a pane must swap its white type too. THE
  CLASS PAGE: the workspace wrapped Plan / Games / Notes — each its own
  ScrollView — in a second ScrollView; on the Mac the inner one took the
  scroll wheel with nothing to move. The tabs now sit in a plain Group
  (iPhone / iPad unchanged; touch scrolled through it). Never nest vertical
  scroll views on a Mac page. LIVE GAME (Mac, two teams): `macScoreboard` —
  team · score (64 pt) | clock (46 pt) with reset / start | score · team —
  over the two panels, which fill the window's height: rows up to 300 pt,
  photo and type scale with the row (`big`, ≤ 1.9×), stat buttons widen to
  200 pt. Keys: Space starts / stops the clock, 1 · 2 · 3 pick the basket
  value, ⌘Z undoes (also on an iPad keyboard). RECAP from 1000 pt on the
  Mac: hero across, then player of the game / how they scored / awards
  BESIDE the box score (≤ 1240). AGE CATEGORIES on the Mac: the ages as a
  grid of cards (adaptive ≥ 380), a category's season + session beside its
  rules / skills / classes; the Guide pages' column is ≤ 1240 and starts
  under the title. REVENUE on the Mac: a ≤ 1000 pt column. Seen on the demo
  copy: live game, recap, age categories.
- MAC AUDIT, ROUND TWO (same day, Luther: "Yes, round two"), all Mac-only:
  TEAMS — cards ≥ 400 pt with the team colour as a wash and a second half:
  next practice / game, focus plays, playbook sections (`macFacts`).
  LEXICON — tiles ≥ 240 pt across a ≤ 1400 pt page, each naming its first
  four terms. ORGANIZATION from 1100 pt — two lists side by side: the
  summary and coaches | venues, schools, share & import. PLAYS — a fourth
  column from 1500 pt. REVENUE from 1100 pt — two lists: total, breakdown,
  trend, top athletes | private clients and the month's classes (it was a
  ≤ 1000 pt column). Seen on the demo copy: all five.
- NO ROLL-CALL PROMPT ON THE MAC (2 Dec 2026, Luther: "no roll-call on
  mac"): neither the 5-minutes-left sheet (MainTabView) nor the one after
  Complete Session (FlightySessionPageView) opens when FilmRoom.isOn. The
  session page's own photo button (add / replace, choose from library) stays.
- NOT DONE YET (Mac): the live game and the game recap were not seen (the
  Create Game cover was); drag-and-drop was never driven by a real mouse.
- The glass's tint over a BRIGHT desktop was
  never seen (the capture shows glass as flat grey; the one full-screen look
  was over a dark desktop).
- HOW IT IS LOOKED AT: the layers in the iPad mini simulator with
  HOOPWISE_FILM_ROOM=1 (FilmRoomUITests: every sidebar place, a pushed
  session, an athlete, a drill, a popup; DEBUG HOOPWISE_GLASS_TRACE=1 logs
  any ancestor still painting a background). The REAL Mac window with the
  computer-use tool once the coach's own Hoopwise is closed (it only ever
  sees one Hoopwise): `open -n --env HOOPWISE_SCREENSHOT_STORE=1 --env
  HOOPWISE_CONNECTOR_PORT=47729 <Debug-maccatalyst app>` (+
  HOOPWISE_MAC_COMMAND=newSession for a popup), app_screenshot, then
  `pkill -f dd-mac/…/Hoopwise.app` (killing by that path works). The Mac
  demo store is nearly empty. Background clicks are refused while his screen
  is in a full-screen Space; the View menu (app_menu) still works.

## The defense moves like bodies, screens catch, an advantage map (10 Dec 2026, Luther)
"They jiggle when they have to move … they always perfectly defend so it's
impossible to see the effect of a screen … one stays caught in a screen for a
second before chasing or switching … somewhat organic … his colour should go
yellow and recover the normal colour when he is back in position … an optional
toggle that creates a sort of heat map of the floor … zone defenses too."
- WHY THEY JIGGLED (measured, JournalPlayDefenseMotionTests: 21–39 reversals of
  direction per play): (1) playback averaged each worked-out spot over the last
  0.35 beat — a spot that jumps (help, tag, on-ball handed between defenders)
  averaged at a moving window shakes; (2) the ZONE read the players in
  DICTIONARY ORDER, which Swift changes from one dictionary to the next: with
  two attackers in an area the off-ball shading came out different at the same
  moment (now one attacker per area, nearest the anchor, players sorted);
  `clearOf` and `ballHolder` ties likewise. RULE: never let a Dictionary's
  iteration order decide a result in the play engine — sort first.
- NOW (Models/JournalPlays/JournalPlayDefenseMotion.swift): playback reads a
  SIMULATED track — the step run once in 0.04-beat ticks and CACHED
  (`DefenseTrackCache`, 12 steps): each defender reads his spot a moment late
  (0.07–0.14 beat, his own, `organic` hash), smoothed (0.1 beat), and chases it
  as a critically damped spring (stiffness 12/beat) that matches the spot's
  speed, capped at 7.5 m/beat. Result ≤ 2 reversals a play, every defense.
  `reactionBeats` is gone. The static spots (editor, still diagrams,
  placingDefense) are unchanged.
- SCREENS CATCH: when a screen is used (`screenUses(allModes: true)` — zones
  too) the user's defender (zone: the defender nearest the screen) is HELD
  against the screener (0.85 m off him, on the side he came from) for
  `catchBeats` = (0.3 + 0.55 × closeness) × setting × (0.75…1.25 chance seeded
  by who is involved); closeness from 1 (ran into the screener) to 0 at 3 m (he
  was under it — no catch). Then he chases or switches as the coverage says.
  `PlayFrame.caught` 0…1: 1 while held, fading as he closes on his spot, 0 back
  in position — drawn as a YELLOW X with a soft halo
  (`JournalPlayDiagramView.caughtColor`). `PlayFrame.guards`: the X's small
  number follows switches during playback. DefenseScheme gained `screenFight`
  (fights · average · caught = ×0.5 / ×1 / ×1.6; JSON tolerant, default
  average) — "Through screens" in the controls.
- ADVANTAGE MAP (Models/JournalPlays/JournalPlayAdvantage.swift): every 0.5 m
  of floor = OPEN (nearest defender, ×0.85 when he is on the rim side, ×1.05
  beside, ×1.25 behind; 1 m covered → 4.2 m wide open) × WORTH (rim 1, short
  paint 1→0.7, long two 0.7→0.45, arc 0.9, corner three 1, fading beyond 8.2 m,
  nothing behind the rim). Drawn under the court lines as blurred warm cells
  (value > 0.3), clipped to the court, from the defenders' positions at that
  moment — so it moves in playback (a caught defender opens the floor). Device
  setting `plays.advantageMap` (`PlayAdvantageStore`, off); shown only where a
  host sets env `playShowsAdvantage` (the step editor, JournalPlayStepPlayer) —
  never thumbnails or sheets. Switches: the editor's top controls ("Advantage
  map", `board.advantageMap`), the defense controls' READ THE FLOOR
  (`plays.advantageMap`, any mode, hand-drawn defenders too) and the play page's
  ⋯ (`plays.advantageMap.menu`).
- CONTROLS regrouped (defense dock on iPad, inspector on the Mac, Defender tool
  on the phone): mode + what it does, then COVERAGE (on the ball, one pass
  away, help), SCREENS (ball screens + its line, Through screens + the yellow X
  line — zones get Through screens too), SITUATION, READ THE FLOOR.
- FOUND WITH IT: Classic's white paper was painted OVER the areas (and the
  map) — it is painted first now.
- Seen: renders of a 5v5 pick-and-roll (switch, chase, 2-3) at eight moments
  (TEST_RUNNER_HOOPWISE_RENDER_DEFENSE=1 writes defense-motion-*.png to the
  test host's tmp); the map in the iPad mini editor; the controls on the Mac.
  NOT seen: a catch during live playback on a device, the map in dark mode,
  the phone's Defender tool panel. Pre-existing failure, not from this:
  PlaySheetTests.sheetsAreA4AndAWrinkleFollowsWhenItFits fails on the HEAD
  before it too. Tests: JournalPlayDefenseMotionTests (+ every defense test,
  BoardDefenseUITests, PlayDefenseUITests pass).

## The step editor on the Mac is a desktop editor (10 Dec 2026, Luther)
"The box in the lower corner is not appropriate to mac … we got more space to
properly display tools. Why does the mac version feel like an iPad version?"
WHY IT DID: the board layout (plays, the Coach board, drill drawings — every
regular-width step editor since 23 Nov) was built for a touchscreen held in the
hands: icon-only rail, steps + words + selection tucked in a POPOVER from the
rail's foot (a popover on Catalyst is its own clipped window), offense and
defense in floating docks, the court / lanes / annotate / save controls as bare
icons in the navigation bar (Catalyst draws toolbar items icon-only). The Mac
had its own branch on most pages, never on the editor.
NOW, Mac only (`isMacLayout` = FilmRoom.isOn && board != nil; extension at the
end of Views/Plays/JournalStepEditor.swift): TOOL PALETTE (196 pt) naming each
tool with its key, grouped under LINES and ON THE COURT, the tool's hint as
the pointer tooltip (icon rail below 1100 app points of editor width);
a NAMED CONTROL STRIP over the court (Court, Style · <theme>, Lanes, Annotate,
Clear, Save — bordered buttons; icons only if the column is too narrow) in
place of the toolbar icons; the PLAY BAR under the court ("Step N of M", ‹ ▶ ›
+); an INSPECTOR (320 pt) always open — Steps, This step, the selection, the
tool, OFFENSE SETS (folded under the set on court; presets two across) and
Defense. No steps popover, no docks. Ids kept (`plays.editor.offenseDock` is
the offense row). The Coach board window opens at 1500 × 1000 app points (was
1100 × 820). iPhone and iPad unchanged. Seen on the Mac demo copy: the play
editor full-window (named palette) and the Coach board window at its old size
(icon rail). NOT seen: Chinese, a selection in the inspector, opened offense
sets, the board window at its new default size, a real mouse session.

## After the audit (25 Nov 2026, Luther: "build all of them, in that order")
The audit of 24 Nov found: ratings without history, no per-athlete focus, no
progress report, nothing noticing an athlete outgrowing a program, fields
stored and never shown, two rating systems, ~7,500 lines never opened.
1. EVALUATION HISTORY. `SkillsEvaluation.history: [EvaluationSnapshot]`
   (date + the eight ratings; inside skillsData JSON, written only when it
   has entries — no schema change). THE writer is
   `recordEvaluation(replacing:at:)`, called by the Quick Peep's saveSkills:
   the evaluation being replaced becomes the first entry when there was no
   history; two evaluations on one day are one; an unchanged save adds
   nothing; 60 kept. `baseline` (first, once there are two), `change(axis)`,
   `series(axis)`, `rating(_:asOf:)`. Quick Peep: a grey mark on each bar
   where the first evaluation stood and "+2" / "−1" beside the rating; the
   footer says how many evaluations and since when. Profile: SkillGrowthCard
   (Views/Components — `athlete.skillGrowth`: per skill a sparkline, "4 → 6",
   the change; `SkillGrowthRow.rows`, pure). Tests: EvaluationHistoryTests.
   Not looked at on screen.

2. THE PROGRESS REPORT. Services/ProgressReportFacts.swift (`make`, pure
   apart from names) + Views/Components/ProgressReportViews.swift. One A4
   page for a parent over a PERIOD (1 month · 3 months · This term = since
   the latest 1 Sep / 1 Mar · All time): attendance (classes where a mark was
   taken — unmarked is not absent), games with PTS/REB/AST a game, "player of
   the session ×N", SKILLS then → now (then = the evaluation in force when
   the period began, else the first made in it; a black mark on the bar),
   what the classes they attended worked on most (PlanCoverage), tracked
   results first → latest per comparable setup (shooting and the coach's own
   drills), WHAT WE WORK ON NEXT, the coach's words (typed, never stored).
   A part without data is left out. Opened from the athlete profile
   (`athlete.report`) and the Quick Peep (`peep.report`) →
   ProgressReportSheet (`report.preview`, `.period`, `.focus.<axis>`,
   `.words`, `.pdf` / `.image` / `.print`). A SwiftUI page drawn into the PDF
   context (text stays text); language = Exported PDFs.
3. EACH ATHLETE'S FOCUS. `SkillsEvaluation.focus` (one or two DrillAttribute
   raw values, same JSON, written only when set) = the coach's pick;
   `AthleteFocus.current` = the pick, else `suggested` (the two lowest
   ratings, octagon order on a tie; needs ≥ 4 rated skills; never a skill at
   8+). Writers: `setAthleteFocus` (not an evaluation — ratings and history
   untouched). Shown on the session roster under the name in orange
   (AthleteFocusLine, `athlete.focus`, list rows and iPad cards), picked in
   the Quick Peep under the ratings (AthleteFocusPicker, `peep.focus.choose`),
   printed on the report (the sheet's chips override for that report only).
   The plan engine does not read it (it reads the group's ratings).
   Tests: EvaluationHistoryTests, AthleteCardUITests.testTheProfileOpens
   TheProgressReport. The roster line and the peep row were not looked at.

4. GROUP FIT. Views/Coaching/GroupFitCard.swift on the program page under
   the athletes (`program.groupFit`, hidden when empty, never for a private
   program): `GroupFit.signals` (pure) lists who is OLDER than the group's
   age band (`band(forAge:)` on the age on 1 September of the school year;
   playing UP is the coach's choice and is not listed), who is the skill
   level's Best in THIS program ("could move up") and who is its Bottom.
   For the coach only; not an attention rule, nothing on Home.
5. STORED AND NEVER SHOWN. Edit Athlete gained a SECOND GUARDIAN (name,
   phone, under Parent/Guardian → Player.secondaryParentInfo) and a HEALTH
   AND SAFETY section (Player.medicalNotes, `editStudent.medical`). A
   medical note shows where the child is: a red cross beside the name on the
   session roster (MedicalFlag) and a red banner at the top of the Quick
   Peep and the profile (MedicalNoteBanner) — never on anything shared.
   CONTACT WITH THE FAMILY (ParentContactCard, profile and peep,
   `contact.card` / `contact.log`): the last three contacts (all on tap) and
   Log → call, message, in person, email, report sent, parent meeting + an
   optional note → `logParentContact` (appends to Student.parentalTouch
   points, sets lastParentContact — which the Athletes list's "no recent
   contact" filter and churn risk already read; until now only the Claude
   connector could write it). Sharing a progress report logs "Report sent"
   once. MEASUREMENTS (height, weight, wingspan, handedness) stay hidden:
   Luther took them off the profile on purpose (seventeenth exception).
   All in Views/Components/AthleteSafetyViews.swift. Tests:
   AthleteSafetyTests. None of it was looked at on screen.

6. CLEAN-UP (about 9,000 lines of Swift, nothing reachable changed).
   DELETED, none of them constructed anywhere: the League screens
   (FlightyLeagueView, CreateTeamView, ScheduleGameView — LiveScoringView
   STAYS, Home still opens it for a League game marked live), the Basketball
   Lab (BasketballCourtLab.swift, CourtScheme's last views), SalesView.swift,
   QuickMeasurementView, StudentLeagueStatsView (CollapsibleTrainingStats
   Section), SkillsEvaluationView, TrainingStatsGridView, FlightyMacDesign
   System, SessionReminderSection, the session page's LiveTimelineDrillRow /
   LiveAttendanceSheet / LiveAttendanceRow / LiveNotesSheet, StudentIntelli
   gence's scorecard / milestones / alerts, the last `#if os(macOS)`
   branches, 23 Supabase SQL files + supabase/. The gallery shots
   trainingStats, contractRow, contractExpired, contractStatus went with them.
   KEPT ON PURPOSE: Components/SessionNotesBoard.swift — unreferenced, but
   the only code that can read the old unsynced board notes
   (`session_notes_board_v1`) until Luther decides what to do with them.
   FOUND WHILE DELETING: SalesView's ContractDetailView held the ONLY
   Contract Signed / Jersey Given / Ball Given toggles, and SalesView was
   already unreachable — those three facts cannot be set from any screen
   (the contract editor shows jersey/ball as read-only marks). Raised with
   Luther, not built.
   DECIDED 25 Nov 2026 (Luther: "don't add them, remove that code"): the
   Bools `isSigned` / `jerseyGiven` / `ballGiven`, the contract row's jersey
   and ball marks and the DEBUG HOOPWISE_HANDOVER report are DELETED. The
   three date columns (signedDate, jerseyGivenDate, ballGivenDate) STAY on
   Contract and SDContract — CloudKit columns cannot be removed — and are
   carried through every save untouched (ContractHandoverTests). Nothing
   sets or shows them; do not add toggles back.
   ONE RATING: the A/B/C performance grade is gone from the screens —
   `StudentPerformanceGrader.computeGrade` deleted (`effectiveGradeKey`, the
   school-grade peer key, stays); Home's Today's-athletes hero shows the
   SKILL LEVEL (dot + name, "level in the group", `home.hero.level`, nothing
   when unranked) and its "focus area" is the athlete's FOCUS (it read the
   retired six-skill evaluation); the program page's "Avg" stat is the
   enrolled athletes' average evaluation ("Avg rating", "–" until someone is
   rated — it averaged a stored grade nothing ever set, so it always read
   0.0) and its letter badge is gone. Student.performanceGrade / gradeHistory
   stay in the schema, unread.
   THE SESSION PAGE FILE IS SPLIT: SessionGamesTabView.swift (the Games tab)
   and LiveGameScoringView.swift (the live game + NextTeamsChooser) moved out
   of FlightySessionPageView.swift verbatim (7,900 → 5,660 lines).
   SessionRemindersUITests now finds the due chip by `reminders.due` (its
   words depend on the data) and cleans up by row.
   THE iPAD MINI SIMULATOR IS SHARED: during this work another app ("Vitals
   by HW") came to the front mid-test. A UI test failing with another app on
   screen is that, not Hoopwise — rerun.

7. ENTERED AND NEVER READ, NOW USED. PLAYER OF THE SESSION
   (`manOfTheMatchId`): counted on the progress report and a Quick Peep
   insight ("Player of the Session ×3 … last on <day>"). THE STAR RATING
   (`SessionEvent.rating`): the program page's stat strip gains "4.2★ Recent
   classes" — the average of the last eight rated classes, shown from three
   (`program.classRating`). DRILL-RATING REASONS steer the engine:
   `DrillItem.preference(atLevel:)` — a USE LESS drill rated too easy is
   planned normally for a level 1–2 group, one rated too hard / no one at
   that stage yet normally for level 4–5; boring is boring at any level;
   Never stays never. `DrillLevelHint`: three or more drills of the program's
   library age turned down for one reason (and two more than for the
   opposite) add a rationale note — "you rated N drills at this age too easy
   — a higher level may fit" — said, never applied. Tests:
   DrillPreferenceTests.

## Data-logic audit (26 Nov 2026, Luther: "airtight logic, then optimisation")
An end-to-end audit of the evaluation, game stats and everything they feed;
Luther approved the list ("go with your recommendations, clear any rating
that was never individually set"). What changed, and the rules that now hold:
- UNRATED STAYS UNRATED. The Quick Peep's Edit used to fill every unrated
  skill with 5 and Save stored all eight — those 5s fed the level, the
  suggested focus and "Group's weakest" (an average ≤ 5 counts as weak). Edit
  now leaves unrated skills at "—" until their slider is moved
  (`peep.skill.slider.<axis>` / `peep.skill.value.<axis>`).
  ONE-TIME CLEAN-UP: `SkillsEvaluation.sweepUnsetRatings` (run from
  loadAllData through `SwiftDataManager.sweepUnsetRatings`) clears every
  skill that reads 5 now AND in every evaluation on record, in the
  evaluation and its history, then marks the evaluation `swept` (same JSON,
  written only when true) so no device does it twice. A 5 the coach truly
  meant is cleared too — it cannot be told apart; a skill that was ever
  anything but 5 is kept. IT RUNS ON THE REAL STORE at the first launch of
  the build that carries it.
- ONE RULE FOR "EVALUATED": `SkillsEvaluation.ratedAverage` (≥
  `minimumRated` = 4 skills). The level, the focus suggestion, the plan
  engine's level and the program's "Avg rating" all read it (two of them
  counted a single rated skill).
- LEVELS GO BY THE SIZE OF THE GAP (`SkillLevel.gameDeltas`): production as
  distance from the group's average in spreads (standard deviation, never
  under 15 % of the average or half a point), −2…+2. It was a RANK, so three
  players producing 5.1 / 5.0 / 4.9 came out Best / Average / Bottom. Games
  weigh 35 % for everyone in a group that has evaluations — also for an
  unrated member (who used to count at full weight); alone only in a group
  nobody rated. PRODUCTION COUNTS BASKETS (points ÷ that game's basket value
  × 2), not points. After a break with < 3 games in the 42 days, the latest
  6 games stand in (`fallbackGames`).
- PROGRAM TARGETS ARE THE EIGHT SKILLS: `ProgramSkillTargets.axes` (same
  JSON; `target` / `setTarget` / `below` / `comparable` / `overallTarget`;
  `hasTargets` = any set). The sheet's six sliders (Scoring … Intangibles)
  are eight, each unset ("—") until moved, with ✕ to remove; athletes are
  compared only on skills they are rated on. Targets saved on the six retired
  skills are no longer read (they stay in the JSON). PlanCoverage.target
  reads the eight directly. The churn factor (StudentIntelligence) and the
  Quick Peep's Coach Insights read the eight skills too — they read the
  retired six, where everyone was a flat 5 ("Leadership Material" from
  intangibles is gone; the scoring insight is "Top Scorer" / "Needs Scoring
  Focus" by RANK among program-mates on baskets a game, groups of four or
  more — it was 10 / 6 / 3 points a game after a single game).
- ONE ASSISTS-PER-BASKET: `GameStatsReport.assistsPerBasket(games:roster:)`
  (a basket = points ÷ that game's basket value); the plan engine's
  passingSignal calls it (it assumed two points a basket, so it disagreed
  with the Games tab in 1- and 3-point games). defenseSignal counts
  everyone who TOOK PART, not stat lines. shootingSignal judges each test
  (drill + setup) alone — free throws and threes were averaged together.
  The engine's signals read only classes that happened.
- SkillEvidence ranks scoring on baskets a game (shown in points) and builds
  every peer's numbers in ONE pass (it built a full report per peer).
- A tracked drill SUGGESTS a rating only with six or more athletes with
  results (`CustomTrackHistory.suggestionPeers`); the standing still shows
  from three.
- TeamBalance: baskets not points; shooting evidence = the standing WITHIN
  each tracked test (`shootingStandings`); the level stands in only when no
  skill is known (it double-counted the ratings).
- DELETED: `SessionEvent.attendanceRate` (divided by a roster that is empty
  on real classes → always 0) and `averageAttendanceRate` (no caller).
- NOT CHANGED, on purpose: who counts as a peer differs by screen (game
  evidence: program-mates; tracked drills and shooting: same school grade);
  the level reads its own program's games while the profile reads every
  game. `SDSessionEvent.attendanceRate` was left.
- STOP COLLECTING WHAT NOTHING READS (same day, Luther: "remove data nothing
  reads and stop collecting"). Gone from the app's models and screens:
  FOULS on a stat line (`StatType.foul` too — no screen recorded one), the
  TIME of a basket (`GameBasket.at`), EVALUATION NOTES
  (`SkillsEvaluation.notes`), MEASUREMENTS on Player (height, weight,
  wingspan, handedness, the formatted helpers) and the A/B/C PERFORMANCE
  GRADE + its history on Student (the Athletes list's grade badge and its
  sort by grade went with them — it now sorts by name within a school
  grade). TWO THINGS STAY ON PURPOSE: (1) the games JSON still WRITES
  `fouls: 0` and a fixed `at` — a build from before this decodes both as
  required and would lose the whole game without them (custom Codable on
  SessionPlayerStats and GameBasket; drop the keys only once no device runs
  an older build); (2) the SDPlayer / SDStudent COLUMNS stay — a CloudKit
  column cannot be removed — holding what they hold; nothing reads or
  writes them except the .hoopwise bundle, which copies the store. Do not
  add a measurement, grade, foul or basket-time field back without a screen
  that reads it.
- THE FOCUS SUGGESTS (same day, Luther: "let the athlete focus suggest
  rather than steer"). `AthleteFocus.common(among:players:)` = the skills at
  least two athletes — and at least a quarter of the class — have as their
  focus (the coach's pick, else the suggestion), most athletes first, two at
  most. Generate Plan's "Build it around" shows them under the chips as
  orange "+ Shooting · 5 athletes" buttons (`generate.focus.<axis>`); a tap
  adds the skill to the chosen ones. Never preselected, and the plan engine
  still does not read the focus.
- SAME DAY, finishing: the session page's `phaseInsightsSection` (185
  lines, never referenced — it held an "Avg Level" worked out from AGE) is
  deleted; `CustomTrackHistory.standings` gathers everyone's results in one
  pass over the classes and `ShootingHistory.previous` finds the last result
  without sorting.
Tests: DataLogicAuditTests, SkillLevelTests, CustomTrackingTests,
TeamBalanceTests, PlanGeneratorTests, EvaluationEditUITests.

## Coach board (17 Nov 2026, Luther)
"Half or full court … the full play editor with every feature, including
Scribble. Not cleared when I leave … save as play or skill in the corner …
I hit Clear myself." Then, the same night: "land directly in the editor in
full screen with only the tool bar on the side and steps at the bottom left
tucked into a button." Hub → Coach board (the third PEOPLE tile on a wide
screen, a wide tile on the phone; glyph `.board`) opens a FULL-SCREEN COVER
that IS the step editor in BOARD MODE (`JournalPlayStepEditor(drawing:
onChange:board:onSave:)`, `BoardActions`): tool rail | court, no inspector;
a glass "Step N of M ⌃" button at the bottom left opens a popover with the
steps strip, this step's words, defense, the tool's options and the
selection. Top bar: Court (Half/Full — converts the steps and rebuilds the
editor), Clear (asks; `board.confirmClear`), Save ▾ — Save as Play
(JournalNewPlaySheet(drawing:) → the concept's steps, cones dropped —
`JournalPlay.fill`) / Save as Drill (AddDrillView(drawing:) — the drawing is
the new drill's first visual); Done closes. No Cancel: `onChange` reports
every change and Views/Hub/CoachBoardScreen.swift saves it at once to a
DEVICE-LOCAL file (Application Support/CoachBoard/board.json,
`CoachBoardStore`) — a scratchpad; syncing would need a schema field.
Saving leaves the board as it is. BOTTOM RIGHT (same night, Luther: "remove
the play button … a bar in the lower right corner with previous step, play
and next step … play right there", "add the scribble functionality too"):
a glass bar — Scribble (iPad only) · ‹ · ▶/❚❚ · › (`board.scribble`,
`board.previous`, `board.play`, `board.next`). ▶ swaps the editable court
for the step player IN PLACE (`boardStage` — JournalPlayStepPlayer `bare`:
court only, driven by `scribbling` / `playToken`, reporting
`onPlayingChange`), playing from this step on; when it ends the court is
editable again. Scribble keeps the player on with Scribble on (ink, reading,
Reset ink) until switched off or a tool is picked; never saved, as on the
play page. ‹ › move between steps. The Watch button and its popup are gone.
A + at the bar's end (18 Nov 2026, Luther: "a plus button besides the next
button to add a new step quick") adds a step after this one and shows it
(`board.addStep`); its words go in the bottom-left steps panel.
DRILL DRAWINGS USE THIS EDITOR (19 Nov 2026, Luther: "adding a drawing to a
drill should use the general play editor like the one accessed in the hub,
not the halfcourt set editor"): the drill page's Add / Edit and New Drill's
"Draw on the court" open `DrillDrawingEditor` (Views/Drills/) — the board
layout titled "Drill drawing", Court + Clear in the top bar (no Save menu;
`BoardActions` clear/save are optional), Cancel + Done kept (a court change
rebuilds the editor and `edited` keeps Cancel asking). HOOPWISE_SHOT=
drillDrawingEditor.
ADDED TO THE BOARD'S EDITOR (19 Nov 2026, Luther), board and drill drawings:
· LANES — the top bar's Lanes button draws four dashed lines splitting the
  floor's width into five lanes, on every step (`JournalPlayDiagram.lanes`,
  written only when on; shown wherever the step is drawn; next steps keep it).
· DEFENDERS CUT — the Cut tool starts from a hand-drawn defender too: the
  line's `player` is −(index + 1) (`defenderActor` / `defenderIndex`), so the
  format is unchanged and older builds leave it unplayed. Only cuts, only
  while the defense is By hand (auto defense drops those lines). Playback
  moves him (`PlayFrame.defense`), the next step starts him at the end,
  dragging him takes his line's start, deleting one renumbers the others'
  lines (`removing(defender:)`). The inspector calls it "A defender's cut".
· ANNOTATIONS — Annotate (top bar menu): free ink over the court (finger,
  Pencil, pointer; each stroke one undo step) with a floating palette — Pen
  (red, white, yellow, blue, green) or a thick translucent Highlighter
  (yellow, green, pink, blue, orange), remembered per device
  (`plays.annotate.*`). KEPT only when "Keep annotations" is on (device
  setting `plays.keepAnnotations`, off): `JournalPlayDiagram.ink` = the
  PencilKit drawing at `inkScale` (40) points a metre of the court drawing,
  so it lands on the same spot at any size (`PlayInkImages`); off, Done /
  the board's autosave drop it. A new step starts without ink. "Clear this
  step's annotations". DEBUG HOOPWISE_BOARD_ANNOTATE=1 opens annotating.
  The simulator's synthetic touches draw near-invisible pen strokes (no
  touch size); the highlighter shows — real fingers/Pencil need a device.
Tests: BoardDrawingExtrasTests, BoardExtrasUITests (iPad mini).
ON THE PHONE (23 Nov 2026, found fixing DrillVisualUITests): the board
layout's top-bar controls (Court, Lanes, Annotate, Clear, Save) as a row
pushed DONE into the iPhone's overflow "•••" — in the drill-drawing editor
and the Coach board alike. In compact width they are now ONE menu at the top
left (`board.more`, "More"), so Cancel, undo, redo and Done stay in sight;
the iPad / Mac keep the row. DrillVisualUITests run again: the first drill
row sits under the skill chips, filters and nine Tracked shooting rows, so
`firstLibraryRow()` scrolls to it; the test starts by deleting drawings an
earlier failed run left on that demo drill (on a phone the page shows ONE
drawing at a time); steps are added by the board's + (iPad) or the phone
bar's "+ Add a step" tapped directly; the phone test puts the keyboard away
(Return) before scrolling the New Drill form, and skips on an iPad (it draws
in the board editor there).
CLEAR WIPES IT, STEPS IN THE RAIL, OFFENSE PRESETS (22 Nov 2026, Luther,
markup: Clear "is not functioning as intended … it should wipe the board
clean"; "move [Step] in the side bar and replace it with offense option &
preset"). Clear put the default five back (`DrillDrawing.new`); it now
leaves `DrillDrawing.empty` — one step, nobody on it — on the board AND in
drill drawings, and a new board starts empty (a new drill drawing still
starts on the five). `CoachBoardStore.isBlank` = an untouched empty court
or the five. The Step button is a 40 pt tile at the FOOT of the tool rail
("2/3" under a stack; same id `plays.editor.steps`; the panel opens beside
it). Bottom left is the OFFENSE DOCK (`plays.editor.offenseDock`, saying
the set on screen — `OffensePresets.matching` — else "Offense"): a panel
upward of presets 5v5 → 1v1, each a small court (`plays.editor.preset.<id>`;
a plain Grid — a lazy one left the lower tiles unbuilt): 5-Out (= the
default alignment exactly), 4-Out 1-In, Horns, 1-4 High, 1-4 Low, Box,
1-3-1 · 4-Out, 3-Out 1-In · 3-Out, 2-Out 1-In · Top and wing, Wing and post
· 1v1 at the top. Models/JournalPlays/OffensePresets.swift (pure, half-court
metres, converted to the attacked end of a full court). A tap
(`JournalPlayMath.applying`, one undo step) puts the set on THIS step: 1 with
the ball, the step's lines gone (drawn from the old spots), cones / lanes /
notes / ink kept, an auto defense re-matched one per attacker (by hand:
kept). Opening one dock closes the other. Tests: OffensePresetsTests,
CoachBoardUITests.testClearWipesTheCourtAndPresetsSetItUp (the ball-rule and
dock tests put 5-Out on after their Clear).
HOOPWISE_SHOT=coachBoard. Tests: CoachBoardUITests (opens in the editor,
draw, steps button, relaunch → still there, Save → Play/Drill, Clear; full
court upright; ball rule + play in place), SkillIntegrationTests.

## Plays arranged by what they do (29 Nov 2026, Luther)
"Make play in the hub easier to navigate. arrange plays by what they do.
Transitions, defense, dead ball (inbounds), set series, triggers, actions."
Before, a play was filed by WHERE it runs, and 20 of his 26 plays were under
"Half court". Models/JournalPlays/JournalPlayPurpose.swift: `JournalPlayCategory`
is now a KIND (fastBreak, earlyOffense, pressBreak · setSeries · trigger ·
action · motion · zoneOffense · baselineInbound, sidelineInbound, special
(after a time-out / last shot) · manDefense, zoneDefense, pressDefense · other).
Each kind belongs to a `JournalPlayGroup`, and each group to one of TWO
HALVES, `JournalPlaySide` OFFENSE | DEFENSE (30 Nov 2026, Luther: "2 big
subcategories: Defense and offense"). Offense: Transition, Set series,
Triggers, Actions, Motion and continuity, Against a zone, Dead ball (inbounds
are offense). Defense: Man-to-man, Zone, Press and traps. Then Other. The
library, the plan picker and the connector all use these groups.
NO SCHEMA CHANGE: it is stored in the same `categoryRaw` string. OLD VALUES
("halfCourt", "transition", "versusMan") are NEVER rewritten in bulk —
`JournalPlayPurpose.resolve` reads them as the kind the play's NAME says
(whole words: "Spain pick-and-roll" → action, "Program" ≠ "ram"), then its
situation, else a set; old "transition" splits into break / early / press
break. Starter plays go by key (`starters`). The stored string changes only
when the coach moves the play. An older build reads a new value as "Other".
LIBRARY (JournalPlaysScreen): ONE dropdown button at the top
(`plays.filter`, "All plays 25 ⌄"; pinned on iPhone/iPad, scrolling with the
page on the Mac). It replaced a row of group chips (Luther, 30 Nov: "instead
of a whole row at the top make it a dropdown menu that appears on tap"). The
menu: All plays · OFFENSE: All offense, then its groups · DEFENSE: All
defense, then its groups · Other — each with its count (`PlaysFilter` .all
/ .side / .group). All shows "Offense 25" and "Defense N" as big titles
(tap = that half alone), every group under them with a one-line description
(tap the header = that group alone). On a phone a group with several kinds
is split under kind headers; in columns (2 from 680 pt, 3 from 1080) each
card names its kind instead. Search covers the whole library. Hold (or
right-click) → MOVE TO (Undo) files a play. A group with no plays offers New play, and the new play starts in that
group. New play's "What it does" picker is grouped, and it fills itself from
the name until the coach picks. A footnote says how many plays were placed
by their name. CONNECTOR: category takes the kinds (`connectorName`), plus
the old names (read through the play's name) and aliases (blob, slob, ato,
continuity …); the guide explains each kind. CONCEPTS (30 Nov 2026, Luther, sending a club's "Reacción a balón
interior" sheet: "add concepts of this nature"): kind `concept`, group
CONCEPTS on offense (after Actions) — principles and reactions the team plays
by, not one called play; the name words concept / principle / reaction / rules
place a play there (before triggers, so "Reaction to the post entry" is a
concept). "Reaction to the ball inside" was created in his library over the
connector, in English, 4 steps — stored as set_series (his running build
predates the kind): Move to → Concepts. Its step 4 hand-off is drawn as a pass
+ "Hand-off" note (the connector client's schema had no handoff).
PLAY SHEETS LAID OUT LIKE THAT SHEET (same day): the title "<team>  <play>"
across the top with the team's badge at the right, a quiet meta line, then
FOUR steps a page two by two (an upright full court: two), each court with its
words under it led by the step's number and caption; no frame around courts;
later pages repeat the title smaller (PlaySheetDocument).
HAND-OFFS DRAWN AS PASSES (30 Nov 2026, Luther: "lots of plays that are
supposed to have hand off are still drawing short passes"): the connector's
tool schema listed cut / dribble / pass / shot / screen only, so every
hand-off Claude drew became a short pass (often with a "Hand-off" note). The
schema now lists handoff. `JournalPlayHandoffRepair` (pure) +
`JournalPlayLibrary.repairHandoffs` (loadAllData and the Plays screen; saves
only on a change; idempotent): a pass ≤ 2.6 m apart → a hand-off; with no
such pass, the step's words or a court note saying hand-off / DHO / 手递手
turn the SHORTEST pass ≤ 6 m into a dribble hand-off (dribble to 1.9 m first);
the note goes. Tests: JournalPlayHandoffRepairTests. A connected Claude keeps
the old tool list until its connector reconnects.
AREAS (same day, Luther: "zones as in areas that a player covers … a tool
that highlights in a sophisticated and thoughtful way, that means what it
shows without being a nuisance"): `JournalPlayDiagram.areas` ([Area]:
outline + owner = an offense number or a defender actor, nil = nobody's;
written only when present — no schema change; older builds read the step
without them). Editor tool AREA (key A, after Ball/Cone): draw a loop round
the floor (smoothed to 14 even points, one closed Catmull-Rom curve; owner =
who stands in it nearest its middle) or tap a player / hand-drawn defender
for a 2.4 m ring (tap again removes it); Move selects (lowest hit priority —
only where nothing else is), drags and nudges it; the inspector's "Covered
by" changes the owner; Erase / ⌫ removes it. DRAWN under the court lines:
a radial wash in the owner's colour (offense blue, defender muted red,
nobody grey) brightest at the owner, a hairline edge; ×1.9 on a dark court;
0.6 while the play moves; following a player leaves only theirs at full
strength; hidden with the defense on a sheet. A defender's (or nobody's) area
carries to the next step, an attacker's does not. Connector: step "areas"
[{"owner": n | "defender": k, "path": [[x,y]…] | "radius"}]. Models/
JournalPlays/JournalPlayAreas.swift. Tests: JournalPlayAreaTests.
DEBUG HOOPWISE_PLAYS_GROUP=<group | offense | defense> (shot plays);
HOOPWISE_DEMO_PLAYS=1|clear (demo store only) adds 18 well-known plays filed
the old way. Tests: JournalPlayPurposeTests, PlaysLibraryGroupsUITests (iPad mini).

## Team plays: faces, follow a player, play sheets (23 Nov 2026, Luther)
"When I'm using a play in a team practice or team option in the hub, let me
have the choice of having either numbers or bubble pictures on the play … share
a play to the team … share a play to a player: this highlights what that player
does … as PDF or printed. The quality of the export matters." Decided: A4,
defenders asked EACH TIME, names on paper by default, photos only with media
consent.
- ON SCREEN (Views/Plays/TeamPlaySharing.swift): where a play is opened FROM A
  TEAM — the breakdown page (PlayBreakdownView), the play page opened from it,
  a team practice's plan plays (`JournalPlayScreen(teamId:)`,
  `SessionPlanPlaysSection(teamId:)` = curriculum.teamId) — `TeamPlayCastBar`
  sits over the court: Numbers | Players (device-local per team,
  `team.play.people.<team>`), Share, and a chip per role (photo, name, role
  badge) that FOLLOWS that player; a role with several players is a Menu
  (tap follows, the menu picks who is on — `team.play.lineup.<team>.<play>`).
- THE COURT (JournalPlayDiagramView) reads three environment values
  (Views/Plays/PlayBubbles.swift): `playBubbles` (number → photo or initials,
  role number as a badge; the skill-level backdrop behind a cut-out),
  `playFocus` (the followed player's lines bold ORANGE `PlayFocusStyle.color`,
  a pass to them orange, every other line, player and defender faint grey, only
  their end spot), `playHidesDefense`. One drawing for the page, playback and
  paper. Who plays a role = the team's PlayBreakdown (`DataManager.
  teamPlayCast`); a play not broken down shows numbers.
- PLAY SHEETS (Views/Plays/PlaySheetDocument.swift): A4 portrait, VECTOR —
  each court is JournalPlayDiagramView drawn by ImageRenderer straight into
  the UIGraphicsPDFRenderer context (y flipped; Canvas paths and text stay
  vector — the courts' letters are selectable text in the PDF; only a photo
  is a bitmap). Header: team-colour rule, eyebrow (TEAM PLAY SHEET / PLAYER
  SHEET · name · ROLE n), play name, category · court · steps · options,
  When, The idea; ROLES key (team) or "Your role" box with the role's standard
  and drills (player); a grid of steps — half court two across, full court
  (upright) three across, the court as wide as lets the part take the FEWEST
  pages and never under 75 mm; caption over each court, its words under it,
  and on a player sheet "Your job: …" worded from the drawing by
  Models/JournalPlays/PlayRoleJob.swift (cut / dribble / pass / hand-off /
  shot / screen for whom / catch from whom, spots named "the left wing", "the
  right elbow", "the top"…; nothing drawn = "Stay at …"; bilingual, pure);
  each wrinkle / variation from a new page (since 8 Dec 2026 only when it
  does not fit — see SIXTH PASS); footer = the line legend (+ "Your
  moves" on a player sheet), academy, page n of m. Long image for WeChat =
  the pages stacked (1242 px JPEG). Language: Languages by Area → Exported
  PDFs.
- SHARE SHEET (`PlaySheetShareSheet`): the first page as a live preview on
  top; For: the team / one role's player / sheets for everyone (one PDF, a
  page set per player); On the court: Numbers | Players, "Include photos"
  only when someone has a photo AND recorded publication consent
  (`mayPublishMedia`; staff coaches count as consenting) — the others print
  as initials; Defenders Show | Hide with NO default (PDF / Print / Image stay
  disabled until answered). Actions in a fixed bottom bar. Print =
  UIPrintInteractionController.
- DEBUG: HOOPWISE_SHOT=teamPlay (+ HOOPWISE_TEAMPLAY_PEOPLE=1,
  HOOPWISE_TEAMPLAY_FOLLOW=<n>) and =playSheet (+ HOOPWISE_PLAYSHEET_EXPORT=
  team|player|everyone, HOOPWISE_PLAYSHEET_DEFENSE=0 → playsheet.pdf +
  playsheet.jpg in the App Group Library/Caches). Tests: PlaySheetTests
  (jobs, spots, consent, A4, pages, text is text), TeamPlaySharingUITests.
- EXPORT FROM HUB → PLAYS, IN THE CLUB SHEET'S LAYOUT (7 Dec 2026, Luther,
  the "Reacción a balón interior" sheet again: "export plays from plays in
  hub … in this layout. it's simple and clean"). The play page's ⋯ →
  "Export play sheet" (`plays.exportSheet`, any drawn play) opens the same
  PlaySheetShareSheet with no team. The sheet now: the organization's LOGO
  centred at the top (else the team's badge, else nothing), the title
  centred under it ("<team> <play>"), NO meta line (a player sheet keeps
  "Player sheet · who · role"), courts two by two with the court's BOUNDARY
  drawn as a firm 1.6 pt black frame — a cell's width is the framed court,
  the drawing's out-of-bounds margin spills into the 32 pt gutter —, the
  step's words under it as plain sentences (caption, when set, as a
  semibold first line; no step number unless nothing is written), no legend
  (only on a player sheet, for the orange line), a quiet "n / m" only when
  there are several pages. PlaySheetTests.aHubSheetHasTheTitleAndFourCourts
  (TEST_RUNNER_HOOPWISE_RENDER_PLAYSHEET=1 writes the PDF + PNG). Seen as a
  render; NOT seen: the menu item on screen, a real logo on the sheet.
  SECOND PASS (same day, Luther: "still some differences. really try to
  emulate the original. also number the images"): env `playSheetStyle`
  (PlayBubbles.swift; set only by PlaySheetDocument) draws the court in
  BLACK with a club sheet's markings (`JournalPlayCourtDetails`: lane hash
  marks, no-charge arc, the free-throw circle's dashed half inside the lane,
  sideline marks, the centre circle at half court — half court only),
  players as bold black numbers with ONLY THE BALL HANDLER CIRCLED (no
  blue rings, no held-ball dot, no dashed end-spot circles; a followed
  player in orange), and each court carries its step NUMBER above its left
  corner, outside the frame (so it never covers a player). Action lines
  in the club sheet's navy (`JournalPlayCourt.sheetLine`), 1.4× heavier
  (Luther: "make the action lines blue like the original"). On screen
  nothing changed.
  THIRD PASS — MEASURED AGAINST THE ORIGINAL (same day, Luther: "make it a
  perfect match. use the original to compare at every stage"). Every size
  is in `JournalPlayCourt.Sheet` (metres of court) and PlaySheetDocument's
  layout constants, measured from his sheet: court lines 0.035, frame 0.19,
  cuts 0.10, passes 0.085 dashed 0.27 / 0.12, dribble a sine wave (`wave`,
  0.30 long, 0.17 high, 0.075 wide, whole waves), notched dart arrowheads
  0.94 × 0.80 (notch 25 %), numbers Helvetica-Bold 0.9, the ball handler's
  ring 0.64 radius; inner lane lines, dashed no-charge arc. Page: 42 pt side
  margins, two 250 pt text columns 11 pt apart, each court 208 pt centred
  over its column (`courtFraction`), first courts 104 pt from the top, rows
  317 pt apart, Helvetica 23 title / 8.5 body / Bold 11 step numbers.
  PlaySheetTests.theClubSheetRedrawn redraws his play (club-sheet.pdf/.png
  with the render flag) — compare against his sheet after any change. Kept
  different on purpose: the FIBA court (his has an NBA court's longer
  corner-three lines).
  FOURTH PASS (same day, Luther: "the curve line seems crooked … the cut
  from player 5 is barely visible … if what is preventing a better export,
  fix them in the play editor"). (1) KEY ACTIONS: `Action.highlight` (in
  the diagram JSON, written only when true, carried by the court
  conversion; older builds ignore it). The editor's line inspector has a
  "Key action" switch (`plays.editor.highlight`, board / workspace layouts
  — the phone's tap still toggles a line's shape, so no switch there); the
  connector takes and returns "key": true. On a sheet the key actions are
  blue and every other line black; with none marked, all blue. In the app
  a key action draws in the offense blue. (2) CLEAN ARCS, EVERYWHERE: a
  curved line's END tangents are the parabola's through its first / last
  three points (it was Catmull-Rom with the ends doubled: straight off
  each end, a kink at the bend), in `JournalPlayDiagramView.smooth` AND
  `JournalPlayMath.drawnPath` (playback follows the same curve) — so one
  bend is one smooth arc, on screen and on paper (PlaySheetTests.
  oneBendIsOneCleanArc). (3) A sheet line leaves a bare number at 0.45 m
  (the ball handler's ring + 0.1), a cut / dribble / screen's arrow reaches
  the spot itself, a pass stops 0.32 m short of its receiver — the fixed
  0.6 m gap at both ends left a short cut nothing but its arrowhead.
  FIFTH PASS (8 Dec 2026, Luther, a "Smash" sheet: "there goes again the red
  arrow head without its tails. For shots to the basket make the arrow head
  smaller"). Classic only (`drawAction`): a SHOT's head is 0.6 of the
  others' (`Sheet.shotHead`); a player who already moved in the step (a cut
  to the rim, then the shot) acts from a spot with no number, so the line
  starts AT that spot (no start clearance); every arrowed line keeps
  `Sheet.minimumTail` (0.45 m) of line behind its head — the head shrinks
  for a short line (to `smallestHead`, half, at most) and a line still too
  short is drawn back past its start. PlaySheetTests.
  aShortShotIsDrawnWithItsLine writes shot-sheet.png with the render flag.
  SIXTH PASS (8 Dec 2026, Luther, his exported "Smash" sheet — four pages,
  three of them mostly empty: "when there is space on the same page, add the
  title than the wrinkle to it"). `PlaySheetDocument.layout` FLOWS: a
  wrinkle or variation follows on the same page — `partGap` (28 pt) under the
  last row, its title (WRINKLE / VARIATION, name, notes), then its courts —
  when the title and its FIRST ROW fit above the footer; otherwise it starts
  the next page. Rows go to a new page when they do not fit (no fixed four a
  page); a part's courts are sized as on a page of its own, so they are the
  same size wherever it lands; the 317 pt row pitch gives way when the next
  row only fits closer. FOUND WITH IT: the step NUMBERS above the courts had
  been missing since the themes (Classic's white paper reaches past the
  frame and covered a number drawn first) — the number is drawn after the
  court. PlaySheetTests.sheetsAreA4AndAWrinkleFollowsWhenItFits (writes
  flow-sheet.pdf / .jpg with the render flag).
  ANYONE ON A NUMBER (8 Dec 2026, Luther: "on the export setup page, give
  me an option where I can assign any athlete or coach to a player on the
  court, so the number would show the profile picture. Navigating the list
  … by either names, class, or coach. It would carry a search bar").
  PlaySheetShareSheet opens on PLAYERS ON THE COURT: a row a number
  (`playSheet.assign.<n>`; ✕ `playSheet.assign.clear.<n>` = back to the
  number) → `PlayPersonPicker` (Views/Plays/PlayPersonPicker.swift): every
  athlete and active organization coach, By name (A–Z, pinyin initial) | By
  class (each class's roster, private clients together, "Not in a class",
  Coaches) | By coach (each coach, then the athletes of the classes they
  run; "No coach assigned") — `playPerson.arrangement`, remembered —, a
  search bar, rows `playPerson.row` ("on 2" when they already stand
  somewhere: picking moves them), `playPerson.clear`. The pick shows as
  their photo (initials without one) on every court of the sheet and their
  name in the Players line; "For" (the team / that player / everyone),
  Numbers | Players and Include photos now appear as soon as anyone stands
  at a number, with or without a team. `PlaySheetAssignments` (PlayBubbles.
  swift): number → person id, DEVICE-LOCAL per play and team
  (`playSheet.assigned.<team|hub>.<play key>`); it wins over the team
  breakdown's player for that number and never changes the breakdown.
  `DataManager.playPerson(id:chinese:)`. In Classic a line leaves a photo at
  its edge and a pass stops there. DEBUG HOOPWISE_PLAYSHEET_HUB=1 (shot
  playSheet) opens the page with no team. Seen on the iPad mini simulator
  (sample season: initials, no photos). NOT seen: a real photo on a printed
  court, the phone, the Mac. Tests: SearchTextTests, PlaySheetAssignUITests.
  SHEETS FOR EVERYONE = A FILE A PLAYER (8 Dec 2026, Luther: "can the
  engine export multiple PDF for each players? right now it stitched together
  everything into one"). `PlaySheetDocument.files(_:stem:image:)`: one sheet
  is one file as before; several sheets are one PDF (or long JPEG) EACH,
  named "<stem>_<role>-<player>" (the role keeps two players of one name
  apart; `safeFileName`), and the share sheet gets them all. Each share
  writes into a folder of its own. PRINT is still one job with every
  player's pages. The "For" row says so under it when Sheets for everyone is
  picked (`playSheet.everyoneNote`). Not seen: the system share sheet
  carrying several files on a device.
- PLAY DRAWING THEMES — HOOPWISE | CLASSIC (7 Dec 2026, Luther: "add this
  style to hoopwise play editor as a theme … one would be original Hoopwise
  style and the other be this style let's call it classic … the
  repercussion of choosing a theme has to be app wide … in the app's
  general settings … wherever plays drawn are seen. drills too").
  Models/JournalPlays/PlayTheme.swift: `PlayTheme` (.hoopwise — the app's
  own look, unchanged; .classic — the club sheet's look measured above) and
  `PlayThemeStore.shared` (@Observable; device setting `plays.theme`,
  default hoopwise; NOT an @AppStorage — see the Home redraw trap).
  `JournalPlayDiagramView` reads it (env `playThemeOverride` wins — a
  printed sheet's own Style), so EVERY court follows: the editor, Coach
  board, drill drawings and their carousel thumbnails, the play page and
  playback, the study screen, library thumbnails, team breakdowns, session
  plan plays, the Home play card, the legend, Guide session sheets.
  Classic on screen: white paper whatever the appearance (the canvas fills
  white and sets its colour scheme light; tiles behind a court use
  `JPalette.courtTile`), the court's frame drawn by the view
  (`Sheet.frame`), black X defenders, the hand-off as an UPRIGHT thin "‡"
  with no line to it, no end-spot circles, the held ball shown by the ring
  round the number (a ball dot while the play moves and in thumbnails),
  marks scaled ×1.8 in thumbnails. The legend drops "End spot" in Classic
  and gained "Key action". WHERE IT IS PICKED: Profile → Preferences →
  Play Drawing Style (`profile.playTheme`; the Mac Settings window's
  General pane shows the same row), the editor's / Coach board's top bar
  and the phone's More menu (`plays.theme`, PlayThemeMenu), the play page's
  ⋯ and the Plays library's ⋯. THE SHARE SHEET has its own Style
  (`playSheet.style`, starts on Classic; `PlaySheet.theme`). Seen on the
  iPad mini simulator: play page (light and dark), library thumbnails, the
  play editor, a drill drawing in the dark, HoopWise unchanged. NOT seen:
  the Preferences row, the Mac, playback in Classic, a phone.
  PlayThemeTests; PlaySheetTests.theClubSheetRedrawn now includes the
  'Grenade' hand-off.
- NEXT (agreed, not built): a BOOKLET — every play of a playbook section or
  the focus plays in one PDF.

## The media vault (26 Nov 2026, Luther)
"A media vault per player … the photos or videos I shot of the athlete … quickly
find media from a player and post it or share it with them or parents …
Hoopwise can automatically overlay a cool stat on it, well designed templates
that adjust to the player's stats … NBA like overlays." Decided (his "go with
your recommendations, start with photos"): the coach's PHOTOS LIBRARY is the
store and Hoopwise keeps only the INDEX; photos first, no video overlays yet.
- THE INDEX: `VaultPhoto` (Models/AthleteVault.swift: localId, iCloud Photos'
  `cloudId`, addedAt, takenAt, sessionId) in `MediaAssetStatus.vault` — inside
  the athlete's EXISTING synced `mediaAssetsData` JSON (a legacy column nothing
  read): NO schema change, older builds ignore the key. THE writer is
  `SwiftDataManager.setVault(studentId:)` / `addToVaults(_:studentIds:)` (a
  photo by either identifier is never added twice; one photo may be in several
  athletes' vaults); `updateStudent` KEEPS the stored vault, so an older copy's
  whole-athlete save cannot undo photos filed since.
- PHOTOS (Services/PhotoVault.swift): read-write permission; `entries` stores
  each photo's PHCloudIdentifier so the iPad / Mac turn it back into their own
  photo (`localIdentifierMappings`) — a photo deleted from Photos or not synced
  yet is simply left out (the card says so). `file(localIds:inAlbumFor:)` also
  puts them in Photos › folder "Hoopwise" › an album per athlete (best effort).
  `photos(during:)` = photos shot 30 min before a class to 1 h after it. On the
  MAC the sandbox now allows the Photos library
  (ENABLE_RESOURCE_ACCESS_PHOTO_LIBRARY = YES → photos-library entitlement).
- SCREENS (Views/Components/AthleteMediaViews.swift): `AthleteMediaCard`
  (`athlete.media`, on the profile under the tracked drills and in all three
  Quick Peep layouts): count, See all (`media.all` → AthleteMediaVaultView
  grid), + (`media.add`, PhotosPicker on the library), a strip of the newest
  12. A photo (`media.photo`) → VaultPhotoView: the photo, "Make a post with
  their stats" (`media.makePost`), ⋯ Share the original / Remove from vault
  (stays in Photos). Session page ⋯ → "Photos from this class"
  (`session.photos` → SessionPhotosSheet): the class window's photos, tap to
  pick, then WHO is in them — only that class's athletes (present once roll
  call started, else expected) — "Add N photos to M athletes". No face
  recognition: iOS does not give apps the People albums.
- POSTS: Services/AthletePostFacts.swift (pure) — Last game = the BEST game
  (most counted) of the latest class with games, "vs <opponent>" (game plan,
  else the other team); This month / All games = per-game averages + GAMES;
  `headline` = the three biggest NON-ZERO stats in the usual order; nothing
  invented when there are no games. Views/Components/AthletePostTemplates.swift
  — 1080 px wide, 4:5 or 1:1, the athlete's program colour, the academy's name
  where a league's would stand (NO league marks — App Review 4.1):
  GAME LINE (the photo, FIRST light + LAST heavy compressed, three stat tiles,
  eyebrow and academy, a colour rule), STAT CARD (colour gradient + halftone,
  framed photo, white panel: names, six numbers), POSTER (colour wash, the last
  name repeated behind, a faded portrait, the athlete LIFTED OUT by Vision —
  else the photo fading out on every side —, the jersey number or biggest stat
  huge, the non-zero stats as "Points 12.4" lines). AthletePostComposer (full
  screen): preview, template (`post.template`), stats (`post.source`),
  aspect, the CONSENT line (`post.consent`: publication consent on record →
  fine to post; else share with the family only), Share image (JPEG).
  Language = Languages by Area → Player card.
- TEN MORE TEMPLATES (26 Nov 2026, Luther: "be creative … 10 more remarkable
  templates"), Views/Components/AthletePostTemplatesMore.swift — fourteen in
  all, picked from a chip strip (`post.template.<raw>`): DUOTONE (the photo in
  the program colour, last name up the edge), SCOREBOARD (an amber LED board
  under the photo), MAGAZINE (academy masthead behind the lifted athlete, cover
  lines, a barcode), HOLO CARD (a foil-edged trading card, "★ RARE"), DIAGONAL
  (a slash of colour, stats beside), GIANT NUMBER (the jersey or best stat huge
  behind the athlete), SCRAPBOOK (a taped polaroid, handwritten stats, the top
  one circled, a stamp), FILM STRIP (a frame with a subtitle line), SWISS
  (cream grid, ultralight numbers, a red rule), NEON (glowing tubes on a night
  scene), and (27 Nov 2026, Luther, from a season-poster reference) TORN
  PAPER (a half face in black and white on the program colour, torn white
  edges, grid paper, the last name huge with the first name as a signature,
  up to three numbers stacked with coloured tags, the athlete cut out beside
  them — without a cut-out the photo is a torn-out print; the academy's name
  where a logo would stand). `liftsSubject` (poster, magazine, giant number,
  torn) asks Vision for the
  cut-out; without one the photo fades out. Every template shows only non-zero
  stats and works in 4:5 and 1:1 (square: scrapbook's notes go beside a
  smaller polaroid, swiss lists three). HOOPWISE_POST_ASPECT=square exports the
  1:1 set. All thirteen were looked at as exports (portrait and square) on the
  simulator; never with a real cut-out.
- THE FACE INDEX + TORN PAPER CLOSER TO ITS REFERENCE (28 Nov 2026, Luther,
  markup on a Torn paper post: "Force" on the strip, "Larger" on the athlete;
  "store faces in the media so that wherever a face needs to be used in the
  poster the engine knows from which photos it should choose").
  `VaultPhoto.face: VaultFace?` (normalized rect, top-left; face height in the
  photo's pixels; Vision capture quality; byCoach) + `facesChecked`, inside the
  synced vault JSON — no schema change. Services/FaceIndex.swift: `faces(in:)`
  (VNDetectFaceRectanglesRequest + capture quality, largest first),
  `athleteFace` = the largest, `bestFace(in:)` = the coach's pick, else the
  biggest × sharpest (≥ 80 px), `index(studentId:)` looks at each vault photo
  ONCE (the Media card's task, and the composer) and writes once. A vault
  photo with several faces shows them on VaultPhotoView; a tap makes one the
  athlete's (`media.face` / `media.face.chosen`). `PostLift.lift` cuts out
  the person whose face is largest (focus under the chin; companions ≤ 12 %
  — `cutOut(companionShare:)` — so a teammate leaning in stays out);
  `trimmedFigure` crops to the athlete and says whether they run off the
  bottom. TORN PAPER: the strip is a HALF FACE — the best close-up in the
  vault (else this photo, else the profile picture), face ~46 % of the page,
  its middle on the tear, B&W; cut out → the program colour behind; the
  athlete stands 68 % of the page tall at the right (a waist-up figure sits on
  the bottom edge); the big name is the GIVEN name with the whole name signed
  over it (`AthletePostFacts.signature` = student.name); numbers tight, tags at
  their top right; a white sheet torn behind the name. FIXED: pinyin of a
  Chinese name runs FAMILY NAME FIRST (`nameParts`: "Liú Chén Lín" →
  last Liú, first Chén Lín — it printed "LÍN" as the surname, every template).
  VISION'S FACE AND FOREGROUND REQUESTS DO NOT RUN ON THE SIMULATOR: DEBUG
  athletePost export takes HOOPWISE_POST_FACE=x,y,w,h (measure post-standin.jpg
  on the Mac) and HOOPWISE_POST_LIFTED=1 (the athlete's cut-out profile
  photo), + HOOPWISE_POST_SAMPLE=1. Tests: MediaVaultTests (faces, names,
  trim). NOT seen: a real full-body cut-out, the face index on a device, the
  face picker on screen.
- PICKING A TEMPLATE, TEAM MEDIA, THE PLAYER'S MEDIA ON A TEAM (28 Nov 2026,
  Luther: the chip strip was "a pain"; "for teams, add a vault too … exporting
  would be for the final score, Game day … team related stats"; "choosing a
  player in the roster of a team also gives access to the player's media vault
  and capability to export his own poster"). (1) Views/Components/
  PostTemplatePicker.swift: SWIPE the preview (`PostSwipe`), or ‹ › in
  `PostTemplateBar` ("Torn paper 14/14", `post.template.previous/next/all`);
  the name opens a GRID of every template drawn small with the real photo and
  numbers (`post.template.grid.<n>`). Used by both composers. (2) TEAM MEDIA:
  `TeamPlaybook.media: [VaultPhoto]` (playbookData JSON, written only when
  non-empty — no schema change); THE writer `setTeamVault`; `updateTeam` keeps
  the STORED media (an older copy of the team never drops photos).
  Views/Hub/TeamMediaViews.swift: TeamMediaBlock on the team page under the
  roster (`team.media`, + adds, photos open TeamPhotoView, "Make a team post"
  `team.media.makePost`), TeamPostComposer: Final score | Game day | Season
  (`teamPost.kind`), a game picker when there are several, the same template
  bar. Services/TeamPostFacts.swift (games = .game sessions of the team,
  GameDay.score the one rule; season = finished games: record, points for /
  against, last five). Views/Components/TeamPostTemplates.swift: Score bar,
  Big score (final) · Matchup, Tip-off (game day — the players lifted out
  with `cutOutAll`, every instance, on a burst) · Season collage, Record.
  Without a photo the team colour stands in. (3) The team player page
  (TeamWorkoutView) shows the athlete's AthleteMediaCard; the card has a
  "Post" button (`media.quickPost`) → the composer on their newest photo.
  Tests: TeamPostTests, TeamMediaTests (renders every team template; the
  media survives an older copy). Seen on the iPad mini simulator: the bar and
  the grid; the team templates as renders. NOT seen: the team page's block
  on screen, a lifted team photo (Vision), the player page's card.
- VIDEOS (26 Nov 2026, Luther: "now let's do overlay templates for videos").
  The vault takes VIDEOS too — same index (a VaultPhoto names any asset), the
  picker offers images and videos, thumbnails show ▶ and the length, a class's
  ⋯ → Photos from this class lists its clips. A video opens VaultVideoView
  (plays; "Make a video with their stats" `media.makeVideo`) →
  VideoPostComposer (Views/Components/VideoPostViews.swift): six ANIMATED
  overlays (`videoPost.template.<raw>`): LOWER THIRD (broadcast name bar and
  stat strip slide in, and out before the end), SCORE BUG (corner box, its
  stat turning over every 2.4 s), TITLE CARD (a colour card opens the clip
  and slides away; from 7 s it returns to close it), COUNT-UP (the best stat
  runs up from 0, a colour glow behind, the others under it), CINEMA
  (letterbox bars, the name in the bar, a subtitle typing itself), NEON (a
  tube of light drawn round the frame, the name flickering on); the stats
  range; 9:16 · 4:5 · 1:1; the part of the clip (start + length, ≤ 60 s).
  Services/VideoPost.swift: `cut` (trim, upright + centred fill, sound kept),
  `export` (.mp4, temporary, for the share sheet), `VideoTrack` (keyframes on
  the clip's clock; `frames` for counting / typing). The overlay is ONE
  CALayer tree (Views/Components/VideoOverlayTemplates.swift — parts drawn
  once by SwiftUI, moved by Core Animation): the preview rides it on an
  AVSynchronizedLayer, the export burns the same tree in through
  AVVideoCompositionCoreAnimationTool. THE SIMULATOR CAN DO NEITHER: playing
  a composed clip fails (-12784) and the export's overlay pass CRASHES there
  (IOSurface in CA's GLES renderer) — export refuses in the Simulator with a
  message. The Mac runs both: DEBUG HOOPWISE_SHOT=videoPost (a clip made in
  the app: the athlete's photo, a ball, 8 s landscape; HOOPWISE_POST_SAMPLE=1
  sample numbers) + HOOPWISE_VIDEOPOST_EXPORT=1 exports every overlay
  (HOOPWISE_VIDEOPOST_ONLY=a,b; HOOPWISE_POST_ASPECT=portrait|square) and
  logs "videoPost <template> exported in N s" (~1.5 s for 8 s) to
  hoopwise.mac; + HOOPWISE_VIDEOPOST_SHEET=1 lays the frames out in the
  window to capture by window id (the Mac's App Group cannot be read from
  the terminal). Seen on the Mac: all six exported (frames at 0.3–7.6 s) and
  the preview playing Lower third. NOT seen: a real iPhone / iPad (play and
  export), a clip from Photos, iCloud downloads, 4:5 / 1:1 exports, Chinese.
- DEBUG: HOOPWISE_SHOT=athletePost (+ HOOPWISE_POST_EXPORT=1 writes
  post-<template>-<source>.jpg, sample numbers when the demo athlete has no
  games); HOOPWISE_DEMO_VAULT=1 on studentProfile files the newest six library
  photos under the athlete (grant Photos first: `xcrun simctl privacy <udid>
  grant photos OKTO.SAMp`). Tests: MediaVaultTests, MediaVaultUITests (iPad
  mini; skips without library photos). The simulator cannot run Vision, so the
  poster's cut-out was NOT seen; nor the Hoopwise albums in Photos, nor two
  devices resolving the same photo, nor the Mac.

## Birthday posters (4 Dec 2026, Luther)
"Create a couple of nice happy birthday posters for when we want to post
about a kid's birthday." Three templates beside the fourteen stat ones
(Views/Components/AthletePostTemplatesBirthday.swift; cases birthdayConfetti,
birthdayBalloons, birthdayCard on AthletePostTemplate — `isBirthday`,
`statTemplates` / `birthdayTemplates`): CONFETTI (the photo, confetti that
leaves the upper middle clear for the face, HAPPY BIRTHDAY across the foot,
the name on a gold tag, the age in a round badge), BALLOONS (cream stock, the
age as a giant foil number — three balloons without one — behind the athlete
LIFTED OUT by Vision, a round photo without a cut-out; `liftsSubject`) and
PARTY CARD (the class colour, bunting, a taped polaroid, the age on a gold
star). 4:5 and 1:1, English or Chinese (生日快乐) by the Player card language,
the organization's name and logo at the foot, no game numbers. THE COMPOSER
(AthletePostComposer) opens with Game stats | Birthday (`post.kind`); Birthday
shows only those three and swaps the stats range for TURNING (`post.age`:
No age · 4–18). THE AGE IS THE COACH'S — `AthletePostFacts.age`, never read
from the store: a stored birthdate is usually the 1 September estimate a
school grade writes, and Edit Athlete has no birthday field. With no age no
number is printed. There is no birthday reminder for the same reason. Seen as
renders of a drawn stand-in (all three, both sizes, with / without age,
Chinese). NOT seen: the composer's switch on screen, a real photo, a real
cut-out. Tests: BirthdayPostTests (TEST_RUNNER_HOOPWISE_RENDER_POSTS=1 writes
the pictures).

## Roll-call photos live in Photos (3 Dec 2026, Luther)
"The roll call on device should store photos on the photos app and work like
the media library does. this way this syncs and is visible across devices."
Before, the photo was a file in the app's Documents and the session's synced
`attendancePhotoPath` named it — other devices got a path to nothing.
Services/RollCallPhotos.swift: after the shutter the local file is written as
before (shows at once), then the photo goes into Photos (album Photos ›
Hoopwise › Roll calls, `PhotoVault.file(localIds:inAlbumNamed:)`) and the
session's `attendancePhotoPath` becomes a REFERENCE — `RollCallPhotoRef`
(localId, iCloud Photos cloudId, takenAt, sessionId) as "photos:" + base64
JSON, same String column, NO schema change. Readers: `RollCallPhotos.image(
for:)` (local cache named by the photo — `rollcall_<session>_<hash>.jpg` —
else the device's own photo via `PhotoVault.assets`, downloaded from iCloud
when needed, then cached); `RollCallPhotoLoader` view (thumbnail, full-screen
viewer); the watermark export loads it async; the taken time comes from the
reference. Remove clears the reference and this device's copy — the photo
STAYS in Photos. No Photos permission = the old local-file behaviour.
OLDER PHOTOS: `upgradeStoredPhotos` (MainTabView, 8 s after launch, never
asks for permission, never on a DEBUG demo store — it shares the real Photos
library) moves photos still kept as a file on that device into Photos and
fills a missing cloudId; one save, no revisions
(`setAttendancePhotoReferences`). An older build reads a reference as a path
it cannot find ("Unable to load photo"). Tests: RollCallPhotoRefTests. NOT
seen on a device: Photos writing, iCloud resolving on the iPad / Mac.

THE MAC VAULT TAKES FILES (same day, Luther: "do the same for the media
vault on the Mac"). The vault already named Photos assets by iCloud id on
every device; on the Mac the coach's pictures are often FILES. On the Mac
(FilmRoom.isOn) the athlete and team vault's + is a menu — From Photos… /
From Files… (`VaultAddButton`) — and image / video files dropped from Finder
onto the card are taken too (`.vaultFileImport`, Views/Components/
VaultFileImport.swift): each file is IMPORTED INTO PHOTOS
(PHAssetCreationRequest, the file left in Finder), filed in the athlete's /
team's Hoopwise album and added to the vault like a picked photo, so it
reaches the iPhone and iPad. iPhone / iPad unchanged. Seen: the card on the
Mac demo copy. NOT run: an actual import (it would land in the real Photos
library the demo copy shares), the drop.

## Tracked shooting, second pass (11 Dec 2026, Luther)
Four iPad markups: on 5-Spot Threes' table "instead of this, a shot chart where
I can track (like the shot chart drill but only with 3pts zones)" and on the
setup's Change "a choice between track makes out of reps, makes in time,
target makes"; on 5-Spot Twos "same … chart should show 2pts zones"; on the
Shot Chart station "touch up and improve appearance"; on the Quick Peep's
Shooting "combine all trackable shooting on court in one map: 3pt, 2pts, free
throw" and, on the spot dots under it, "remove this part and make it a
combined shooting graph that shows trends". Asked to design it "as if Apple's
design team took it on".
- TARGET MAKES: `ShootingMode.target` — make N at each spot, log the SHOTS IT
  TOOK. `shots` = the target; an entry's `attempts` = shots taken and its
  `makes` = the target (`ShootingRun.logged` / `setLogged` are what every pad
  reads and writes — the shots for a target, the makes otherwise). A share,
  so it pools across rounds, joins the shot chart, the trend and the plan
  engine like made of N; key `target|t<N>` (never compared with made of N).
  Summary "Make 10 a spot". OLDER BUILDS CANNOT DECODE "target": a session
  holding one reads as no tracked shooting there (try? on the whole array) —
  update every device first. `ShootingMode.choices(for:)` (Shot Chart: made /
  attempted · same shots each zone; every other drill: makes out of reps ·
  makes in a time · target makes), `title`, `explanation` (the setup's footer).
- FIVE-SPOT DRILLS LOG ON A COURT: `ShootingDrill.courtLayout` — .full (Shot
  Chart), .threes (the five three-point zones), .twos (five sectors inside the
  arc — corner, wing, top — the rim's circle left out). `ShotChartLayout`
  (ShotChartMap.swift: zones, labels, the quiet `backdrop` of the floor that is
  not the drill's, corner zones, names). The station sends any drill with a
  layout to the court card (ShotChartAddOnCard(drill:)): every mode logs there
  — made / attempted, made of N, target (one box "shots to make 10"), on the
  clock (`SpotClock` above the court, the makes on the zones via
  `ShotChartMap.counts`). ✓ walks the athlete's empty zones, then the next
  athlete (the strip follows); on the clock, the next athlete at the same
  zone. Zone ids stay `shotchart.zone.<i>` (local index). The table
  (ShootingAddOnCard) stays for free throws, lay-ups, Mikan, mid-range,
  pull-ups and dribble out — with target makes too.
- SETUP BESIDE LOG: `ShootingHeaderButtons` (SpotClock.swift) — Setup (bordered
  capsule, `shooting.setup`, gone once results exist) and Log
  (`shooting.log`) at the top right of both cards; the summary line under the
  title (`shooting.summary`). The clock is `SpotClock` in both cards.
- THE COURT'S LOOK: the system's own hues for the bands, dark ink on every
  coloured zone, empty zones a faint fill, hairline seams, the court lines
  quieter, rounded corners with a hairline edge, the zone being logged lifted
  with a white edge and shadow; the athlete strip hidden with one athlete
  (Group means nothing then), photos 48 pt with today's number (green once
  every zone is in); the numbers in a quiet panel; Share a small capsule.
  ShotChartBreakdown / SessionShotChartShareCard take the layout (the five
  zones' names, no range tiles) and a title.
- THE ATHLETE: ONE MAP — free throws sit ON THE LINE as a pill in their band
  (`ShotChartMap.freeThrow`, `shotchart.freeThrows`; profile, Quick Peep,
  full screen, the shared picture). ONE GRAPH (`ShootingTrendView`,
  `athlete.shootingTrend`): 3PT · 2PT · FT figures (every shot so far, ↑/↓ the
  latest session against all before it) over one line each, session by
  session (`ShootingHistory.trend`: threes = the map's three-point zones;
  twos = rim + mid zones plus short twos, mid-range shooting and pull-ups;
  free throws). The per-drill rows and their spot dots are gone; drills on
  the clock keep a short line each under "On the clock".
- DEBUG HOOPWISE_DEMO_SHOOTING=1 now also puts 5-Spot Threes in the plan.
- Seen on the iPad mini simulator: Twos and Threes on their courts (made of
  10, target makes, the setup sheet's three choices); the profile map with FT
  and the trend as renders (TEST_RUNNER_HOOPWISE_RENDER_SHOOTING=1). NOT
  seen: the trend inside the real profile / Quick Peep, the clock on a court,
  a group of several athletes walking the pad, the phone, Chinese, the Mac.
  ShootingAddOnUITests.testFreeThrowsLogFromThePad fails on the mini's demo
  store because today's session has one athlete (it wants two) — data.
Tests: ShootingTestTests (target, layouts, trend, renders), ShootingAddOnUITests.

## The play scrub bar (11 Dec 2026, Luther)
Markups on the play page and the step editor: "add a scrub bar to every play
viewer and editor. It should allow me to scrub through smoothly to show
slowly." Views/Plays/PlayScrubBar.swift: ONE bar for the WHOLE play — every
step end to end on the playback's own clock (`PlayScrub.duration` = 1.2 s a
beat, the same numbers ▶ uses; `start(of:)`, `locate`), a tick where each step
begins, a white thumb, the played part in the accent (`plays.scrub`, VoiceOver
adjustable by 5 %, a selection tick as it crosses into another step).
- VIEWER (JournalPlayStepPlayer — the play page, the step screen, drill
  drawings, team breakdowns): under the court, above ‹ ▶ ›. It follows
  playback; a drag stops it and HOLDS the players at that moment (`frozen`)
  when the finger lifts; crossing a tick changes step without the pager's
  slide; ▶ plays ON from the held moment; ‹ ›, a swipe to another step or
  Scribble drop the hold. Hidden while Scribble is on.
- EDITOR (JournalPlayStepEditor — plays, the Coach board, drill drawings): a
  glass bar above the Offense / Defense / transport row (iPad), above the play
  bar (Mac), under the court (phone). Scrubbing draws the step on screen at
  that moment on the editable court (`scrubSeconds`, `scrubFrame`) and the
  court takes no input; a tap on the court, picking a tool, any edit, ‹ › or ▶
  goes back to drawing. Moving into another step through the bar is not an
  edit (`scrubMovingStep`; undo stays as it was). While the board plays in
  place, the bar does not follow it (a drag stops the playback and scrubs).
Seen on the iPad mini simulator (Classic): the viewer through both steps of a
play, held mid-cut and mid-pass; the editor across two steps, back to drawing
by a tap. NOT seen: the phone layouts, the Mac, Chinese.

## The defense dock as a bubble; no defense; defense colour (11 Dec 2026, Luther)
iPad markup on the board's defense panel: "open option in a bubble like this"
(the Annotate menu), "make it a bit wider", "add No defense so the defense
disappears", "add a way to choose a color to the defense", "make tapping
outside the box dismiss the window". JournalStepEditor:
- The DEFENSE dock (and the OFFENSE dock beside it, for the same feel) open a
  system POPOVER anchored to the dock with an arrow (`.popover(isPresented:)`,
  `.presentationCompactAdaptation(.popover)`); a tap outside closes it. The
  defense bubble is 500 pt wide (was a 420 pt panel) and as tall as its
  content (`defensePanelHeight`, ≤ 680, scrolls past that); offense 440 × 560.
  Ids unchanged (`plays.editor.defensePanel`, `.offensePanel`).
- NONE (`removeDefense`): the picker reads None · By hand · Man · 2-3 · 3-2; None
  takes every defender, their drawn cuts and the auto defense off EVERY step of
  the part (one undo step on each); defenders' areas become nobody's. Man or a
  zone brings defenders back (one per attacker). The dock says "No defense".
  "None" is shown whenever a step has no defenders and no auto defense.
- COLOUR: `JournalPlayDiagram.defenseColor` (hex, in the step JSON, written only
  when set — no schema change; older builds ignore it), set on every step of
  the part (`setDefenseColor`, carried to new steps by startOfNextStep's copy);
  the X's draw in it everywhere a play is drawn (a "read" defender keeps his
  own colour; caught-on-a-screen yellow still mixes in). The row under the
  explanation: the style's own X, then red, orange, amber, teal, blue, purple,
  slate (`plays.editor.defense.color.<hex>` / `.default`). The connector does
  not set it.
Seen on the iPad mini simulator: the bubble, red defenders, None, a tap outside
closing it. NOT seen: the offense bubble, the phone's Defender tool panel (it
shows the same controls), the Mac inspector, Chinese.

## Wrinkle / variation from here (11 Dec 2026, Luther)
"Add wrinkles and variations to the overlapping steps window the way you
suggested it. For the choice, start after the action, like a new step would."
In a PLAY's step editor (not the Coach board, not drill drawings) the steps
panel's header has a branch button (`plays.editor.branch` → "Wrinkle from
here" `.wrinkle` / "Variation from here" `.variation`; also in the phone's
steps menu). An alert asks the name; Create writes every draft (as Done does,
`writeDrafts`), makes the part with `JournalPlay.addPart(_:name:start:in:)`
whose first step is `startOfNextStep` of the step ON SCREEN (offense at their
end spots, the ball where it ended, the defense and its settings, lanes,
defenders' areas — no lines, notes or ink), and the editor turns into the new
part's editor: hosts present `JournalPlayPartEditor` (keeps the step in
@State, `.id` per step). The one-key tool shortcuts stand down while the name
is asked (they took typed letters). Closing the new part returns to whatever
opened the editor (from a part's step screen, that part — the wrinkle is on
the play page). Seen on the iPad mini simulator. NOT seen: the phone's menu,
the Mac inspector, Chinese. Test: PlayBranchUITests (it leaves its wrinkle in
the demo store).

## The ball rule (17 Nov 2026, Luther)
"A pass can only be drawn from a player with a ball, otherwise nothing is
drawn; a dribble same." In the step editor (every play and drill, not only
the board) a PASS, DRIBBLE, SHOT or HAND-OFF starts only from a player who
holds a ball at that point of the step — at the start or after the passes
already drawn (`JournalPlayMath.ballsAfter`); `JournalPlayStepEditor.
mayStart` is the test, checked when the stroke begins (and for the hover
ring). Cuts and screens need none. Scribble applies it to passes and
dribbles (the strokes stay ink). The connector's authoring is unchanged (a
pass without a ball still saves with a warning there). Tests:
JournalPlayScribbleTests.onlyAPlayerWithTheBallPassesOrDribbles.
THE STEPS PANEL REDESIGNED (same night, Luther: "the steps bottom tab is not
so well designed"): one header line — "STEPS  2 of 3", then move (menu) and
delete as one small capsule (shown with two or more steps;
`plays.editor.deleteStep`) — over a FILMSTRIP: each step a 104 × 74 drawing
with its number on it and its caption under, the one on screen ringed in
the accent, "+ Add a step" as the strip's last, dashed frame
(`plays.editor.addStep`). The ‹ › buttons are gone (tap a frame); ⌘[ ⌘]
still step through (hidden buttons, `stepKeys`). Used under the court
(upright) and in the board's popover; the side column keeps rows with the
same header and a dashed "+ Add a step" row. The phone's steps bar is
unchanged.

## Editor tools redrawn (18 Nov 2026, Luther: "revamp how the tools look … the same quality as a modern design software … simple but precise")
Views/Plays/EditorToolGlyph.swift draws every tool icon — rail, phone grid
and Pencil palette (`icon(_:)` is the one entry): one unit grid, one stroke
(1/12 of the side, ≥ 1.5 pt), round caps, ONE filled dart arrowhead for
every line tool, every line on the same diagonal; monochrome (pointer,
cut, dribble zigzag, dashed pass, hand-off bars, shot into a rim, screen T,
player ring with 1, defender X, seamed ball, banded cone, eraser). The RAIL:
56 pt, 40 pt tiles corner 10 (continuous) on 4 pt spacing, the tool in use
an ACCENT tile with a white glyph and a soft accent shadow, hover a faint
fill, hairline group dividers and a hairline rail edge; the hover tooltip
shows the name AND its key (a small keycap). Identifiers unchanged
(`plays.editor.tool.<tool>`).
COLOUR (same night, Luther: "I love the new icon looks … color the shoot to
the basket red and the circle around the offensive player blue"): the shot's
line is JPalette.shot and the player ring JPalette.play (`colored`, off on
the selected accent tile, where the glyph is white).
DRAWING DETAILS (same night): (1) a ball IN FLIGHT (pass, shot) or resting
at the rim is drawn ON its line — only a held ball sits on its holder's
shoulder (it was offset by 0.78 r even mid-flight: "the ball travels too
far off the drawn line"); playback already moved it along the drawn path.
(2) A SCREEN's T stands just past the screener's circle where he ends (end
+ r + 2 widths along the run, a stem to it), and it is drawn AFTER the
players (`ScreenPart`: line under, mark over), so it reads even when set
against a teammate ("the screener is literally over the sign").

## The full court is drawn UPRIGHT (17 Nov 2026, Luther: "full court should be vertical")
Attacking UP, the attacked basket at the top like the half court's baseline,
everywhere a play is drawn (editor, board, play page, study, thumbnails,
drill drawings). ONLY THE DRAWING TURNS: stored metres keep x along the floor
(0…28, attacking +x) and y across (0…15), so saved plays, the connector's
format and guide, defense, playback and Scribble's reading are unchanged.
`JournalPlayCourt.isUpright` / `turn` (x' = y, y' = 28 − x) / `drawnSize`;
every court ↔ screen conversion is `JournalPlayCourt.point(_:scale:court:)`
and `courtPoint(_:scale:court:)` (the editor's `metres`/`viewPoint`, the ink
layer and Scribble all use them) — never add a raw `(p.x + margin) * s`.
Arrow keys move the selection the way they point on screen
(`nudgeOnScreen`). Pinned by CoachBoardUITests.testTheFullCourtStandsUpright.

## Languages by area (17 Nov 2026, Luther)
Profile → Preferences → Languages by Area (AreaLanguageSettingsView):
Exported PDFs (the Parent Guide PDF and long image), Player card (app,
image, A3 — names, words, octagon labels), Game recap —
each Same as app / English / 中文 (Models/AreaLanguage.swift, UserDefaults
`language.area.<area>`, nonisolated — it reads `app_language` directly).
The roll-call photo is ALWAYS Chinese (removed from this list 19 Nov 2026). Statement and
agreement PDFs are bilingual by design and unchanged.
`Student.primaryName(chinese:)` / `secondaryName(chinese:)`,
`DrillAttribute.title(chinese:)` / `short(chinese:)` serve a page with its
own language.

## Small moves (17 Nov 2026, Luther)
- "ALL PRESENT" left the roster: it is in the session page's ⋯ menu
  (`session.more` → `attendance.allPresent`), same confirmation, attached to
  the page so it opens from any tab.
- The Quick Peep always shows its REMINDERS card with the add line (it hid
  when empty), so a reminder can be added from the peep.
- (18 Nov 2026, Luther) The program page's PHASES header has MANAGE beside
  + Add (`program.managePhases` → PhasesListView: reorder, multi-delete; it
  was only in the ⋯ menu). Its ATHLETES card shows the WHOLE roster (it
  stopped at six behind "View all"). The drill page's Tags hide the skill
  ratings (`attr:…`, `attr:by:coach`) and `by:` — bookkeeping shown as
  "Attr:Passing=3" chips; the ratings live on the octagon card.
- EDIT PHASE (18 Nov 2026, Luther: tapping a phase in Manage Phases showed
  "nothing to be modified" — it opened a read-only stub, MicroCycleDetailView,
  now DELETED). Manage Phases' rows open the program page's own phase page
  (FlightyMicroCycleDetailView, which now reads the STORED phase so edits show
  at once) and its toolbar has Edit Phase (`phase.edit`) → EditPhaseSheet
  (Views/Coaching/): name, what it is about, focus areas (Generate Plan and
  the phase balance read them), objectives; saved on a COPY through
  updateMicroCycle (the 2.7 words guard). Dates stay with the chain — Manage
  Phases' drag re-anchors them and moves the sessions inside. Tests:
  EditPhaseUITests.
- DRILLS IN THIS PHASE (18 Nov 2026, Luther: "remove planned drills from all
  sessions or some within the phase, add a recurring exercise to all or a
  select number of sessions"). Edit Phase's second section lists every drill
  in the phase's UPCOMING sessions with "In N of M upcoming sessions"; a tap
  → PhaseDrillChooser (Remove: the sessions holding it, all preselected); "+
  Add a recurring drill" → the library picker → the chooser (Warm-up |
  Skills, the sessions without it, all preselected). Applies AT ONCE (the
  name/focus/objectives still wait for Save). Services/PhaseDrillEditing.
  swift (pure): `editableSessions` (this phase, .scheduled, not didNotHappen,
  start in the future — completed/live/skipped keep their plan as the
  record), `usage`, `removing` (both blocks), `adding` (end of the block;
  never doubled — a drill already in either block is left alone). Writes
  re-read the STORED session and go through updateSessionEvent
  (keepLiveFields). Tests: PhaseDrillEditingTests, EditPhaseUITests.
  testARecurringDrillGoesInAndComesOut.
  EDIT PHASE LAYOUT REVISITED (18 Nov 2026, Luther: "the UI for edit phase is
  worth revisiting"): a page-sized sheet (`presentationSizing(.page)`), in
  order: HEADER (PHASE N pill, "dates · N wks · N upcoming", the name as a
  large field, the summary under it, the dates note as footer) → DRILLS IN
  THIS PHASE (each row: name, a Warm-up/Skills tag, a DOT STRIP — one dot
  per upcoming session, filled where the drill is planned — and "4/6", the
  red minus; "+ Add a recurring drill" in bold) → FOCUS as toggle CHIPS in a
  FlowLayout (accent when on; `phase.focus.<raw>`) — eight full rows were
  most of the form → OBJECTIVES numbered in accent circles.
- DRILL SERIES (18 Nov 2026, Luther: "series or evolutions of drills …
  increasing level of difficulty … when planning a phase … spread the
  exercises per session with progression from easy to hard"). Models/
  DrillSeries.swift: a series = an ORDERED LIST OF DRILLS (each level a whole
  drill — drawing, minutes, ratings; library drills allowed), stored with NO
  SCHEMA CHANGE as one personal SDDrill tagged `kind:series`, levels in tags
  `series.level:<n>=<drill id>`, block `series.block:warmup|skills`. The
  levels' own records are never touched (library drills are re-seeded).
  `DrillItem.isSeries` keeps a series OUT of the drills list and pickers
  (visibleDrills), the plan generator's candidates, Home search and
  list_drills. SCREENS (Views/Drills/DrillSeriesViews.swift): drills page
  "Series · N" row (`library.series`, not in pick mode) → DrillSeriesListView
  (+ New Series) → DrillSeriesView (name, summary, Warm-up | Skills, numbered
  levels — Edit to drag, swipe to take out, + Add a level from the library
  picker, Delete Series keeps the drills; every change written at once);
  DrillSeriesCard on a drill's page ("Dribbling · Level 3 of 7", Previous /
  Next); New / Edit Drill's "Series" section joins one as its next level or
  starts "New series…". SPREADING: Edit Phase → "Add a series"
  (`phase.series.add` → a sheet of series) → SeriesSpreadSheet: block,
  overflow choice when levels > sessions (stop where the phase ends | two
  levels in some sessions), "N sessions, up to level K of M", and a
  session-by-session preview (review line + level badges); Apply writes each
  upcoming session. `SeriesSpread.plan` (pure): EVEN PACING, early levels
  take the extra sessions; never more than one new level a session (unless
  doubleUp, which pairs from the END so level 1 keeps its own); the first
  session of each level from the second on opens with the previous level as
  a REVIEW; `applying` removes every level of the series first, so a
  re-spread never doubles. A skipped class holds the level through the
  existing plan shift (SessionPlanShift). CONNECTOR: list_drill_series,
  create_drill_series (levels = existing drill refs, easiest first; `by:
  claude`); create_drill now says progressions are a SERIES of separate
  drills (it used to say one drill with one instruction per progression).
  Tests: DrillSeriesTests, DrillSeriesUITests (A create, B spread + clean
  up, C delete). LATER (agreed): moving up a level by MASTERY (the group's
  evaluation on that skill) instead of by calendar.

## Cycle planner (October 2026, Luther)
- "Generate N phases" is now PLAN A CYCLE (Views/Coaching/CyclePlannerSheet,
  Services/CyclePlanner, both targets): the coach gives START, DELIVER-BY
  date (required — open-ended programs plan cycle by cycle; defaults to the
  program end, else 12 weeks), LEVEL (the program's Training level) and
  EMPHASIS (preselected from evaluations + game stats via
  DrillPlanGenerator.dataFocus). `plan` is pure and previewed live; `apply`
  writes: phases from the coach's templates else FEB, the NEXT age group's
  chain at level 4–5 and the previous at 1, stretched to fit start…target
  exactly (weeks shared out, each ≥ 1); emphasis added to every phase's
  focus; up to 8 library activities suggested per phase; sessions via
  materializeSessions (existing ones adopted, never doubled); a plan for
  every planless session IN DATE ORDER so review/new builds up; the level
  saved to the program. Phase titles stay template strings so PhaseNaming
  still localises them.
- NEXT-CYCLE REMINDER: AttentionEngine rule 6 (`.nextCycle`, sanctioned by
  Luther as a sixth rule) — an active program whose LAST phase ends within
  14 days or ended < 7 days ago; one item per cycle; opens the program. Plus a
  local notification at 09:00 two weeks before the target
  (`next-cycle-<programId>`, replaced on every new plan). "Plan the next
  cycle" button under the phase list starts the day after the last phase.
- A planner-made session with no block minutes gets its length split evenly
  over warm-up/skills/game before planning. Tests: CyclePlannerTests.

## Mac directory pattern (August 2026) — HISTORY (Mac retired; code at tag mac-app-final)
- DirectoryView (HoopwiseMac/Views/Directory/) is the Contacts skeleton:
  groups column → indexed list → detail card, three columns inside the
  page. Instances: AthletesDirectoryView, SessionsDirectoryView. Pages own
  DATA logic (membership, collation, search, selection coherence); the
  skeleton owns layout, rail, drag-to-group. Generalize only what a second
  page exercises — the index rail became optional because Sessions
  sections by month, not letter.
- COLLATION is NameIndex (Utilities, both targets): one derivation feeds
  sort key, A–Z section, and search blob — pinyin for hanzi, diacritics
  stripped (roster latin names carry tone marks). 蔡一铭 sorts under C and
  is findable by "cai" or initials "cym". Verified against the real 133.
- Sessions has a CALENDAR mode (toggle in the list-accessory row, persisted):
  month grid with dot indicators per session day, day selection drives the
  same selection binding as the list. It uses DirectoryView's listOverride
  slot — the page swaps the List body while search/accessory/count stay
  skeleton-owned. That slot exists because a second page exercised it; keep
  it a full-body swap, don't grow per-page knobs inside the skeleton.
- Directory keyboard rides KeyDispatchCore (the editor's dispatch layer):
  DirectoryKeyDispatcher maps ↑↓, ⌘F, ⌘N, Esc, type-to-select. Never add
  onKeyPress handlers to directory subviews.
- Card editing is EXPLICIT: Edit → draft → Done commits student+guardian
  in ONE undo step, Esc cancels. Contact fields live on Player.parentInfo,
  not SDStudent. No always-live editing in read mode.
- SDDirectoryGroup is the ONE record type for custom groups across all
  directory pages (entityKind field) — registered in the schema now so the
  next Dev→Production deploy (roadmap step 3) carries it. Run the iOS app
  once in Debug before relying on group sync (rule 7c/7e). The smart
  group ("Attendance < X%") is VIRTUAL — only its threshold persists, in
  AppStorage — so no auto-created records can duplicate across devices.
- AthletesView.swift / SessionsView.swift keep the tab content the new
  cards embed (Athlete*Tab, SessionDetailView); their old page structs are
  unwired. Old Sessions had a graphical calendar the directory dropped —
  flagged for reassessment, restore point intact.
- NEVER nest a NavigationSplitView inside RootView's on a Mac page. A
  second split-view controller re-bridges its own toolbar during sidebar
  page switches, and with concurrent layout invalidation (avatar preloads
  finishing mid-transition) AppKit's update-constraints pass livelocks —
  NSGenericException "more Update Constraints in Window passes than there
  are views", SIGABRT. It is a RACE: it can pass ten times and kill the
  eleventh. Two-pane pages use HSplitView (Drills, Programs, League,
  Playbook were converted August 2026; the directory pattern was already
  HSplitView).

## Court / play authoring decisions (July 2026)
- Coordinate space is COURT-FEET, not normalized 0-1. The legacy
  CourtPlayer.position was 0-1; nothing was persisted, so it converted for
  free. Never reintroduce a normalized space.
- Full court 50x94 with courtMode (.half / .full). Half-court alone cannot
  express pressBreak or fastBreak, which are existing PlayCategory cases.
- courtStandard (.nba / .fiba) is part of the model, not the renderer.
  FIBA is 28m x 15m with a 6.75m arc and a rectangular key; NBA uses a
  23'9" arc. Coaching happens under FIBA rules, analysis content is NBA.
  Retrofitting this after diagrams exist is a coordinate-semantics
  migration, so it ships with the model.
- Time model is KEYFRAMED TRACKS, not frames. The legacy
  CourtFrame/order shape is a discrete slideshow. Tracks carry t, easing,
  and path type. The entity vocabulary (CourtPlayer, CourtMovement,
  MovementType, pathStyle, lineStyle) is kept and ported.
- A play is a TREE of read nodes, each branch a defensive read with its
  own tracks. This is the core structure, not a feature.
- NO SceneKit, NO RealityKit. Source of truth is 2D court-feet. The
  oblique look is a perspective projection (3x3 homography) of the court
  plane applied at render time, with an animatable camera-angle parameter.
  Reasons: PDF export requires vector output, one model must serve both
  PDF and video, and 3D scene graphs would shadow the read-tree state.
- Player pucks are BILLBOARDED, not projected. Project the puck's ground
  point through the homography, then draw the puck upright at that point
  scaled by depth. A circle pushed through the homography shears into a
  wrong-looking ellipse. The cast shadow IS the projected ellipse.
- Diagram geometry is stored as a Codable JSON blob in a Data column, not
  a normalized entity graph. A diagram is a document — always loaded and
  saved whole, never queried by keyframe. This also keeps the CloudKit
  record-type count low.
- External constraint driving all of the above: DaVinci Resolve Fusion
  chokes on ten player spheres in Merge3D groups at 16GB RAM (Resolve
  ~9GB, swap engaging), which forces baking comps to rendered video.
  Exports must be flat 2D media, not 3D scene data. This constraint lives
  in the editing suite, not in this repo — it is not greppable here.

## Court editor (step 5, in progress) — HISTORY (Mac retired; code at tag mac-app-final)
- HoopwiseMac/Views/PlayEditor/: PlayEditorModel (authoring state, the only
  place the diagram is mutated), DiagramCanvasView, TimelineView,
  PlayEditorView. Reachable from the sidebar under Library > Court Editor.
- Opens on an empty FIBA half-court diagram so there is always something
  authorable. Playbook wiring comes with the read-tree navigator.
- Authoring loop: scrub the timeline to a moment, drag an entity on the
  court, a keyframe appears at the playhead. Everything is court-feet;
  gestures convert via CourtProjection.unproject.
- Hit testing is in COURT FEET with a feet tolerance, not a pixel radius —
  a pixel tolerance changes meaning with zoom and tilt.
- LOOK PARAMETERS ARE NOT BAKED. CourtLookParameters (maxConvergence,
  minDepthScale, minElevationDegrees, minLabelPointSize) is tunable from
  the editor's Look popover. These are look decisions to iterate against
  real output, not constants to rebuild for. Freeze them only once the
  coach has settled the numbers.
- LEGIBILITY FLOOR: pucks scale with depth, labels do not shrink past
  look.minLabelPointSize (default 9pt) via
  CourtProjection.labelPointSize(base:at:). Billboarding fixes orientation,
  not size — at 35 degrees the far baseline is 68% scale, so unclamped
  numbers become unreadable in a 1080p export and it is only discovered
  after rendering a sequence.
- SwiftUI type-checker budget bites in this area. Two bezier expressions in
  CourtProjection and a chained map/filter/min in DiagramCanvasView.hitTest
  both had to be split into explicit statements. Write geometry as explicit
  typed steps, not one expression.

## Court editor phase (August 2026) — what landed and its rules — HISTORY (Mac retired; code at tag mac-app-final)
- Playhead is ABSOLUTE branch time. Chained playback resolution lives in
  PlayDiagram (segmentIndex/resolvedPosition/segmentPosition over
  BranchSteps), NOT the view model — the frame exporter uses the same
  resolver so playback and export cannot disagree. Boundary continuity is
  by construction: a read without a track resolves to the branch-moment
  position recursively.
- NSUndoManager holds registered targets unowned(unsafe). Any model that
  registers undo actions against the WINDOW's undo manager must purge them
  (removeAllActions(withTarget:)) when the manager reference swaps, when
  its content is replaced, on view disappearance, and in deinit — a
  dangling target makes Cmd-Z dereference freed memory and crash with a
  nonsense cast. The editor model is owned by RootView so its lifetime
  matches the window; do not move it back to a per-visit @StateObject.
  Purge-on-load also matters for correctness: without it, Cmd-Z after a
  play switch restores the PREVIOUS play's snapshot into the current one.
- The playback-path Picker bridges to NSPopUpButton, which TRAPS on an
  out-of-range selection index. activeBranchIndex must be reset on load
  and clamped after every structural tree change (clampBranchIndex), and
  the binding clamps both directions.
- Auto-dribble is COMPUTED at render from (movement AND possession
  overlap) at segment midpoints. Never store a dribble style.
- Easing gained .hold (apply() = 0): previous value holds, jumps at the
  keyframe. Context-menu interpolation actions set the segment LEAVING
  the clicked key, which this model stores on the ARRIVING keyframe —
  the off-by-one is deliberate; see setOutgoingEasing.
- Layer eye/lock/solo are transient editor state, deliberately outside
  undo. Locked and hidden layers pass canvas clicks through.
- Save to Playbook: family lives in SDPlay.formation, note in
  playDescription, thumbnail PATH in the legacy diagramUrl (bytes on disk
  under Application Support, never CloudKit). savedToPlaybook derives
  from formation being non-empty. No close prompt by design: the diagram
  autosaves continuously, so a data-loss prompt would lie; the edited dot
  signals unpublished metadata only.
- RENDER STYLES: RenderStyle (Utilities/, both targets) owns every visual
  decision as data — .edit is the authoring overlay (numbers, full paths,
  semantic dash/wavy), .presentation is the published video look
  (terracotta #A76458 soft brush at 0.6x puck diameter with 0.35x blur,
  flat #FFFF70 discs, #FE1A2C ball at 0.4x, black court, white lines).
  Semantic pass/cut/dribble distinctions stay in the DATA; presentation
  renders one uniform brush and the travelling ball reads as the pass.
- PATH CONSUMPTION (PathConsumption, pure functions of t): presentation
  paths live AHEAD of motion only — draw-on tip-first 0.25s starting 0.3s
  before the segment, consumed behind with the tail tucked 0.8 FEET
  (distance, not time — a time tuck stretches with velocity) under the
  puck, gone at completion. Stateless in t so scrubbing regrows. Blur is
  applied AFTER trimming, path layer only, never entities or court. ONE
  arrowhead per path at the destination — direction changes must not
  sprout heads. Canvas blurs via GraphicsContext.addFilter(.blur) (GPU);
  the exporter via CIGaussianBlur on the offscreen path layer.
- PlayFrameExporter.renderFrame is THE export renderer: absolute time,
  transparent background (verified: corner alpha 0, court alpha 255 at
  1080p), same geometry/projection/movement code as the canvas. The PNG
  sequence and ProRes 4444 encoders must consume it, not re-render.
- SwiftUI type-checker budget failures in this codebase so far: bezier
  flattening, hitTest chain, drillDetailColumn, and the editor's body
  modifier chain. Write geometry and long modifier chains as explicit
  statements / hoisted subviews.
- KEYBOARD: every editor shortcut routes through EditorKeyDispatcher (one
  local NSEvent key-down monitor). Never add onKeyPress/focusable/
  onDeleteCommand handlers to editor subviews — per-view handlers are the
  focus-fragility class that made Delete and the tool letters fire
  inconsistently. The dispatcher gates on the editor's own window, stands
  down while a text field is first responder (responder chain, not
  @FocusState), consumes handled keys so Space can never hit a default
  button, and DEBUG-logs every decision to subsystem "hoopwise.keys".
- BALL LANE is a continuous state bar (rest / dribble / pass flight / shot
  flight / loose) computed by ReadNode.ballSpans — breakpoints from
  possession events + derived arrivals + holder keyframes, each interval
  classified THROUGH ballState so the bar cannot contradict the canvas.
  The bar is display; the event glyphs on top remain the editable handles.
- SHOTS: dropping the ball within RenderStyle.rimSnapFeet (2.5 ft) of the
  hoop authors a shot; rim beats receiver snap so a player under the
  basket cannot steal the drop. Shot↔pass conversion lives in the
  inspector (convertShotToPass / convertPassToShot) — a misdrop never
  requires redoing the gesture. Post-shot the ball rests at the rim.
- DemoScenario (DEBUG, env-gated) drives the real editor for agent
  verification runs — no Accessibility on this Mac, so synthetic input is
  impossible; screenshots via screencapture, results via unified log
  subsystem "hoopwise.demo". It disables persistence so scratch plays
  never reach the library.

## Mac desktop widgets (24 Dec 2026, Luther: "create a Mac widget for Hoopwise")
- TARGET HoopwiseMacWidgets (embedded in HoopwiseMac; Release
  OKTO.SAMp.MacWidgets, Debug OKTO.SAMp.macdev.MacWidgets): Next Up, Today,
  Attention, Cadence — the iPhone's own views (SAMWidgets/NextUpWidget.swift,
  WidgetSuite.swift, one copy compiled by both extensions; no lock-screen
  sizes, the Mac's blue accent, `widgetBackdrop`). A new file they need must
  join BOTH extensions (membershipExceptions).
- WidgetSnapshotWriter now runs on the Mac too: each device writes its own
  snapshot, only while its app runs. The DEBUG Mac app and widgets share
  their own App Group (3SGGYH29MQ.OKTO.SAMp.macdev), never the live one.
- AGENDA BY DAY (iPhone too): past midnight the Today widget shows the list
  stored as tomorrow's; it kept yesterday's. Tests: WidgetSnapshotTests.
- MAC LINKS: routes go through AppRouter, so one that LAUNCHES the app waits
  for the window (it was lost); `hoopwise://sessions` opens Calendar; an open
  window takes the link (`handlesExternalEvents` — each link opened another
  main window).
- Seen: the views drawn with made-up athletes (docs/mac-native/evidence/
  widgets-*.png), the snapshot written on the demo copy, the extension
  registered, links cold and warm. NOT seen: a widget placed on a real
  desktop, photos in it, the tinted / clear look, a signed Release build.

## Widget suite (iOS home screen, August 2026)
- FOUR widgets (NextUp, Today, Attention, Cadence in SAMWidgets/) + lock
  accessories, all reading ONE snapshot (schema v2, versioned) through one
  provider. v2 fields are optional so a v1 snapshot on disk renders old
  content instead of crashing — keep that invariant when extending.
- PHOTOS: the widget process cannot read the app container or SwiftData
  external storage. WidgetSnapshotWriter EXPORTS square 360px JPEGs into
  AppGroup/WidgetPhotos/<athleteID>.jpg via CGImageSource thumbnailing
  (full-res never decoded), gated by a SHA256 manifest (re-encode only on
  change), orphans pruned each write. Widgets load ONLY those files
  (WidgetAvatar), monogram fallback, photo redacts to monogram.
- SAMWidgets/NextUpWidget.swift renders a snapshot JSON from the App Group
  (group.OKTO.SAMp) — the widget NEVER touches CloudKit/SwiftData. The
  app writes the snapshot via WidgetSnapshotWriter (Services/, hooked into
  refreshAllCaches + refreshCachesSync, debounced; inert on Mac) and the
  model lives in Models/WidgetSnapshot.swift (member of iOS + Mac + widget
  targets — the widget's Hoopwise-folder membershipExceptions list).
- AttentionRules in WidgetSnapshot.swift is THE source of truth for alert
  thresholds (bundle low ≤3, attendance <50% over ≥4 sessions, noted
  ≤14 days). The widget's student pick and any curation surface must read
  these constants, never re-invent the numbers.
- Timeline entries sit at display-change moments (now, session starts and
  ends, midnight) — rollover is an entry, not luck. Snapshots older than
  24h render an "open app to refresh" footer.
- hoopwise://session/<id> and hoopwise://athlete/<id> are registered
  (Info.plist), routed in SAMApp.onOpenURL to
  .hoopwiseOpenSession/AthleteRequest notifications, and OBSERVED by
  MainTabView (the sanctioned freeze exception): one sheet(item:) presents
  the session page or student profile. Cold start is covered by
  PendingWidgetRoute in SAMApp.swift — the URL lands before MainTabView
  exists, so the route is queued and drained in MainTabView.onAppear
  (data is loaded by then; lookups by id, unknown ids dropped).
- Photos in the snapshot: thumbnail bytes ≤120px, monogram fallback;
  privacy redaction collapses photo+name to monogram + reason chip.
- WINDOW HIGHLIGHT LADDER v2 (August 2026, on-device evidence): expected
  roster = attendeeIds if non-empty, else PROGRAM ENROLLMENT — real device
  sessions are created with EMPTY attendeeIds, and reading the array alone
  froze one attention student into every window (the stuck-Mason bug; the
  simulator seed data had the arrays filled). Ladder per window:
  attention-in-roster → roster-top-attender (≥1 recorded session) →
  roster-any (deterministic, photo-having first) → attention-first →
  global top attender; the global rungs may fire ONLY when the roster is
  empty even after the enrollment fallback — a kid actually in the
  displayed session always beats an unrelated noted student. Noted expiry
  follows the NOTE'S SESSION (same-day session resolved against ALL
  events, horizon or not); a session-less note gets a 48h window, NOT the
  attention list's 14 days — 14d + a global rung let one stale note
  colonize every abstaining window. Past the last window, window(at:)
  returns nil and the widget renders rest/stale — never the final
  window's student.
- DEBUGGING without root/Accessibility: provider and writer log to unified
  log subsystem "hoopwise.widget" AND mirror to App Group
  Library/Caches/nextup-{provider,writer}-trace.log (256KB-capped), which
  `devicectl device copy from --domain-type appGroupDataContainer` can pull
  from a physical iPhone. `log collect --device` needs root; the group
  container ROOT is not transferable, only Library/Documents/tmp.
  Deep links are testable headless via `devicectl device process launch
  --payload-url "hoopwise://..." OKTO.SAMp` (add --terminate-existing for
  the cold-start path); routing writes "deeplink …" lines to the writer
  trace. Widget "screenshots": copy a `render-request` file into the group
  Library/Caches and the NEXT timeline build renders every window (medium)
  into Library/Caches/renders/. ANY reload consumes the flag — drop it
  only after the snapshot you want rendered is already on disk, or the
  renders come from the stale one.

## Play Editor v2 Phase D (August 2026) — playback, print, playbook — HISTORY (Mac retired; code at tag mac-app-final)
- PLAYBACK CONSUMES FRAMES. `FramePlayback` (Models/, both targets) re-expresses
  the presentation consumption rules on ACTIONS: draw-on tip-first, consumed
  behind motion, tail tucked in FEET, hold guard, one head. The look is
  unchanged because every knob is still `RenderStyle.presentation`; only the
  geometry source moved. Two simplifications are structural, not shortcuts — an
  action is traversed by ARC LENGTH so the tuck is `feet / length` of progress
  rather than a backwards time-walk, and an action IS the whole movement so
  ONE ARROWHEAD needs no enforcing.
- `BallDerivation` (Models/) is ReadNode's ball code extracted verbatim: a pure
  function of `[Possession]` plus a position resolver, so frames and reads
  answer "where is the ball" with ONE implementation. ReadNode's methods are
  one-line forwards. v2 uses `HeldBallOffset.fixed` (1.9ft, matching what the
  editor draws) rather than v1's direction-of-travel offset — both ends of a
  pass shift by the same vector, so the flight length equals the
  centre-to-centre distance the frame model priced its duration from and the
  two cannot drift. A SHOT is priced hand-to-rim while its frame is priced
  centre-to-rim; the gap is bounded by offset ÷ shot pace (~0.07s), nothing
  follows a shot, and a test pins the bound.
- THE BASE PLAY IS A RUN. A read's branches are what happens INSTEAD, so a node
  played to its own end is itself a way the play unfolds — and it is emitted
  first. Before Phase D a single branch silently truncated the play at the
  branch point and its later frames were on no leaf at all, so they could not be
  played back or printed. Fixed in `frameRuns` AND `frameBranches`; they must
  agree about what a play's runs are.
- PLAYBACK IS A MODE, not a second editor: Space enters it anywhere (through the
  key dispatcher, so no default button can steal Space), the frame strip is
  replaced by a thin scrub bar whose ticks are FRAME BOUNDARIES — the only time
  ruler v2 has, because nothing here is authorable in time — ←/→ step
  boundaries, scrubbing pauses, Esc lands on the frame you were watching. The
  authoring frame stepper is HIDDEN during playback: it counts frames of the
  read being edited while the canvas shows a spliced RUN.
- PRINT IS THE EDITOR'S SHAREABLE ARTIFACT, replacing video export.
  `PlayCardDocument` (Services/, both targets) on `PDFDocumentRenderer`: A4,
  2x2 frames per page, captions under each, bilingual header, ink and hairlines
  with ONE accent on the ball. It draws the AUTHORING notation, not the
  presentation brush — a card is read, not watched, and the coach needs to see
  that this line is a screen and that one a dribble.
- A READ PRINTS AS ITS OWN SECTION, headed by its condition and carrying only
  its own frames. Printing whole runs reprints the shared entry once per read.
  Frame numbering continues across sections so "frame five" means one thing.
- `FrameCardRenderer` (Utilities/, both targets) draws ONE frame into a
  CGContext and is shared by the printed card and the playbook thumbnail — the
  same picture at two sizes. The canvas works y-DOWN and CoreGraphics documents
  are y-UP, so geometry is drawn inside one flipped state and TEXT outside it.
  `FrameNotation` moved to Utilities for the same reason: print and canvas must
  not disagree about what a dashed line means.
- THUMBNAIL IS FRAME 1, not the midpoint. A play is recognised by its SET-UP;
  the keyframe editor rendered the middle instant, which is the moment every
  play looks alike. `FrameThumbnailRenderer` is in Services, not beside the
  editor, because it draws a play rather than a view — and so it can be tested.
- Playbook cards read `frameCount` / `frameDuration` for a v2 play;
  `nodeCount` / `totalDuration` describe the keyframe model and read ZERO for a
  play authored in frames.
- DEBUG evidence hooks (Mac, env-gated, subsystem "hoopwise.demo"):
  `HOOPWISE_FRAME_DEMO_PLAY=<t>` parks playback at an instant and logs what the
  path layer produces there (visible feet per path, head count, ball state);
  `HOOPWISE_FRAME_DEMO_CARD=container` renders the card into the sandbox
  container. The Mac app is SANDBOXED with only user-selected file access, so a
  headless export cannot write anywhere an outside agent can read — the play
  card's real verification is `PlayCardDocumentTests`, which renders and
  inspects the PDF.

## PDF layer defects found in Phase D (both pre-existing, both shipped)
The document layer had NO tests until Phase D. The first one that touched it
found two bugs, and both were in code that renders documents sent to clients.
- USE AFTER SCOPE in `PDFTextStyle.attributes()`: `CTParagraphStyleSetting`
  stores a RAW POINTER, and the settings were built inside `withUnsafeBytes`
  closures and then handed to `CTParagraphStyleCreate` AFTER those closures
  returned. CoreText read stack memory that was out of scope. It "worked"
  because the bytes were usually still there. The create now happens INSIDE
  both scopes.
- `PDFDocumentRenderer` was implicitly `@MainActor` (the project sets
  `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`), which made its DEINIT isolated;
  releasing one aborted in malloc via `swift_task_deinitOnExecutorImpl`.
  Constructing a renderer and dropping it was enough to kill a test process,
  which is why this layer had no tests. It is now `nonisolated` — rendering a
  document is not main-thread work and pinning it there was never intended.
  `PlayCardDocumentTests.testARendererCanBeCreatedAndReleased` pins it.

## Export decisions
- PDF: draw with CoreGraphics into CGPDFContext. NOT ImageRenderer —
  it silently rasterizes any view containing materials, blurs, or images,
  producing a valid PDF that is secretly a bitmap. NSPrintOperation backs
  a Print menu item only, not the export path.
- Animation: PNG sequence with alpha first, then ProRes 4444 with alpha
  via AVAssetWriter (proRes4444 + 32ARGB buffers; alpha is silently
  dropped if output settings are wrong). Transparent background is
  non-negotiable.
- No Fusion JSON importer. Resolve imports PNG/ProRes natively; a real
  bridge means emitting .comp or Lua, which is a separate deliverable.
- Exported media NEVER goes in CloudKit — it counts against the personal
  iCloud quota. Sync vector model data only; write exports to disk. This
  follows the existing SDDrillMedia pattern (paths in the model, bytes on
  disk via DrillMediaStorage).

## Attention system v2 (August 2026) — the engine is the record
- ONE principle: attention = an action inside ~48h that changes an outcome.
  Everything else is automated (Tier 1) or a report (Tier 3). The rules
  live in Hoopwise/Services/AttentionEngine.swift (BOTH app targets) with
  thresholds in AttentionRules (Models/WidgetSnapshot.swift). The iOS
  Attention card (AttentionInbox is now an adapter), Mac Today's rail,
  Whistle curation, and the widget writer ALL consume this layer — never
  re-implement a predicate in a view; that duplication is exactly what
  produced the 158-item card.
- TIER 1: SessionLifecycle gained .autoClose (legal from scheduled/
  inProgress; sets .completed and appends the stable "Auto-closed: <date>"
  notes marker — same mechanism as "Skipped:"). AttentionEngine.
  runAutomation closes sessions past end + 12h grace; hooked debounced
  into refreshAllCaches/refreshCachesSync (foreground + post-sync, both
  platforms), throttled 5 min, idempotent. The first run IS the amnesty.
  Reopen = resetToScheduled (strips the marker). The ledger derives from
  the marker (no longer shown on Home since 19 Nov 2026 — Luther).
- ATTENDANCE MATH: AttendanceMath.rate is THE per-student attendance
  definition for attention decisions — denominator counts ONLY sessions
  with an explicit mark (present/excused/unexcused). Unrecorded sessions
  are excluded, so auto-closing backlog cannot move any percentage.
  Unmarked is NOT absent, in statistics exactly as in money.
- TIER 2 state (snooze/dismiss/edge fire dates) is DEVICE-LOCAL JSON in
  UserDefaults ("attention.state.v2") — deliberately unsynced, like the
  smart-group threshold. Dismissal is per-edge (keys embed the edge).
  Items age out at their deadline; display cap AttentionRules.displayCap
  is a safety rail — if a rule alone produces >5 items, tune the rule.
- The Home ATTENTION card has no category chips (11 Nov 2026, Luther:
  the "Close out" box repeated the line above): the urgent row opens its
  category, "See everything" covers several.
- RARE BY CONSTRUCTION (October 2026, Luther: "every single thing appears
  in it"). The list carries ONLY five rules; the red card appears only when
  one fires:
  1. Attendance not taken — any session that ENDED within
     recoveryWindowHours (48h) with zero marks, whatever its status (not
     only auto-closed), unless it did not happen. Partial roll calls are
     not flagged.
  2. Bundle running out — private bundle with ≤ renewalRemaining (1) left
     and a session inside 7 days; once per contract.
  3. Re-engage — RETIRED 9 November 2026 (Luther: "re-engage shouldn't be
     part of need your attention alerts" — it listed twenty names at once).
     The Kind case, AttentionRules constants and cooldown state stay so
     adapters and stored state decode; consecutiveMisses still exists.
  4. Note follow-up — only ON its due date (24h), never ahead.
  5. Reminders — only once due, shown 48h.
  6. Next cycle — added October 2026 at Luther's request (see "Cycle
     planner").
  RETIRED from attention: plan needed (visible on the session itself) and
  new student with no first session. Their Kind cases stay so adapters
  compile. Do not re-add a rule without asking: each one must cost
  something real if missed.
- iOS has NO snooze/dismiss controls (UI freeze) — the engine and Mac
  Today have them; the iOS card benefits from the filtering only. Adding
  iOS controls is an OPEN FREEZE QUESTION, not sanctioned.
- Debug evidence hooks (DEBUG, env-gated, iOS): HOOPWISE_ATTENTION_REPORT
  and HOOPWISE_ATTENTION_SELFTEST write attention-report.txt to the App
  Group Library/Caches.
- The Mac target's membership for Hoopwise/ files is an explicit
  membershipExceptions OPT-IN list in project.pbxproj — a new shared file
  compiles on iOS but NOT Mac until added there (this is rule 1's actual
  mechanism; AttentionEngine.swift is in the list).

## Attendance and bundle redemption — read before touching any of it
- FOUR states, THREE stored arrays on SDSessionEvent: actualAttendeeIds,
  excusedAbsences, unexcusedAbsences. Membership in none means UNMARKED.
  An unexcused absence consumes a bundle session (agreement clause 4).
- INFERRED ABSENCE (October 2026, Luther's decision — REVERSES the earlier
  absolute "unmarked is NOT absent"). Services/AttendanceInference.swift is
  the ONLY place absence is inferred, inside four bounds that keep it from
  inventing charges: (1) only once ROLL CALL STARTED — at least one student
  on the session has an explicit mark; a class nobody marked stays unmarked
  and the "Attendance not taken" alert fires instead; (2) SHOWN at once,
  CHARGED one hour after class ends — `chargeInferredAbsences`, run first in
  AttentionEngine.runAutomation, writes them as explicit unexcused absences
  through the one redemption authority; (3) only sessions starting on/after
  `effectiveFrom` (2026-10-15) — never retroactive; (4) never for a session
  that did not happen. Covered by AttendanceInferenceTests. Do not infer
  absence anywhere else.
- ONE redemption authority: redeemPrivateAttendance. FIFO by
  effectiveBundlePurchaseDate. A client who buys a second bundle before
  exhausting the first expects sessions consumed in purchase order;
  charging the newest strands sessions already paid for. A second path in
  updateContractsForAttendance used to select by highest contract number
  and could charge a different bundle for the same session — it is gone.
  Do not add a second redemption call site.
  A THIRD writer survived until October 2026: syncAllContractAttendance ran
  on every loadAllData and overwrote the newest contract's bundleSessionIds
  with every present-marked session (any kind, skipped included). Each
  launch un-charged unexcused absences, re-charged skip refunds, charged
  group classes to private bundles and double-charged FIFO. Deleted; tests
  never caught it because they never call loadAllData.
- Present and unexcused-absent consume. Excused and unmarked do not.
- NOT RETROACTIVE, deliberately. Absences recorded before this change stay
  un-deducted. Silently reclaiming past sessions would move a client's
  balance without her knowing why and would contradict figures already
  discussed with her. Do not "fix" this with a backfill migration.
- Nothing un-charges a session automatically, WITH TWO EXCEPTIONS added in
  the restructure's Phase 0 (August 2026), both because the alternative is
  a charge the coach cannot see or find:
  a. A session that becomes SKIPPED or CANCELLED refunds whatever it
     consumed, and can never be charged afterwards (redeemPrivateAttendance
     gates on status). SkipSessionSheet has always promised "Skipped
     sessions won't count toward contracts" and nothing enforced it —
     mark attendance, then skip, and the client stayed charged forever.
  b. DELETING a session refunds what it consumed. This is what makes the
     back-dated private-session flow undoable in one step; without it the
     charge outlived the record that explained it.
  Marking someone ABSENT still consumes, and still un-charges only via the
  coach's explicit refundSessionToBundle. Covered by
  SAMpTests/SkipDoesNotChargeTests.swift — change these rules and it fails.
- The 24-hour threshold in clause 4 is NOT representable in data. Nothing
  timestamps when notice was given, so excused-vs-absent rests on the
  coach's judgement at the moment of marking. This is acceptable and
  intentional. Do not add a notice-timestamp field.
- No 'late' state. A late arrival consumes the session exactly as present
  does, so it earns a schema change for nothing, and "late" printed on a
  payment statement to a parent is not wanted. Behavioural detail goes in
  the session note.

## Attendance UI — one control, deliberately
- ONE shared control: `AttendanceMarkControl` / `AttendanceStudentRow` in
  Hoopwise/Components/AttendanceMarkControl.swift, with the `AttendanceMark`
  enum. Every iOS attendance surface uses it.
- SINCE OCTOBER 2026 the control is a THREE-POSITION switch: left =
  excused, middle = not marked, right = present (Luther's design, the fifth
  sanctioned freeze exception). SINCE NOVEMBER 2026 (Luther: "they slow down the
  system … use the native iOS 3-position control") it is the SYSTEM SEGMENTED
  control (clock · — · check), same three positions. The hand-built switch's
  zero-distance drag fought the List's scroll/swipe recognisers and its knob
  waited for the store. The segmented control's selection is local (instant).
  WRITES ARE BATCHED: each mark used to be a full save + reload of every
  record on the main thread. The session page shows a tap at once, holds it in
  `pendingMarks`, and writes a run of taps in ONE
  `setStudentAttendanceStates` call (one revision, one save, then the one
  redemption authority) after 0.6 s idle, on leaving the page, or when the app
  leaves the foreground; `refreshSessionFromStore` re-applies pending marks so
  a refresh cannot undo them. "ALL PRESENT" (above the roster, confirmation
  states the money consequence) marks every expected student not present or
  excused — excused keep their excuse — in one write. Tests:
  AttendanceControlUITests (HOOPWISE_SHOT=pastSession), AttendanceSwipeUITests. There is NO absent position and no explicit
  Absent action anywhere (menu, swipe, Mac segment): absent is what the
  middle MEANS once roll call starts (AttendanceInference). Rows pass the
  EFFECTIVE mark (`SessionEvent.effectiveAttendanceMark`) so an inferred or
  recorded absence sits in the middle captioned "Absent". The control only
  writes present / excused / unmarked.
- The session tab's roster is a non-scrolling List sized to its rows,
  because `.swipeActions` only fire on List rows. Until October 2026 it was a
  LazyVStack and every documented swipe (Excuse, Clear, Refund) was INERT —
  the long-press menu was the only working path. Each row height is rounded
  UP to whole points when sizing the List, or the last divider clips and the
  first row jitters. SAMpUITests/AttendanceSwipeUITests swipes real rows, so
  a regression to a non-List container fails there. Remaining swipes:
  Photo (leading — opens ProfilePhotoCamera, replaces the profile picture;
  it was Metrics/Quick Measure until October 2026). NO trailing swipe since
  October 2026 (Luther: redundant) — Clear duplicated the switch's middle
  and the long-press menu; Refund lives on the contract sheet only.
- There used to be TWO surfaces with different capabilities: a binary
  present/absent toggle in the Take Attendance sheet and a three-way
  control in the session attendance tab. Which states could be recorded
  depended on which screen was open, and the binary toggle could not
  express "excused" at all — so a notified absence recorded there consumed
  a session. Do not add a second attendance control.
- Unmarked is visually distinct from absent: dashed border, muted fill.
  Each row states the money consequence in words ("Deducts 1 session" /
  "No session deducted") because two of the four states charge the client.
- "Clear" means UNMARKED. It previously mapped to absent, which now
  consumes a session — clearing must never charge.
- refundSessionToBundle has UI on the contract sheet's "Sessions deducted"
  section (both platforms). The session-row Refund swipe was removed in
  October 2026 at Luther's request.

## Mac attendance marking (decision REVERSED August 2026) — HISTORY (Mac retired; code at tag mac-app-final)
(October 2026: the Mac row follows the three-position model too — segments
Excused · — · Present, no Absent segment, inferred absence in the caption.)
The earlier rule was "Mac does not mark attendance — phone for operations,
Mac for authorship." Luther reversed it in the full-editability phase: Mac
roll call now exists and MUST be exact parity — the four-state model
(unmarked is NOT absent), every write through setStudentAttendanceState
(which keeps contracts in lockstep via the one redemption authority),
money consequences stated in words on each row. The previous Mac
RollCallTab was a three-state cycle writing arrays wholesale and never
deducting — that class of divergence is what to grep for when touching
any attendance surface.

## Shared editing rules (August 2026, full-editability phase)
- SessionLifecycle (Models/, both targets) is THE session state machine:
  isAllowed + apply, extracted verbatim from the iOS coaching flow, which
  now calls it. Mac transition buttons gate on isAllowed. Skip appends
  "Skipped: reason" to notes; resetToScheduled preserves attendance.
  Platform effects (Live Activity, haptics) stay per-platform.
- setStudentEnrollment is THE enrollment writer: one relation stored in
  two fields (student.programId and program.enrolledStudentIds) that
  drift when written separately — always go through the writer.
- Edit sheets commit small transactions on Done (CloudKit is
  last-write-wins per record; no long-lived drafts), one undo step each.
- Contract edits append a minimal timestamped old→new line to the
  contract's existing notes field — the history mechanism available
  without inventing schema. Bundle-size floor = sessions consumed, so
  remaining can never go negative.

## Documents
- PDFDocumentRenderer (Services/) is the shared vector layer: CoreGraphics +
  CoreText only, A4, both targets. Everything else here builds on it,
  including the future Part 3a play sheet via `draw(path:in:)`.
- Checkboxes are DRAWN as stroked CGPaths via `inlineRow`, never glyphs.
  U+25A1 and U+2611 are absent from PingFang SC and fell through the
  cascade to Hiragino, whose availability differs between iOS and macOS —
  that would break identical output for a signed document. Target font list
  is Helvetica + PingFang SC only; re-audit if new characters are added.
- AttendanceStatementDocument: ONE student, ONE contract, one file. Never
  build a multi-student variant — it goes to a client's phone and would
  leak other families' rates and balances. No images, ever: it keeps a
  minor's photo out of a forwardable document and preserves the vector
  property.
- The statement is a CLIENT-FACING ONE-PAGER (v2, August 2026): NO MONEY —
  zero currency symbols; it states attendance, the agreement states price.
  Its table rows ARE contract.bundleSessionIds (the redemption authority's
  array) resolved to events, and the Consumed stat DERIVES from those rows
  — rows shown = sessions consumed by construction, so the document can
  never contradict itself. Never recompute consumption from attendance
  arrays. Five columns (# 日期 时间 地点 备注), three-stat strip, accent
  (#007AFF) exactly twice (wordmark + remaining), hairlines only, must
  survive grayscale. DEBUG headless export: launch the iOS app with env
  HOOPWISE_EXPORT_STATEMENT="<name>:<contractNo>" → PDF lands in the App
  Group Library/Caches as statement-debug.pdf (pullable via devicectl).
- TrainingAgreementDocument: the coach's clause text is VERBATIM and must
  not be edited, paraphrased, or "improved". Unknown fields print fill-in
  rules, never plausible defaults. Two modes: blank-for-signing (empty
  consent boxes) and from-contract (stored consent state). Never
  pre-tick a consent form handed to a client.
- ProgramGuideDocument (Services/, BOTH targets, October 2026) is the
  parent-facing program guide, replacing a SwiftUI-card screenshot. ONE
  composition renders two outputs: A4 PDF (paginated, vector) and a long
  single-column JPEG for WeChat (same drawing code on one tall page, sized
  by a measuring pass via PDFDocumentRenderer.cursorPosition, then
  rasterized with ImageIO). Content comes from the program's own data:
  phases (title via PhaseNaming, dates, focus, description, objectives),
  example activities (phase.suggestedDrillIds, else the drills its
  sessions used), a typical session read from a REAL planned session's
  curriculum (with "from the plan for <date>"), and checkpoints = phase end
  dates. NOTHING INVENTED: missing data omits the section. It states that
  goals describe what the program teaches, not what a child achieved.
  Academy/coach is the identity; Hoopwise is a footer credit.
- DEBUG headless export: launch iOS with env HOOPWISE_EXPORT_GUIDE="<program
  name>" ("*" = first program; append ":stress" to fill every coach field
  with long text, unsaved) → guide-debug-{en,zh}.{pdf,jpg} in the App Group
  Library/Caches, through the same makeInput/render calls as the screen.
  Simulator: `SIMCTL_CHILD_HOOPWISE_EXPORT_GUIDE='*' xcrun simctl launch …`.
- Parent-facing wording (introduction override, phase title/summary
  overrides, session note, progress note, coach's note, home activity,
  academy name) is DEVICE-LOCAL in UserDefaults via ProgramGuideStore —
  deliberately not synced, because syncing needs schema fields (rule 5).
  An override equal to the program's own text is not stored, so later
  program edits still flow through. If it must sync, that is a schema
  decision for Luther, not a quiet addition.
- Filenames: `Attendance_<name>_Contract<N>_<yyyy-MM-dd>.pdf` and
  `Agreement_<name>_Contract<N>_<yyyy-MM-dd>.pdf`.
- Export UI: iOS contract sheet (system share sheet, for WeChat), Mac
  ContractCard menu (NSSavePanel).

## Group session balances and the class list (October 2026)
- GROUP CLASSES NOW CHARGE. A `.group` contract with `bundleSize > 0` is a
  prepaid SESSION BALANCE (`Contract.hasSessionBalance`); bundleSize 0 is an
  enrollment with no balance, exactly as before. redeemPrivateAttendance (the
  one authority, name kept) draws private sessions from private bundles and
  group-program sessions from group balances — never across the two pools.
  A balance with `programId == nil` is SHARED by every class the student
  attends ("课时与其他班共用"); one naming a program serves only that class.
  FIFO, present + unexcused absent, skip/delete refund — same rules.
  Renewal attention and the widget pick read `hasSessionBalance`.
  Covered by GroupBalanceTests.
- iOS AddEditContractSheet SAVES IN PLACE (October 2026). It used to build a
  fresh Contract from its fields, silently resetting what it does not show
  (signed/jersey/ball dates, the consent ledger, validityMonths,
  sessionMinutes) and zeroing a group contract's bundleSize. Never rebuild a
  record from a form — copy the existing one and set the fields it edits
  (the Mac editor already did). Its group section shows the student's
  classes (from rosters), sessions left, "counts for" (shared or one class)
  and the deducted sessions with Refund.
- MONTHS are entered as sessions at FOUR a month (one class a week) and count
  down by attendance; the contract notes carry `ClassList.monthsMarker` so the
  export prints them back in months. Luther's decision.
- A student can be on SEVERAL class rosters: `addStudentEnrollment` ADDS
  (student.programId = primary class, set only when nil);
  `setStudentEnrollment` still MOVES (clears every other roster).
- The coach's spreadsheet (上课名单.xlsx) imports and exports on BOTH
  platforms (sixth sanctioned freeze exception): Services/ClassListImport.swift
  — `ClassList.parse` (the sheet's own 人数/总人次 checks become issues),
  `ClassList.plan` (pure; matches students by name/Chinese name, programs by
  weekday + time + age; NEVER adds to an existing group balance, so a
  re-import cannot double one), `applyClassListImport` / `undoClassListImport`
  (all writes through the existing writers), `ClassList.export` — ONE tab
  上课名单 in the coach's own layout (October 2026, Luther): every class in
  week order as a light-blue band (人数 = COUNTA formula with a cached value),
  one row per student, low balances (≤ `ClassList.lowBalance` = 8) pink,
  then 长期不来 and one 总人次 row per coach. It is written with the coach's
  stylesheet copied VERBATIM (`ClassList.exportStylesheet`, cellXfs ids in
  `ClassList.Style`) via `XLSX.write(_:stylesheet:)`; XLSX now writes shared
  strings, formulas, per-cell styles, row heights and no-gridline views. iPhone: Athletes → + → Import/Export Class
  List (Excel). Mac: Settings → Data. Utilities/XLSX.swift is the
  dependency-free codec (zip + XML, CRC-32, deflate via Compression).
- NAMES: the sheet's hanzi becomes the CHINESE NAME and the name field is
  toned pinyin (the AddStudentView convention). `romanizeHanziNames` runs in
  loadAllData and repairs records the first import wrote with hanzi in both
  fields — only when the name is purely hanzi and the Chinese name is empty
  or identical. PinyinConverter reads polyphonic SURNAMES from a table on the
  first character (任 Rén, 曾 Zēng, 单 Shàn …); toPinyinPlain derives from it
  so NameIndex search/sort agree with the displayed name.
- DEBUG: HOOPWISE_CLASSLIST_PREVIEW=<path> writes a READ-ONLY plan to the App
  Group Library/Caches/classlist-preview.txt; HOOPWISE_SHOT=classListImport
  shows the preview screen over that file. Real class lists hold children's
  names — never commit one or use it as a fixture.

## App Store screenshots (October 2026)
- THE SIMULATORS ARE SIGNED INTO LUTHER'S iCLOUD: the iPhone Air sim's
  default.store holds the REAL roster (synced from CloudKit Development).
  Anything an agent does in a normally-launched simulator reaches the
  coach's phone. Never prune, seed or experiment in the synced store.
- HOOPWISE_SCREENSHOT_STORE=1 (DEBUG, Hoopwise/ScreenshotStore.swift) opens
  `screenshots.store` in the App Group with CloudKit OFF — a copy of the
  synced store, pruned to demo data (students WITHOUT a Chinese name, the
  programs they are on, their coaches), shifted so a demo class falls today,
  and enriched once (named phases, 24-session balances, history, today's roll
  call half-taken, two private bundles for Hub revenue). prune refuses to
  run unless this unmirrored store is the one open.
- SAMpUITests/AppStoreScreenshots captures the set; it is SKIPPED unless the
  runner gets HOOPWISE_SCREENSHOTS=1, so ⌘U never runs it:
  `TEST_RUNNER_HOOPWISE_SCREENSHOTS=1 TEST_RUNNER_HOOPWISE_LANG=en|zh
  xcodebuild test-without-building … -only-testing:HoopwiseUITests/AppStoreScreenshots
  -resultBundlePath r.xcresult` then `xcrun xcresulttool export attachments`.
  Use the iPhone 17 Pro Max sim (1320×2868, the 6.9" size), status bar via
  `simctl status_bar override --time 9:41 --batteryState discharging
  --batteryLevel 100`, light appearance. Seed it by copying the Air sim's
  App Group default.store* AS screenshots.store* (never as default.store).

## Media consent
- Stored as a LEDGER on SDContract (`consentsData`, `[MediaConsentEntry]`
  of purpose/granted/date/note), not booleans — clause 8 allows withdrawal
  at any time and a Bool loses the date and the fact of a withdrawal.
  Append, never edit.
- `mayPublishMedia(for:)` and `publicationConsent(for:)` on SwiftDataManager
  answer the student-level question. Only an EXPLICIT grant permits
  publication; unasked and declined both block. Surfaced in the iOS Media
  Vault banner and as a badge on the Mac ContractCard.

## Contract decisions
- Payments are a JSON ledger (paymentsData: Data? holding
  [ContractPayment]), not a separate record type — same idiom as
  bundleSessionIdsData. Supports partial and multiple payments with zero
  new CloudKit record types.
- Travel is travelFeeAmount + travelFeeBasis (.perContract / .perSession,
  default .perContract). Travel money stays OUT of amountPaid and OUT of
  session revenue — folding it in corrupts the paid-sessions arithmetic.
- expiryDate stays as a dead legacy column. Do not revive it (contract
  validity is derivable from bundle exhaustion + manualStatus, and a
  second source of truth will drift) and do not drop it (removing a column
  from a live CloudKit schema is a sync risk for no gain).

## The Whistle — integrated LLM assistant (Mac only, August 2026) — HISTORY (Mac retired; code at tag mac-app-final)
- HoopwiseMac/Assistant/: AssistantTools (tool registry), AnthropicClient
  (raw URLSession Messages API — no Swift SDK exists), AssistantEngine
  (conversation store + agent loop + Today curation), WhistleBubble
  (floating NSPanel). AssistantView is the sidebar page.
- THE RULE: the assistant never touches the database directly. Every tool
  handler calls the shared business-rule layer (SessionLifecycle,
  setStudentEnrollment, updateContract…), so app rules gate it for free.
  Never add a tool that bypasses that layer.
- Writes are previewed as confirmation cards; contract changes can NEVER
  be always-allowed. Every mutation registers one undo step tagged
  "Assistant: …". Deletes have no tool at all — deliberately.
- API key lives in the macOS Keychain (Settings → Assistant), falling
  back to the xcconfig ANTHROPIC_API_KEY. Chat = claude-sonnet-5,
  curation = claude-haiku-4-5. Data minimization is ON by default:
  guardian contacts, money amounts, and photos never enter prompts.
- Curation is an enhancement, never a dependency: offline/keyless, Today
  renders its deterministic layout and chat degrades with a clear notice.
- DEBUG env HOOPWISE_DEMO_ASSISTANT=script swaps in a scripted transport
  that exercises streaming, a real read tool, and the confirmation card
  with no key or network — the E2E verification path.

## Referential integrity / orphan census (Phase 1, August 2026)
- Services/SessionIntegrity.swift (BOTH targets) is the detection that did
  not exist: a PURE census over sessions/programs/phases — dangling
  programId, dangling microCycleId, phases naming a deleted program,
  sessions whose phase belongs to another program (the invariant nothing
  validates), plus advisory counts for sessions outside their phase window
  and same-program/day/TIME duplicate groups. No repair, no I/O.
- Run it on real data: launch iOS with env HOOPWISE_ORPHAN_CENSUS=1 → the
  report lands in the App Group Library/Caches as orphan-census.txt.
- BASELINE, live store, 2026-08-09: 217 sessions / 20 phases / 12 programs,
  **BROKEN TOTAL 0**. The inconsistent delete paths documented in the
  survey have evidently never been exercised on this data. Advisory:
  41 standalone (programId nil) sessions — the Phase 2 adoption workload;
  12 duplicate groups; 3 sessions outside their phase's window.
- Note the duplicate test bucket is program + day + START TIME. The legacy
  dedupeProgramSessions buckets on start-of-day alone, so it treats a
  morning and an afternoon session as duplicates; SessionIntegrityTests
  pins the correct behaviour.

## Restructure Phase 2.2 — decomposing programId == nil (August 2026)
- SCHEMA CHANGE PENDING DEPLOY: SDSessionEvent gained `seriesId: UUID?`
  (optional + defaulted, so additive and CloudKit-safe). Rule 7 still
  applies — it must be deployed Development→Production by hand, and an iOS
  build carrying the field must ship, before any released build writes it.
  It rides along with the other registered-but-undeployed types.
- Services/SessionSeries.swift owns what `programId == nil` used to imply:
  · SERIES IDENTITY. A generated run stamps one `seriesId` on every session
    it creates (materializeSessions, backfillSessions).
    SessionSeries.siblings prefers the id; the old structural fingerprint
    (title + venue + weekday + time + duration + no program) survives ONLY
    for unstamped legacy records. The fingerprint was wrong in both
    directions: renaming a session or moving its venue ejected it from its
    own series, and two unrelated one-offs in the same slot looked like one.
  · LIVE ACTIVITY. allowsLiveActivity is an explicit rule: group-shaped
    programs yes, private behind the `liveActivity.privateSessions`
    preference (default OFF, preserving today's behaviour), no program → no.
    Private clients previously got none purely because privateness was
    encoded as the absence of a program — never a decision.

## Restructure Phase 2.1 — adoption (August 2026, executed)
- PHASE-WINDOW RULE (decided): CALENDAR DAYS, inclusive of both edge days —
  SessionIntegrity.phaseWindow(start:end:contains:) is its only home, and
  2.4's date-derived phase assignment must call it. Instant comparison
  flagged every edge-day session as misfiled, because a phase window carries
  whatever clock time the phase was created at (13:54, 15:25, 10:59 in the
  live store) — times the coach never chose.
- Services/SessionAdoption.swift plans where standalone sessions land, and
  writes nothing. Tiers, in order: PRIVATE FIRST (a 1:1 session must never be
  swept into a group program by shape, slot or title), then exact shape owned
  by exactly one program, then the program's declared SLOT (weekday + time +
  duration + venue — a newly created program owns no sessions, so the shape
  index can never match it), then title == program name. Two candidates at
  any tier means Unassigned, never a guess.
- Executed on the live store: the "Training" / "Road to Elite Fridays"
  Friday series (15 sessions) adopted into the EXISTING Elite U10 Development
  — profile the existing programs' slots BEFORE creating a new one; a
  duplicate 酷迅 · U10 was created and deleted when the slot tier flagged the
  clash. Five one-person `Private · <name>` programs created
  (.privateSessions, planless, no recurringDays and no defaultSessionTime so
  the slot tier can never match them; note Program.init defaults
  recurringDays to [.saturday]). Age bands derived from birthdates.
- Adoption sets programId ONLY. Phase links stay nil for 2.4.
- Store after 2.1: 216 sessions, BROKEN 0, window violations 0, standalone
  41 → 5 (Scrimmage x2, 义蓬U10周日上午9:30, Summer Camp, Private Session -
  Mason — awaiting triage). Duplicate groups 11 → 16: adoption created 5 new
  pairs where Elite's phase-generated sessions already sat on those Fridays.
  ALL 16 remain PENDING until derived names land (2.3).

## Restructure Phase 2.9 — the Contract shims stop lying (August 2026)
- The dangerous class was a CONTROL THAT CLAIMED TO SAVE: SalesView offered
  Contract Signed / Jersey Given / Ball Given, called save, and the setters
  discarded the write. `isSigned` also returned TRUE for every contract ever
  created, so the sheet showed "Signed on <enrollment date>" for agreements
  nobody had signed. `isExpired` returned FALSE always, behind a red warning
  in four screens that could never fire.
- SCHEMA CHANGE, PENDING DEPLOY: SDContract gained `signedDate`,
  `jerseyGivenDate`, `ballGivenDate` — three optional Dates, additive and
  CloudKit-safe (rule 7a). They ride the SAME pending Dev→Production deploy as
  seriesId and the play record types; adding them before that deploy is why
  they cost nothing extra. Rule 7d/7e still apply before any released build.
- THE DATE IS THE TRUTH, the Bool derives — same reasoning as the consent
  ledger: a Bool loses when it happened, and the rows already wanted to print
  "Given on <date>". Re-setting a true toggle does NOT restamp.
- Signing NEVER touches enrollmentDate. The old setter wrote it, and bundle
  revenue is attributed via effectiveBundlePurchaseDate (which falls back to
  enrollmentDate), so ticking "Contract Signed" moved revenue between months.
- `isExpired` DERIVES from validityMonths + effectiveBundlePurchaseDate. Zero
  months means no agreed term, which cannot expire. `expiryDate` returns that
  derivation so a contract cannot read "expired" with no expiry date — this is
  NOT a revival of the dead expiryDate COLUMN, which stays dead; there is
  still one source of truth.
- STATUS IS DELIBERATELY UNCHANGED. An expired contract stays `.active`, so
  redemption and the private-session rule behave exactly as before. Making
  expiry inactive is a MONEY decision, not a display one, and is not taken here.
- LIVE-STORE FLIP LIST (HOOPWISE_EXPIRY_FLIP, read-only, 2026-08-10): of 176
  contracts, **0 flip to expired** — every one has validityMonths == 0. The
  warning becomes capable of firing; nothing changes on screen today.
- Mac ContractCard gained the same three toggles (rule 6: fix on both or
  remove), each one contract write and one undo step.
- ROUND TRIP PROVEN for ALL THREE toggles on real data (2026-08-11), Mac →
  CloudKit → iPhone → back: Frank's contract #1 [F5269E85] signed+jersey+ball
  all false→true from the Mac at 14:16, read on the phone as three stamps at
  14:16, then all→false at 14:17 and read back as no facts recorded. The
  contract is exactly as it was; only `updatedAt` moved. Development
  environment, both debug builds.
- THE RED EXPIRY WARNING has exactly ONE live home:
  StudentQuickPeepView.contractInfoSection. StudentDetailView.contractSection,
  UnifiedStudentCard.contractSectionCard and .contractDetailSection all render
  the same warning and are NEVER REFERENCED — so four of the nine isExpired
  sites could not have fired whatever isExpired returned. Verified firing on a
  six-month term bought 2025-09-01: "49 Weeks" (tenure, purple) → "Mar 1 /
  Expired" (red).
- The Mac write went through HandoverWriteDebug (HOOPWISE_HANDOVER_WRITE=
  "<idPrefix>,jersey=on", Mac target, DEBUG) rather than synthetic clicks. The
  coach is often AT the machine — driving the UI with CGEvent clicks risks
  landing them in whatever window is frontmost, and a gated call through the
  same `updateContract` the toggle uses proves the same thing safely. Read side
  is HOOPWISE_HANDOVER on iOS.
- `applyContract` hand-lists its columns, which is how four session fields were
  silently dropped before SessionRoundTripTests existed. ContractHandoverTests
  now carries the same reflection guard for Contract.
- Still shims, and now honest about it: contract `jerseyNumber` / `jerseySize`
  return nil (nothing ever wrote a jersey number to a CONTRACT —
  Player.jerseyNumber is the real one) and the two read sites are guarded, so
  a ticked jersey no longer renders "Jersey #0". `weeklyAttendance` is still
  always empty.

## Restructure Phase 2.8 — deadwood verdicts (August 2026)
Every candidate the restructure surfaced, with its verdict. Recorded so none
of them gets re-investigated from scratch a third time.

DELETED:
- `SampleDataGenerator.swift` (488 lines, both targets) — zero references
  anywhere. Gone.
- `syncFromCloud()` / `syncToCloud()` — no callers, and they only stamped
  lastSyncDate, which made the stamp a lie: it read "synced just now" when
  nothing had been asked of CloudKit. CloudSyncMonitor reports real state.
- `deleteLocalDatabase()` + `getLocalStorageURL()` — no callers, and the URL
  was never passed to ModelConfiguration, so the "delete the local database"
  utility deleted a path the store does not live at. A break-glass reset that
  silently resets nothing is a trap, not a tool. The stale platform-storage
  comments went with them.

DELETED (found during 2.9, added to this ledger afterwards):
- `StudentDetailView.contractSection`, `UnifiedStudentCard.contractSectionCard`
  and `UnifiedStudentCard.contractDetailSection` — 351 lines of view code
  DEFINED AND NEVER REFERENCED. This class is worse than ordinary deadwood: all
  three render the red expiry warning, so four of the nine `isExpired` sites
  could never have fired whatever `isExpired` returned. The dead views made a
  lying shim look like the whole explanation. When a warning "never appears",
  check that its view is reachable before concluding the predicate is wrong.
  `allContracts` and `showContract` were orphaned with them and went too.

FIXED (it was not deadwood — it was armed):
- `dedupeProgramSessions` sits behind a coach-facing iOS button captioned
  "This can't be undone". It grouped by CALENDAR DAY ALONE and deleted every
  session but the most populated one, while its own comment claimed it spared
  "back-to-back morning/afternoon sessions" — which is exactly what grouping
  by day destroys. Since Phase 0 a delete also refunds, so one press could
  remove a real session and move a client's balance. It now runs the tested
  Phase 1 layer (SessionIntegrity.duplicateSessionGroups + SessionDedupe:
  program + day + START TIME, merge into the survivor, leave review cases
  alone), and the count on the button uses the same rule so the number is
  what would actually go. Live store 2026-08-10: 0 real duplicates and 0
  same-day-different-time pairs, so nothing was at risk that day — the defect
  was latent, not active. Covered by ProgramDedupeTests.

KEEP, with the reason:
- `SDCoach.autoSyncEnabled` — unused, deliberately. Removing a column from a
  live CloudKit schema is a sync risk for no gain (same verdict as
  Contract.expiryDate).
- The five Supabase mentions in Swift (ImageCacheManager, SwiftDataManager)
  are NOT deadwood: they detect dead-host and file:// profileImageUrls in real
  legacy data. The 23 `supabase_*.sql` / migration files are deadwood and are
  roadmap step 10's job — nothing blocks that step now.
- `CourtScheme` / `CourtFrame` — superseded by PlayDiagram but still wired to
  the Basketball Lab views. They die with the step 5 port, not before.

STILL OPEN, needs a decision rather than a verdict:
- The Contract legacy shims that LIE (isSigned always true, isExpired always
  false behind a red warning that can never fire, jerseyGiven/ballGiven,
  jerseyNumber/jerseySize, weeklyAttendance) and SalesView's three toggles
  whose setters discard the write while the UI says it saved. Fixing them
  removes or changes iOS controls, so it needs the same explicit call the 2.6
  iOS half got. Listed under "Known broken things" since July 2026.
- `AddProgramView.swift` contains no `AddProgramView`. It holds
  EditEnrolledStudentsView, EditProgramView, MicroCycleDetailView and
  FlowLayout — all live. The file name and its doc comment are the deadwood;
  a rename is cosmetic and was not taken during a data-correctness phase.

## Restructure Phase 2.7 — a phase's WORDS are derived (August 2026)
- Services/PhaseNaming.swift (BOTH targets) finishes what 2.3's header comment
  flagged: PhaseTemplate carries LocalizedTriple(en/zh/es), but `instantiate`
  calls resolve(currentLanguage) and STORES one string. A plan built in
  English is called "Pre-Season" forever, and after 2.3 that English leaks
  onward into every session name, the calendar, the widget and the PDFs on a
  phone running in Chinese.
- The stored column is the LEGACY FALLBACK, same as 2.3. No schema change and
  no migration: the link back to the template IS the stored string, matched
  against every locale of every template for that program's AGE BAND.
- Two rules keep it honest. PER FIELD — title, description and each objective
  match independently, so a coach who keeps the preset title and rewrites the
  objectives keeps their objectives. NEVER GUESS — no match or two different
  renderings returns the stored string verbatim. ("Pre-Season" really is two
  phases in Chinese: 季前适应 for mini12, 季前 for infantil/senior. That is why
  the lookup is scoped by band, not a global title index.)
- Coach-authored templates (PhaseTemplateStore) are searched BEFORE the FEB
  defaults — a coach's programs are built from their own templates.
- Wired at the MANAGER BOUNDARY (cachedMicroCycles), like 2.3, with the same
  kind of write-path guard: `phaseTextToPersist` keeps the stored words when
  the caller round-tripped a cached copy, so saving an unrelated edit while
  running in Chinese cannot burn the Chinese rendering into an English plan.
- Switching language POSTS .hoopwiseLanguageChanged and the manager rebuilds
  its caches. Without that the chrome changes language and the coach's plan
  does not.
- Live-store evidence (HOOPWISE_PHASE_LANG, read-only, 2026-08-10): of 21
  phases, 11 preset ones resolve per language and 10 stay verbatim — the
  generic "Phase 1…5" and "Summer Block", which are not preset text. No false
  positives.
- STILL ENGLISH-ONLY, not addressed here: TrainingFocus.displayName. It is a
  missing translation rather than a frozen one, so it belongs to a
  localization pass, not to this rule.

## Restructure Phase 2.6 — the skip rule (August 2026)
- `SessionLifecycle.didNotHappen` is THE predicate: skipped and cancelled are
  the same fact — it did not take place and it will not. Before this the app
  agreed with itself in exactly two places, both about money (the Phase 0
  refund and the redemption gate); ~20 other sites asked "did this happen?"
  by testing `.cancelled` ALONE.
- So a holiday-skipped session was still real everywhere else: it sat in
  today's list, it could be NEXT UP on the home screen, and marks recorded
  before the skip still weighed on a student's attendance rate — after the
  money had been refunded. MONEY AND STATISTICS NOW AGREE.
- Adopted in: AttendanceMath.rate and consecutiveMisses, the monthly card
  export, WidgetSnapshotWriter (all three: NextUp roster, noted-session
  resolution, weekly attendance), the iOS dashboard's Today list and its
  per-athlete row, both "isUpcoming" badges, and Mac Today/Sessions.
  The two money gates now call it too, so there is ONE definition.
- IT IS NOT A VISIBILITY RULE. A skipped session stays in the calendar and in
  history carrying its "Skipped: <reason>" note — that record is how the coach
  explains the gap later. Status STYLING (the cancelled strikethrough, the
  gray) is untouched.
- Mac's session context menu now routes through SessionLifecycle.apply and
  gates on isAllowed. It used to set status directly, which let it offer
  "Cancel Session" on an already-skipped session — a transition the state
  machine forbids, performed anyway because the menu never asked it.

## Restructure Phase 2.5 — ONE creation service (August 2026)
- Services/SessionCreation.swift (BOTH targets) is THE way a session is born.
  Nine sites built a SessionEvent by hand and disagreed on every derived
  field; the stray Frank session (no program, venue typed "Kuxun Main court"
  for a gym stored as 酷迅, no phase) is what that cost in practice.
- Two steps: pure `plan` decides (so it is testable without a store), then
  `SwiftDataManager.createSession` writes. Callers state an INTENT.
- `Group` is the whole point: `.program(id)`, `.privateClient(id)`,
  `.unassigned`. programId == nil still exists — a scrimmage or a camp really
  belongs to no program — but it now means ONLY that. Nothing infers
  privateness from it, and no site may hardcode it "because private".
- PRIVATE CLIENTS: find-or-create their micro-group, in the 2.1 shape (no
  recurringDays, no defaultSessionTime, planless). The search IGNORES status,
  so a returning client REACTIVATES their archived program instead of
  spawning "Private · Frank 2" beside it.
- ENROLMENT is only written when the student has no program pointer at all.
  setStudentEnrollment clears every other program's roster by design, so
  pointing a group athlete at their private micro-group would silently remove
  them from the squad they train with.
- UNDO IS ONE STEP: createSession returns a SessionCreationResult and
  `undoSessionCreation` reverses all of it — session, auto-created program,
  reactivation, enrolment. ⌘Z on a mistaken booking never leaves an empty
  "Private · <name>" program behind. Program deletion is guarded on the
  program being provably empty, because deleteProgram cascades to sessions.
- Derived at creation: phase FROM THE DATE (2.4's window rule), venue and
  roster from the program, `date` == `startTime` (one convention), and the
  stored title = what the coach typed, else the derived name. `Intent.phase`
  overrides derivation for the generators, which generate FOR a phase — 16
  links in the live store sit in dateless plans and would otherwise be lost.
- Every batch stamps ONE seriesId, including the two wizard generators that
  used to stamp none.
- Residue, deliberately not converted: SDSessionEvent.from (model mapping),
  #Preview and `samples` fixtures, AttentionDebugReport's scratch records
  (DEBUG, deleted immediately, and they test the attention engine), and
  SampleDataGenerator — which has NO call sites at all and is a 2.8 verdict.

## Restructure Phase 2.3 — names are DERIVED (August 2026, executed)
- Services/SessionNaming.swift (both targets) computes a session's name from
  the group and the plan. groupFirst = the program's resolved display name
  (calendar, widget); planFirst = "<phase> · Session N of M" (inside a
  program). The stored column is a LEGACY FALLBACK, used only when a session
  has no program; the "Private ·" prefix is stripped there because
  privateness is the program's TYPE now, not a string prefix.
- Wiring is at the MANAGER BOUNDARY, not in 45 views: cachedSessionEvents
  carry the derived title (SwiftDataManager.withDerivedNames), so renaming a
  phase or program renames every surface at once.
- THE WRITE-PATH GUARD: `titleToPersist` compares the incoming title to what
  was rendered for that id. Identical → the caller round-tripped a cached copy
  and never touched the name, so the STORED string is kept. Different → a
  deliberate rename, stored as an override. Without this, every save would
  burn the derived name into the column and derivation would become a
  one-time rename. Covered by SessionNamingTests — do not remove.
- The stored `title` column is UNCHANGED on disk. "Retiring title to
  legacyTitle" is semantic only: renaming the column would be a CloudKit
  schema removal, which is not allowed.
- With names derived, the 16 pending duplicate merges executed: 216 → 200
  sessions, 0 groups remaining, BROKEN 0, 0 bundle slots moved.

## Restructure Phase 1 — integrity foundations (August 2026)
- Services/SessionReconciler.swift (BOTH targets) is the enforcement point.
  `addSessionEvent` validates at creation, but CloudKit materialises records
  without running app code, so the GUARANTEE is a repair pass: one pure
  `normalize` rule shared by creation and repair, debounced into the same
  refresh paths as auto-close, 5-min throttle, idempotent. It clears dangling
  programId / microCycleId and a cross-program phase pointer (the phase link
  is the invalid half). It COUNTS duplicates and orphan phases and touches
  neither — the 11 approved merges wait for Phase 2's derived names, because
  applying them today renames sessions in the coach's calendar.
- Services/SessionPrivacy.swift is the ONE isPrivate. Program type when a
  program is named; for programId == nil the strictest interim rule (an
  attendee holds an ACTIVE private contract). A dangling programId is NOT
  private — inventing privateness invents a charge. eventIsPrivate, the Hub
  sheet, Mac Sales and sessionFormat all delegate; the attendee-majority
  badge vote is deleted. Grep proof: `programType == .privateSessions`
  appears exactly once in the app.
- AttendanceMath.expectedIds is the ONE roster definition; the five inline
  `attendeeIds.isEmpty → enrolledStudentIds` copies are gone. One of them
  (the calendar row) had been showing NO headcount for enrollment-backed
  sessions.
- CASCADE SEMANTICS LIVE IN THE MANAGER: deleteMicroCycle orphans its
  sessions by clearing the pointer (never deletes them); deleteProgram
  cascades to phases AND sessions via deleteSessionEvent so slots refund and
  contract references are released. All four former phase-delete call sites
  and all five program-delete sites call these; views no longer compensate.
- PhaseSession is DELETED (no persistence, no writers; its only reference was
  an unused `phaseSessions` array on the manager). Verdict recorded: gone.

## Stale session saves — games and attendance lost in class (25 October 2026)
- Luther lost a class's games and attendance mid-session (瓜沥 U10, 16:32,
  just after taking a photo). FlightySessionPageView keeps an `@State` copy and
  `saveSession()` wrote the WHOLE copy back on many actions (plan, notes,
  skip/cancel/complete…); a copy older than the store erased everything
  recorded since, and a whole-record write kept no revision. The exact trigger
  that day was not proven.
- FIX: `updateSessionEvent(_:keepLiveFields: true)` — the page's saves never
  write games, actualAttendeeIds, excusedAbsences, unexcusedAbsences or
  attendancePhotoPath; those keep the store's values (they are written field
  by field as they happen). `refreshSessionFromStore` copies those live fields
  ALWAYS (it gated them on updatedAt, so the page could keep showing an empty
  list), and now also copies unexcusedAbsences, which it never did.
- Any other whole-record write that would REMOVE games, stat lines or marks
  (`erasesLiveData`) records a revision first, actorLabel "Before overwrite".
- RECOVERY: session ⋯ → Restore Earlier Version (SessionVersionsSheet) lists
  the session's revisions (last 10, one before every field-level write) with
  games / stat lines / points / present / excused / absent / photo and
  restores one (`restoreSession`, which keeps the current version first).
  SessionSnapshotV1.apply did not restore unexcusedAbsences — fixed.
- Never add a whole-record session save from a view's copy without
  keepLiveFields. Tests: SessionStaleSaveTests.
- SECOND TIME (14 November 2026, Luther, U14 intermediate 10:00): three games
  vanished when the Home tab's "ending soon" roll-call photo was taken —
  MainTabView saved `liveEngine.session` (a copy from the START of class)
  whole, with the photo path set. FIX: that sheet writes the photo alone
  (`setSessionAttendancePhoto`), and `keepLiveFields` now DEFAULTS TO TRUE —
  a whole-record save keeps the stored games, marks and photo unless the
  caller passes `keepLiveFields: false` (only duplicate-session merges,
  whose survivor carries the merged games/marks, and DEBUG seeding). Live
  fields have field-level writers: appendSessionGame / deleteSessionGame /
  replaceSessionGames, setStudentAttendanceStates / setSessionAttendance,
  setSessionAttendancePhoto. The bad write was redeemed through
  updateContractsForAttendance, which never un-charges, so balances were
  untouched; the "Before overwrite" revision restores games and marks.

## Programs list: no weekday is not Saturday (23 November 2026, Luther: "why are my clients appearing on Saturday?")
The Sessions tab's programs list grouped by `recurringDays.first ?? .saturday`,
so every program WITHOUT a weekday — each private client's own program, a
camp — sat under Saturday. `ProgramListGroup` (FlightySessionRootView.swift,
file scope): `.day(first weekday)`, else `.privateLessons` ("Private lessons"
/ 私教课, via `SessionPrivacy.isPrivate(program)`), else `.noFixedDay` ("No
fixed day"); those two sections come after the weekdays. Nothing stored
changed. Test: ProgramListGroupTests. Not looked at on screen.

## Session notes save themselves (23 November 2026, Luther: "make sure notes are syncing to the cloud like everything else")
- AUDIT: every kind of note is in the synced store — session notes
  (`SDSessionEvent.notes` / `coachNotes`), reminders (SDReminder), athlete
  notes and the contact log (SDPlayer), team playbook notes (playbookData).
  Device-local on purpose: Parent Guide wording (ProgramGuideStore).
- THE GAP was WHEN session notes were written: only when the Notes tab was
  LEFT (`.onDisappear { saveSession() }`). Notes typed and left on screen — a
  Mac or iPad sitting on the tab, or the app put away and closed by iOS —
  never reached the store, so never iCloud.
- NOW: `setSessionNotes(sessionId:notes:coachNotes:)` is the field-level
  writer (no revision — it runs every few seconds of typing and the ten kept
  revisions are the restore points for games and attendance). The session
  page writes 2 s after the last keystroke, and at once when the editor loses
  focus, the tab or page closes, or the app leaves the front (`notesEdited`,
  `flushNotes`). `notesBaseline` = the notes as last taken from / written to
  the store; text that differs is unsaved (`notesDirty`).
- STALE COPIES: a whole-session save from a page that did NOT change the
  notes now takes the store's notes first (another device's newer notes used
  to be written back over by an older open copy), and a refresh never
  replaces notes typed here and not yet written.
- DEAD, NOT SYNCED: Components/SessionNotesBoard.swift (`BoardNotesStore`,
  UserDefaults `session_notes_board_v1` — the 33 MB blob in the phone's
  prefs) is referenced by nothing. Whatever old board notes it holds exist
  only on the device that wrote them and show nowhere. Bringing them into
  the session notes is a decision for Luther (asked 23 Nov 2026).
- DEBUG HOOPWISE_DEMO_NOTES=<text> (sessionPage, demo store) sets the demo
  session's notes. Tests: SessionNotesSaveTests, SessionNotesAutosaveUITests
  (types, kills the app on the Notes tab, relaunches: the text is there).
  SessionRemindersUITests failed the same evening at "the options appear
  while writing" — not shown to be related (it expects a "Before next class"
  option, which needs a later class that day); check it in the morning.

## No third-party imagery (App Review 4.1(a), 29 October 2026)
- Version 1.0 (5) was REJECTED under 4.1(a) Copycats: "the app's metadata
  contains third-party content … from a third-party platform". The listing
  text was clean; the screenshots showed Unsplash stock photos — every
  session header was a random Unsplash photo minted on first view, and
  athlete cards/parent reports/card PDFs used a second Unsplash set.
- REMOVED: SessionEvent.randomUnsplashURL, StudentProfileHeaderView's
  curatedImages/basketballURL/randomBasketballURL, the Edit Student
  "Regenerate Card Background" button, UnsplashImageService/UnsplashConfig
  (unused, and fatalError'd in Release without a key), and the card
  exporters' background fetches. Headers are now `CardCourtBackground`
  (StudentProfileHeaderView.swift): the program's or athlete's colour with a
  half court drawn in code. Stored headerImageURL values are ignored (legacy
  column, kept — removing it would be a schema change).
- RULE: no hot-linked or bundled third-party images, logos or brand names in
  the app or the listing. Student portraits in screenshots are AI-generated
  (Luther, 30 October 2026). Real business names from the coach's store
  (e.g. 酷迅) must not appear in App Store screenshots.

## Tests: never let CloudKit into the test process
- ModelConfiguration's `cloudKitDatabase` defaults to **.automatic**, which
  attaches CloudKit mirroring whenever the target has the iCloud entitlement
  — EVEN FOR AN IN-MEMORY STORE. Both test configurations must pass
  `cloudKitDatabase: .none`. Symptom when they don't: NSCloudKitMirroringDelegate
  failing CKAccountStatus, then "No eligible connection available" landing on
  a random test's setUp, then a crash loop ("Restarting after unexpected exit").
- `SwiftDataManager.isRunningUnitTests` must check XCTestBundlePath /
  XCTestSessionIdentifier / NSClassFromString("XCTestCase") — the
  XCTestConfigurationFilePath variable is NOT set in the app-host process on
  this toolchain, and relying on it alone left the real CloudKit store open
  during tests.
- ONE ModelContainer per test process: `inMemoryForTesting()` reuses a single
  container and wipes it per caller. Building one per test method crashed the
  runner intermittently.
- Run tests SEQUENTIALLY against a pre-booted simulator
  (`xcrun simctl boot <id>` then `build-for-testing` once, then
  `test-without-building -destination 'id=<udid>'`). Two concurrent xcodebuilds
  deadlock on the build DB, and `test-without-building` with no booted sim
  hangs instead of failing. Note `timeout(1)` does not exist on macOS.

## Tests (added Phase 0, August 2026)
- The HoopwiseTests / HoopwiseUITests targets existed in project.pbxproj all
  along as EMPTY SHELLS: their synchronized folder (SAMpTests/) had never
  been created, TEST_HOST still pointed at the pre-rename SAMp.app, and the
  Hoopwise scheme had no <Testables>. All three are fixed; tests live in
  SAMpTests/ and ⌘U (or `xcodebuild test -scheme Hoopwise`) runs them.
- SwiftDataManager.inMemoryForTesting() (DEBUG) is the test seam: a second
  instance over the SAME Schema (now `SwiftDataManager.schema`), in memory,
  no CloudKit. The app still only ever touches `shared`.
- SDSessionEvent.apply(_:) is THE whole-record writer — both `from(_:)` and
  updateSessionEvent go through it. updateSessionEvent used to hand-list 19
  of 23 columns and silently dropped unexcusedAbsences (revenue-critical),
  developmentFocus, headerImageURL and createdByCoachId on every save.
  SessionRoundTripTests reflects over SessionEvent and FAILS when the model
  gains a property, so a new field cannot be silently un-persisted again.
- SessionEvent.init no longer invents a random Unsplash headerImageURL.

## The blended skill: one evidence model for the eight skills (5 Dec 2026, Luther)
An audit he asked for found that the card's skill graph was drawn from his
RATINGS ALONE: games, tracked drills and Guide ratings never moved it. His
decisions, in three phases — (1) the evidence model, drill shooting and the
graph [DONE, below]; (2) steal attribution (drag STL onto who lost the ball =
steal + turnover; skippable) and a separate TO button, turnovers at half
weight each into Ball handling and Passing plus a "Ball security" line
(turnovers a minute); (3) the three pages — game page = this session only,
class page = Insights (group focus, private-session candidates, rating v
data), athlete page = "Why this graph". Rules for (3): numbers before
sentences, ONE accent colour, no verdict from tiny samples, tap a line for
its evidence.
- Services/SkillBlend.swift (pure): `SkillBlend.make(members:evaluations:
  sessions:now:)` → `ClassBlend` (each athlete's `Skill` per axis: rating,
  signals, evidence, weight, sample, value; `average` = the class's average of
  the blended values; `widest`).
  blended = (1 − w) × rating + w × what the data points at.
  · Every signal is a DISTANCE from the class's average in class spreads
    (±2), within ONE test at a time. A spread of evidence = a spread of the
    coach's own ratings in that class (1…2 points), from the class's average
    rating.
  · w = sample ÷ (sample + 100), at most a half. Sample: a drill shot 1, a
    GAME SHOT 2 ("games are what we train for"), a game 6, a timed / counted
    drill result 10, a Guide check half a counted drill's, a Guide rating 5.
  · Floors: 5 games; 20 of sample from drills; 10 from the Guide; 10 shots in
    one test; a signal is compared only when 4 class-mates have it.
  · Recent: games of the last 8 weeks, or the latest 10 when that is more;
    drill / Guide results of the last 8 weeks, else the latest 3.
  · PEERS ARE THE CLASS for every source. An athlete's games count wherever
    they were played.
  · An UNRATED skill has no value (the data moves a rating, it never stands
    in for one). His rating is never rewritten.
  · (Phase 1 read every game a minute, crediting an untimed game's length to
    everyone who played — replaced in phase 2, below.)
- Which evidence feeds which skill: SHOOTING drill shots + game shots per
  test, baskets a minute (points feed Shooting and Finishing — accepted);
  FINISHING drills · Guide · baskets a minute at 33 / 33 / 34, a source under
  its floor giving its share to the others; PASSING assists a minute + its
  drills / Guide check; PLAYMAKING assists ÷ (assists + own baskets), ≥ 5
  (assists feed two skills — accepted); DEFENSE steals, blocks and REBOUNDS a
  minute as three separate signals sharing the games' sample (he chose Defense
  over a ninth skill: "short kids earn them … they're proud of it") + the
  Guide's team-defence and rebounding words; BALL HANDLING, FOOTWORK their
  drills and Guide checks; GAME IQ the Guide's team-offence words (my
  mapping). The Guide's measured checks come in as tracked drills at half
  weight; its three words (0 / ½ / 1) are weighted by the rung's stage.
- THE GRAPH (card back, in app, image, A4): exactly TWO shapes — the athlete
  = blended values, the class = the class's average of blended values
  (`AthleteCardFacts.evaluation` / `groupEvaluation` / `groupSpread` now hold
  these; `make(blend:)` takes a class's blend worked out once for a sheet).
  Parents see the blended value (his yes). A private client keeps the ratings.
- TEAM BALANCE reads the blended skill ONCE: `TeamBalance.profiles(…blend:)`;
  the 30 % game-rank evidence (gameNumbers, shootingStandings) and the
  who-wins term in `cost` are deleted. The prediction line on Create Game stays.
- BEFORE / AFTER (Views/Components/SkillBlendReview.swift): a ROW under the
  card on the athlete profile AND in the Quick Peep (`athlete.blendReview`,
  "Skill graph: before / after") whose second line says what the data did —
  "3 of 8 skills moved by data · Defense 6 → 6.8", or why nothing ("Not rated
  yet", "3 of the 5 games needed", "Data too thin to count yet", "No data
  yet", "The data agrees with your ratings"; `SkillBlendReview.summary`,
  from `ClassBlend.gamesFound` / `readingsFound` — what was found before any
  floor). A tap opens the sheet: that line as a headline (with the floors
  spelled out when nothing moved), the graph from ratings alone beside the
  graph now, each skill's You · Data · Weight · Now with its evidence lines,
  and a class menu naming how many skills moved for each class-mate. A REVIEW
  TOOL for phase 1 — "Why this graph" (phase 3) replaces it. (Build 206 had
  it only as a small pill on the Athletes-tab profile; Luther: "can't see
  anything changed or to check".)
- THE CLASS AN ATHLETE IS COMPARED WITH: `AthleteCardFacts.comparisonClass` —
  their own class; when that is their private lessons, the first group class
  that has them (a private client who later joined a group kept the private
  class as primary and got no class graph); nil = private only.
- THE CLASS'S LINE IS THE CLASS AS IT IS (6 Dec 2026, Luther: "the rest of the
  class … is a perfect octagon as if the average of the class was that
  perfect"). The class's AVERAGE was right (each skill = the plain average of
  its athletes' blended values, two or more), but `AthleteCardFacts.
  comparison` put it on the middle ring on EVERY skill — an even octagon by
  construction since 1 Dec. Now both shapes share one zoomed scale centred on
  the class's OVERALL level (`overallLevel` = the average of its skill
  averages); the edge is `groupSpread` = `reach(of:)` — the widest any
  athlete, or the class's own average on a skill, stands from that level,
  held to 1.5…3, the same for every card of the class. The class bulges where
  it is strong, dips where it is weak; the athlete is outside the class's
  line where above it. Card in the app, image, A4 alike. Test:
  SkillBlendTests.testTheClassLineIsTheClassAsItIs.
- PHASE 2 (5 Dec 2026, Luther: "Start phase 2", with three changes folded in).
  · STEALS NAME WHO LOST THE BALL. Stat line gained `turnovers` (written only
    when > 0); `SessionGame.stealLog: [GameSteal]?` (stealer, loser, teams —
    games JSON, optional, only attributed steals) with `addSteal` /
    `removeSteal` / `attributeSteal` / `removeAttribution` /
    `reconcileStealLog` (a hold that takes a steal back takes its latest
    attributed turnover with it; a turnover taken back only drops the link);
    `countsTurnovers` = a turnover was recorded in the game. No schema change.
    LIVE SCREEN (LiveTeamPanel): the row's buttons are REB (MISS) over
    STL · BLK · TO (block 128 pt). iPad / Mac (both teams on screen): press STL
    and DRAG onto the opponent who lost the ball — `StealBoard` (@Observable,
    rows' frames ON SCREEN per team, the line, the target row), an orange line
    drawn over both panels (`StealLineOverlay` on liveEntryWide), the target
    row ringed; let go anywhere else, or tap = the steal alone (`StealDrop.
    loser`, pure). Phone (one team on screen): a steal is followed for 5 s by
    "Taken from?" with the other team's floor players (`live.steal.ask`,
    chips `live.steal.from`, ✕ `live.steal.skip`); the answer is a `.turnover`
    action naming the stealer — the turnover and the link, never a second
    steal. TO = a turnover on their own; hold removes one. `GameStatAction`
    gained `.turnover`, `counterpartId` / `counterpartTeamId`, `stealId`; Undo
    reverses exactly. StatPressButton gained `drag:` (a drag that starts on
    the button; a touch that already removed is not also a drag; the lift
    that ends a drag is not a tap). The stat line shows "n TO" once there is
    one, two parts a line at the narrowest (a longer last line pushed the
    panel off screen). Leaderboard: a TO column — only games that counted
    turnovers, "—" otherwise, no leader mark. DEBUG HOOPWISE_LIVE_SCRATCH=1
    (liveGame) = both teams scratch players, for a demo store with fewer than
    five athletes (every live-game UI test sets it).
  · EVIDENCE MODEL (Services/SkillBlend.swift): `gather(sessions:)` reads the
    sessions ONCE into `Evidence` (every athlete); `make(members:evaluations:
    evidence:)` is a class's selection of it. GAME NUMBERS are `.game(GameStat,
    Basis)`: A MINUTE on court in a game the clock timed, A GAME where it did
    not ("use per-game numbers for those players instead of crediting the full
    game length") — two measures, each compared with the class on its own; the
    5-game floor is on the games together. TURNOVERS (fewer is better) count
    only in games that recorded one and speak for Ball handling and Passing at
    half weight each; their evidence line reads "Ball security: …". EACH GAME
    NUMBER CARRIES THE GAMES' OWN SAMPLE (the sharing among same-game signals
    is gone). ON DEFENSE steals, blocks and rebounds are FACETS (`facets`):
    each pulls the rating by its own weight (its sample ÷ (sample + 100), ≤ ½)
    and the pulls ADD, stopping two spreads out at half weight — so a strong
    rebounder level with the class on steals and blocks moves Defense exactly
    as rebounds alone would ("moves Defense fully"). Every other skill still
    averages its signals by sample (Finishing by its shares).
  · THE LEVEL READS THE BLENDED SKILL (Models/SkillTier.swift): score = the
    average of the athlete's blended skills (four or more), level = its
    distance from the group's average (same bands). The 65 / 35 mix, game
    production, courtScale and the game route are DELETED; an athlete who is
    not rated has no level (data moves a rating, it does not stand in for
    one — a group nobody rated used to be ranked by games alone).
    `SkillLevel.standings(values:ratings:)` (pure), `Standing` = value,
    groupValue, rating (the coach's own average), needed; `SkillTierMap.build`
    gathers the evidence once for every class (28 ms for 200 athletes / 600
    sessions in a debug build). LevelPathSheet: "Skill average 6.1 · group
    5.6", "your ratings alone average 5.8; games, drills and the Guide moved
    it", one route to the next level (the skill average), the missing page
    asks for ratings only.
  · STRENGTHS: "<skill> stands out" and "Best skill" read the blended values
    (`AthleteStrengths.make(blended:groupBlended:)`, passed by
    AthleteCardFacts); the detail says "Evaluation and results" only where
    results moved a skill. "Most improved" stays on the rating history.
  · SEEN: the iPad mini simulator — the drag (line, ring, "Steal A · from B",
    Undo), TO, the stat line; the iPhone layout. LiveGameStealUITests passes
    on the iPhone (question, answer, skip, TO, hold) and the iPad mini (drag,
    Undo, tap). NOT seen: a real finger on a device, the Mac, a mouse drag,
    the level page and the leaderboard's TO column on screen, real data.
  · NOT CHANGED: the evaluation card's same-grade evidence lines (phase 3
    replaces them); the recap's box score has no TO.
- PHASE 3 (5 Dec 2026, Luther: "Go with phase 3") — THE THREE PAGES, as laid
  out in the proposal he accepted. His rules hold on all three: numbers
  before sentences, ONE accent colour (Color.accentColor on the number that
  matters in a row — arrows and everything else grey), nothing from a tiny
  sample, a tap on any row opens the evidence behind it.
  · ENGINE (pure): Services/ClassInsights.swift — `blends` (the class's
    blended skills now and 28 days ago, ratings and evidence as they stood),
    `make(program:…)` → `Report` (focus, candidates, absentees,
    disagreements), `why(_:pick:blend:earlier:)` → one athlete's rows;
    Services/SessionGameSummary.swift — one session's games against each
    player's usual. FLOORS: a DISAGREEMENT = the data 1.5 points from the
    rating with 8 games or 30 shots behind it; a PRIVATE-SESSION CANDIDATE =
    1.5 behind the class on a skill WITH counted evidence that stands below
    the class, attending ≥ 75 % of the class's recent sessions where their
    attendance was taken (≥ 4; unknown does not exclude) — behind and under
    75 % is listed apart ("behind, and missing sessions"); GROUP FOCUS = at
    most two skills with need ≥ 0.4, need = how far the class sits below its
    own average on the skill + half of how far the data sits below the
    ratings (a level class has no focus, said so); TREND = a step of 0.3;
    a player's USUAL = their latest ten games before the session, five
    needed; a number STANDS OUT a point AND half the usual away.
    `SkillBlend.Signal` gained `first` / `last` (the days it stands on).
  · WHY THIS GRAPH IS ONE ROW (8 Dec 2026, Luther, markup on the Quick Peep:
    "collapse all this under a single button that opens the page"): the
    profile and the peep show one row (`athlete.why`: "Why this graph", Work
    on … · Strongest …, chevron) → WhyThisGraphPage (a sheet: the class, All
    data, Work on / Strongest, EVERY skill's row — no "more skills" — page
    `why.page`). What follows describes that page.
  · ATHLETE PAGE AND QUICK PEEP: `WhyThisGraphCard` (Views/Components/
    WhyThisGraph.swift, `athlete.why`) above the evaluation card — "WORK ON"
    (the coach's pick, else the skills 0.5 or more behind the class, else
    their own two lowest) and "STRONGEST", then Skill | You | Graph | Vs
    class | Trend with the strongest evidence under each skill ("no data —
    your rating alone"), four rows and "4 more skills" (`why.row.<axis>`,
    `why.more`). A row → `SkillEvidenceSheet` (`evidence.sheet`): You · Data
    · Weight · Graph · Class, the ratings with their dates (and "rated N
    weeks ago" from eight weeks), every number with its count, its dates and
    "too few, not counted", the athlete's latest ten games, Re-rate.
    REPLACES the evaluation card's "from games and drills" block, the
    orange suggestion tick and "Results suggest N · Use"
    (`CustomTrackHistory.suggestion` is deleted), and phase 1's before /
    after tool (SkillBlendReview.swift is deleted).
  · CLASS PAGE: `ClassInsightsCard` (Views/Coaching/, `program.insights`)
    under the Schedule card, group classes of three or more: GROUP FOCUS
    (Skill | Rated | the rating as a bar with the data as a tick | Trained =
    share of the last eight weeks' plan time | Sample; a row → the skill
    across the class, `ClassSkillSheet`), PRIVATE SESSION CANDIDATES
    (Athlete | Focus | Gap | Trend, the evidence under; a row → the
    evidence), YOUR RATING AGAINST THE DATA (Athlete | Skill | You | Data |
    Sample | Re-rate; the rating's age from eight weeks). Under 560 pt the
    bar and the sample columns go.
  · GAME PAGE: the Games tab's window is `SessionGamesSummaryView`
    (`games.thisSession`) — THIS SESSION AGAINST THEIR USUAL: Player | PTS |
    REB | AST | STL / TO, the session's number over the usual in grey, chips
    "Present, not played: N" (names on tap) and "Class insights →" (the
    class's card in a sheet). GameAnalytics.swift, GameAnalyticsView.swift
    and their tests are DELETED (class-wide findings on one session's page
    were the noise); GameImpact stays for Create Game's prediction.
  · FOUND WITH IT: Save on the evaluation card and the focus picker kept
    NOTHING for an athlete with no player record (one added through the
    Claude connector has none) — both create the record now. The
    leaderboard's name column narrows on an upright iPad mini so nine
    columns fit (TO had pushed FG% off the edge).
  · DEBUG: InsightsDemoDebug.swift writes a class "Demo Insights U10" (eight
    athletes, ratings, five weeks of free throws and games, today's session)
    into the DEMO store once; HOOPWISE_SHOT=insightsClass | insightsAthlete
    (+ HOOPWISE_STUDENT=<name>) | insightsGame. The gallery mixes themes
    (dark cards on a light page): set the simulator to dark to look.
  · SEEN on the iPad mini and iPhone simulators, on the demo class: all
    three pages and their sheets (InsightsUITests passes on both). NOT seen:
    his real data, a device, the Mac, Chinese, a class where a skill stands
    out as the focus or plan time is shown under Trained.
  · NOT CHANGED: the leaderboard keeps its amber leader marks; "game trend
    per athlete" exists only as the latest ten games in the evidence sheet.
    (The focus suggestions read the blend since phase 4.)
- PHASE 4 (5 Dec 2026, Luther: "go for phase 4") — RATING PRESETS, ONE PER
  ORGANIZATION, NO FREE SLIDERS. `SkillBlend.Preset`: "Coach's eye" 教练视角
  (data holds 25 % of a skill at most), "Balanced" 均衡 (50 % — the model as
  built), "Evidence-led" 数据优先 (75 %, and games weigh highest: a game 12
  and a game shot 4 instead of 6 and 2, games half of Finishing). A preset is
  a `Rules` (ceiling, gameSample, gameShotSample, finishingShares) — nothing
  else in the model differs. `Preset.current` reads `OrganizationIdentity.
  ratingPreset` ("" = Balanced; an unknown value reads as Balanced) from
  OrganizationStore — it RIDES THE ORGANIZATION RECORD, so it syncs with no
  schema change; `OrganizationIdentity.isEmpty` ignores it. An OLDER build
  that saves the organization drops the key (back to Balanced).
  `SkillBlend.make(… preset: = .current)`: every reader follows without being
  told — levels, card graphs, team balance, Insights, Why this graph.
  NOTHING BLENDED IS STORED, so switching re-reads all history under the new
  preset (a trend compares now and 28 days ago under the same one).
  · THE WRITER: `setRatingPreset` (saveOrganization + rebuildSkillTiers).
  · SETTINGS: Profile → Coaching → Rating Preset (`profile.ratingPreset` →
    Views/Profile/RatingPresetView.swift): the three as radio rows
    (`ratingPreset.<raw>`, "IN USE" on the organization's); picking another
    shows WHO CHANGES LEVEL (`SkillLevel.levelChanges(programs:…from:to:)` —
    each athlete and class, level → level, skill average → skill average,
    biggest jump first; `ratingPreset.change`, or `ratingPreset.noChange`)
    BEFORE anything is switched, then "Use <preset>" (`ratingPreset.use`).
    TRAP met again: an identifier on the Section overrode its rows'.
  · THE PAGE SAYS WHAT THE DATA IS (same day, Luther, on the page: "say
    explicitly what are the data that the app actually uses"): three more
    sections — WHAT "DATA" IS (game stats, game shots, tracked shooting
    drills, your own tracked drills, the Guide; each with what it weighs
    under the preset picked — `SkillBlend.sources(_:chinese:)`,
    `ratingPreset.source.<id>`) with a "Not used: attendance, wins and
    scores, plus-minus, court time itself, Player of the session, plan time,
    measurements" footer; WHAT SPEAKS FOR EACH SKILL (`SkillBlend.feeds`);
    WHEN IT COUNTS (`SkillBlend.floors`). The words live in SkillBlend.swift
    beside the rules and read the model's own constants — change a rule and
    change its words there.
  · PRINTED: `AthleteCardFacts.ratingPreset` (nil when the graph is the
    ratings alone — a private client) → the card back's header reads
    "SKILLS · BALANCED" (app, image, A4), and the A4 sheet's top margin says
    "Rating preset: Balanced" over the third card.
  · FOCUS SUGGESTIONS READ THE BLEND: `DataManager.classBlends` (every group
    class's blend, filled with the levels — one pass over the sessions) and
    `athleteFocus(_:)` = the coach's pick, else what the athlete's "Why this
    graph" says to work on (0.5 behind the class, else their two lowest
    blended values), else — a private client — the two lowest ratings. The
    roster line, the focus picker, Home's hero, the Mac header, the progress
    report and Generate Plan's "+ skill · N athletes" chips all read it
    (`AthleteFocus.common(among:focus:)`).
  · The evidence sheet's and the level page's footers say the preset and its
    cap; the class Insights header names the preset.
  · DEBUG HOOPWISE_SHOT=ratingPreset (over the demo class).
  · SEEN on the iPad mini simulator: the page, the pick, "No athlete changes
    level" on the demo class, the switch and back (RatingPresetUITests); a
    sample card back with the header. NOT seen: a level-change row on screen
    (the demo class has none between Balanced and Evidence-led — the rows are
    covered by RatingPresetTests), the A4 margin line on paper, two devices
    following one switch, the Mac's Settings window, Chinese.
Tests: SkillBlendTests (TEST_RUNNER_HOOPWISE_RENDER_BLEND=1 writes sample
before/after pictures), TeamBalanceTests, StealAttributionTests,
SkillLevelTests, AthleteStrengthsTests, LiveGameStealUITests,
ClassInsightsTests (TEST_RUNNER_HOOPWISE_RENDER_INSIGHTS=1 writes the evidence
sheet), InsightsUITests, RatingPresetTests, RatingPresetUITests.

## The court board: the iPad / Mac live game, and fouls (6 Dec 2026, Luther)
"Game scoring screen (iPad) redesign, ergonomics first", iterated on a mockup
(claude.ai/artifact/Hf3j17nS1yYhDNz4xnxC6A) until "Build it, consider what
fouls means to our trove of data and how it could be interpreted in our
engine". REPLACES, in regular width and on the Mac with two teams on court,
the two LiveTeamPanels of rows with per-row REB / STL / BLK / TO buttons
(the TWELFTH exception's "REFINED + ON THE iPAD") and the Mac scoreboard.
The phone keeps its screen unchanged (rows, one team at a time, "Taken from?").
- Views/Coaching/LiveCourt.swift: GameScoringScheme (Tap = miss, the default ·
  Classic = tap is a basket), GameScoringSettings (device keys
  `game.scoring.scheme`, `.hold` 0.2–0.6 s default 0.3, `.haptics`,
  `.hintGames`; rebound window 5 s; foul-out 5; team-foul penalty 5),
  CourtHaptics (gated; an iPad has no motor), CourtChip, CourtFX, CourtGesture
  (pure: `outcome(scheme:moved:held:team:target:reboundOpen:)`), CourtBoard
  (@Observable, shared by both panels, the island and the overlay: card frames
  on screen per team, the drag line, target, chip drag, `rebound` token,
  per-card fx, a passing message), CourtCardStyle, CourtCard, CourtCardPhoto,
  CourtStatIsland, CourtChipIcon + WhistleGlyph (no SF whistle exists),
  CourtDragOverlay, CourtFooterLine, CourtClock.
- THE CARDS (LiveTeamPanel with `court:`): a big photo on each team's OUTER
  edge (left team leading, right team trailing — mirrored), the name (Chinese
  under), the points on the inner side, the non-zero stats as figures
  (`CourtFigures`: FG first in a game counting misses; PF orange at 4, red at
  5). The full photo (profileImageData, decoded off the main thread, cached
  as "court.<id>") — a cut-out stands on the team-colour glow, an opaque
  photo fills its space, none = initials. Card colour = the team's: white
  text on a strong colour, ink on a pale one, a WHITE team's card white with a
  dark edge, a black team's near-black with a light edge. A narrow card (an
  upright iPad, < 430 pt panel) puts the points over a two-line name; a short
  one (< 86 pt, the mini on its side) uses smaller type. Rows cap at 190 pt
  (260 on the Mac). Identifier `live.card` (rows on the phone stay
  `live.row`). Bench strip, planned subs and the opponent's score pad are the
  panel's as before.
- GESTURES (Tap = miss): TAP = a miss (the game's `tracksShots` turns on with
  the first miss logged) and "REBOUND?" opens for 5 s — the next card tapped,
  EITHER team, gets the rebound; a tap on empty space or the time running out
  = nobody (said in the footer). HOLD (the setting) = a basket at the strip's
  value — a ring traces the card while holding, a tick when it closes; a hold
  in the rebound window is a basket (a put-back). DRAG (moved > 10 pt before
  the hold closed) onto a TEAMMATE = basket + assist; onto an OPPONENT = the
  player LOST THE BALL to them: `.steal` on the opponent with the dragged
  player as counterpart (their turnover, the steal log); let go away from every card = nothing (a completed hold stays a
  basket). Classic: tap = basket, MISS sits on the island, a drag let go
  anywhere stays the basket. Any basket, steal, REB or TO closes the window;
  BLK and FOUL leave it open; Undo closes it.
- TOUCHES ARE UIKIT (`CourtTouchLayer`, an overlay on each card): SwiftUI's
  DragGesture(minimumDistance: 0) reported a finger held still on iPadOS
  ~0.75 s late (measured with a log: the first update came just before the
  release), so the hold ring never showed and every hold came out a miss.
  The hold is also decided by how long the finger was down before it moved,
  not only by the timer. Do not put the cards back on a SwiftUI gesture.
- THE ISLAND between the teams: REB · BLK · STL · TO · FOUL (MISS first in
  Classic) on one glass pill, each a tinted circle; DRAG one onto any player
  (the chip rides under the finger, the card is outlined); a tap only says
  "Drag REB onto a player". Ids `live.island`, `live.chip.<raw>`.
- THE CLOCK IS PLAY / PAUSE (`live.clock`; Space on a keyboard): paused =
  dimmed digits, amber ring, "▶ TAP TO START / PAUSED · TAP TO PLAY"; running
  = a pulsing green dot, "LIVE · TAP TO PAUSE"; a spring on each tap. Reset
  clock moved to the ⋯ menu, beside the gesture scheme. In landscape
  (screen ≥ 1000 pt) the +1/+2/+3 strip sits beside the clock, else under it.
  Team fouls under a team's name once fouls are counted (orange at 4, red
  "penalty" from 5 — a game is a period here).
- FEEDBACK (all ≤ 0.6 s; Reduce Motion = colour and fades, no scale or
  travel): basket = spring 1.045, a glow, "+2" rising; the team score springs;
  miss = a red flash and two red rings + ✕ from the touch point; assist = the
  passer glows; a stat = "+REB" / "FOUL n" in its colour with a glow; steal =
  "+STL" amber on the taker, "TO" on the loser. The hint line (first three
  games on the board, `GameScoringSettings.showsHint`) says the gestures.
- SETTINGS → Coaching → Game Scoring (`profile.gameScoring` →
  Views/Coaching/GameScoringSettingsView.swift): scheme, hold slider, haptics.
- FOULS IN THE DATA: `SessionPlayerStats.fouls` — written in the `fouls` key
  that has ALWAYS been written (as 0 since 26 Nov 2026, because older builds
  require it), so every build reads the real count; `StatType.foul`,
  `GameStatAction.Kind.foul`; `SessionGame.countsFouls` (a game with none
  recorded is never "no fouls") and `teamFouls(_:)`. A foul makes a stat line
  (they played).
- FOULS IN THE ENGINE (SkillBlend): DISCIPLINE — a facet of DEFENSE of its
  own, fewer is better, half weight (`foulShare`), only from games that
  counted fouls, a minute in timed games / a game in untimed ones. Facets
  pull on their own, so a defender who steals and fouls a lot is moved by
  both (steals at full weight outweigh). Half weight because youth fouls are
  few and noisy and a hard-working defender fouls more; nothing else reads a
  foul as skill. Evidence line "Discipline: 4.0 fouls a game · …"; the Rating
  Preset page's source and Defense lines say so.
- FOULS ON SCREEN: leaderboard PF column (only games that counted them, "—"
  otherwise, no leader mark), the session's this-session-vs-usual table (PF
  when counted), the recap's box score (TO and PF columns when the game
  counted them), the card's figures, team fouls on the scoreboard. NOT done:
  enforcing foul-out, free throws, per-quarter resets beyond a game = period.
- POLISH (6 Dec 2026, Luther's screenshots of a real 3v3: "unrefined visual
  details … it felt a bit unresponsive"). RESPONSIVENESS: each stat used to
  save the session (revision snapshot, store save, every cache reloaded)
  BEFORE the tap's animation could draw. `LiveGameWrites`
  (SessionGamesTabView.swift) batches the live game's store writes: the
  screen's copy changes at once, the store gets the latest copy 0.6 s after
  the last change, and at once when the game closes, the next game or round
  starts, the tab goes or the app leaves the front (still the field-level
  `updateSessionGame`). The feel comes first in `perform` (haptic, animation,
  then the record); haptics are prepared generators (`CourtHaptics`, woken
  on touch-down); a card sinks to 0.975 the moment a finger lands. CARDS:
  keyframes are Cubic (a Spring cut at its duration left a card ~1.5 %
  larger than its neighbours) and every card frame is minWidth 0 (the stats
  line reported itself wider than the card); the stats are one line, else
  two even lines, else one line scaled (`figures` — never clipped); on a
  narrow card the points sit beside the name, inner side, labelled PTS (on
  their own line they read as a jersey number); the white team has a
  hairline edge (was a 2.5 pt dark outline) and no haze behind its photos;
  the second name and stat labels are darker. PHOTOS are framed alike
  (`CourtPortrait`): the face (Vision, device only) at 42 % of the photo's
  height, middle 42 % from the top; a cut-out without a face found, its head
  and shoulders from the drawn figure's bounds; an opaque photo without one
  fills from the top. SCOREBOARD: the clock is one width (236 pt) whatever it
  says and overtime is an orange OT badge, digits never red (one warm
  colour); a pale team colour's score (yellow, white) is drawn in ink
  (`readableScore`); "Team fouls" shows only once that team has one. BENCH:
  the same quiet dashed edge on both sides, 66 pt, and a bench player's
  points as a badge on their photo (so the cards and the bench add up to the
  score). The hint line is whole phrases on one, two or three lines (it broke
  "Clock = / tap to play"; a too-wide first attempt pushed the screen off its
  edge). The footer line (rebound stripe, message, hint) is ONE fixed height
  (`CourtFooterLine.height`, 44 pt) even when empty — the stripe coming and
  going resized the cards (Luther, same night). The HOLD RING is one colour
  for every team (`CourtCard.holdRing`, system green, a soft glow; it was the
  team's colour and vanished on some cards). WAITING TEAMS ARE NOT DROP
  TARGETS (6 Dec 2026, Luther's recording, four teams of three): a panel
  handed another team (who is up, the next game) kept the old team's card
  frames in `CourtBoard.rows`, and a drag onto a teammate could be matched —
  in dictionary order — to a waiting player whose card had stood there:
  "Steal <a waiting player>" and a turnover instead of an assist. Now
  `CourtBoard.onCourt` (set from the teams on the court) filters `card(at:)`
  and forgets other teams, and a panel clears its old team's frames when its
  team changes. Tests: CourtBoardTests.testOnlyTeamsOnTheCourtCanBeDroppedOn,
  LiveGameLineupUITests (swap a waiting team in, drag onto a teammate = an
  assist; HOOPWISE_LIVE_TEAMS=3 now gives Yellow three players). Undo is
  smaller there.
  DEBUG HOOPWISE_LIVE_PHOTOS=1 (liveGame) gives
  the scratch players drawn portraits — cut-outs at different sizes for
  White, opaque for the other team (`DemoPortrait`). Not changed (Luther):
  the empty half below a 3v3's cards, the drag line and target ring.
  Seen on the iPad mini simulator, upright and on its side. Not seen: real
  photos framed by Vision (device only), the Mac.
- ONE COLOUR, BENCH INSIDE ITS HALF (8 Dec 2026, Luther's iPad screenshot of
  a 4v4 with six on a common bench). (1) The bench strip was an HStack of
  44 pt photos that grew past its half of the screen, so the left team's
  cards ran under the stat island and the right team's off the edge. The
  strip now measures its width and SHRINKS the photos to fit (≥ 30 pt, never
  wider than the panel); a bench photo's name is the GIVEN name for a pinyin
  name ("Chén Lín", not two "Wú"), the first word otherwise. (2) "The
  student's background … one continuous uniform color": the photo area has
  no glow or panel of its own; an opaque photo is CUT OUT on the device
  (ProfileBackgroundRemoval, kept in memory only, cache "court.cut.…") so
  the card's colour runs behind the athlete; where Vision finds nothing (and
  always on the simulator) the photo's inner edge fades into the card.
  DEBUG HOOPWISE_LIVE_COMMON=1 (liveGame, demo store with ≥ 10 athletes) =
  4v4 with the rest on a common bench.
- FROSTED GLASS + A LIGHT FROM UNDER (8 Dec 2026, Luther: the hold ring
  "should be a blurred light wrapping the button around, lighting up from
  under the button — very noticeable"; "the cards frosted glass, see-through,
  the team colour under the glass, the light from under the coloured sheet").
  A card = the hold light (green, blurred, growing with the hold, blazing once
  it closes — background) → `glassSheet` (ultra-thin material, the team colour
  at 86 % — 72 % while held, so the light shows through — a sheen from the top
  left, a shade at the foot) → photo → words, under a light gradient edge.
  The traced ring is gone. DEBUG HOOPWISE_LIVE_HOLD_DEMO=1 (liveGame) shows
  each team's second card as held.
  PHOTOS AT THEIR NATURAL WIDTH (same day: Chén's drawn hair was cut by the
  photo column): a cut-out's crop keeps the whole figure's width
  (`CourtPortrait.framed`, ≤ 1.8 × the area's shape) and `CourtCardPhoto
  (natural: true)` draws it that wide, running under the words; the words keep
  their column. Opaque photos are unchanged. Test:
  CourtPortraitTests.testACutOutKeepsItsWholeWidth. Seen on the iPad mini: the layout,
  cut-out portraits on the card colour. NOT seen: a real opaque photo cut
  out (Vision is device-only), the fade on screen.
  ON THE DEVICE THE PHOTOS CAME OUT SMALL (same night, Luther, build 258 on
  his iPad): Vision finds a face there (never on the simulator), and the
  face path zoomed out to face ÷ 0.28 — past the foot of a head-and-shoulders
  photo, so the lower half of every card was empty. A CUT-OUT is now framed
  by the figure itself: from 5 % of its height above the hair down to where it
  ends, the face (when found) only setting the middle and the limits — never
  bigger than 0.42 of the height, never smaller than 0.2 (a full-body picture
  stops at the chest). The face-only framing is left for opaque photos.
  `framed(_:aspect:face:)` takes a face so the simulator can test it:
  CourtPortraitTests.testWithAFaceFoundTheCutOutStillFillsTheHeight.
- TEAMS ARE ANIMALS (8 Dec 2026, Luther: "each team color should be
  associated to a ferocious animal that chinese would love … with a logo …
  in the same Notion style"; he left the choice to me). Models/TeamMascot.
  swift: Black Wolves 黑狼队 · White Tigers 白虎队 (the Four Symbols) ·
  Golden Lions 金狮队 (lion dance) · Red Dragons 红龙队 · Blue Sharks 蓝鲨队
  (Shanghai Sharks) · Green Pythons 绿蟒队 · Fire Phoenix 火凤队 · Purple
  Qilin 紫麒麟队 · Pink Panthers 粉豹队 · Cyan Eagles 青鹰队. DISPLAY ONLY:
  the stored team name stays the preset colour ("Red"); `GameTeam.
  localizedColorName` turns a preset name into the animal in both languages
  (every screen that showed "红队" now shows "红龙队"); a name the coach typed
  is left alone and has no animal (`GameTeam.mascot` nil). LOGOS: drawn like
  the Hub's icons (24-point grid, 1.6 stroke, round caps, the animal's Notion
  colour on a 17 % tint) as SVG path data parsed by `MascotPath`;
  `TeamMascotBadge` (`solid:` = a white tile, for the recap's coloured hero),
  `TeamMark` (badge, else the colour dot). Shown on the live scoreboard (both
  layouts, waiting teams, team tabs, Next teams chooser), Create Game's team
  header (the badge IS the colour picker) and the recap. The designs were
  iterated in tools-free SVG in the scratchpad; edit the strings in
  `TeamMascot.parts`.
  THE LOGOS ARE ARTWORK NOW (8 Dec 2026, Luther: the line logos were
  "terrible"; he generated a set with ChatGPT): Assets.xcassets/Mascots/
  mascot-<team>.png (360 px, transparent, from tools/mascots/pack — the
  1024 px masters, 128/64/32 sizes and single-colour silhouette SVGs);
  `TeamMascot.artName`; TeamMascotBadge draws the image (×1.12 for its
  built-in margin; `solid` = on a white disc). THE TIGER HAS NO ART YET
  (his credits ran out) and keeps the line glyph on a tint. The full-body
  black-ink drawings he made first are in tools/mascots/art (unused). Seen on the iPad mini (dark): scoreboard, Create Game.
  NOT seen: the recap, the phone, light mode, Chinese.
- DEBUG: HOOPWISE_SHOT=liveGame + HOOPWISE_LIVE_SCRATCH=1 shows the board on an
  iPad. Seen on the iPad mini simulator: upright and on its side, a tap = miss
  with "Rebound?", the clock started by a tap, a hold = basket ("+2" rising,
  the glow, the score). NOT seen: the full ring trace (a screenshot lags),
  the miss ripples on screen, a real cut-out photo on a card, the Mac,
  Chinese, a device. Tests: CourtBoardTests, SkillBlendTests (fouls),
  CourtBoardUITests (iPad); LiveGameStatUITests / LiveGameStealUITests skip on
  the iPad (their buttons are the phone's now).

## Shots by kind; the opponent's pad takes a lost ball (13 Dec 2026, Luther)
iPad markups on a Game Day live game: "Make it so dragging to the opposite
team gives a steal" (the opponent is a score pad, no players) and "when 1 is
selected a missed shot is a missed free throw, a missed 2 when 2 pts … a
missed 3 when 3pts … in the stats breakdown … shots attempted vs made by type".
- THE PAD IS A DROP TARGET: CourtBoard.pads (team → the pad's frame on
  screen) / `pad(at:excluding:)` / `padTarget` (orange ring while over it).
  A card dragged onto the OTHER team's pad = `CourtGesture.Outcome.lost(to:)`
  = a `.turnover` on the dragged player with `counterpartTeamId` = that team
  and no counterpart player (no steal log entry — nobody in the app took it);
  footer "<name> lost the ball to <team> · TO". A card under the finger wins
  over the pad.
- A MISS HAS A VALUE: `GameStatAction.shotValue` (set in LiveGameScoringView.
  log from the strip's selected value when nil — every miss path goes through
  it) and `SessionPlayerStats.missesByValue` ("1"/"2"/"3" → count, games
  JSON, written only when set; `misses` stays the total so older builds read
  it). `noteMissValue` writes it; Undo takes from the miss's own value.
  `SessionGame.shotsByValue(for:)` → value → ShotTally (made from the basket
  log by points — no log: points ÷ standard; misses without a value = the
  standard value). +1 IS A FREE THROW only when the game's standard basket is
  2 or 3 (`oneIsFreeThrow`); in a game played for ones it is a field goal.
  `shooting(for:)` = FIELD GOALS ONLY now (free throws left out) — FG%, PPS,
  usage, efficiency and the blend read it. `threes(for:)`, `freeThrows(for:)`,
  `anyoneShot(_:)`. The footer says "Missed 3 · name" / "Missed free throw".
- SHOWN: the court card's small row (FG, 3PT, FT once taken), the phone's
  stat line, the recap's box score (3PT / FT columns when anyone took one;
  the narrow table's extras line), the game stats sheet (GameBox columns
  `.threes` / `.freeThrows`; GameLedger.Line.threes / freeThrows). NOT on the
  leaderboard, the athlete pages or the shot chart.
Tests: CourtBoardTests (shots by kind, the pad), CourtBoardUITests,
GameDayUITests.testCoachesOnTheTeamAreInTheLineupAndTheGame (drags the coach
onto the opponent's pad).

## Quarters; the opponent's score typed in; coaches cut out (13 Dec 2026, Luther)
"Add quarters too in the pregame settings … to a set amount of points per
quarter (30 … 60, 90, 120) first to 120. Some games are time based … for the
opposing team give me the option to simply write their score if I fill this
post game … profile pictures are still inconsistently showing … background
should be removed for the coaches too … start at the bottom and end a few
pixels from the very top" (a broadcast player card as the model).
- QUARTERS: `GamePeriods` (Session.swift: mode time | points, count 4,
  minutes, points; `target`, `quarter(clock:topScore:)`, `finished`,
  `milestone`, `summary`) in `SessionGame.periods` (games JSON, written only
  when set; an unknown value reads as one game). Create Game's second chip row
  has QUARTERS (`setup.quarters`: One game · 4 quarters by time · by points,
  then minutes or points a quarter; device settings `game.periods.*`); with
  quarters the TIME chip goes, and by time the game's `durationMinutes` =
  every quarter. Game Day: GameDaySheet's Quarters row (`gameDay.quarters`) →
  `GamePlan.periods`, applied by `startTeamGamePeriod`. Next Game carries it.
  LIVE: by time the clock shows what is left of the quarter and STOPS at each
  buzzer ("End of Q1 · tap the clock for Q2"; wall-time gaps are cut at the
  buzzer), the last one rings the end alarm; by points the clock counts up and
  never runs out, a team reaching the next milestone says "Q1 to <team> · 30",
  the winning total stops the clock and says who got there first (End Game
  stays the coach's). A badge on the clock (`live.period`): "Q2", "Q2 · to 60",
  "Final" — the court clock and the phone's scoreboard.
- THE OPPONENT'S SCORE TYPED: a tap on the number on a team without players
  (the Game Day score pad) opens the number pad (`live.opponent.score` →
  `live.opponent.pad`, ✓ writes). Written by the live screen's `typeScore`:
  not credited to the floor's plus-minus, no quarter announced; on a finished
  game the winner and each team's W–L follow the new score. The pad stays
  tappable on a finished game (the rest of the screen does not).
- COACHES WITHOUT THEIR BACKGROUND: `CoachPhotoCutout` — a photo picked in the
  coach form is cut out before it is saved; 6 s after launch every
  organization coach's photo still with its background (the signed-in coach's
  profile photo stands in when their row has none) is cut out ONCE per photo
  (fingerprint remembered; a photo with no person found is not retried), the
  original kept in Application Support/PhotoOriginals (no undo screen yet),
  written by `setStaffCoachPhoto` (the photo alone). Governed by the device
  setting Remove Photo Backgrounds. Coach avatars draw on the coach's colour.
  Vision runs on devices only — the simulator changes nothing.
- FRAMING: a cut-out on the court cards and the recap starts at the card's
  FOOT and its hair ends just under the top (`CourtPortrait.headroom` 3 %); the
  face cap only shortens a full-body picture and never stretches the frame
  below the figure (a tight headshot left empty space under the shoulders).
- DEBUG HOOPWISE_LIVE_QUARTERS=points|time (liveGame).
Seen on the iPad mini: the badge "Q2 · to 60" on the court clock. NOT seen:
the buzzer stopping the clock, the milestone messages, the chips, typing the
score, any coach cut-out (device only). Tests: CourtBoardTests (quarters),
CourtPortraitTests (the tight headshot).

## A sample season on the simulator (6 Dec 2026, Luther)
"Loads with at least 10 sample students and an organization … a month of
practice with games in it … instead of having to go from 0 every time I open
the app fresh." Hoopwise/SampleSeasonDebug.swift (DEBUG). A simulator with the
marker file `~/Library/Developer/CoreSimulator/Devices/<UDID>/data/hoopwise-demo-store`
(set on the iPad mini 54392A20…, 6 Dec 2026) opens the DEMO store
(`screenshots.store`, CloudKit off — never the synced store) from a plain
launch, home screen included, skips onboarding, and keeps it after the app is
deleted (the marker lives outside the app). The older App Group marker
`screenshots.store.on` does the same per install. On such a device every
launch (after the demo prune) runs `SampleSeason.seedIfNeeded`: it fills the
organization's BLANK fields (Riverside Basketball Academy, colour, address…),
and writes once — two staff coaches (Marcus Lee head, Anna Zhou), a venue
(Riverside Court), twelve athletes with Chinese names, school grades P3–P5,
guardians, jersey numbers and eight-skill evaluations (an earlier one five
weeks back, so growth shows), a group class "U10 Development" Tue/Thu 17:00 +
Sat 10:00 with a 24-session balance each, every session of the last ~4.5 weeks
completed with attendance (a few excused / absent, charged by the real
redemption) and two timed 8-minute games each (basket log with assists, made
and missed shots, rebounds, steals, blocks, turnovers, fouls, minutes on
court, a player of the session, a star rating), and the next three weeks
scheduled. Every record has a fixed id (`5A301E00-…`): the demo prune spares
them (it deletes students with a Chinese name otherwise), staging leaves the
class's dates alone, and a second launch writes nothing. When the newest
completed sample session is more than ten days old the sample is deleted and
written again around today. Not seeded by HOOPWISE_SCREENSHOT_STORE=1 alone
(App Store screenshots keep their own data). To turn it off for a simulator,
delete the marker file.

## Game footage on a play (8 Dec 2026, Luther)
"Give me the ability to add short game footage to a play in plays — an actual
visual representation of the play beyond the schema. Being able to scrub
through, slow down and other tools to study footage is very important."
- THE CLIPS are the same `SessionClip` a private session and a media drill
  keep (a video or photo NAMED in the coach's Photos library — device id +
  iCloud Photos id — never copied, with an optional "what to look for").
  `ClipOwner.play(<plan key>)` joins `.session` / `.drill`, so the one
  `ClipsCard` and `ClipViewer` serve a play too (ids `play.clips.*`).
- STORAGE, NO SCHEMA CHANGE (Models/JournalPlays/PlayFootage.swift): JournalPlay
  has no spare field, so each play's list is ONE SDDrillMedia row with NO
  drill — `kindRaw` "playFootage", `caption` = "hoopwise-playclips:" + base64
  JSON {key, clips}. Media rows are only read through their drill, so no
  screen of this or an older build lists it; it syncs like any row. The play
  is named by `planRef.key` ("starter:<key>" / "created:<ms>", matched within
  a millisecond — `PlayFootage.sameKey`). Two devices' rows for one play are
  read together (a clip never twice) and folded into one by the next write.
  `PlayFootageStore.shared` (@Observable) holds what was last read —
  `loadPlayFootage` at launch and after every sync refresh; THE writer is
  `setPlayClips(_ key:_:)` (Managers/SwiftDataManager+PlayFootage.swift),
  which removes the row when the list is empty. Deleting a play leaves its
  row (so Undo keeps the footage); nothing prunes it.
- ON SCREEN: the play page shows GAME FOOTAGE under the step's words
  (`play.clips`, + `play.clips.add`: videos and photos from Photos, From Files
  on the Mac); a tap opens the clip viewer. A play with footage shows a film
  mark and the count on its library row (JournalPlayContents).
- STUDY TOOLS in the coaching player (CoachingVideoPlayer — every clip viewer:
  sessions, media drills, plays): ⅛× joins ¼× · ½× · 1× (`.speed.12`); LOOP A
  MOMENT — A (`.loop.start`, key A) and B (`.loop.end`, key B) mark the frame
  on screen, with both the clip repeats just that, drawn in orange on the
  scrub bar, ✕ `.loop.clear` (`ClipPlayback.loopRange`: in order, two frames
  apart); ZOOM — pinch the picture to 5×, drag to move around while zoomed
  (the drag scrubs again at 1×), double-tap = 2.5× / back; badges on the
  picture say the speed, LOOP and the zoom. The controls are one row where
  they fit, two on a phone (ViewThatFits). SOUND IS OFF when a clip opens
  (same day, Luther: "footage by default should be on mute. add an unmute
  button"): the speaker button at the picture's top right (`.mute`, key M)
  turns it on; every clip opens muted again.
- MOMENTS AND TRIM (9 Dec 2026): every clip viewer — a play's footage too —
  has named time marks and in / out points; see "Player Study — step 2".
- DEBUG (demo store): HOOPWISE_DEMO_CLIPS=1 | clear on a play page files the
  newest library videos as its footage; HOOPWISE_CLIPS_OPEN=1 opens a clips
  card's first clip by itself.
- Seen on the iPad mini simulator (its 4-second test video): the card on the
  play page, the player, ⅛×, a marked loop. NOT seen: the pinch and the pan
  (no pinch from here), a real game clip, iCloud bringing a clip to a second
  device, the phone's two-row controls, the Mac.
Tests: PlayFootageTests, MediaDrillTests (loop, zoom), PlayFootageUITests.

## Name search: tones and spaces never matter (8 Dec 2026, Luther)
"App wide, search bars should ignore the tones and spaces when searching for
Pinyin names. Example: writing qidong should still show Qí Dōng Dōng."
- THE RULE lives in Utilities/NameIndex.swift. `NameIndex.matches` also
  compares with everything but letters and digits taken out of both sides
  (`compactBlob`), so "qidong", "qi dong", "qídōng", the hanzi and the
  initials all find the athlete. `Student.matchesSearch(_:)` /
  `StaffCoach.matchesSearch(_:)` are what a screen calls;
  `SearchText.matches(text, query)` is the same rule for text that can hold a
  name (a class's name, a venue, a session title).
- NEVER search a person's name with `localizedStandardContains`, `.contains`
  on a lowercased string or a hand-rolled fold — they ignore tones at best,
  never spaces, and never find a hanzi name by its pinyin. Twelve screens did
  (the Athletes list, the athlete pickers, Add Athlete, the session's Manage
  Students, Today's athletes, transfer, the Hub's private-client picker,
  Organization, the class list); all call the rule now. Home search's
  sessions, classes and teams match in one piece too (`Item.compact`).
- Not changed: drills, plays, lexicon and phases search (not names), the
  Claude connector's lookups (already NameIndex for athletes).
Tests: SearchTextTests.

## Spotlight & Siri (12 Dec 2026, Luther)
"Index the full app, rich — typing a student's name must show their face."
- THE INDEX (Services/SpotlightIndex.swift): ON-DEVICE Core Spotlight
  (`CSSearchableIndex.default()`) — athletes (photo, Chinese name, pinyin with
  and without tones / spaces, initials, class, school grade; the level only as
  a hidden keyword — level names are coach-only), private clients (sessions
  left — a count, never money), classes (age, days, time, venue, next session),
  sessions (upcoming + the last 60 days, never one that did not happen; title
  = the derived name), teams, coaches (photo), plays (the first step drawn),
  drills (library + personal: age · block · type), the glossary, studied
  players, films and reels. BOTH organizations (the name is a keyword when
  there are two). NEVER in it: guardians' names / phones / emails / WeChat,
  prices, payments, medical notes, coach notes, session notes
  (SpotlightIndexTests checks with a store holding all of them).
- PICTURES: `SpotlightItems.photo(of:)` — a child with a drawn face in the
  app's photos OR the widgets (both seen by others) is drawn here too; no photo
  = initials (a Chinese name's last character) on the level colour, as the
  avatars. Square 180 px JPEGs, cached by what they were made from.
- FED by `SpotlightIndex.scheduleRefresh` after both cache refreshes —
  COALESCED, never restarted (a restarting debounce starved on a busy launch).
  A manifest of digests (Application Support/Spotlight/manifest.json) sends
  only what changed and deletes what is gone; bump `SpotlightIndex.version`
  when the item shape changes (forces a full re-index). Pure builders in
  `SpotlightItems`.
- THE SWITCH: Profile → Preferences → "Show in Spotlight & Siri"
  (`profile.spotlight`, UserDefaults `spotlight.enabled`, ON by default); off
  deletes everything it indexed. The footer points at Settings → Siri.
- ROUTES (Services/AppRoute.swift): ONE `AppRoute` for links, Spotlight and
  Siri — `hoopwise://athlete|client|session|class|team|coach|play|drill|
  lexicon|study|film|reel/<value>` (a play by its plan key, a glossary entry by
  `Lexicon.stableId`); the Spotlight identifier is `<host>:<value>`.
  `AppRouter.open` → MainTabView opens the page in its route sheet (a session on
  the Mac goes to the film room); a cold start waits in `AppRouter.pending`
  (PendingWidgetRoute is gone). Spotlight taps arrive through
  `onContinueUserActivity(CSSearchableItemActionType)` in SAMApp.
- SIRI / SHORTCUTS (Services/HoopwiseAppIntents.swift): entities Athlete,
  Class, Play, Drill (queries read the store, names matched like the app's
  search); intents Open Athlete / Class / Play / Drill, Next Class (says "Your
  next class is U10 Development, today at 17:00 at Riverside Court" — the one
  under way first; never a skipped one), Open Today's Session. NO NAME INSIDE A
  PHRASE: with "Open \(athlete) in Hoopwise" Spotlight lists every athlete as
  a SHORTCUT row (grey icon, no detail) IN PLACE OF the rich row with the face
  — seen on the iPad mini. The phrases are "Open an athlete in Hoopwise" and
  Siri asks which. Items are NOT associated with the entities for the same
  reason (`deleteEntityEntries` clears a first build's). ENGLISH PHRASES ONLY:
  Chinese ones need a zh-Hans AppShortcuts strings file, and a zh-Hans .lproj
  changes the language iOS runs the app in on a Chinese phone. DECIDED 12 Dec
  2026 (Luther: "Leave English only") — do not add a zh-Hans .lproj for Siri.
- DEBUG HOOPWISE_SPOTLIGHT_QUERY="wang,u10" writes what the index returns
  for each word to the app's Library/Caches/spotlight-query.txt; the log is
  subsystem hoopwise.spotlight. Typing into the simulator's Spotlight from the
  agent tool drops the first keystrokes — type twice.
- Seen on the iPad mini (demo store): an athlete found by pinyin with their
  picture, Chinese name, class and grade, the tap opening the profile; links to
  a class and a glossary entry. NOT seen: a real photo, a device, the Mac's
  Spotlight, Siri speaking (intents covered by tests), the switch on screen.
Tests: SpotlightIndexTests.

## One enrolment per athlete; attendance read from the sessions (12 Dec 2026, Luther)
Qí Dōng Dōng was present on 4 Nov; the Quick Peep said 11 attended, Attendance
History listed 3 in eleven months. Then: "why do so many students have 2 to 3
contracts … consolidate if that doesn't compromise data … keep private + group
separate … the group contract should display useful data on attendance … quickly
change an attended session into excused … overview and clarity".
- THE HISTORY BUG: AttendedSessionsListView read `bundleSessionIds` of the
  NEWEST contract (`attendedSessionDetails`, deleted) — what was CHARGED. A group
  enrolment with no balance is never charged, so it held only what the launch
  rewrite deleted in October had last written. Services/AthleteAttendance.swift
  (pure) reads the SESSION MARKS: one entry per session that started and
  happened where the athlete has a mark, or was expected and has none (only
  from their first mark on — classes before they joined are not gaps); `mark` =
  the effective mark (inferred absence shown), `totals` = attended / excused /
  absent / not marked + rate (present over recorded marks, AttendanceMath's
  rule). The profile's "Done" reads it too.
- THE DUPLICATE CONTRACTS: `ensureDefaultContractsForAllStudents` ran at every
  launch and made an "Auto-created tracking contract" (group, no balance) for an
  athlete with none — before iCloud had delivered theirs on a fresh install or
  for an athlete just synced. A copy of the iPhone store (11 Dec 2026): 229
  contracts for 183 athletes, 28 with 2–3 identical enrolments made at the same
  minutes (13 / 20 Feb, then one a device for athletes added in Nov). The sweep
  and `getOrCreateDefaultContract` are DELETED. An athlete on a class with no
  group contract shows a "Group enrollment" row on the profile
  (`athlete.groupEnrollment`) that opens the sheet to make one.
- CONSOLIDATION (Services/ContractConsolidation.swift, pure plan + the writer
  `consolidateGroupContracts`, scheduled after both refreshes, debounced 3 s,
  once in 5 min): an athlete's GROUP contracts with NO BALANCE (bundleSize 0)
  fold into one. Never private contracts (two bundles are two purchases), never
  a group balance. Survivor = earliest created, then smallest id — the same on
  every device, so two devices never delete each other's. It takes the union of
  charged ids, payments and consents, the earliest joined / handover dates,
  every distinct note, a class when it had none; written straight onto its row
  (updateContract's auto-enrol would put a child back on a class they left),
  then the others deleted, one save. Dry run on the store copy: 28 athletes, 45
  contracts folded, none holding a payment, consent or handover date.
- THE GROUP CONTRACT SHEET (AddEditContractSheet, kind .group): OVERVIEW
  (Attended · Excused · Absent · Not marked, rate, classes, last attended, the
  balance), NOT MARKED (ended, expected, no mark), ATTENDANCE (the latest 12,
  Show all) — each row the roster's own control (Excused · — · Present) writing
  through setStudentAttendanceState at once, a long-press menu, and on a balance
  "1 session used · Refund" (refundAndRemember); a row opens the session. Then
  Enrolment (joined date), the balance, documents (no statement for an enrolment
  without a balance — it would print the legacy charged list), notes, the kind.
  The old "Sessions deducted" list is not shown for group contracts.
- ATTENDANCE HISTORY (AttendedSessionsListView, rebuilt): All time by default
  (period menu `attendance.range`), the summary, a filter (`attendance.show`),
  month sections, the same editable rows (Views/Students/
  AthleteAttendanceViews.swift: AthleteAttendanceSummary / Row / Sections). The
  link on the profile shows always.
- DELETED with it: Edit Athlete's ContractEditSheet and its contract section
  (defined, never shown).
- NOT CHANGED: the Quick Peep's Contract Status card; `isSessionRedeemed` still
  reads every contract's list (legacy ids on a no-balance enrolment can still
  block a group balance from charging that session — pre-existing).
Tests: ContractConsolidationTests.

## Contracts, one way everywhere (12 Dec 2026, Luther)
"Unify the logic in the way they function seamlessly, the visual language …
see if some can reuse other views or link to them … a unified mechanism so
that one always knows how they work. Contracts data should show in a
consistent way and have a solid build behind." Found first: the Quick Peep
showed a client's GROUP balance ("11 remaining") while the profile showed
their private bundle ("3 left"); six screens each picked "the" contract their
own way (highest number, first active, first in the store); "low" was 3, 2 or
1 by screen; a private contract opened a read-only card from the Hub and an
editor from the profile.
- THE READING: Services/ContractStanding.swift (pure). `Line` = one contract
  (or a class enrolment with no contract) as every screen shows it: kind,
  `Balance` (used / total / left), `State` (running · low · usedUp · open =
  pay as you go · enrolled = no balance · closed = manual status), paid
  sessions (pay as you go), class names, the class a balance is kept to,
  last charged, `unresolvedCharges` (charged ids with no session), expiry.
  Words: `title` ("Private bundle" / "Pay as you go" / "Group sessions" /
  "Group enrollment"), `headline` ("3 sessions left", "Used up", "8 paid
  sessions", "Attendance only"), `detail` ("7 of 10 used · bought Nov 22",
  "¥300 a session", the classes; used up: "10-pack · last session Dec 11"),
  `rule` (the charging rule, once).
- ONE LOW LINE: `ContractStanding.lowRemaining` = `AttentionRules.
  bundleLowRemaining`, now 2 (was 3; the Hub said 2, the group sheet 1).
  Orange at or under it, everywhere, the widget too. The attention ALERT
  ("bundle running out", renewalRemaining 1 + a session in 7 days) is
  separate and unchanged.
- WHICH CONTRACT SPEAKS FOR AN ATHLETE: `headlineContract` = the one the
  next session uses (redemption's own order): a private bundle with
  sessions left (oldest purchase first), else a group balance with sessions
  left, else pay as you go, else the newest of the rest. Read by the
  profile's "Left" tile, the Quick Peep, Home's hero, the Athletes list
  (`contractsByStudentId` now holds it, and is cleared whenever the
  contracts change — it went stale after a sync), the add-athlete picker.
  `currentContract(for:)` (newest) still decides the athlete's FORMAT dot
  and the attention rules — do not use it to show a balance.
- ONE LIST OF PRIVATE CLIENTS: `ContractStanding.privateClients` —
  bundles running (nearest renewal first), pay as you go, bundles used up
  within 30 days of their last session. The Hub's Clients (pay as you go
  joined it), Revenue's Private clients and the Sessions tab's list read it
  through `dataManager.privateClientLines()` (Views — it reads `scoped`).
- SHARED VIEWS (Views/Students/ContractViews.swift): `BundleRing` (moved out
  of the Hub), `ContractDial` (ring with the number inside, or the kind's
  icon), `ContractLineRow`, `ContractClientRow` (photo in the ring — Revenue,
  Sessions tab), `ContractPhotoRing` (the Hub), `AthleteContractsCard` (THE
  card on the profile AND the Quick Peep — the Quick Peep's "Contract
  Status" card is gone), `ContractPage`.
- ONE PAGE PER CONTRACT: `ContractPage` opens from the profile, the Quick
  Peep, the Hub's Contract button, Revenue, search, the Sessions tab and the
  `client` route. Where it stands (dial, kind, headline, detail, Expired),
  the attendance summary, Schedule a session (private), Share statement,
  Training agreement (from the contract / blank), Edit terms; NOT MARKED and
  ATTENDANCE rows with the roster's control (AthleteAttendanceRow — "charged
  · Refund", a Bonus tag), which sessions it covers by
  `ContractStanding.covers` (a private contract: private sessions, a bundle
  from its purchase day; a group one: class sessions, a balance kept to one
  class that class's; anything charged to it always); "Used, with no session
  on record" with Refund; the charging rule as the footer. An enrolment with
  no contract opens the same page with "Add a prepaid balance". The page
  closes itself if Edit terms deletes the contract. PrivateClientDetailSheet,
  the old ContractDetailSheet and `recentlyUsedUpPrivateBundles` are DELETED.
- EDIT TERMS: AddEditContractSheet is the terms only — kind, price / bundle
  / joined date / prepaid balance, payments, travel, notes, Delete (now asks
  first and says what goes: the sessions used and the payments). Its group
  attendance, "Sessions deducted" and Documents moved to the page.
- Also: Cards.swift (950 lines, nothing used it — an old StudentCard with
  its own contract display) DELETED; the pay-as-you-go list has one
  definition (`ContractStanding.paygSessions`; the statement forwards to it);
  Spotlight says "Pay as you go" / "Private bundle · Used up".
- NOT CHANGED: the session roster still does not say in words whether a
  mark uses a session (`AttendanceMark.consequence` reaches VoiceOver only).
- DEBUG: HOOPWISE_SHOT=privateContract (+ HOOPWISE_CONTRACT=running for a
  bundle with sessions left) / contractTerms / groupContract (a scratch group
  balance on the page).
Tests: ContractStandingTests.

## Build commands — ALWAYS through ~/.claude/bin/xcb (4 Dec 2026, Luther)
The Mac has 16 GB. On 4 Dec 2026 three Claude sessions built at once: five
swift-frontend processes took ~21 GB, swap reached 9.5 GB and the Mac ran out
of memory mid-test (the work was already committed; nothing was lost). Since
then:
- `~/.claude/bin/xcb` takes xcodebuild's own arguments. ONE build at a time on
  the whole Mac (a lockf lock in ~/Library/Caches/xcb.lock — any project, any
  session; a second caller prints "another build is running … waiting" and
  waits). It waits for 20 % free memory (up to 10 min), sizes `-jobs` to the
  free memory (1–4; measured: a debug compile ~1 GB, a release build or archive one ~3.7 GB whole-module process — several archives at once is what filled the Mac), turns off the index store, and runs tests on one
  simulator with parallel testing off. Log: ~/Library/Caches/xcb.log.
  XCB_JOBS=n forces the job count.
- A user-level PreToolUse hook (~/.claude/hooks/xcodebuild-guard.sh, in
  ~/.claude/settings.json) BLOCKS a Bash command that runs xcodebuild directly
  — every session, every project. Cheap queries (-version, -list,
  -showBuildSettings, -showdestinations, -exportArchive) pass. A script that
  calls xcodebuild inside itself is not seen by the hook: write such scripts
  with xcb (the TestFlight ship script archives through it).
- Run builds in the BACKGROUND (they may wait on the lock), never two of your
  own at once, and use at most one or two subagents that build.
- iOS:  ~/.claude/bin/xcb -project Hoopwise.xcodeproj -scheme Hoopwise -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
- Everywhere else in this file that says `xcodebuild …` for a build, archive
  or test, read `~/.claude/bin/xcb …`.

## Drawn faces — steps 1–4 (8 Dec 2026, Luther)
"For kids whom I don't have permission to publish pictures": a drawn face in
place of the photo, like Notion Faces. The drawings are "Notionists" by Zoish,
CC0 1.0, from DiceBear's definition files (tools/faces/src/, licence note
there). Plan, agreed in steps: (1) converter + renderer [DONE]; (2) automatic
faces + a stored choice + child rules [DONE]; (3) a builder off Edit Athlete
[DONE]; (4) where the face replaces the photo [DONE — see PLACES]. Posts
are a separate design job (they use vault photos, not the profile photo).
- `python3 tools/faces/gen.py` (`--check`) writes Resources/DrawnFaces.json:
  per style (`notionists` = head and shoulders, `neutral` = face only) the
  layer order and every part already placed on the canvas, paths rewritten as
  absolute M / L / C / Z (arcs, quadratics, smooth curves and the one ellipse
  converted there). Masks and difference blends only ever wrap the shirt icons
  (`clothesGraphic`), which are left out; the script fails if that changes.
  Regenerate, never hand-edit. Checked against the original SVGs side by side.
- Models/Faces/DrawnFace.swift: `DrawnFace` (style + part → variant name),
  `DrawnFaceLibrary` (the resource decoded once into CGPaths), `draw(in:rect:
  framing:)` — .portrait (head and shoulders, for circles and the card),
  .face (zoomed, the builder's small-part tiles), .whole.
- CHILD RULES (reviewed on a contact sheet of every part): NEVER, not even by
  hand — beards, hand gestures, the nurse-style cap (hair 14) (`neverParts`,
  `neverVariants`; `forChild` strips them, `setDrawnFace` stores only that).
  Left out of AUTOMATIC faces only (`notAutomatic`) — the cap, the mohawk,
  the head-wrap and two headscarves (a family's choice, not chance), the
  blazers and the tie, sunglasses, grumpy / tongue-out / kissing mouths, the
  worried brows. Glasses on ~15 % of automatic faces, clear ones only.
- `automatic(seed:)` = SplitMix64 over the athlete's id: the same face on every
  device with nothing stored. `Student.drawnFace` = the coach's choice, else
  that. THE CHOICE is `MediaAssetStatus.drawnFace` in the athlete's synced
  media JSON (no schema change; older builds ignore it; written only when
  chosen). THE writer `setDrawnFace(studentId:_:)` (nil = back to automatic);
  `updateStudent` keeps the stored face, as it keeps the vault.
- BUILDER: Views/Faces/DrawnFaceBuilder.swift (page-sized sheet): preview on
  the level colour, Shuffle (`faceBuilder.shuffle`), "Use the automatic face"
  (`faceBuilder.automatic`), part chips (`faceBuilder.part.<part>`), a grid of
  every variant drawn on this face (`faceBuilder.choice.<variant>`, "None" for
  glasses). Edit Athlete's "Drawn face" row (`editStudent.drawnFace`, under the
  photo) opens it; the page stores the choice on Save (new athletes with
  their record, existing ones through setDrawnFace).
- PLACES (step 4; Luther: a switch per athlete, NOT recorded consent — most
  kids have no consent on record and going by it would have switched most
  cards at once — and "let me toggle all the places their face happen to
  appear in a special small menu"). Models/Faces/DrawnFacePlace.swift:
  cardShared (share image + A4 sheets), report, plays (court + play sheets),
  widgets, cardInApp (profile, Quick Peep), appPhotos (roster, lists, Home,
  live game, menus). Stored as raw values in `MediaAssetStatus.
  drawnFacePlaces` (nil = nowhere — every athlete keeps the photo until the
  coach turns a place on); THE writer `setDrawnFacePlaces`; updateStudent
  keeps it. Edit Athlete's Drawn face row has "Use instead of the photo ·
  Nowhere ⌄" (`editStudent.facePlaces`) → DrawnFacePlacesMenu popover
  (switches `facePlaces.<place>`, All / None; it keeps its own copy — a
  binding into a popover from a sheet did not redraw). Each place asks
  `Student.photoData(for:)` / `thumbnailData(for:)` / `showingDrawnFace(in:)`
  (the face as a CLEAR PNG, cached per face and size — `DrawnFace.
  cachedPNG`): athleteCard(for:shared:) (`shared: true` from the share sheet
  and athleteCards(forSession:/forProgram:)), ProgressReportFacts, playPerson,
  WidgetSnapshotWriter, LiveCourt, MenuAvatar, StudentAvatarView /
  StudentImageView (draw DrawnFaceView). `withStoredFace` reads the stored
  face and places over a screen's older copy. The shot-chart share card has
  no photo; posts are untouched. Simulator taps from the agent tool do not
  flip a system switch — DrawnFaceUITests does.
- DEBUG
  HOOPWISE_SHOT=drawnFaces (+ HOOPWISE_GALLERY_FULL=1): the store's athletes
  in both styles, then the real card front with the photo beside the same
  card with the face (`pngData()` = a CLEAR PNG, read as a cut-out, level
  colour behind). HOOPWISE_SHOT=faceBuilder opens the builder.
- Seen on the iPad mini simulator: both styles, the face on the card, the
  builder (hair, mouth tiles), Edit Athlete's row → builder → Done → "Chosen
  by you". NOT seen: saving an athlete with a chosen face on screen (the
  writer is tested), the phone, the Mac, Chinese, the dark-mode builder (the
  gallery draws sheets light). The face-only style has no head outline —
  features on the coloured circle, emoji-like.
Tests: DrawnFaceTests, DrawnFaceUITests (iPad mini).

## One data pool: the game ledger, advanced stats, all data on a page (8 Dec 2026, Luther)
From a table of what each stat tells a coach: "start with the audit of what is
being used where … I want every data collected in game, evaluation by coach
and by the guide exposed … consolidate the app's data pool … offensive versus
defensive rebound is great, add that interpretation from the misses". Free
throws (TS%, FT rate) and the TYPE of a steal are NOT recorded — his call.
The plain-language report: claude.ai/artifact/Bg3h8LWnHt4YjouGopMbtX ("HoopWise
Data Map"); the record for code is this section.
- THE GAME LEDGER (Services/GameLedger.swift, pure): ONE reading of a played
  game — a `GameLedger.Line` per player per game with everything the live
  screen recorded and their team's totals. "Not recorded" stays NIL, never 0:
  shots only in a game that counts misses, turnovers / fouls only where one
  was recorded, minutes only where the clock ran, a rebound's kind only where
  the history holds a miss. `lines(sessions:)`, `lines(of:in:)`,
  `recent(_:)` (the graph's window: 8 weeks, or the latest 10). READERS MOVED
  ONTO IT: SkillBlend.gather, GameLeaderboard.rows, SessionGameSummary. NOT
  moved (they still walk the sessions themselves, same counting rules):
  GameStatsReport (profile / card / posts / report per-game numbers),
  AthleteStrengths, SkillEvidence (Quick Peep's scoring rank), GameChemistry,
  GameImpact, GameRecapFacts, the plan engine's signals. New game readers
  use the ledger.
- OFFENSIVE / DEFENSIVE REBOUNDS are DERIVED, nothing new is tapped or stored:
  `SessionGame.reboundKinds` walks the game's history (`events`, kept since
  6 Dec) in order — a rebound belongs to the latest missed shot before it;
  the rebounder's team missed = offensive, the other team = defensive. A
  basket, turnover, steal or another rebound closes the miss; a block or foul
  leaves it open; a rebound with no open miss has NO kind (it stays a
  rebound). Editing the history changes the kind. A game with no miss in its
  history cannot tell (nil) — makes-only games and everything before 6 Dec.
- ADVANCED STATS (Services/AdvancedStats.swift, pure): `numbers(lines)` →
  points per shot (baskets × 2 ÷ shots), usage share ((shots + TO) ÷ the
  team's, beside an EVEN share = their minutes over the team's
  player-minutes, else 1 ÷ players), shot share − point share, AST/TO,
  TO rate, pass-first (AST ÷ shots), stocks a minute (a game without a
  clock), stocks ÷ fouls, fouls projected over a full game, rebounds and
  OREB / DREB, EFF a game and a minute (games that count misses), plus-minus
  a timed game, baskets off a pass, turnovers that were steals, consistency
  (baskets a game: variance ÷ mean, ≥ 8 games), fatigue (their long games
  against their short ones, split at their own median minutes). EVERY NUMBER
  HAS A FLOOR (10 shots, 10 plays, 10 timed minutes, 5 games, 20 team plays)
  and under it the row says what is missing. `rows(_:classAverage:chinese:)`
  = value, the class's (≥ 4 athletes with it), what it stands on, and — past
  the table's lines (PPS < 0.9 / > 1.1, AST/TO < 1, TO rate > 20 %, stocks ÷
  fouls < 1, 4+ projected fouls, usage 1.4× / 0.6× an even share …) — what
  to do, in neutral words. `stealPairs` = who took the ball from whom.
  TO RATE HERE IS TO ÷ (SHOTS + ASSISTS + TO) — his table said TO ÷ (shots +
  TO); assists are in so a passer is not marked down for passing, and it is
  the same number the graph reads.
- WHAT THE SKILL GRAPH TAKES FROM IT (SkillBlend). REVISED 9 Dec 2026 after
  Luther reasoned it through ("shouldn't Game IQ be linked to AST / TO, stocks
  / fouls … Footwork and athleticism should be mainly derived from the coach's
  eval and added to that in smaller quantity, def and off rebounds" → "build
  it that way"):
  · TURNOVERS PER PLAY: in a game that counts both turnovers and shots, ball
    security is TO ÷ (shots + assists + TO) (`Basis.perPlay`, ≥ 10 plays), so
    the player who has the ball most is not marked down for having it; games
    that count turnovers but not shots keep a minute / a game. Half weight
    each to Ball handling and Passing.
  · GAME IQ FROM GAMES (it had no game number): DECISIONS = assists ÷
    (assists + turnovers) over games that counted turnovers
    (`Measure.decisionShare`), and DEFENSIVE JUDGEMENT = stocks ÷ (stocks +
    fouls) over games that counted fouls (`.gambleShare`) — shares, so no
    dividing by zero; ≥ 10 events each (`minimumJudgements`); half weight
    each (`judgementShare`). The same events asked how well judged, not how
    many. Accepted cost: an assist now touches Passing, Playmaking and Game
    IQ, so the level leans a little toward passers; and the decisions ratio
    only sees passing decisions (a pure scorer reads low).
  · REBOUNDS: EVERY rebound, offensive or defensive, speaks for Defense in
    full (its facet, as before 8 Dec) and for Footwork & athleticism at a
    QUARTER (`reboundFootworkShare`) — about 0.4 of a rating point at most
    over ten games. The 8 Dec rule (known offensive rebounds leave Defense
    for Footwork at half weight) lasted one build (260/261) and is gone:
    the KIND of a rebound is a number to read, not a different skill.
  Levels, card graphs, team balance, Insights follow by themselves (they read
  the blend). The Rating Preset page's words (`sources`, `feeds`) say all
  three. NOT fed, on purpose: plus-minus, usage, points per shot, EFF,
  consistency, fatigue.
- ON SCREEN (Views/Components/AthleteDataViews.swift): "All data"
  (`athlete.allData`) on the Why this graph card → AthleteDataSheet
  (`athleteData.sheet`): Recent form | All games (`athleteData.scope`), game
  numbers a game (tiles, OREB / DREB once a game can tell), ADVANCED (a row a
  number, the one accent on a number past its line, tap = formula and what
  it shows; `athleteData.metric.<raw>`), who took the ball, the coach's
  evaluation (ratings, change, date, focus), WHAT SPEAKS FOR THE GRAPH by
  source — games / tracked drills / the Guide — with the skills each counts
  for, and THE GRAPH (You · Data · Weight · Graph · Class + what feeds each
  skill). "Advanced stats" (`insights.advanced`) on the class Insights card →
  ClassDataSheet (`classData.sheet`): athletes × PPS, USG, AST/TO, TO%,
  PASS, STK, STK/PF, OREB, DREB, EFF, +/−; tap a column to sort
  (`classData.sort.<raw>`), an athlete for their page; class average row.
  NOT changed: the leaderboard, recap and box score still show REB as one
  number (another session was redesigning those files that night).
- DEBUG HOOPWISE_SHOT=athleteData | classData (demo store, the insights demo
  class; its games have no history, so no rebound kinds or shot numbers).
- Seen on the iPhone simulator (dark): the athlete page top to bottom on the
  demo class. NOT seen: a game with a real history (OREB / DREB, PPS, usage
  on screen — covered by tests), the class table on an iPad, the Mac, Chinese.
Tests: GameLedgerTests.

## Player badges: seven animals, one a player (8 Dec 2026, Luther)
"A small in app badge for each player — shooter, passer, rebounder, playmaker,
point guard (can handle the ball) … when splitting teams, I want each team to
have one of those … assigning an animal to each archetype to keep it fun, but
also let the psychology of each animal correspond to the archetype." He sent a
sheet of 24 ink animals: "pick the animals from here, and go ahead and use
these".
- THE SEVEN (Models/PlayerArchetype.swift, `PlayerArchetype`): Point guard =
  Seal 海豹 (keeps the ball balanced) · Shooter = Hummingbird 蜂鸟 (holds
  still, hits a tiny target) · Playmaker = Orca 虎鲸 (hunts as a team, sets
  others up; PASSER AND PLAYMAKER ARE ONE BADGE) · Finisher = Ram 公羊
  (charges in, not shy of contact) · Rebounder = Gorilla 大猩猩 · Defender =
  Bear 熊 · All-rounder = Octopus 章鱼. None repeats a team mascot. All
  positive: players may see them (unlike level names). NOT the llama on the
  sheet: 草泥马 is a rude pun in Chinese.
- THE ART IS CUT FROM HIS SHEET (a screenshot, ~200 px an animal): Assets.
  xcassets/Badges/badge-<animal>.imageset, black ink with the darkness as
  alpha, template images (`ArchetypeBadge` draws them near-black on a white
  disc). I DO NOT KNOW THE SHEET'S SOURCE OR LICENCE — it looks like a
  published illustration pack. The standing rule is "no bundled third-party
  images" (App Review 4.1(a), 29 Oct 2026); he chose to use these for
  TestFlight. DECIDED 8 Dec 2026 (Luther, asked whether he has a licence:
  "not sure yet, we'll change that when ready to publish this one for
  review"): the art is a PLACEHOLDER — BEFORE ANY APP STORE SUBMISSION the
  seven PNGs are replaced (his own art, or the pack once its licence is
  confirmed). Whoever prepares a review build raises this first. Swapping
  art = replacing the seven PNGs; nothing else changes.
- HOW A PLAYER GETS ONE (`PlayerBadges.automatic`, pure): the trait furthest
  above THEIR OWN average of the blended skills (so a weaker player has one
  too): Ball handling → Seal, Shooting → Hummingbird, the mean of Passing /
  Playmaking / Game IQ → Orca, Finishing → Ram, Defense → Bear; REBOUNDER is
  not a skill — their rebounds standing ≥ 0.75 class spreads above the class
  (the blend's own rebound signal) with that distance as its edge. Widest
  edge wins; under 0.5 of a rating point = Octopus. Fewer than four skills
  with a value = no badge. THE COACH'S PICK WINS: `SkillsEvaluation.badge`
  (raw value, in the synced skills JSON, written only when set — no schema
  change); writer `setAthleteBadge(_:for:)` (nil = back to automatic).
  `DataManager.badges` is rebuilt with the levels (rebuildSkillTiers) from
  each athlete's comparison class, published only when one changes.
  NO HYSTERESIS: an automatic badge follows the data (nothing is stored to
  hold it); a pick pins it.
- SPLITTING TEAMS (TeamBalance): `badgeCost` — per badge, how far the fullest
  team is from the emptiest beyond what the count makes unavoidable (three
  point guards over two teams is 2 + 1, no cost), weighted point guard 1.0,
  shooter and rebounder 0.6, playmaker / defender / finisher 0.3, all-rounder
  0 — added to `cost` at `badgeWeight` 0.2 (two point guards on one team costs
  what ~0.7 of a rating point of team strength does). `balanced(… badges:)`;
  Create Game passes `dataManager.badges`. The verdict gains an orange line
  when a team has none of point guard / shooter / rebounder while another has
  two or more (`setup.balance.badges`, `PlayerBadges.gaps`).
- ON SCREEN: the badge on the corner of each player's photo on Create Game
  (`setup.badge.<raw>`); a pill beside the level mark on the profile and the
  Quick Peep (`athlete.badge`: "Octopus · All-rounder") → PlayerBadgeSheet
  (`badge.sheet`: the animal, why, "Automatic: …" or "Picked by you", the
  seven to pick `badge.pick.<raw>`, Back to automatic `badge.automatic`).
  NOT on the live game cards, the roster or the Mac athlete header (another
  session was in the live-game files that night), and not on the player card.
- DEBUG HOOPWISE_SHOT=playerBadge (demo store).
- Seen on the iPhone simulator: the pill on the profile and the badge sheet.
  NOT seen: badges on Create Game's photos (the demo roster came up empty and
  the page would not scroll from here), a pick being made, the iPad, the Mac,
  Chinese.
Tests: PlayerArchetypeTests.

## Two organizations (11 Dec 2026, Luther)
"I am soon going to be working for two organizations at the same time …
only the drills library and plays should be shared." Plan and record:
ORGANIZATIONS.md (read it before touching this). Built phases 1–6 on the
night of 11 Dec 2026; SHIPPING (phase 7) WAITS FOR LUTHER — see below.
- THE FIVE RULES. (1) No migration: an EMPTY `organizationId` = the HOME
  organization (today's identity row, `OrganizationStore.recordId`); home is
  ALWAYS stored as nil. (2) The switch only hides: `dataManager.scoped`
  (`OrganizationProjection`) is for SCREENS; every writer, background job,
  the reconciler, redemption, census and export read the complete lists — a
  lint test (OrganizationScopeTests) fails if a file under Managers/ or
  Services/ reads `scoped`. (3) `setOrganization(_:of:)` is THE writer of
  the field; whole-record saves (updateStudent/Program/Team/Location/
  StaffCoach, SDSessionEvent.apply) never write it. (4) Nothing hidden
  without a way back: Both shows everything, an unknown id reads as home, an
  organization is deleted only when empty. (5) No record for the second
  organization until every device runs a build that knows the field.
- SCHEMA CHANGE (approved 11 Dec 2026): `organizationId: UUID?` on SDStudent,
  SDProgram, SDTeam, SDLocation, SDSessionEvent (ONE-OFFS only — a class's
  or team's session follows it). SDStaffCoach already had one (all nil in his
  data). IN CLOUDKIT PRODUCTION since 11 Dec 2026: HOOPWISE_INIT_CLOUDKIT_
  SCHEMA=1 ran on the Mac ("initialized in Development — 27 record types"),
  Luther deployed Development → Production, and TestFlight 3.0 (280) iOS /
  (281) Mac carry the field. The second organization waits until all three
  of his devices run that build or later.
- ORGANIZATIONS THEMSELVES: drill-less SDDrillMedia rows of the identity kind
  (no new record type); `OrganizationStore.organizations` (home first),
  `identity(for:)`, `logo(for:)`, `printing(for:) { }` (TaskLocal);
  `identity` / `logo` = the one being printed for, else home;
  `homeIdentity` for the RATING PRESET, which is ONE for both (Luther).
- `OrganizationScope` precedence: athlete / class / team / venue / coach
  carry their own; session → class → team → own field → home; contract →
  class → athlete; phase → class; reminder → session → tagged athletes →
  class → both. The coach's own staff row is in every organization.
- `OrganizationSelection` (.all / .only) is a DEVICE setting
  (`organization.selection`), starts on .all. With one organization nothing
  shows (no switch, no tags, no pickers) — the app looks as before.
- SCREENS: OrganizationSwitcher on Sessions, Athletes, Home, the Hub, Staff &
  venues and the Mac sidebar; Settings → Coaching → Organizations
  (OrganizationsSettingsView). Lists read `scoped`; pickers INSIDE a class,
  session or team follow that record's organization (a class roster picker
  also keeps anyone already on it). Creation: new athlete, class, team,
  venue, coach and one-off take `organizationForNewRecords` (the one shown;
  nil with Both + several = the form asks — OrganizationPickerRow); a private
  client's own class is made in the client's organization (SessionCreation).
  MOVE: athlete form, class page ⋯ (with its athletes in no other class
  there), team page ⋯ — OrganizationMoveSheet says what moves first.
- OUTPUTS: cards, progress report, game stats sheet, game sheet, posters,
  team posters, shot-chart cards, play sheets, Guide sheets and the Parent
  Guide print the SUBJECT'S organization's name (`ProgramGuideStore.
  academyName(for:)`) and logo (`.environment(\.academyOrganization, id)` —
  AcademyLogo reads it). Revenue counts per organization
  (`coachRevenue(in:organization:)`). Notifications, Live Activities,
  widgets, Apple Calendar and attention ALWAYS cover both. Class list
  import/export and the .hoopwise bundle (export and import) work on ONE
  organization — with Both shown they ask to choose first. The connector:
  lists name the organization (`organization` filter), create_athlete /
  create_session take `organization` (refused when it cannot be derived),
  roster tools refuse an athlete of another organization.
- CENSUS: OrganizationIntegrity (report only) rides HOOPWISE_ORPHAN_CENSUS.
- REHEARSED on a copy of the iPhone's Production store (11 Dec 2026): 27
  tables identical column by column, 5 new empty columns, 32 photo files
  identical. Backup: ~/HoopwiseBackups/2026-12-11-before-organizations
  (read-only) + its census file. OrganizationRehearsalTests reruns it with
  TEST_RUNNER_HOOPWISE_ORG_REHEARSAL=<folder holding a COPY>.
Tests: OrganizationFieldTests, OrganizationScopeTests,
OrganizationRehearsalTests, SessionRoundTripTests.

## Player Study — step 1 (9 Dec 2026, Luther)
"As I'm watching NBA games and really appreciate a player, I had an idea to
break down favourite players and learn the way they move, shoot, attack the
basket … in the hub a new card that opens player study. It's a repository of a
player's series of clips by aspects of the game: his jump shot, footwork etc.
media centred but also with room to write down observations about the
particular clip and the category." Direction agreed in four steps; "go ahead
with step 1". Written in a cloud session with no Xcode, then BUILT, RUN AND
LOOKED AT ON THE MAC the same day (see "BUILT AND SEEN" at the end of this
section).
- WHAT IT IS: a STUDIED PLAYER is somebody the coach watches, never a Student
  or Player record. Player → ASPECTS ("Jump shot", "Footwork") → CLIPS + CUES.
  Notes at three levels: a clip's "what to look for" (the shared
  `SessionClip.note`), an aspect's CUES (one short line each — the observation
  about the category), the player's SIGNATURE line (what makes their game
  theirs). An aspect may name one of the eight skills (`StudyAspect.skill` =
  a DrillAttribute raw value; shown as a chip, read by nothing else yet).
- STORAGE, NO SCHEMA CHANGE (Models/PlayerStudy.swift; the PlayFootage /
  organization idiom): ONE SDDrillMedia row a studied player with NO drill —
  `kindRaw` "playerStudy", the row's id = the player's, the player as JSON in
  `caption` ("hoopwise-study:" + base64, sorted keys, tolerant decoders) and
  the portrait, a JPEG ≤ 480 px and ≤ 120 KB (`PlayerStudy.preparedPortrait`),
  in `remoteURL` ("hoopwise-studyface:" + base64). Media rows are only read
  through their drill, so no screen of this or an older build lists it.
  `PlayerStudyStore.shared` (@Observable: players by name, portraits, decoded
  images) is filled by `loadPlayerStudy` at launch and after every sync
  refresh (both refresh paths, beside loadPlayFootage). WRITERS
  (Managers/SwiftDataManager+PlayerStudy.swift): `addStudyPlayer(_:portrait:)`,
  `setStudyPlayer(_ id:_ change:)` — THE writer: edits the STORED record, keeps
  the id, folds two rows of one player (two devices before syncing) into the
  newest —, `setStudyPortrait`, `deleteStudyPlayer` (the footage stays in
  Photos), `setStudyClips(player:aspect:_:)` through it.
- CLIPS ARE THE SHARED ONES: `ClipOwner.study(player:aspect:)` (ids
  `study.clips.*`), so the one ClipsCard, ClipViewer and coaching player
  (scrub, frame step, ⅛×–1×, A/B loop, zoom, muted) serve an aspect; the
  footage is NAMED in Photos, never copied. The viewer's "Save as a media
  drill…" is offered from a study clip too (`canSaveAsDrill`: session, study)
  — how studied footage reaches a session's plan today.
- ON SCREEN (Views/Hub/PlayerStudyViews.swift): Hub → TRAINING → "Player
  Study" 球员研究, a full-width row under Guide (`hub.study`; glyph
  `HubGlyph.Kind.study` — a player in a viewfinder, the pack's grey; "N
  players · M clips", up to five portraits at its right when wide).
  PlayerStudyScreen: cards (`study.row`: portrait or initials, name, detail,
  counts, aspect names), + `study.new` (empty state `study.new.empty`).
  StudyPlayerPage: header (`study.header`; the signature, or
  `study.signature.add`), one section an aspect (`study.aspect`: name, skill
  chip, ⋯ `study.aspect.more` = Name and skill… / Move up / Move down /
  Delete, then the ClipsCard and the cues card `study.cues` — each cue edited
  where it stands `study.cue`, emptied = removed, a new one from the last
  line `study.cue.add`, Return adds and keeps the line open), the add-aspect
  card (`study.aspect.add`: starter chips `study.aspect.suggestion` for the
  starters the player lacks, "Other…" `study.aspect.new`), ⋯
  `study.player.more` = Edit / Delete (both deletes confirm).
  StudyPlayerForm (`study.form.name` / `.detail` / `.signature` / `.photo` /
  `.save`; a NEW player ticks starter aspects `study.form.starter`, Jump shot
  · Footwork · Finishing preselected — the three he named), StudyAspectForm
  (`study.aspectForm.name` / `.skill` / `.save`). STARTERS
  (`PlayerStudy.starters`): Jump shot, Footwork, Finishing, Handle, Passing,
  Playmaking, Off-ball movement, Defense, Pace & deception — stored in the
  app language at the moment they are added; an aspect is never there twice
  (either language for a starter). Bilingual.
- DEBUG: HOOPWISE_SHOT=playerStudy; HOOPWISE_STUDY_DEMO=1 | bare | clear (demo
  store only) files "Demo Guard" with two aspects, cues and the newest three
  library videos. =bare files it with NO clips and never asks Photos — the one
  to use on the Mac, where a demo copy shares the real Photos library.
- NOT BUILT (the agreed later steps; (2) MOMENTS and TRIM are written — the
  next section): (3) the ASPECT LENS —
  one aspect across every studied player — and showing studied footage where
  an athlete works on that skill; (4) two clips SIDE BY SIDE (a studied
  player beside one of the coach's own athletes). Also not built: a Photos
  album a studied player, Home search over studied players, a UI test, the
  Claude connector.
- FOUND BY A READ-THROUGH OF THE CODE (same day, before the build), fixed in
  their own commit: (1) ON THE MAC PLAYER STUDY COULD NOT BE REACHED — the
  film room never shows the Hub page (the sidebar's fourth item is Revenue,
  FilmRoomShell.page), so `hub.study` did not exist there. It is a sidebar
  place now: `FilmRoomPlace.study` (raw 10, `filmRoom.place.10`, LIBRARY,
  after Guide; no ⌘ number) and Go ▸ Player Study. (2) `refreshAllCaches()`
  — the refresh the iCloud import observer and Reload Data run — never read
  the drill-less media rows: a studied player (and, since 4 and 8 Dec, the
  organization and a play's footage) changed on another device showed only
  after some local write. It calls loadOrganization / loadPlayFootage /
  loadPlayerStudy now, like the synchronous refresh.
- BUILT AND SEEN (9 Dec 2026, on the Mac): it compiled first time, iOS
  simulator and Mac Catalyst — the compiler changed nothing. Changed after
  looking: the cue card's "+" sat a line above "Add a cue" (the row is centred
  now), and the =bare demo mode. SEEN on the iPad mini simulator: the Hub row
  and glyph, the list (empty and with a player), Hub → list → player page, a
  starter aspect added from its chip, a cue added (Return keeps the line open)
  and one edited in place, a photo added from the Photos picker, clips
  opening in the viewer. iPhone 17 Pro: the player page, English and Chinese.
  Mac demo copy (=bare): the Hub row, the empty list, the player page — as
  popups of the gallery, in the light room — and the SIDEBAR PLACE (Library ▸
  Player Study, opened with HOOPWISE_FILM_PLACE=10: selected row, the empty
  page, + at the top right). The Go menu item and the refresh from another
  device were not seen. NOT SEEN: the player form (a new
  player, a portrait), the "Other…" aspect form, moving and deleting an
  aspect, deleting a player, the Hub row's portraits with real photos, a
  device, the Mac's clip viewer.
Tests: PlayerStudyTests (15: record, portrait, starters, aspects, cues, the
writers, two rows folded, moments through the clip writer) — all pass on the
simulator, the portrait and store tests included.

## Player Study — step 2: moments and trim (9 Dec 2026, Luther)
"go ahead with step 2". A studied clip is often a long screen recording of a
game, and the thing worth studying is a few seconds inside it. Written in a
cloud session with no Mac (only the Foundation-only models were compiled, on a
Linux toolchain), then BUILT, RUN AND LOOKED AT ON THE MAC the same day — see
"BUILT AND SEEN" at the end of this section.
- A MOMENT (`ClipMoment`: id, name, time, optional `end`, optional note) is a
  named time mark inside a clip: "0:07 — plants the outside foot". One with
  an END is a STRETCH: opening it repeats just that, through the coaching
  player's own A/B loop (`ClipPlayback.repeatStretch` sets loopStart/loopEnd
  — no second loop; ✕ clears it like any marked loop). A single frame stops
  the clip on that frame (`jump(to:)`).
- A TRIM (`ClipTrim`: start, end) is an in and an out point. The clip opens
  on the in point, repeats just that part, every seek / frame step / scrub
  stays inside it and the scrub bar's width IS that part. The footage in
  Photos is never edited or copied — two times are stored.
- EVERY TIME IS IN SECONDS FROM THE START OF THE WHOLE CLIP, never of the
  trimmed part, on screen too (trimmed to 0:42–0:55 the label reads "0:49.3 /
  0:55.0" and a scissors badge on the picture says "0:42.0–0:55.0"). So a
  moment keeps its place and its label whatever the trim does, and a moment
  OUTSIDE a new trim is KEPT: its chip is dimmed, says "Outside the trimmed
  part", and opening it shows the whole clip for now (`showsWhole`, view
  state, nothing stored) with "Showing the whole clip · Back to the trimmed
  part" to return.
- WHERE THEY ARE KEPT — ON THE SHARED `SessionClip` (`moments: [ClipMoment]?`,
  `trim: ClipTrim?`; optional keys written only when set, a clip without them
  encodes byte for byte as before; no schema change), NOT study-only. Chosen
  because the viewer is one for every owner and a play's game footage wants
  moments as much as a studied player's: a private session's clips, a media
  drill's, a play's footage and a studied player's all get both from the same
  bar. THE COST, accepted (the precedent of `ratingPreset`, shots and
  hand-offs): AN OLDER BUILD THAT REWRITES A CLIP LIST DROPS THE KEYS IT DOES
  NOT KNOW — on a private SESSION that is any save of its plan from a device
  still on an older build, on a play or a media drill an edit of its clips
  there. Player Study itself first ships in the same build, so studied clips
  are exposed only if a build with step 1 alone ever ships. Update every
  device before marking moments on session, play or drill clips.
  `SessionClip.init(from:)` (in an extension, so the memberwise initializer
  stays) reads `id` / `media` / `note` as always and the two new keys
  tolerantly: a moments list or a trim this build cannot read is none, never
  a clip list that fails to load; `ClipMoment` decodes tolerantly.
- THE ARITHMETIC IS PURE (Models/ClipMoments.swift): `ClipTime` (clamped,
  label, loopRange — `ClipPlayback`'s statics of those names now forward to
  it), `ClipMoments.trim` (in order, inside the clip, at least TWO FRAMES;
  nil when unusable or when it is the whole clip within half a frame),
  `window` (a usable trim, else the whole clip — a trim the clip cannot
  honour shows everything), `settingStart` / `settingEnd` (an in point past
  the out point puts the out point back at the clip's end, and the reverse;
  one that would leave less than two frames changes NOTHING), `share` /
  `time(atShare:)` (the scrub bar), `moment(...)` (name required and trimmed,
  time clamped into the clip, an end kept only when two frames later),
  `sorted` / `setting` / `removing`, `isInside`, `loop(of:)`, `label`,
  `current(at:)` (the stretch the picture is in, else a single frame within a
  frame and a half), `summary`. `SessionClips.setting(_:onClip:in:)`,
  `removing(moment:fromClip:in:)`, `setting(trim:onClip:in:)`, `momentCount`.
- WRITES go through the existing writers only: `setClips(of:)` → for a study
  clip `setStudyClips` → `setStudyPlayer` (the STORED record is edited). No
  new writer, no whole-record save from a view's copy.
- ON SCREEN (Views/Coaching/ClipMomentsViews.swift), in the clip viewer under
  a VIDEO's player (`ClipStudyBar`, `<owner>.moments`; a photo has neither;
  read-only viewers show it only when the clip has moments): the SCISSORS
  (`<owner>.player.trim`, orange while trimmed, label "Trim" / "Trim
  (trimmed)") — a menu: Start the clip here `.trim.start`, End the clip here
  `.trim.end`, Trim to the marked loop (A–B) `.trim.loop` (with a loop
  marked), then when trimmed Show the whole clip for now / Back to the
  trimmed part `.trim.whole` and Remove the trim (whole clip) `.trim.clear`;
  "Moment" (`<owner>.moment.add`, key K) marks the frame on screen — with A
  and B marked, the stretch between them — and opens `ClipMomentForm`
  (`<owner>.momentForm.name` / `.note` / `.place` / `.moveHere` / `.useLoop`
  / `.singleFrame` / `.save` / `.delete`; a name is required; Return in the
  name saves); the clip's moments as chips in the clip's order
  (`<owner>.moment`: ⟳ for a stretch, its time, its name; selected = the one
  the picture is on, else the one last opened; hold / right-click = Edit… /
  Delete); under them the shown moment's place, name and NOTE
  (`<owner>.moment.detail`, `.moment.note`) with a pencil (`.moment.edit`).
  A clip with moments ALWAYS keeps that line's room ("Tap a moment to go to
  it." until one is shown).
  Rename, re-note, move to the frame on screen, take the marked loop, keep
  only the first frame and delete (asks) are all in that form. The scrub bar
  ticks every moment in the part that plays (`ClipScrubBar(window:ticks:)`).
  `CoachingVideoPlayer(asset:identifier:playback:trim:marks:)` — `playback`
  is the VIEWER'S own `ClipPlayback` (one for all its clips), so the bar
  reads the frame on screen and sends the picture to a moment. The bar itself never reads the playhead (it
  would redraw thirty times a second); the chips and the line under them do.
- ON THE PAGES: a clip's thumbnail in every clips card carries a badge at its
  bottom left (scissors when trimmed, a bookmark and the moments' count) and,
  under its note, the moments' names ("0:07.0 Plants the outside foot ·
  0:12.0 Release", three then "+N"); a studied player's counts add "· N
  moments". "Save as a media drill…" takes the clip's moments and trim along.
- DEBUG: HOOPWISE_STUDY_DEMO=1 now gives the demo player's first clip two
  moments ("Feet set" at 1.0 s; "Release" 2.0–3.0 s, a stretch), =trim also
  trims it to 0.5–3.5 s, =clear removes the player (clear first when the
  step 1 demo player is still in the demo store); HOOPWISE_STUDY_OPEN=1 with
  HOOPWISE_SHOT=playerStudy shows that player's page (`PlayerStudyDemoPage`)
  so HOOPWISE_CLIPS_OPEN=1 opens its first clip in the viewer.
- ONE PLAYBACK A VIEWER, AND WHAT THAT NEEDED (found by a read-through the
  same day, fixed before any build): before step 2 each clip's player made
  its own playback, which died between clips; now one serves the viewer, so
  (1) `load` sets the sound OFF again — every clip opens silent, the next
  one in the same viewer too (the speed is kept on purpose); (2) `stop()`
  clears the clip's length, place, trim and loop marks, so nothing is worked
  out from the last clip while the next one loads; (3) a `generation`
  counter makes a load that was overtaken (its view went, the next clip
  started) give up after reading the footage instead of installing an item
  and playing unseen; (4) the viewer's `show(_:)` takes the picture down
  before it changes clip, so the old player is never handed the next clip's
  trim. A READ-ONLY viewer (a clip opened from a plan row) shows the bar
  when the clip has moments OR a trim, with "This clip is trimmed · Show
  the whole clip" (`<owner>.player.trim.whole`) and the way back.
- NOT BUILT: dragging the trim's ends on the scrub bar (the in and out points
  are set from the frame on screen), a moment's time typed by hand, moments on
  a photo, the connector.
- BUILT AND SEEN (9 Dec 2026, on the Mac). It compiled first time, iOS
  simulator and Mac Catalyst, no new warning: the compiler changed nothing,
  and `ClipPlayback` (load with a trim, setTrim, seek clamped into the
  window, the two observers on a trimmed clip) behaved as written.
  CHANGED AFTER LOOKING: (1) the line under the chips came and went as the
  clip played through a moment, and the picture and every control above it
  jumped each time — a clip with moments keeps the line's room; (2) "Trim to
  the marked loop" clears the A/B marks (the part repeats by itself);
  (3) PlayerStudyMomentsUITests' FIRST pass ran on a demo player left trimmed
  by hand — the first launch of a UI test run came up without its
  environment, so "clear" never ran: it clears in a loop until the page says
  "No demo player", asserts the clip starts untrimmed, and checks the label
  reads whole-clip time after "Start the clip here".
  SEEN on the iPad mini simulator (a silent 4-second clip with a frame counter
  on the picture, so every frame could be read): the bar (scissors, Moment,
  chips), none on a photo; a single frame stops on frame 30 at 1.000; a
  stretch repeats with LOOP and ✕; a moment marked on the frame on screen and,
  with A and B, as a stretch; the form (new: keyboard up, Return saves; edit:
  "Move to the frame on screen", Delete); trim — Start here, End here, Trim
  to the loop: the scissors orange, the badge on the picture, the bar covering
  the part, the label in whole-clip time, the part repeating (2.0–3.0, and
  2.2–4.0 — a trim ending at the clip's end wraps to its in point, never to
  0), a frame step back at the in point staying there; a moment outside
  dimmed, "Outside the trimmed part", opening it shows the whole clip with
  "Back to the trimmed part"; Remove the trim (the UI test); ticks on the
  bar; the badge and the moments' names on the thumbnail; "· N moments". The
  same viewer on a PLAY's footage: a moment marked, moved and a trim set
  there. iPhone 17 Pro: the viewer (two rows of controls, the chips scroll),
  English and Chinese, a trimmed clip's ticks.
  NOT SEEN: a real drag on the scrub bar (single touches land where the
  arithmetic says — logged), the K / A / B keys, hold → Edit / Delete on a
  chip, "Use the marked loop" and "Keep only its first frame" being tapped,
  "Save as a media drill…" carrying moments, a session's or media drill's
  clip with moments, a read-only viewer, the Mac's clip viewer (a demo copy
  would read the real Photos library), a device. The moment form at its
  medium height is iOS 26 glass: the picture shows through it.
  THE READ-THROUGH'S CHANGES (one playback a viewer) compiled as pushed and
  were run with the rest: the tests below pass on them, and on the iPad mini a
  trimmed clip → the next clip (no trim badge, no moments carried over) → back
  (trimmed again, playing) behaved. Not seen: the sound switching off again
  on the next clip, the read-only "This clip is trimmed" line.
- TRAPS met. (1) On this Mac the simulator cannot play a clip WITH A SOUND
  TRACK while the default output is a virtual device ("Background Music"):
  the audio pipeline fails (FAQRP err -12746), the picture stays black, the
  time stays 0:00.0 and the button says playing. The silent clip
  (`ffmpeg -f lavfi -i testsrc2=duration=4:size=1280x720:rate=30 … -an`) was
  added to the iPad mini's and the iPhone 17 Pro's Photos with
  `simctl addmedia`; the newest video is what the demo files first.
  (2) Simulator taps sent to the agent tool in ONE batch arrive out of order
  (a Moment tap ran before the scrub sent before it, and looked like a moment
  saved on the wrong frame) — send dependent taps one at a time.
  (3) `simctl privacy grant photos` did not stop the Photos prompt on the
  iPhone 17 Pro simulator; Allow Full Access was tapped there.
Tests: ClipMomentsTests (12), PlayerStudyTests.testAPlayerCountsItsClipsAnd
TheirMoments and .testMomentsAndTrimAreWrittenThroughTheClipWriter,
MediaDrillTests (ClipPlayback's statics forward to ClipTime) — all pass on the
simulator; PlayerStudyMomentsUITests (iPad mini, five runs) and
PlayFootageUITests pass on the final code.

## The game stats sheet; a coach's games by format (9 Dec 2026, Luther)
After a 3v3 to 100 between the coaches, shared to the group chat as three
screenshots of the recap: "I'd like a way to export stats in a sheet post
games. Also let each coach profile keep track of their performances in
different formats of games. 3v3, 4v4, 5v5 … as adults they might be interested
in knowing their advanced stats. nothing too crazy but something decent. just
one page export that can be shared in the group chat. clean with each's stats."
- THE NUMBERS (Services/GameBox.swift, pure): `GameBox.Line` = one player over
  ONE game or SEVERAL, built on the game ledger and `AdvancedStats.Numbers`
  (so a number here is the number everywhere). TWO DIFFERENCES FROM THE
  ATHLETES' ADVANCED PAGE, on purpose: NO FLOORS (that page advises a coach
  about a child and hides thin numbers; this is a stat sheet for the people
  who played — every number from the first game, with what it was counted
  from), while "not recorded" STILL stays "–", never 0 (shots only in a game
  counting misses, TO / PF only where one was recorded, minutes and +/− only
  where the clock ran, a rebound's kind only where the history holds a miss).
  Worked out: FG%, points per shot (two a basket), usage (their share of the
  team's shots + turnovers, beside an even share), assists per turnover
  ("5:0" with none to divide by), turnover rate, efficiency (PTS + REB + AST +
  STL + BLK − missed − TO), plus-minus, offensive – defensive rebounds,
  baskets off a pass.
- THE FORMAT: `SessionGame.sideSize` = players a side ON THE FLOOR (each team
  on court's starters, 1…5), and only where that says nothing the setup's
  `playersPerSide` — the chip keeps its last value, so three a side under a
  chip still reading 5v5 is a 3v3. Nil for a game without teams or with more
  than five a side. `GameLedger.Line.side` carries it; `GameBox.formats` =
  all · by side · other.
- THE SHEET (`GameBox.sheet(games:in:advanced:)` → Views/Coaching/
  GameStatsSheet.swift): ONE A4 page — academy + logo, the score with the
  teams' animals (several games: the session's name and each game's score as
  a chip), LEADERS (five tiles), TEAM COMPARISON (the recap's paired rows —
  full rows, two columns, or left out, by the room the players leave), then
  each team's table: photo, name, crown on the best game overall, the counted
  stats, a shaded ADVANCED band (O-D · PPS · USG · AST/TO · EFF · +/−), a
  TEAM row (its shares and +/− print empty), and a footnote saying what each
  advanced column means. A COLUMN SHOWS ONLY WHEN A PLAYER HAS IT. One game —
  or several between the same two teams with nobody changing side (W–L in
  the header) — is a table a team; otherwise everyone in one table, most
  points first, with GP. Row height and type follow the number of players
  (6 to 30+ fit). Light or dark. A SwiftUI page drawn by ImageRenderer into
  the PDF context (text stays text); the picture is the same page at 3×.
  Language = Languages by Area → Game recap. Photos = `thumbnailData(for:
  .report)` (a drawn face where the athlete uses one there).
- WHERE: the recap's header (`recap.export`, beside Done; the icon alone on
  a narrow page) opens it on THAT game; the Games tab's header
  (`games.export`) on every game with something recorded; a game tile's ⋯ →
  Export Stats Sheet. `GameStatsShareSheet`: game chips to add up or leave
  out (`gameStats.game.<n>`; never none), Options (`gameStats.options`:
  Advanced stats · Photos · Dark page — device settings `gameStats.sheet.
  advanced|photos|dark`), the page as it will go (`gameStats.preview`), then
  Image (`gameStats.image`, JPEG) · PDF · Print.
- COACH PROFILE (Views/Hub/CoachGameStats.swift, `CoachGameStatsSections`):
  All · 3v3 · 5v5 … (`coach.format`, only formats they played; Other = games
  without one), the four tiles for that format (games + W–L, PTS / REB / AST
  a game — `coach.statTiles`), PER GAME (STL · BLK · TO · PF · MIN where
  recorded, field goals made/taken · %), ADVANCED rows each with what it
  stands on (`coach.advanced.<id>`). Recent games name their format. Coaches
  stay OUT of every athlete stat, as before; this reads their own ledger lines
  over `sessionsPlayed(byCoach:)`.
- DEBUG: HOOPWISE_SHOT=statsSheet (the demo store's newest played game;
  HOOPWISE_STATS_ALL=1 = every game of that session; "gameStats" was already
  taken by the Games tab shot); HOOPWISE_COACH_GAMES=1 on coachProfile =
  made-up 3v3 / 5v5 games in memory (`scratchSessions`, never saved).
- Seen: eight rendered pages (3v3, 4v4 timed, 5v5 with benches, four games
  added up, makes-only, basic, Chinese, dark); on the iPad mini and iPhone 17
  Pro simulators the share screen over the sample season, the recap's button,
  the coach profile by format. NOT seen: the system share sheet handing the
  picture to WeChat, a print, real photos on the page, the Mac, his real
  3v3 (whether the clock ran there decides MIN and +/−).
Tests: GameBoxTests (TEST_RUNNER_HOOPWISE_RENDER_STATS=1 writes the sample
pages and prints the folder).
BY QUARTER + EXPORT FIXED (14 Dec 2026, Luther: "unable to export the game
stats pdfs … the coach's game sheet to … also show stats per quarter. clean
it up a little"). One game whose stats were logged by quarter
(GameQuarters.isSplit) gets the score line Q1 … T in the scoreboard AND A
SECOND PAGE (`GameStatsQuarterPage`): the line large, then each quarter — its
score, each team's players side by side (PTS REB AST STL BLK, TO / PF where
counted, FG / FT where shots are) — same rows every quarter, the quarter's top
scorer in the accent. `GameStatsSheetFacts.split` (`quarterSplit`); Options →
"Stats by quarter" (`gameStats.sheet.quarters`, on). The PDF has both pages;
the picture stacks them. EXPORT: no crash was found on his iPhone / iPad (the
one crash log, 13 Dec, is unrelated) and the simulator exported — but the page
was rebuilt on every redraw, the PDF drawn on the tap with no feedback (~3 s),
the buttons stayed live (a second tap collided with the share sheet coming up)
and a failed write was ignored. Now: the page is worked out once per change
(`built`, `.task(id: inputs)`), the tapped button says "Preparing…" and the
others wait, each export goes to a fresh folder, a failure shows an alert, the
share sheet is `sheet(item:)`. CLEAN-UP: a team without players (a Game Day's
score pad) has no empty table; comparison rows where both teams have 0 are
left out; a player with nothing recorded is named in grey. Seen on the iPad
mini (recap → sheet → PDF → share sheet; page 2 on a 2-quarter demo game) and
as renders (4 quarters, English and Chinese). NOT seen: on his device, the
iPhone layout, a print.

## Film Study — Player Study grows into cutting, marking up and filing film (10 Dec 2026, Luther)
"Change the Player study into Film study … where I go to cut and edit film be it
for highlight or study … associate it to a player that I'm studying … an athlete
that I coach (then it would go into the athletes media vault) … a play or a drill
… a timeline with a couple of layers, a way to annotate … like Hudl but with the
fluidity of … iMovie." Designed on the canvas claude.ai/artifact/Wnby2ntSjGAoDtoAoMNB8E
(his three corrected screens + seven resolutions), answers: iPhone = the bare
minimum, voice-over where it fits, mixing films yes, Chinese 录像研究. Built in four
steps in one go ("continue until you have done all 4 steps").
- RENAMED: Hub → Training row, Mac sidebar place (raw 10, symbol film.stack) and
  Go menu say Film Study / 录像研究; the Hub glyph `.study` is a film strip.
  Studied players, aspects, cues, clips, moments and trims are untouched — they
  are the home's "Players" tab.
- STEP 1, FILMS AND CUTTING (Models/FilmStudy.swift, Managers/SwiftDataManager+
  FilmStudy.swift, Views/Hub/FilmStudyViews.swift + FilmCutScreen.swift). A FILM =
  a video named in Photos (VaultPhoto, never copied), title, kind (game · player ·
  practice · reference), duration, CUTS. One SDDrillMedia row a film, no drill,
  kind "studyFilm", caption "hoopwise-film:" + base64 — no schema change. THE
  writer `setFilm`; `saveCut` writes a cut AND files it through the places' own
  writers: a play / drill / studied player's aspect get a LINKED SessionClip (id =
  the cut's, trim = in/out; a later change of the cut updates it there, keeping
  moments marked there and a note written there; losing the tag removes it); an
  athlete gets a COPY — `FilmCopy.make` exports the part (AVAssetExportSession,
  highest quality, time range) into Photos › Hoopwise › <athlete> and their vault
  (`addToVaults`); the copy stays as made (removing the tag or the cut leaves it).
  RESULT (make / miss / TO / foul) is a filter tag, never the box score.
  The cutting screen: picture, whole-film bar (blue = cut clips, yellow = this
  one), a zoomed strip of 10 frames (AVAssetImageGenerator) with yellow in/out
  handles, −5 s / +5 s, frame steps that repeat when held (`RepeatStepButton`),
  speed, Mark in [ / Mark out ] (keys I O, Space/K, J L, , .), the clip form
  (in/out, name, File under → `FilmTagPicker`: Plays · Athletes · Drills · Players
  with their aspects, starter aspects added on the spot), the clips already cut.
  Home: continue editing (reels), films (tap one to cut), recently filed, WHERE
  YOUR CLIPS LIVE (Players · Athletes · Plays · Drills). FOUND ON THE WAY: two
  cuts of one film filed to one play were MERGED into one clip (PlayFootage.merged
  deduped by asset) — it now needs the same asset AND trim; library drills dropped
  a `clips:` tag on refresh (now kept); the drill page showed footage only on media
  drills (now any drill with clips).
- STEP 2, THE REEL (Models/FilmReel.swift, SwiftDataManager+FilmReel.swift,
  Services/ReelComposition.swift, Views/Hub/ReelEditor.swift). A reel = clips end
  to end (any films — mixing), each with speed ⅛×…2×, film sound, FREEZES; reel
  MOMENTS; timed DRAWINGS; a VOICE; `sentTo`. One row, kind "studyReel". Clip
  times are FILM seconds; moments, timed marks and the voice are REEL seconds —
  `ReelTimeline` lays out film segments and freeze holds and converts both ways.
  `ReelComposition.build` = one AVMutableComposition (film pieces scaled for
  speed, a freeze = one frame scaled to its hold, sound only where on, voice on its
  own track, every film upright and fitted into 1920×1080); EMPTY TRACKS ARE
  REMOVED and the instruction covers `composition.duration` exactly — without that
  the Mac export failed (-11838). `ReelPlayback` plays it; the simulator cannot
  show a composed picture (-12784 on the iPad sim, a black "ready" item on the
  iPhone sim), so on the SIMULATOR playback skips the video composition (plays,
  unfitted); on devices a failed item, or one not ready in 3 s, is retried the
  same way. Regular width = `ReelEditorScreen`: picture,
  transport (frame steps, play, Split ⌘B, + Moment K, Voice, Loop), the right panel
  (reel / clip / moment / freeze / mark / voice; under the timeline when the page
  is < 1000 pt — an upright iPad), the TIMELINE (Moments · Draw · Film · Voice,
  ± zoom, ruler seeks, trim handles on the selected clip, freezes hatched, a freeze
  row over a marks row on Draw), undo / redo (50 steps, every change through
  `edit` → `setReel`). Compact = `ReelWatchScreen` (Luther: bare minimum): watch
  with drawings, scrub bar with moment ticks, ¼ ½ 1×, frame steps, loop a clip,
  "Cut a clip here" (opens the film's cutting screen at that film second), +
  Moment, Send. The cutting screen takes `reelId` (its Add puts the clip on the
  reel) and `startAt`.
- STEP 3, MARKING UP AND VOICE (Views/Hub/ReelMarkup.swift,
  ReelDrawingRenderer.swift). Paused, a tool strip floats over the picture
  (select, pen, arrow, line, circle, spotlight, text, zoom, colour, Done). A mark
  made while a FREEZE holds the picture joins it (drawn in order: appear at 0, 30,
  60 % of the hold, arrows draw on over 0.6 s); over moving film it is TIMED, two
  seconds from the playhead (zoom 2.5 s), a bar to drag on the Draw track. Paused,
  the editor draws every mark shown WHOLE (`visible(editing:)`) so what was just
  drawn can be seen. Arrows mean Cut (solid) · Pass (dashed) · Dribble (zigzag) ·
  Screen (T end). Zoom scales the picture into its box. Voice (`ReelVoiceRecorder`,
  AAC 22 kHz mono 32 kb/s, ≤ 180 s) records from the playhead while the reel plays
  muted; the audio rides a second row (kind "studyReelVoice", base64 in remoteURL)
  and a local cache file. MAC SANDBOX: ENABLE_RESOURCE_ACCESS_AUDIO_INPUT = YES.
- STEP 4, SEND AND EXPORT (Services/ReelExport.swift, Views/Hub/ReelSendViews.swift).
  Export: 16:9 (fitted) · 9:16 · 1:1 (filled, centred), drawings BURNED IN as CA
  layers timed like the editor (opacity windows, strokeEnd draw-on, zoom = the
  video layer's transform), voice mixed; Save to Photos (Hoopwise › Film Study) or
  Share. Send reel…: LINKED (studied player's aspect, play, drill → `sentTo`; a
  REELS card on that page opens it — follows edits) and COPY (athletes: the 16:9
  export filed in Photos and their vault). The simulator cannot burn layers (and
  says so); it exports the clips plain.
- VERIFIED: iPad mini simulator — home, cutting (mark in/out, add), the reel
  editor (timeline, freeze holding frame 1.000 with its arrow and note, reel 3.1 s
  = film 1.467), drawing an arrow (timed) and a circle into a freeze, the panels.
  Mac (DEBUG HOOPWISE_REEL_EXPORT_CHECK=1 with HOOPWISE_SHOT=filmStudy: a
  synthetic grey film in tmp, never Photos): 16:9 and 9:16 exports 5.00 s, the
  pixel under the arrow yellow 252 214 14, the film grey. NOT verified: voice
  recording (no real mic test), an athlete copy into a real vault, Send on screen,
  the phone layouts on a device, zoom in an export, text layers in an export,
  pinch/Pencil, a real game film. DEBUG HOOPWISE_FILM_DEMO=1 (demo film + demo
  reel from the newest library video), HOOPWISE_FILM_OPEN=1, HOOPWISE_REEL_OPEN=1,
  HOOPWISE_FILM_EDIT=1.
Tests: FilmStudyTests, FilmReelTests.

## Game Day: set up teams; a steal on its own (14 Dec 2026, Luther)
"The setup page is being skipped when I start a game in a coach's practice /
scheduled scrimmage. Also add a way to attribute steals to the coach, maybe
just the button next to blocks."
- A Game Day (`.game` with a team) started its period against the opponent's
  score pad straight away — a coaches' scrimmage scheduled from the team page
  never reached Create Game. The Games tab's button on a Game Day is now a
  MENU (`games.new`): "Against <opponent>" / "Next period vs <opponent>"
  (`games.new.period`) or "Set up teams…" (`games.new.setup` → CreateGameSheet).
  Games set up there have no opponent team, so `GameDay.score` leaves them
  out of the game's score. Other sessions open setup as before.
- STL on the island (CourtChip.steal, orange, between BLK and TO): dragged
  onto any player = a steal with nobody named as losing the ball — for a
  steal from the opponent's score pad (no cards to drag from) or one the coach
  makes. Dragging the player who lost it onto the taker still records both.
Tests: GameDayUITests (setup from a Game Day), CourtBoardTests.


## Quarters made clear; stats split by quarter (14 Dec 2026, Luther)
"The way quarter function is unclear, make sure this is set properly and that
the stats per players can be split per quarter."
- SETUP: Create Game's Quarters left the crowded chip row for a row of its
  own: One game · 4 quarters · time · 4 quarters · points (buttons
  `setup.quarters.one|time|points` — the page's segmented controls ignore
  UI-test taps), then "Each quarter [10 min]" / "[30 points]"
  (`setup.quarters.minutesMenu|pointsMenu`) and one line saying how the game will run
  (`setup.quarters.explain`, `CreateGameSheet.quartersExplanation` — also
  under Game Day's quarters picker).
- FIXED: a game PAUSED (by hand, or by a quarter's buzzer) reopened with its
  clock at 0:00 — Q1 again. `SessionGame.clockSeconds` (games JSON) is
  written with the court seconds and restored for paused and running games.
- ⋯ on the live screen: "End Q2 now" (`live.endQuarter`, time quarters — the
  clock jumps to the quarter's end and stops, as at the buzzer; no court time
  credited for the skipped part) and "Stats by quarter" (`live.quarters`).
- SPLIT: every stat logged on the live screen carries its quarter
  (`GameStatAction.period`, set in `log` BEFORE the stat counts — the basket
  that reaches 30 is Q1's); the history editor keeps it.
  `SessionGame.quarterEnds` = each team's score at each quarter's end (a
  team without players — the Game Day score pad — splits by those).
  Services/GameQuarters.swift (pure) reads them; QuarterStatsView
  (`quarters.card`): the score line Q1 Q2 … T (`quarters.scoreLine`), a
  quarter picked (`quarters.pick.<n>`, the latest first) and each team's
  players in it (PTS REB AST STL BLK, TO / PF where counted, FG / FT where
  shots are counted; names `quarters.player`). In the recap of any game with
  quarters and from the live ⋯. Stats logged before this build have no
  quarter and are not split (the card says so).
- GAME DAY in quarters is ONE game: once one is under way the Games tab's
  menu offers "Back to the game vs …" (`games.new.resume`) instead of
  another period; "Another game vs …" after it ended; the header reads THE
  GAME. Without quarters, periods work as before.
- Not done: the export stats sheet and the athlete pages are not split by
  quarter; 2 halves are not offered (always 4 quarters).
Tests: GameQuartersTests, QuarterStatsUITests (iPad mini);
LiveGameLineupUITests updated for the team animals' names (it looked for
"Yellow" since 8 Dec).

## The busiest players on top; the hold as a visible timer (14 Dec 2026, Luther)
"Predict from the beginning of the game the players who are more likely to get
stats so while scoring live I don't need to search too long … the ones less
likely to score move to the bottom" and "make the green light … visually
time-able … if I release the button before it's full it'll be a miss. I have
accidentally added a score so many times".
- ORDER: Services/CourtOrder.swift (pure) — a player's ACTIVITY = things
  recorded for them a game (baskets, misses, rebounds, assists, steals,
  blocks, turnovers, fouls) over their recent games (GameLedger.recent),
  pulled toward the group's median by 3 games, the game being played left
  out; no games = the median. LiveGameScoringView works it out once
  (`activity`, `.task(id: game.id)`) and LiveTeamPanel shows the FLOOR busiest
  first (`orderedPlayers`) — display only, team.playerIds is untouched. The
  order is decided when the team appears (`slotOrder`, fixOrder) and KEPT for
  the game: a sub takes the slot of the player going off; a late-arriving
  prediction may re-place it only while nothing is recorded for that team.
  Court board (iPad / Mac) and the phone's rows alike.
- HOLD: on the court cards the hold FILLS the card in green from the photo's
  edge across, linear over the hold time, with a bright white front
  (`holdFill`); FULL = armed: solid green, a 4 pt green frame and "✓ +2" over
  the photo's foot (`live.card.armed`, `armedLabel` = the strip's value).
  Letting go before it is full is a miss. The release counts as a basket only
  past the hold time + 0.05 s (`LiveTeamPanel.holdGrace`) unless the armed
  state was already set, so a basket is never recorded before the card could
  show itself full.
- FOUND UNCOMMITTED AND KEPT (a quarter follow-up left in the tree): the
  clock's quarter badge is a menu (how the quarter ends, End Q2 now, Stats by
  quarter — `live.period`, `.period.end`, `.period.stats`) and between
  quarters the clock reads "TAP TO START Q3". Fixed with it: the badge took
  the clock's accessibility name and identifier (they sit on the button now);
  Create Game's "Each quarter" menus are `setup.quarters.minutesMenu` /
  `pointsMenu` (the points one clashed with the option button).
- Seen on the iPad mini: the armed cards, the reordered floor (the sample
  season's history). NOT seen: the fill mid-hold (a screenshot cannot catch
  it), the phone, real games' order.
Tests: CourtOrderTests, CourtBoardUITests, QuarterStatsUITests,
LiveGameLineupUITests.

## Game Day opens the setup; player order as a choice; the value back after a miss (14 Dec 2026, Luther)
"Tapping on start a new game in a coach game should … open the new game setup
page where I get to decide against opponent, type of games, starting fives …
make Players most likely to get stats on top also an option … fixed (doesn't
change during the game) or dynamic (continues predicting and arranging during
the game). Also after a 3pt miss, the points type should go back to standard."
- GAME DAY: the Games tab's Start the game / New Game (`games.new`) is a plain
  button again and ALWAYS opens Create Game (the team's coaches are put into
  the session's coachIds first). Its Against / Set up teams / Back to the game
  menu and `startTeamGamePeriod` are GONE. On a Game Day the setup page starts
  with OPPONENT: "vs <opponent>" (`setup.opponent.vs`, the default) | "Among
  ourselves" (`setup.opponent.scrimmage`). Against the opponent: one team —
  OURS (id = the Team's id, so GameDay.score counts it) with starter slots and
  bench — and an opponent card (`setup.opponent.card`, no players, their score
  entered live); no game type, Add Team, Balance, Bench chip or last game's
  teams. Our lineup = the last game against them (subs and all, the present
  pool added to the bench), else the plan's starters (and the format from
  them when 2–5). Quarters start from the plan. Create appends the opponent
  team and carries planned subs already done. Among ourselves = the page as
  for any session. Resume a game by tapping its tile.
- COACHES ARE "PRESENT" on the setup page (they take no roll call — a
  coaches' game showed nobody present). A Game Day with no roll call taken
  opens on the whole roster (Players: All), as the old direct start did.
- PLAYER ORDER (`FloorOrder`, Services/CourtOrder.swift): Lineup · Predicted ·
  fixed (default) · Predicted · live — a "Player order" chip on the setup page
  (`setup.floorOrder`, device setting `game.floorOrder`), stored on the game
  (`SessionGame.floorOrder`, games JSON; nil = fixed). LIVE (dynamic):
  `CourtOrder.dynamic` = a player's expected stats a game (history, else the
  group's middle) + what they have done in this game (`CourtOrder.live`);
  LiveTeamPanel re-orders 1.8 s after the last stat on that floor and only
  while no finger is on it (`touching`: a hold, a drag, a sub, an island
  chip), the cards gliding into place. A sub keeps its slot in every mode.
- THE VALUE STRIP returns to the standard value after a MISS too (it did only
  after a basket): `log` resets on `.points` and `.miss`. The strip's buttons
  carry the selected trait.
Tests: CourtOrderTests (dynamic, stored choice), CourtBoardUITests (a 3 missed
→ +2 selected), GameDayUITests (both tests go through the setup page).

## Create Game: drag to move, and the page scrolls (18 Dec 2026, Luther)
"A severe bug on the game setup page that does not let me scroll on iOS …
I don't want to have to hold to then being able to drag … drag to move."
REPLACES the hold-then-drag of 21/28 Nov (IN-APP CARRY above). The cause: the
page's carry was a SwiftUI LongPress→Drag added as a SIMULTANEOUS gesture on
the whole scroll content, and it kept the scroll view from scrolling. Now
(CreateGameSheet.swift, `PlayerCarryTouches` + `PlayerCarryRecognizer`): a
probe behind the page content finds the UIScrollView around it and adds a
UIKit recognizer there; the scroll view's pan `require(toFail:)` it. A touch
that does NOT start on a player (`CarryGeometry.player(at:)`, the "p.<id>"
frames) fails it at touch-down, so scrolling never waits; one that starts on
a player and moves 4 pt carries it at once. A tap without movement fails it,
so the player's Button still opens its options. It must recognize
SIMULTANEOUSLY with SwiftUI's own gestures (the Button's press starts at
touch-down and otherwise knocks it out before it moves) but never with the
scroll pan. Points: the touch in the probe's (= content's) points + the
content's frame on screen (`contentFrame`), so they meet the targets' screen
frames. Edge auto-scroll starts only after the finger moved 24 pt. Drops,
swaps, the ghost and haptics are unchanged. THE TRADE-OFF: a drag that starts
ON a player moves the player — scroll from anywhere else. Test:
CreateGameSlotsUITests (rewritten without data assumptions: scrolls, drags
with no hold, a tap opens options) passes on the iPhone Duo sim folded (phone
layout). Seen by hand on the iPad mini: scroll, a no-hold drag between teams.

## The Guide's weekly sheet for coaches (16 Dec 2026, Luther)
"Add a share button, to export the guide on a weekly basis, as I am supposed
to share it with the coaches so they learn my methods. Something in this
structure of Amigo but instead of three months set it to our guide's pace."
It replaces his hand-written weekly sample-lesson PDFs per age ("第5周 + 第6周
示例课 U5…U8": Chinese first, English under, 0–30 / 30–60 / 60–90, a diagram).
- THE PACE (Shared/Documents/GuideWeeklySheet.swift, `GuideWeekly`, pure): a
  week = that week's sessions (1–3), counted through the pathway's phases of 20
  held sessions (week 5 at two a week = phase 1, sessions 9–10; three a week can
  straddle two phases; once a week a phase is 20 weeks). `suggested(age:…)`
  opens on every level the age has, the weekday count of the classes following
  that age (else what was chosen last, else 2) and the week the first such class
  is in (its phase + held + 1). Device settings `guide.weekly.perWeek /
  .chineseFirst / .weeks`.
- THE SHEET (`GuideWeeklyFacts.make` → `GuideWeeklyRenderer.pages`): Amigo's
  layout — the organization's logo and name, the age big, a band in the
  level's colour (C green · B blue · A purple) "U8 · B级 · 中级 — 周训练计划",
  then Goal 目标 | Items 项目 | Details 细节, grouped by WEEK (sessions, the
  phase's purpose the first time) and BLOCK: 0–30 routine = each routine
  skill's LADDER shown whole as an arrow chain (the coach climbs it when the
  group has it; "start from the last step" for a routine from the top) + the
  coach's small game; 30–60 = a row a session: Review (the previous session's
  target) · New (the drill, step n of N) · Compete (its game), the test day's
  checks when it is one; 60–90 = format, the phase's games and rules, "+ one
  coach rule", what to look for. A second week of the same phase shows Block 2
  only ("Warm-up and game as week 5"). Up to two library diagrams of the week's
  drills at the end. One level a page or more — rows are measured and flow onto
  the next A4 page; a heading is never left alone at a foot. Chinese first or
  English first (default Chinese first). Footer: the academy spaced like a
  letterhead, page n/m; draft pathways say so under the band. Nothing invented:
  a place the library does not fill reads "资料库暂缺" in orange.
- WHERE: iPhone / iPad — the age category page's share button
  (`ageCategory.weeklySheet` → GuideWeeklySheetShare: levels, week, sessions a
  week, weeks on the sheet, language, the pages, Share PDF / Print). Mac — the
  Guide's toolbar "Weekly Sheet…" once an age with a pathway is chosen
  (`guide.weeklySheet` → GuideWeeklySheetMac: choices | PDF preview, Share… /
  Print… / Save PDF…). DEBUG HOOPWISE_MAC_GUIDE=U8 + HOOPWISE_MAC_GUIDE_SHEET=
  weekly opens it.
- THE COACH CHANGES IT (16 Dec 2026, Luther: "allow me to change things in
  it like if I don't like the drill change it with something else even if
  that's more appropriate in my opinion"). On screen (iPhone / iPad preview,
  and the Mac's preview — now the live pages, not a PDFView) every item that
  comes from the Guide is a button (env `guideWeeklyEdit`, `guideWeekly.item`;
  a changed one is tinted orange with a pencil — never on the PDF) →
  GuideWeeklyItemEditor (Shared/Documents/GuideWeeklyEditor.swift): SWAP for a
  library drill (this age's, games first for a game place; search = the whole
  library) or one of the coach's own (Personal as the drills page defines it),
  WRITE YOUR OWN (English, Chinese, key points), TAKE IT OFF, BACK TO THE
  GUIDE'S. "Your changes · n" above the sheet lists them (the only way back for
  a removed item). A PLACE is age | level | phase | session + item (or the
  phase's routine ladder / small game / Block 3 game / coach rule) — never the
  week, so a change holds at any pace (`GuideWeeklyEdits` place helpers). A swap
  copies the drill's name and two key points (they replace the old ones in
  Details); the next session's Review follows a swapped new skill; a swapped
  library drill brings its diagram. STORED with no schema change: ONE
  SDDrillMedia row, kind "guideWeekly", `caption` "hoopwise-weekly:" + base64
  {edits: place → replacement}; newest change of a place wins across rows;
  "back to the Guide's" is kept as `.guide` so another row cannot bring an old
  change back. THE writer `setGuideWeeklyEdit`; `loadGuideWeeklyEdits` on the
  three refresh paths. The Guide itself never changes. DEBUG HOOPWISE_SHOT=
  guideWeekly (+ HOOPWISE_GUIDE_AGE). Seen on the iPad mini: a swap, its mark,
  the changes list, back to the Guide's. NOT seen: write your own and search on
  screen, the Mac's preview clicks, two devices.
- NOT built: a class's own week (its series levels, its real dates) — the sheet
  is the Guide's, per age; WeChat long image.
Tests: GuideWeeklySheetTests (TEST_RUNNER_HOOPWISE_RENDER_WEEKLY=1 writes sample
PDFs and PNGs).

## Stat cards for every player, coaches too; the team page in three parts (16 Dec 2026, Luther)
"I need every coach to also have their own stats cards … keeps the
competitiveness. So the team page should be also organized in a way that
displays those stats. make sure there is a difference between an
individual's stat in a 3v3 vs a 5v5. it should tell … use [the data
analysis] fully on coaches and teams … Navigation through it should be
intuitive and redundancies should be cut to a minimum … question some
previous choices."
- THE ENGINE (Shared/Services/SquadStats.swift, pure): a GROUP = players'
  game-ledger lines — a team's members over the team's OWN sessions
  (practices + Game Days, `SquadStats.sessions(of:)`), or a coach and
  everyone they played with (the profile). FORMATS NEVER MIX: every number
  is inside one format (a line's `side`; nil = "Other", −1); `mainFormat` =
  most games, a tie → the most recent, then the bigger side; there is no
  "All" for per-game numbers anywhere now (the coach profile lost it too).
  `ranked` (a zero ranks nobody, plus-minus aside), `leaders` (marked only
  when somebody is behind), `records` (best single game a format, from 3
  games, floors PTS 6 · REB 4 · AST/STL 3 · BLK 2), `scoringShare`, `tell`
  (their share of the team's baskets in their two most played formats, said
  when it moves ≥ 8 points — "27% of the team's scoring in 3v3, 13% in
  4v4"), `badge` FROM GAMES (coaches have no ratings): the trait furthest
  above the group in its own spread, one format, ≥ 3 games, ≥ 3 players —
  Seal AST÷(AST+TO), Hummingbird points a shot (10 shots), Orca assists,
  Ram baskets, Gorilla rebounds, Bear STL+BLK; under 0.75 = Octopus; the
  reason says the numbers. An ATHLETE keeps their own badge (ratings +
  data). `Stat.overall` = "Game score" = the recap's weighting a game.
  Team: `results` (a Game Day = one result, its periods added; each game
  among ourselves its own row), `record` (finished Game Days, all and by
  format; W–L–T), `there` (present ∪ coaches on the session ∪ played),
  `together` (duos ≥ 2 assists, pairs ≥ 4 games winning together,
  `GameImpact` worth from 6 games between our own sides).
- THE CARD (Shared/Design/TeamMemberCard.swift, `TeamMemberCard` +
  `MemberCardFacts.make`): the recap's dark pane with the team colour, photo
  with the badge, name (an athlete given/family, a coach as written), COACH
  tag, "3V3 · 6 GP", W–L, rank; PTS · REB · AST big (gold = leads the
  team), STL · BLK · FG% made/att · +/− (wraps, FlowLayout); then team
  records they hold (orange), their OTHER formats as rows, the tell line,
  "2 roles · 9 drills". Shared too: `SquadFormatPicker` ("3v3 · 11
  games"), `SquadSortMenu`, `SquadInsightsPanel` (records + Together),
  `SquadRecordStrip`, `SquadResultRow`, `TeamTabBar`, `MemberGamesPanel`.
- TEAM PAGE, iPhone/iPad (TeamScreens.swift) AND Mac (TeamDetail.swift):
  hero = badge, name, coach · venue · N players, the next game, the record
  (the faces left — the cards are the people); THREE PARTS (`TeamTabBar`,
  `team.tab.<players|games|playbook>`, device setting `team.page.tab`):
  PLAYERS = the cards (format picker, rank by — `team.page.sort`; a card
  opens the player's team page; ⋯ / right-click = profile, remove), Add
  Players, records + Together, a footnote saying what is counted; the old
  roster list / Table is gone. GAMES = the record strip, RESULTS (dark rows,
  → the session; Show all), Game Day (next + upcoming only — played games
  are in Results), Practices ("N there"), Media. PLAYBOOK = shelves /
  section tiles, Practice focus (was Focus now; on the Mac no second
  thumbnail — focus plays carry a FOCUS tag on the shelf), Standards.
- FIXED: the Mac's Game Day rows printed `plan.opponent` raw ("vs " and
  nothing); they use `opponentName`. Practices said "0 present" for a team of
  coaches (coaches take no roll call). "1 roles".
- COACH PROFILE (CoachGameStatsSections, both apps): format picker (their
  formats, most played first) → THEIR CARD (`coach.statCard`; it replaced
  the four tiles) → "Also a game" (TO · PF · MIN, FG) → Advanced
  (`GameBox.advancedRows`, now shared), headed with the format.
- PLAYER'S TEAM PAGE (iPad TeamWorkoutView, Mac TeamPlayerPage):
  `MemberGamesPanel` (`team.player.games`) — their games with the team in one
  format, every advanced number, who they find / who finds them.
- DEBUG: HOOPWISE_DEMO_TEAM=1 | clear (demo store) writes "Riverside
  Coaches" (the sample season's 2 coaches + 8 athletes — ten, so its 5v5
  practices are five a side; an older 8-person demo team is rewritten — practices
  of 3v3 and 5v5, and three Game Days;
  Shared/Debug/TeamStatsDemoDebug.swift); HOOPWISE_SHOT=teamPage
  (+ HOOPWISE_TEAM_TAB). Mac: HOOPWISE_MAC_OPEN=team[:<name>]
  (+ HOOPWISE_MAC_TEAM_TAB), coach[:<name>].
- Seen: the Mac dev copy of the 11 Dec backup (Kuxun: the 3v3 to 100 and
  the 4v4, seven coach cards, Together, Games, Playbook, a player's page);
  the iPad mini (demo team: all three parts, records, tell lines). NOT
  seen: the iPhone layout, Chinese, the coach profile cards on screen, a
  real device. Tests: SquadStatsTests (9); TeamsUITests and GameDayUITests
  tap the parts first.

## The game camera and the XbotGo Chameleon (17 Dec 2026, Luther)
"I have an XbotGo Chameleon — is there any way it can work with Hoopwise?" →
"iPhone records, iPad scores: both are mine … the iPhone sits on the gimbal,
so it would hold the Bluetooth link, and the iPad would send it start and
stop." TWENTY-FIFTH SANCTIONED iPHONE EXCEPTION (his request): the Game
Camera screen, the session ⋯ item, the Games tab camera bar and game films,
the live screen's REC mark and Earlier button, the athlete's Game highlights.
- THE GIMBAL (Shared/Camera/ChameleonProtocol.swift — read its header). No
  SDK; the protocol was read from a capture of the XbotGo app (iPhone
  Bluetooth logging profile + sysdiagnose) and replayed from the Mac. BLE
  service AE30, AE01 commands / AE02 replies, no pairing or encryption.
  Frame `aa 55` · length LE · payload · CRC-16/XMODEM (whole frame, LE).
  BASKETBALL TRACKING RUNS ON THE GIMBAL ITSELF (the phone only switches it
  on/off) and it streams a text log (where it sees the play, 2560×1440,
  ~16/s). "Track me" = the phone steers with pan commands — how Hoopwise aims
  it by hand. ONLY COMMANDS SEEN IN THE CAPTURE ARE SENT. One connection at a
  time: the XbotGo app must be closed. Link: Hoopwise/Services/GameCamera/
  ChameleonLink.swift (hold-to-aim, reconnect, battery from command 0x67).
- THE FLOW (GameCameraController — camera and scorer roles): the phone opens
  session ⋯ → Game Camera (records with the back camera via
  GameCameraRecorder; first frame's time from the recording's startPTS); the
  iPad with that session's page open finds it over MultipeerConnectivity
  (GameCameraLink, service `hwgamecam`, invitation must name the session),
  measures the clock difference (8 pings, fastest round trip — ClockSync),
  and starts/stops it: GAMES ONLY (default) = start when a live game screen
  opens, stop 20 s after it closes with no game under way; WHOLE SESSION =
  follows the session's status. On Stop the iPad sends the session's games;
  the phone saves the film into Photos (album Hoopwise › Game film; a failed
  save keeps the file and retries — GameFilmWaiting), makes the game film and
  cuts its highlights. A lost link never stops a recording.
- GAME FILM = a Film Study film with `game: GameFilmInfo` (session, first
  frame on the SCORER's clock, settings, `hidden`) — no schema change.
  Highlights = FilmCuts with `auto`, `event` (the stat's basketId), `players`,
  `edited`; DETERMINISTIC ids (GameFilmKeys.cutId), so `reconcile` (run after
  every refresh, coalesced) agrees on every device and never duplicates.
  Rules (Services/GameHighlights.swift): baskets, steals, blocks; 12 s before
  the tap → 3 s after; same-team plays within the lead = one clip (≤ 25 s);
  credited to scorer, passer, stealer, blocker. A clip the coach moved is his
  (never redone); one he took out is `hidden`. "Check these" = moved earlier,
  bursts (3 stats in 6 s), off the film. LATE TAPS: GameStatAction.
  `movedEarlier` (live screen's Earlier button, the history editor).
- HIGHLIGHTS ARE LINKED by default (derived from the film's cuts, nothing
  copied); Copies mode (setting) exports each athlete's clips into Photos and
  their media through FilmCopy (`makeGameCopies`). Settings: Profile →
  Coaching → Game Camera (GameCameraSettings, device-local, sent with Start).
- Screens: GameCameraScreen / GameCameraBar / GameCameraPanel /
  GameCameraSettingsView (Views/Coaching/GameCameraViews.swift);
  GameFilmScreen, SessionGameFilmsSection, GameHighlightsCard
  (GameFilmViews.swift); Film Study opens a game film on its highlights; Mac:
  AthleteGameHighlightsSection + highlight names in the cut window.
- Info.plist: Bluetooth, local network (`_hwgamecam._tcp/_udp`), wider
  camera/microphone strings.
- DEBUG: HOOPWISE_SHOT=gameFilm (+ HOOPWISE_GAMEFILM_DEMO=1, demo store: a
  60 s synthetic film and stamped stats), =gameCamera, =gameCameraSettings.
  Tests: ChameleonProtocolTests, GameFilmTests.
- NOT SEEN on a device (needs his iPhone + iPad + gimbal, TestFlight only):
  recording, the startPTS timing, the pairing, auto start/stop, the film
  reaching the iPad through iCloud Photos, Copies mode. Later: vertical reels
  following the gimbal's readout (kept beside each film on the camera,
  GameFilmReadout), its zoom suggestions, another person's phone, a GoPro.

## Multicam: several phones film one game (17 Dec 2026, Luther)
"Can we do multicam? say for example two iphones running hoopwise contribute
two different angles" → "Plan for the case where the second iphone is mine and
the case where it's someone else's. For the location of the second phone, let
that be a quick setup when starting game recording. it might even be
handheld." Built on the game camera above; no schema change. The iPhone
screens here (the angle question, the guest camera, the angle switch) are part
of the twenty-fifth sanctioned exception, at his request.
- WHERE A PHONE STANDS: `GameCameraAngle` (Models/GameFilm.swift) — mount
  gimbal | tripod | handheld, place sideline | corner | baseline | other (+
  note), `by` (who films), `confirmed`. The camera screen asks "Where is this
  phone?" (`AngleSetupCard`, `gameCamera.angle.*`) until answered; it never
  blocks recording (the guess: gimbal when one is connected, else the phone's
  last answer, else tripod). A pill in the top bar changes it
  (`gameCamera.anglePill`); the iPad can set it per camera. It NAMES the
  camera everywhere ("Gimbal", "Corner", "Handheld · Mike") — `UIDevice.name`
  is only "iPhone" on iOS 16+. Only the phone answered "on the Chameleon"
  holds the gimbal (`followAngleWithGimbal`): two of his phones never fight
  over its one connection. Stored on the film: `GameFilmInfo.angle`
  (optional; a film from before reads as the gimbal).
- THE iPAD TRACKS EACH CAMERA: `GameCameraController.cameras`
  ([RemoteCamera], by join order) — status, angle, its OWN clock offset
  (pings and samples per peer), receiving progress. Start / stop go to each
  camera with its own offset; the games JSON only to his own cameras; aim and
  tracking only to the gimbal one. Messages added (envelope still v1 — an
  older build drops them): `.angle`, `.hello(coach:)`, `.filmOffer`,
  `.received`; status gained optional angle / guest / sending / unsent.
- HIS OWN SECOND PHONE: exactly the first camera's path (session ⋯ → Game
  Camera); each phone saves its film into his Photos and files it
  (`fileGameFilm` — THE way a game film is made now; title ends with the
  angle).
- SOMEONE ELSE'S PHONE (a guest): the iPad's panel → "Add someone's phone"
  shows a QR code `hoopwise://camera/join?s=<session>&k=<key>` (GuestJoin;
  key from `GuestKeys`, 7 days, per session). Scanned with the iPhone's
  Camera (or Profile → Game Camera → "Film for another coach", or the
  onboarding page's "Here to film a game for a coach?" — VisionKit
  DataScanner), Hoopwise opens `GuestCameraScreen` ABOVE everything,
  onboarding included (SAMApp fullScreenCover, `GuestCameraLauncher`). The
  guest advertises the session + key; the iPad invites only keys it issued.
  The guest gets no games, names or data and writes nothing to its store; its
  film stays in Hoopwise's own folder (`GuestFilmStore`, Documents/GuestFilm),
  NEVER in its Photos. On Stop it sends a `GuestFilmOffer` (its start on its
  clock, length, size, angle, offset) then the file (`sendResource`); the
  iPad moves the file before the delegate returns, imports it into HIS Photos,
  files it with the offer's id as the film id (sent twice = filed once), then
  sends `.received` — only then is the guest's copy deleted. Not sent: Try
  again · Send with AirDrop (lands in the iPad's Photos; the iPad keeps the
  offer in `GuestOffers` and "Find it in Photos" files it with the right
  timing) · Delete; unsent films are deleted after 7 days; the guest screen
  reopens at launch while one waits. The guest needs Hoopwise (TestFlight).
- ANGLES TOGETHER (Services/GameAngles.swift, pure): a session's films
  (`gameAngles(ofSession:)`, gimbal → tripod → handheld). A PLAY = one
  highlight seen from every angle: cuts matched by stat (`event`), or — a
  camera that started late begins its clip with a later stat — by half the
  shorter clip overlapping on the clock. The angle it plays from: the coach's
  pick (`FilmCut.angleChosen`), else the best-ranked angle whose clip is
  whole. Writers: `nudge(play:)`, `place(play:inFilm:at:)`, `hide(play:)`
  (every angle), `chooseAngle(play:film:)`, `makeSessionReel(session:
  replays:)` (plays worth ≥ 4 replayed from the next angle at ½×, ≤ 6),
  `makeAthleteReel(athlete:session:)`, `makeGameCopies(session:)` (Copies
  mode: one copy per play per athlete, from its angle).
- THE FILM PAGE (GameFilmScreen, session-wide; opening any angle opens the
  game on it): the angle bar (`gameFilm.angle` — the same moment in the
  other angle), SIDE BY SIDE in regular width (`gameFilm.sideBySide`;
  `AngleSyncPlayback` keeps each follower on the master's moment four times a
  second — muted, paused where it was not rolling), highlights once per play
  with angle chips (`gameFilm.play.angle`), −1 s / +1 s / Here on every
  angle. Games tab: one row "Game film · 2 angles (…) · N highlights".
  Athlete card and clip sheet: plays once, an angle switch in the sheet.
  The iPad panel: a section per camera, "Films still to come", "Add a film
  from Photos…" (any video of the game — placed by its own date,
  `alignedBy: "date"`).
- LINING UP: `GameFilmInfo.alignment` (seconds added to the start; the
  highlights follow — `filmTime` reads `effectiveStart`) + `alignedBy`
  (clock · sound · hand · date). BY SOUND (Services/AngleAlignment.swift):
  each film's sound (8 kHz mono) → onsets every 10 ms → normalised
  cross-correlation (Accelerate); clear only when ≥ 0.2 and ≥ 1.3 × the next
  peak; ±60 s for a film with no clock (applied), ±1 s for a clock-placed
  one (applied only past ¼ s). Runs once a run per film when the film page
  opens (`lineUpBySound`). BY HAND: −1 s / −0.1 / +0.1 / +1 s under each
  follower. Honest limit: sound crosses a court in up to ~80 ms.
- MAC: `GameFilmWindow` (HoopwiseMac/Film, its own window, side by side by
  default); Film page and the athlete card open it.
- DEBUG: HOOPWISE_SHOT=gameFilm + HOOPWISE_GAMEFILM_DEMO=angles (two
  synthetic films of a sample game with the same bounces on their sound, the
  corner 1.3 s late and filed by date only); HOOPWISE_SHOT=guestCamera
  (+ HOOPWISE_GUEST=invite for the QR sheet), =cameraPanel.
Tests: MulticamTests.

## The film desk: Film Study as one window (17 Dec 2026, Luther)
His mockup "HoopWise Film: visual guide and page wiring" (Direction B,
claude.ai/artifact/PCvEKZU29yVvUFHqnSXhrj — 18 boards: B0 rules, B1–B13
screens, L1 the action button, L2 cards and menus, L3 keys, L4 wiring and a
7-step build order). The Mac's three film windows (FilmCutWindow,
ReelEditorWindow, GameFilmWindow) become ONE: the picture fills it, dark glass
controls float over it and fade while it plays, one dock (pill: play, time,
speed, then ONE action button that names the next step) at the bottom centre,
one strip that is the film, the clip list and the timeline, cards for what is
selected instead of an inspector, tools only while a reel is paused. No schema
change. Its colours, one job each (`FilmDeskInk`): yellow #FFD60A here ·
blue #2563EB do · teal #37C8DC clip (dashed = from the stat sheet) · purple
#B48CFF freeze · green #3ED36B voice · red #FF453A recording / delete.
- STEP 1 DONE (17 Dec 2026), the shell: HoopwiseMac/Film/FilmWindow.swift
  (scene `filmDesk`, hidden title bar, 1440 × 900; `FilmWindowTarget` film,
  reel, cut, startAt), Shared/Film/FilmDesk.swift (`FilmDeskChrome` — fades
  after 2 s playing with nothing moving, back on any key, click or pointer
  move; `.filmDeskGlass`, top bar, Film | Reel switch, the pill, messages) and
  Shared/Film/FilmStrip.swift (whole-film strip: named clip boxes, dashed for
  highlights, yellow playhead, click / drag seeks; thins to a 3 px line).
  Keys: Space / K play, J / L ±5 s, comma / full stop a frame (repeats when
  held); click the picture plays, double-click = full screen. Reel switch
  opens the attached reel's existing editor (else disabled). DEBUG builds open
  a film (not a game film) in the desk; RELEASE still opens FilmCutWindow, and
  HOOPWISE_FILM_OLD=1 / More → "Open in the Cutting Window" reach the old one
  in DEBUG. A paused player that was never seeked draws no frame — open()
  always seeks.
- Looked at: run the dev binary with HOOPWISE_MAC_DEMO=1
  HOOPWISE_MAC_STORE_TAG=filmdesk HOOPWISE_MAC_DEMO_FILM=1
  HOOPWISE_MAC_PLACE=film HOOPWISE_MAC_FILM_OPEN=desk (+
  HOOPWISE_FILM_DESK_PLAY=1 plays at once) and capture by window id
  (`screencapture -l`). HOOPWISE_MAC_SNAPSHOT draws the desk's picture BLACK
  (it misses the AVPlayer layer here) — use screencapture for this window.
- STEP 2 DONE (17 Dec 2026), the strip and cutting: Shared/Film/
  FilmDeskCutting.swift (pure: `FilmDeskRange` markIn / markOut — the old
  window's rules: O with no In puts In 5 s earlier, I drops an Out under two
  frames — / sweep; `FilmDeskAction` Mark In · Mark Out · Add Clip · Add to
  the Reel · Too short; `FilmDeskCutting.window` = ~30 s around a closed range,
  wider for a long one; `newCut` = the FilmCut the old window writes) and
  Shared/Film/FilmCards.swift (`FilmDeskCard` 410 pt on the pill, the
  NEW-RANGE card: name selected for typing, filed under + / T → FilmTagPicker,
  Make · Miss · TO · Foul 1–4, the length; `FilmDeskActionButton`, blue when
  it commits). The strip: the range in yellow (open: to the playhead), fat
  ends to drag (each drag seeks to its frame), in / out times under them, the
  self-zoom with the whole film as a thin line above, ⌥-drag sweeps a range
  (a plain drag scrubs), overlapping clips in two lanes. Keys I · O · ⌘↩ (a
  hidden shortcut, works while typing) · Esc (leaves the name field, then
  drops the range) · 1–4 · T; letters stand down while the name is typed.
  Adding: saveCut, + the reel when the window has one; the card closes, the
  places stay, the name counts on. DEBUG HOOPWISE_FILM_DESK_RANGE=<in>[,<out>]
  (+ HOOPWISE_FILM_DESK_ADD=1 adds it and prints the cut's JSON to stderr).
  Seen on the Mac demo copy: Mark Out after In, the card, Add to the Reel →
  the clip on the strip (JSON as the old window), lanes. Not seen: the
  self-zoom (the demo film is 12 s; covered by FilmDeskTests), a sweep or an
  end dragged by a real mouse, the tag picker, Chinese. Stat ticks moved to
  step 4 (only game films have stats; they open in GameFilmWindow until then).
  Tests: FilmDeskTests.
- STEP 3 DONE (17 Dec 2026), open, Find, film details. A SAVED CLIP opens
  on the card (click its box — the shorter of two overlapping —, ↑ / ↓, or
  Find): "Clip 2 of 4", its range in yellow with fat ends to re-trim, name,
  places, result, the athlete copy lines (Copying… · Copied · Couldn't save +
  Retry), Add to Reel (the window's reel in one click, else recent reels + New
  Reel), Play clip ↩ (once, stops at its end), the bin / ⌫ (asks). The action
  reads Done esc when nothing changed, Save ⌘↩ when something did
  (`FilmDeskCutting.isChanged` — an athlete's copy is not a change). SAVE
  EDITS THE STORED CUT (`FilmDeskCutting.edited`): a highlight keeps its stat,
  players and camera — the old window rebuilt the record and dropped them.
  FIND (Shared/Film/FilmFind.swift, ⌘F, the magnifier, or the clip count
  under the title) takes the dock's place: search over names and places
  (`FilmDeskFind`), All · Plays · Athletes · Drills · Players and the result
  chips, rows with a frame, times, two places, the result; ↑ ↓ ↩ esc, ⌘↩ adds
  to the window's reel; the strip lights only the matches. MORE: Film
  Details… (a card: title, kind, Remove from Film…), Kind, Find, Sound on /
  off (its key comes in step 7), Remove from Film…. Every control of
  FilmCutWindow's inspector now has a home. DEBUG HOOPWISE_FILM_DESK_CLIP=<n>
  (+ _EDIT=1 changes the name), _FIND=<query|1>, _DETAILS=1. Seen on the Mac
  demo copy: a clip open (Done), changed (Save), Find filtered and whole, the
  details card. Not seen: a Save written from screen (the writer and
  `edited` are tested), the copy lines (the dev copy writes no Photos), Add
  to Reel's menu, ⌫'s question, Play clip stopping, Chinese.
- STEP 4 DONE (17 Dec 2026), game film. A game film opens in the desk (DEBUG
  routes FilmPage and the athlete's highlights there; release keeps
  GameFilmWindow): the title is the session's, the detail "Game · 0:22.0 · 2
  cameras · 4 highlights". CAMERA CHIPS in the top bar (an orange dot = still
  to line up) make another camera the main picture at the same moment, still
  playing (`angleId`; every data call reads `filmId`, the film on screen); the
  split button (and More → Side by Side) puts the other cameras in a 320 pt
  column on the right, following (AngleSyncPlayback), a tile swaps itself in,
  each says how it was lined up (orange "by the video's date only") with −1 s
  −0.1 +0.1 +1 s; cameras filed by date are lined up by sound on opening.
  HIGHLIGHTS are dashed boxes (solid once the coach names one), every logged
  stat a TICK on the strip's lower edge (a click near one jumps there). A
  highlight opens the HIGHLIGHT CARD: the stat sheet's name as the prompt
  (typed = kept, saved on Return / Next / closing — `commitHighlightName`),
  Shown from (a chip per camera; the lit one again = back to automatic), −1 s
  / +1 s / Start here (`nudge` / `place` on every camera — its ends do NOT
  drag: a re-trim through saveCut would be undone by the reconcile, which only
  keeps `edited` highlights), the bin (`hide`, then the next opens). The action
  reads Next ↓. Find gets an Athlete menu (`FilmDeskFind.player`, the
  highlights crediting them). More: Session Highlights Reel, Reel Without
  Replays (several cameras), Side by Side. Cut by hand = I and O. The shared
  `AngleFootage` loader now also serves DEBUG demo files. DEBUG
  HOOPWISE_MAC_DEMO_GAMEFILM=1|clear (HoopwiseMac/Film/FilmDeskDebug.swift —
  two 22 s films as files, stats stamped into the newest sample game, filed
  through `fileGameFilm`; the corner by date only), HOOPWISE_MAC_FILM_OPEN=
  gamedesk. Seen on the Mac demo copy: the chips, the column following while
  playing, the highlight card with Shown from, Next, ticks, Find's Athlete
  menu. Not seen: switching camera by a click, a nudge, Start here, take out,
  lining up by sound (the demo films have no sound), a session reel. NOT
  CARRIED OVER: a play filmed only by another camera is on that camera's strip,
  not this one's (GameFilmWindow listed every play) — switch camera to reach
  it. Tests: FilmDeskTests, MulticamTests, GameFilmTests.
- STEP 5 DONE (17 Dec 2026), building a reel. HoopwiseMac/Film/
  FilmDeskReel.swift is the REEL VIEW, in the same window: Film | Reel
  switches both ways (⇧⌘1 ⇧⌘2) — Reel → Film opens the film under the
  playhead at that frame (`FilmDeskReelRules.filmUnder`; angleId + pendingTime),
  Film → Reel the attached reel, else a chooser card (recent reels + New Reel,
  sheet B11). `FilmWindowTarget.view` = .reel opens on it; `FilmDeskRouting.
  openReel` routes every place that opened ReelEditorWindow (library tiles,
  New Reel, the athlete's and studied player's reels, the session reels) to the
  desk in DEBUG. The view: picture with the reel's marks (as the old editor
  draws them), top bar (undo, redo, More: Add Clips · Export ⌘E · Rename ·
  Delete; Send, blue), the pill (play, time, Loop ⌘L; "Frozen · 2.0 s" while a
  stop holds; Add Clips on an empty reel), the REEL STRIP (Shared/Film/
  FilmReelStrip.swift: clips end to end with names and speed, freezes purple
  inside their clip, moment flags and mark bars above, the voice line under, +
  at the end; a click selects, the selected clip has fat ends that trim it in
  film seconds at its speed — `FilmDeskReelRules.dragged` — and a drag that
  starts on it moves it — `dropIndex`). The CLIP CARD: name, "2.5 s on the
  reel", the source, speed ⅛×–2×, Film sound, Split ⌘B, Re-trim in Film (the
  film view on that clip), the bin. Every change through `edit` (one undo
  step, 50 kept — the stacks live in FilmWindow so switching views keeps
  them). Keys: Space/K , . ⌘B ⌘Z ⇧⌘Z ⌥← ⌥→ [ ] ⌘L ↑ ↓ ⌫ esc. Add Clips' "cut a
  new clip" opens the Film view with the reel attached (Add to the Reel). DEBUG
  HOOPWISE_FILM_REEL_AT=<s>, _CLIP=<n>; HOOPWISE_MAC_FILM_OPEN=reel now opens
  the desk. Seen on the Mac demo copy: the demo reel (freeze, arrow, moment)
  playing as before, a clip's card, the Frozen readout. Not seen: a drag to
  reorder or trim by a real mouse, undo, split, Re-trim, the chooser, Send /
  Export from here. Tests: FilmDeskTests (drop, brackets, handle at speed,
  film under the playhead), FilmReelTests.
- STEP 6 DONE (17 Dec 2026), marking up (HoopwiseMac/Film/
  FilmDeskReelMarkup.swift, an extension of FilmDeskReel — its state is
  internal for that). Paused, a TOOL RAIL on the right (52 pt): Arrow A ·
  Circle C · Pen P · Text T · Spotlight S, then the five inks; Esc puts the
  tool down, play takes it away. No Select tool: without one, a click on a mark
  selects it, a drag moves it, a click on empty picture plays; with one, a tap
  still selects (the shared ReelDrawingInput now calls onSelect for a tap — the
  iPad / iPhone editor too). PAUSE AND DRAW MAKES THE STOP (Luther's yes, 17
  Dec 2026): `FilmDeskReelRules.placing` — a stop holding the picture takes the
  mark; on a moving frame a 2 s stop is made there first; a zoom still plays
  over the film (2.5 s). F makes an empty stop (the key the old panel printed
  and never wired); M a moment, named on its card. Selection is ReelSelection
  (clip / freeze / drawing / moment); the strip's stops, flags and mark bars
  select. CARDS: a MARK (arrow meaning 1–4, colour, Shows: On the freeze |
  Over the play — `FilmDeskReelRules.showing` moves it between the stop's list
  and the reel's timed list —, a text mark's words typed in place (a text mark
  left empty goes), from / to with Start here / End here, the bin); a STOP
  (hold − / + in half seconds 0.5–10, its marks in order with ↑ ↓, draws
  themselves on, Name this moment, the bin); a MOMENT (name, what to look for,
  Go to ↩, the bin). The picture's right-click menu: the five tools, Line,
  Zoom In Here, Freeze Here F, Name This Moment M, Split Here ⌘B, Cut a New Clip
  from This Film…. Same data and the same Reels functions as the old editor, so
  either opens the other's work. DEBUG HOOPWISE_FILM_REEL_SELECT=freeze|mark|
  moment, _TOOL=<tool>, _DRAW=1 (an arrow at the playhead). Seen on the Mac demo
  copy: the rail, a stop's card, a mark's card, a moment's card, pause and draw
  (a 2 s stop made, the reel 9.4 → 11.4 s). Not seen: drawing with a real mouse,
  moving a mark, Shows switched on screen (tested), the right-click menu, text
  marks, an export of a reel marked here. Tests: FilmDeskTests, FilmReelTests.
- STEP 7 DONE ON THE MAC (17 Dec 2026). VOICE-OVER in the Reel view: the
  mic in the dock (R) records from the playhead while the reel plays muted
  (ReelVoiceRecorder, as before); recording, everything but the red Stop
  (Space, R or esc) dims to 45 % and stands still, a line above the dock says
  "Recording from 0:04 · the reel plays muted 0:07.2 / 3:00", the voice line
  under the strip grows red; after, it is green and opens the VOICE CARD
  (times, Record again — asks first, one voice a reel —, the bin); a refused
  microphone is said in the dock with Open Settings (no alert). THE FILM MENU
  (HoopwiseMac/Film/FilmDeskCommands.swift, `FilmDeskMenu` in the app's
  commands): every desk command with its key, acting on the desk window in
  front through `FocusedValues.filmDesk` (dimmed with none); it NAMES the keys
  (the views handle them, letters only while nothing is typed) rather than
  binding them twice. The Keyboard Shortcuts window (⌘/) has "Film: the Film
  view" and "Film: the Reel view". THE OLD WINDOWS ARE GONE: FilmCutWindow,
  ReelEditorWindow and GameFilmWindow and their scenes are deleted; every way
  in opens the desk in DEBUG AND RELEASE (FilmPage, Recently Filed, the
  athlete's highlights and reels, studied players' and sent reels — via
  `FilmDeskRouting.openReel`); HOOPWISE_FILM_OLD is gone. FilmCutTarget,
  ReelEditorScreen, ReelToolStrip, ReelTimelineView, FilmOverviewBar and
  FilmZoomStrip STAY: the iPhone and iPad screens use them.
  A BUG FOUND BY THE VOICE CHECK, fixed in Shared/Services/ReelComposition.
  swift: the voice-over's AVURLAsset was made inline and released before its
  track was inserted, so the insert failed (-11800/-12780), the error was
  swallowed and EVERY VOICE-OVER WAS MISSING from reel playback and exports
  on every device. The asset is kept now, and the voice goes in at 0:00 with
  an empty range before it (an empty track takes nothing past its end).
  DEBUG HOOPWISE_REEL_VOICE_CHECK=1 (with HOOPWISE_MAC_PLACE=film on the dev
  copy): a 2 s tone as the voice at 0.5 s, a 16:9 export, read back — "reel
  voice export 4.00 s · 1 sound track(s) · in 0.519 out 0.000" (before the
  fix: 0 sound tracks). A REAL MICROPHONE RECORDING WAS NOT MADE (the dev copy
  would ask for the microphone and nothing here can answer the prompt).
  Build clean (no warnings in the desk's files). Tests: 76 film / reel / game
  / multicam tests pass.
- THE iPAD TAKES THE DESK (18 Dec 2026, Luther: "Yes, the iPad"; sheets B12 /
  B13). The window and both views MOVED to Shared/Film/ (FilmDeskWindow.swift
  = FilmWindow, FilmDeskReel.swift, FilmDeskReelMarkup.swift) and compile in
  both apps; `tr(_:_:)` moved to Shared/Utilities/Tr.swift, FilmDeskActions +
  the `filmDesk` FocusedValue to Shared/Film/FilmDeskActions.swift (the Film
  MENU stays in HoopwiseMac/Film/FilmDeskCommands.swift), the Mac's reel
  routing to HoopwiseMac/Film/FilmDeskRouting.swift.
  Shared/Film/FilmDeskPlatform.swift is every platform difference:
  `FilmDeskPlatform.touch`, optionHeld, toggleFullScreen, openMicrophoneSettings,
  `FilmDeskStatusBar` (iOS hides the status bar and home indicator),
  `FilmDeskMetrics.control` (36 pt controls on touch, 28 on the Mac).
  ON TOUCH: a Back button (chevron) leads the top bar; a tap on the picture
  shows / hides the controls (it does not play — Play is in the pill); the
  pill puts In and Out either side of Play and the action button then shows
  only Add Clip / Save / Done (no Mark In / Mark Out duplicate); the strip
  sweeps a range with a 0.35 s HOLD then drag (no ⌥ on a touchscreen) and its
  handles take a 14 pt wider touch; key hints are hidden; the name field is
  not focused by itself (the keyboard would cover the dock); upright, cards
  run the window's width (`filmDeskWideCards`); the Reel picture's
  right-click menu items are in More (Freeze Here, Name This Moment, Line,
  Zoom In Here). The 900 pt minimum width is the Mac's only.
  WHERE IT OPENS (Hoopwise/Views/Hub/FilmDeskScreens.swift): `FilmDeskHost`
  (the window, navigation and tab bars hidden) and `FilmScreen(filmId:cutId:)`
  — regular width = the desk, compact = today's GameFilmScreen /
  FilmCutScreen; Film Study's films, `ReelScreen` (regular width opens the
  desk's Reel view) and the Games tab's game films (a full-screen cover).
  The iPhone keeps FilmCutScreen, GameFilmScreen and ReelWatchScreen.
  SEEN on the iPad mini simulator (upright, demo film): the desk fitting the
  screen, In / Out on the pill, a range → the full-width card with Add Clip,
  the self-zoomed strip, the chooser, the Reel view (rail, strip, Send), an
  arrow drawn by finger making a 2 s stop and opening its card. NOT SEEN:
  landscape, the hold-to-sweep, dragging a range end or a reel clip by
  finger, Find and the highlight card on the iPad, Apple Pencil, a hardware
  keyboard's keys, Chinese, a device. Tool taps sent while the film PLAYED
  did not register on the simulator (paused they did) — check on the iPad.

## Taking media back out; the session's Media tab (18 Dec 2026, Luther)
"I still lack the ability to delete from hoopwise footage … it feels like once
added it's sealed in. I can only do it one media at the time … within a session
change the Note tab into Media tab … a complete one stop tab for media … the
button to record a game … and links to the ipad. Not a bloated page but one
that is thoughtful. As for the notes and reminders move it to the bottom of the
Plan page making it a small card." His answers: REMOVE only (never delete from
Photos); a highlight's STAT — ask, the default keeps it; order Record → Game
film → By athlete → Session photos. iPhone UI change at his request.
- THE RULES (Shared/Models/MediaRemoval.swift, pure; writers in Shared/
  Managers/SwiftDataManager+MediaRemoval.swift): `MediaPick` = .vault(student,
  entry) · .clip(owner, clip) · .highlight(session, key). `remove(_ picks:,
  alsoStats:)` takes them out through the existing writers (setVault, setClips,
  hideHighlight) and returns a `MediaUndo`; `undo(_:)` puts it all back (vault
  entries with their ids, clips at their places, highlights un-hidden with
  their cuts — every angle). `moveVaultEntries(_:from:to:)` files entries under
  other athletes (new ids, no face carried) and takes them off the first.
  `removeHighlights(alsoStats: true)` takes back the stats a clip was cut for
  (`GameHighlights.stats` = the planned group behind the clip — a steal and the
  basket after it are ONE clip, two stats) via `SessionGame.removeEvents(keys:)`
  (the history editor's Delete) and `updateSessionGame`; Undo restores the game
  only if nobody changed it since. Nothing touches Photos.
- iPHONE / iPAD (Hoopwise/Views/Components/MediaSelection.swift): Select, tap
  to tick (`.mediaSelectable`), `MediaSelectionBar` (Select All / None, n
  selected, Move… where it applies, Remove), `mediaRemoveDialog` — says what
  goes; with highlights: "Remove — keep the stats" (first, plain) or "Remove
  and delete N stats" (red, only when there are some); `MediaUndoCenter` + the
  `.mediaUndoToast()` (8 s, `media.undo`) on the session page, the athlete
  profile, the Quick Peep, the vault and the game film page. Long-press any
  thumbnail: Remove / Select Several…. Applied to: the athlete's media (See all
  = grouped by the session each came from, "Select these" per group, Move… to
  athletes through AthletePickerSheet), every ClipsCard (session, drill, play,
  studied player), the game film page's highlights (Select, Remove N), an
  athlete's Game highlights card (long-press).
- THE SESSION'S MEDIA TAB (Hoopwise/Views/Coaching/SessionMediaTab.swift; tab
  3, "Media" / 媒体 — the Notes tab is gone): RECORD THE GAME (Record with This
  Device → GameCameraScreen, which asks where the phone stands; LINKED DEVICES
  → GameCameraPanel, each camera's state), GAME FILM (the session's film row,
  moved off the Games tab — the Games tab keeps the live camera bar), BY
  ATHLETE (each athlete with media filed from this session or highlights that
  credit them: highlights as orange tiles, then photos/videos; Select / per-row
  All), SESSION PHOTOS AND VIDEOS (roll-call photo, what this device shot
  during the session and nobody filed yet, File to Athletes → SessionPhotosSheet,
  the session's ClipsCard). The ⋯ menu lost "Add Session Photos to Athletes" and
  "Game Camera" (both here now). A private session's Plan keeps its clips
  read-only when it has some. NOTES & REMINDERS: one card at the foot of the
  Plan (`plan.notes`: the coach's first line — `SessionEvent.coachNoteLines`,
  Shared/Models/SessionCoachNotes.swift, the app's markers left out — and the
  open reminders); a tap UNFOLDS the notebook and the reminders under it, in
  place. Not a sheet: the page's FocusState (the reminder line's options, the
  notes' save on leaving the editor) does not reach a sheet —
  SessionRemindersUITests caught it.
- MAC: the session's Notes tab is Media (`SessionTab.media`, HoopwiseMac/
  Session/SessionMediaPane.swift: how to record from the phone/iPad, the game
  film (opens the film desk), by athlete with click / ⌘-click selection,
  Remove… ⌫ with the same stats question, File Photos to Athletes…, the clips);
  Plan ends with a Notes & reminders row → SessionNotesView in a sheet; the
  athlete's media grid groups by session with Select These, ⌘A, Remove… ⌫, Move
  to Athletes… (MoveMediaSheet); ClipsList takes ⌘-click and Remove N Selected;
  every removal / move is one Edit ▸ Undo (`registerMediaUndo`).
- DEBUG HOOPWISE_SESSION_FILMED=1 (shot sessionPage) opens the session that has
  game film; Mac HOOPWISE_MAC_OPEN=session:filmed.
- Seen on the iPad mini: the Media tab on the 3-angle demo film, Select, the
  stats question ("delete 3 stats" for a steal clip + a block), Remove, the
  toast; the Plan's notes card; the iPhone 17 Pro's Media tab (no film); the
  Mac Media pane (no film). NOT seen: the toast's Undo tapped in time on the
  simulator (the tool's lag outran 6 s; the store's Undo is tested, multi-angle
  too), the athlete vault's select/move on screen (the simulator has few
  vault photos), the Mac selections by a real mouse, a device.
Tests: MediaRemovalTests, SessionMediaTabUITests; SessionRemindersUITests and
SessionNotesAutosaveUITests now open the notes from the Plan's card.

## Scoring a game from film (18 Dec 2026, Luther)
"Videos that I just recorded without really paying attention to the app … I
want to be able to say, oh, here's a made basket. By who? This is a turnover by
who? … like it creates a game from the media … at the top the video, at the
bottom the game engine … a miss is a tap, an assist is a drag, a score is a
hold, a turnover and steal is a drag to the opponent … if I pause a video at X
moment and log a stat, the engine knows that at this moment of the video this
has happened … a game timer that I could hit to say that the game is running
or pause." Minutes and plus-minus included (his words).
- THE ENGINE (Shared/Services/FilmScoring.swift, pure): a game scored from film
  carries `SessionGame.film: FilmScoreRecord` (games JSON, written only on such
  a game — no schema change; an older build ignores it and keeps the stats):
  the film, `start` (video second 0 on the stats' clock — the film's
  `effectiveStart`, so highlights line up with no offset), each team's lineup
  and starters at the film's start, the common bench, the GAME CLOCK as runs of
  video seconds (`ClockRun`, `to` nil = still running), SUBSTITUTIONS (video
  second, team, in, out) and PAD POINTS (a team with no players). A stat is an
  ordinary GameStatAction whose `at` = start + video second. `rebuilt(game)`
  replays everything IN VIDEO ORDER (subs before stats at the same moment):
  stats via `apply`, subs via `substitute`, pad points; court seconds credited
  to the floor only while a clock run covers the time; plus-minus to the floor
  of that moment; each stat's `clock` and `period` from the game clock;
  `quarterEnds` (time: where the clock reaches each boundary; points: the
  stat that reaches the milestone); `secondsOnCourt`, `plusMinus`,
  `clockSeconds`. `state(game, at: t)` = the game AT A MOMENT (what the board
  shows — scrub back and the score, the floor and the clock are as they were).
  So logging out of order (scrub back to add a rebound) keeps everything right.
  `togglingClock(at:)` starts a run or ends the one holding t (a run started
  before a later one ends where it begins); `stoppingClock` closes an open run
  (leaving the screen, a quarter's buzzer); `applying(board:shown:to:at:)`
  turns the live board's own edits of the shown game (a sub, a pad score, a
  planned sub answered) into timeline entries; `logging`, `undoing(Logged)`.
- iPAD (Hoopwise/Views/Coaching/FilmScoringScreen.swift, regular width): the
  coaching player on top (`filmScore.player`, every stat a mark on its scrub
  bar), the bar between (the game clock `filmScore.clock` — "RUNNING · TAP TO
  STOP" / "STOPPED · TAP TO START" at the moment on screen —, +1 +2 +3, what
  was logged last with its video time `filmScore.last`, Undo), and the LIVE
  COURT BOARD below — LiveTeamPanel for each team, the stat island, the drag
  line, "Rebound?" — fed the shown game through a binding whose setter is
  `FilmScoring.applying`. Top: Done, the score at the moment, History (the game
  history editor, rebuilt after), Finish (stops the clock, `endGame`). A time
  quarter's buzzer stops the clock where the quarter runs out while the film
  plays. START: the session's Media tab → GAME FILM → "Score a game from film"
  (`media.filmScore`) → FilmScoreStartSheet: the session's films or a video
  from Photos (filed as the session's game film by its own date), then a game
  of the session with no stats, a game already scored from that film
  ("Continue scoring"), or Set Up a New Game… (the ordinary Create Game; the
  game it makes opens on the film). Games scored from film are listed there
  (`media.filmScore.continue`). The game is written through LiveGameWrites.
- MAC: the live game window takes a film (`MacRoute.filmScore(session:game:
  film:)`, `GameWindow(filmId:)`): CoachingPlayer above the scoreboard and the
  same board, keys and chips. MacLiveGame has a FILM MODE (`startFilm`,
  `setFilmTime` — the window feeds playback time; `game` is the shown state,
  `filmStored` the stored game): log / substitute / typeScore / skipPlannedSub
  / toggleClock / undo / endGame write on video time; Space = the game clock at
  the moment on screen; Next Game, Reset and End Q now are hidden. The window
  retries loading for 5 s (a game just set up may reach the store's lists a
  beat after the window opens). Start: the session's Media pane → Score from
  Film → MacFilmScoreStart (film, then game or Set Up a New Game… → Mac
  CreateGameSheet).
- DEBUG: HOOPWISE_SHOT=filmScore (a scratch copy of the demo film session's
  first game, never saved; HOOPWISE_FILMSCORE_QUARTERS=1 = 4 × 1 min); Mac
  HOOPWISE_MAC_OPEN=filmscore with HOOPWISE_MAC_DEMO_GAMEFILM=1 and
  HOOPWISE_MAC_PLACE=film (the demo film is made by the Film page; a fresh store
  tag takes over 40 s to seed — run it twice).
- Seen on the iPad mini: the screen, the clock started, a held basket at 0:04.7
  (score 2–0, its mark on the scrub bar), scrubbing back to 0:01.1 (0–0, clock
  0:01), a bench drag = "Huáng Yì Chén in for Zhōu" at 0:01.1, the whole path
  Media tab → Score from Film → Set Up a New Game → Create → scoring Game 2 →
  Done → "Game 2 · scored from film · Black Wolves 2 – White Tigers 0" and a new
  highlight cut from that basket. Mac: the window (film pane, scoreboard,
  board, Finish Game). NOT seen: a real recorded video, the drag-to-opponent
  steal and assist on film (same board code as live), the Mac start sheet and
  clicks, quarters by time on screen, a phone (not offered there).
Tests: FilmScoringTests (out-of-order replay, clock on video time, minutes
through subs, plus-minus of the moment, a dragged steal + Undo, pad points,
quarters by time, JSON), FilmScoringUITests (iPad mini; needs the demo film).

## Two-finger scroll, game film from Files, the Plan tab crash (18–19 Dec 2026, Luther)
- CREATE GAME, TWO FINGERS SCROLL ("on iPhone and iPad it scrolls 2 times out
  of ten when using 2 fingers"): the fingers of a two-finger swipe land a few ms
  apart; the first, on a player, became a carry and the page's pan (which waits
  for `PlayerCarryRecognizer` to fail) never began. A second finger before the
  carry begins — or two fingers down when it would begin — now fails it. The
  simulator hid it (trackpad scrolling has no touches).
- FILM THAT NEVER OPENED ("stuck on opening the film"): `VideoPost.loadVideo`
  reports the iCloud download (0…1), returns Photos' own error, cancels with
  the task. `AngleFootage` shares one load per film (a second caller used to get
  nil and give up), keeps `progress` / `problems`, `cancel` / `forget`. The
  film-scoring screen shows the percentage, the error, Try Again after 12 s.
- GAME FILM IN FILES (Shared/Services/FilmFiles.swift — "not have my personal
  photos … populated by game stuff"): a video chosen from Files (iPad
  FilmScoreStartSheet, Mac MacFilmScoreStart) is copied into iCloud Drive ›
  Hoopwise › Game Film (the iCloud container's Documents; entitlements
  CloudDocuments + ubiquity container, Info.plist NSUbiquitousContainers),
  else Application Support on the device. `VaultPhoto.file` = its path,
  `localId` = "file:<path>" (optional key, old builds ignore it).
  `FilmFiles.load` / `.video` open either kind (downloading from iCloud Drive
  with NSMetadataQuery progress); films, highlights, reels, session clips,
  sound line-up and thumbnails go through them. Athlete copies of a cut still
  go to Photos (athlete media is Photos-based). Tests: FilmFilesTests.
- THE PLAN TAB CRASH (iPhone only, SIGSEGV in the Swift runtime's type decoder
  under `FlightySessionPageView.tabContent`): the page's view type was nested
  too deep for the iPhone's main-thread stack (the simulator's is bigger).
  `planTab` is now `planTopCards` / `planDrillBlocks` / `planBottomCards`
  (AnyView each) and every tab is AnyView where it is chosen. Keep new Plan
  cards inside one of those parts. Device crashes: `xcrun devicectl device
  process launch --console` + the .ips from `--domain-type systemCrashLogs`.

## Highlight pictures (19 Dec 2026, Luther)
"The videos shot with the iPhone should show the thumbnail on the iPhone, and
on the iPad as soon as it appears in iCloud." Highlight tiles were orange
cards: nothing read a picture from the film.
- Models/HighlightFrames.swift: one JPEG (≤ 400 px, ~10–20 KB) a highlight,
  taken 1.5 s before the clip's last logged stat (a hand cut: its middle).
  SYNCED, NO SCHEMA CHANGE: one SDDrillMedia row a film, no drill, kind
  "studyFilmFrames", caption "hoopwise-frames:" + JSON; at most 600 KB of
  pictures a row (later clips keep the orange card). `HighlightFrameStore`
  holds them; `addHighlightFrames` is THE writer (keeps only the film's cuts,
  folds two rows); deleting a film deletes its pictures.
- TAKEN ONLY FROM FOOTAGE ON THIS DEVICE (Services/HighlightFrameMaker.swift:
  Photos asked with no network, a downloaded Files film, DEBUG demo files) —
  never a game pulled down from iCloud for a picture. The phone that filmed
  makes them and they sync, so the iPad has them once the ROW syncs, usually
  before iCloud Photos has the video. A device that opens a film (AngleFootage
  loaded it) makes the missing ones too. `HighlightFrameJob`: runs 4 s after
  things go quiet, at most every 45 s while changes keep coming (a game scored
  from film is not re-uploaded after every stat); a film not on this device
  is asked about again after 10 min. Triggered by the reconcile after every
  refresh, by setFilm when a game film's cuts change, and by the Media tab.
- Shown: the Media tab's By athlete tiles (frame under a scrim, words
  shadowed), the game film page's highlight rows and the athlete's Game
  highlights card (iPhone/iPad and Mac) — `HighlightPicture` /
  `HighlightRowPicture` (Shared/Design).
- Seen on the iPad mini: the Media tab's tiles over the demo film. NOT seen:
  a real iPhone film, the iPad receiving the row, the athlete card, the Mac.
Tests: HighlightFrameTests.

## Drag the picture to scrub; Start instead of Create (19 Dec 2026, Luther)
"On all video players make scrubbing the finger on the screen scrub through
the film. When setting up a game, instead of create up there, it should be
start. Starting a game start recording on the linked device."
- Shared/Film/DragScrub.swift: `.scrubsOnDrag(ScrubTarget)` — a sideways drag
  across the picture scrubs, the coaching player's own measure (a full width
  = 4 s, ClipPlayback.dragged), pausing; a bare AVPlayer target can play on
  when the finger lifts. On iPhone/iPad it is a UIKit pan that only BEGINS
  sideways (UIGestureRecognizerRepresentable): a SwiftUI DragGesture on the
  picture, even a simultaneous one, stopped the page under it scrolling.
  Mac: a DragGesture. `allowed` is asked as the drag starts.
- On: the cutting screen, the phone's reel, the film desk's Film view and
  Reel view (playing: the modifier; paused: the markup input scrubs a drag
  that starts off every mark with no drawing tool — `scrubDrag`), the
  video-post preview (iPhone/iPad and Mac), the Mac's team media video. The
  athlete media-vault video on iPhone/iPad is now the COACHING PLAYER (as on
  the Mac) instead of Apple's player. The coaching player already scrubbed.
  NOT changed: the drill media viewer (Apple's player in a paging TabView —
  a scrub would trap the swipe; no way left in the app to add drill videos)
  and YouTube embeds.
- Create Game's button is START (iPhone/iPad `setup.start`; Mac "Start
  Game"). From the Games tab Start makes the game, opens its live screen as
  the setup closes (`onStart`) and calls GameCameraController.gameStarted,
  which starts every linked camera of the session whatever the recording
  scope (a camera already rolling ignores a second Start). The game clock
  still waits for its own tap. From "Score from film" Start opens the film
  scoring, no cameras.
- Seen in the simulator: the iPhone cutting screen scrubs both ways and a
  vertical drag on the picture scrolls the page; the iPad mini film desk
  scrubs (Film view 0:00 → 0:02.9; the paused Reel view off the marks, no
  edit made); Start on the iPad mini opens the live screen. NOT seen: a real
  linked camera starting, the Mac.
Tests: DragScrubTests; GameDayUITests updated for Start (not run).

## Controls stay while film plays; credit players on a clip; the Media tab refined (19 Dec 2026, Luther)
"Make the UI not disappear during video playback. Make the New clip pop up …
more practical … with bubble profile of the players marked present … tapping
on one of them opens … a basket (1, 2, 3), an assist or a highlight move. The
media page needs refinement … record with this device, score with this device
(this first links the available phone and open the camera in hoopwise, then
open the create new game page) … Game Film … videos recorded using hoopwise or
imported … a plus button to actually import … Session photos and videos …
game highlight … player highlight … clean execution and no redundancy."
- THE DESK'S CONTROLS NO LONGER FADE (`FilmDeskChrome`, Shared/Film/FilmDesk.swift):
  the 2 s idle fade is gone, playing or paused; only a tap on the picture
  (touch) hides them. Film and Reel views, iPad and Mac.
- CREDITS ON A CLIP (Shared/Film/FilmCredits.swift, pure; `FilmCredit` /
  `FilmCreditAct` in Models/FilmStudy.swift; `FilmCut.credits`, optional key —
  no schema change). On a GAME FILM the clip card (new or saved, not an
  app-made highlight) shows the session's players as bubbles (`FilmCreditRow`,
  FilmCards.swift: the roll call, else everyone expected, then anyone on a
  game's team; two-letter initials). A tap opens a menu: Basket · 1 / 2 / 3
  pts, Assist, Highlight move; one act a player, the same again takes it off;
  lit bubble + badge (1 2 3 A ★). The name follows ("Chén Yǔ Tóng 3 pts · ast
  Wú Kě Xīn") until the coach types one; a basket sets the result to Make.
  Saving sets `players` from the credits. NOT the box score (scoring from film
  is). Films that are not game films keep "Filed under" and the result row.
- A CREDITED CLIP IS A HIGHLIGHT (`GameAngles.isCredited`): `GameAngles.plays`
  adds it as a play of its own (key = the cut's id, one angle, never merged
  with another camera's clip), worth `replayScore` in the session reel. So it
  is in the player's reel, the session reel, Find's Athlete filter, the
  athlete's Game highlights card, the desk header's highlight count.
- THE MEDIA TAB (Hoopwise/Views/Coaching/SessionMediaTab.swift, rewritten):
  1. RECORD THE GAME: Record with This Device · Score with This Device
     (`media.score`, side by side in regular width). Score calls the phone
     (below), switches to the Games tab and opens its Create Game
     (`SessionGamesTabView.openSetup`); its Start starts the camera
     (gameStarted). One line under them (`media.linked` → GameCameraPanel):
     the cameras linked, "Looking for your phone…", "<phone> is ready to film"
     or how to link.
  2. GAME FILM with + (`media.film.import`: From Photos / From Files —
     `GameFilmImport`, Hoopwise/Services/GameFilmImport.swift, the filing that
     was in FilmScoreStartSheet). One row a film (`media.film.open` → the desk
     on iPad, GameFilmScreen on iPhone): its first highlight's frame, "Gimbal"
     / "Corner" / "Imported video", length, highlights, the game scored from it;
     regular width: Score / Continue / Edit (`media.film.score`).
     FilmScoreStartSheet now only picks the game for a given film.
  3. SESSION PHOTOS AND VIDEOS: GAME HIGHLIGHTS (`media.gameHighlights`, the
     frame of a play, "N plays · every player's highlights, stitched" →
     makeSessionReel → the desk's Reel view / ReelWatchScreen) and PLAYER
     HIGHLIGHTS (`media.playerHighlights`, avatar + count → makeAthleteReel);
     then the roll call / unfiled photos with File to Athletes, the ClipsCard.
  GONE (redundant): the By athlete list and its Select / Remove (removing a
  highlight stays in the desk, the game film page and the athlete's card), the
  "Score a game from film" rows, SessionGameFilmsSection.
- CALLING THE PHONE (GameCameraLink / GameCameraController): a PHONE with a
  session page open (scorer) also advertises "standby" for that session. The
  scorer lists them (`phones`) and never invites them; `callCamera` sends an
  invitation with context "session|camera" to each (now, and to any found
  later while `callingCamera`, until a camera links). The phone declines it
  (it joins nothing; a standby phone accepts no other invitation) and sets
  `cameraCall`; its session page opens GameCameraScreen (`answerCall`), which
  makes it a camera that links the ordinary way.
- Seen on the iPad mini (demo store): the controls on screen 6.7 s into
  playback; a video imported with + → "Imported video · 1:00 · Score"; a clip
  credited (Chén 3 pts, Wú assist) → the bubbles, the name, saved, reopened
  with its credits; the Media tab's Game highlights and Player highlights
  (WK 1, CY 1); Chén's reel in the desk; Score with This Device → Games tab →
  Create Game (cancelled). NOT seen: a real phone called and opening its camera
  (needs two devices on one session), Start rolling that camera, iPhone
  layout, the Mac (its Media pane is unchanged; the desk's bubbles and
  controls are shared), Chinese.
Tests: FilmCreditsTests (one act a player, names, round trip, people, a
credited play in plays and the reel, never merged).

## Delete and undo at every step (19 Dec 2026, Luther)
"Ability to delete clips and video and undo stuff should be built in at every
step and it should be foolproof."
- PUTTING BACK (Shared/Managers/SwiftDataManager+Restore.swift): `restoreFilm`
  (a removed film comes back whole; otherwise each cut through saveCut /
  deleteCut, so plays, drills and studied players get their linked clips back
  or lose them again, then the rest of the record), `removeFilm` (returns the
  snapshot), `removeReel` / `restoreReel` (the reel AND its voice-over).
  Nothing touches Photos or Files — removing never deleted footage.
- THE FILM DESK'S FILM VIEW HAS UNDO / REDO (top bar, `filmDesk.undo` /
  `filmDesk.redo`, ⌘Z ⇧⌘Z — not while a name is typed), like its Reel view:
  `UndoHistory<[StudyFilm]>` (Shared/Models/UndoHistory.swift, pure, 50 steps,
  a key folds a run of the same edit — typing the title). The state is every
  camera of the game (a highlight moves on all of them). Recorded before:
  Add Clip, Save, delete clip, credits (saved with the clip), highlight
  name, −1 s / +1 s / Start here, Shown from, take a highlight out, line up a
  camera, title, kind. After undo / redo the open card reloads from the store
  (`reloadOpenCard`) so nothing typed is saved over it. Deleting a clip asks
  nothing now ("Clip deleted — Undo puts it back"); taking out a highlight
  says the same.
- REMOVING A WHOLE FILM OR REEL offers Undo on the page it lands on
  (`MediaUndoCenter`, moved to Shared/Models/MediaUndoCenter.swift; the toast
  now stays 15 s, was 8): the desk's Remove from Film…, the Media tab's
  long-press "Remove Video (the original stays)" on a GAME FILM row, Film
  Study's long-press Remove / Delete Reel on its tiles, the phone's cutting
  screen (Remove from Film Study, Delete clip — it had no undo at all), and
  Delete Reel in both reel views. `.mediaUndoToast()` is now also on Film
  Study and the phone's cutting screen. MAC: Film page Remove and Delete Reel
  register Edit ▸ Undo (`restoreFilm` / `restoreReel`); the Mac desk's Remove
  from Film… still asks first and has no Undo after the window closes.
- Already undoable before: session clips (ClipsCard), athletes' media,
  highlights removed from the game film page / athlete card (MediaRemoval),
  reel edits in both reel views, stats while scoring from film.
- Seen on the iPad mini: a clip deleted in the desk, Undo → back ("1
  highlight"), Redo lit; a video removed from the Media tab → the toast →
  Undo → the row back. (A first try missed: the 8 s toast ran out while the
  screenshot was read — hence 15 s.) NOT seen: Film Study's long-press, the
  phone's cutting screen, reel delete + Undo, the Mac, Chinese.
Tests: UndoEverywhereTests (history steps / folding / limit, a deleted clip
refiled on its play, a removed film back exactly with credits, a deleted reel
back).

## Eight iPad markups (19 Dec 2026, Luther)
- SESSION HEADER: Complete Session is a green pill at the end of the header's
  row (`session.complete`, `heroCompleteButton`), not a full-width bar; the
  empty Games tab's "Why Play Games?" card is gone.
- HUB AS ONE PAGE (regular width): board hero 132 pt, study cards 104 pt,
  clients THREE across (six shown) with small Contract / Log session, the
  Reference rows 48 pt, section titles title3. The phone is unchanged.
- FILM STUDY HOME REDONE ("such a mess … rethink it"): a segmented Film ·
  Reels · Filed (`film.home.part`, remembered). FILM = one card a GAME
  (`GameFilmCard`, `film.game`: every camera of a session together — "2
  cameras", date, highlights; long-press removes one camera's film), then
  OTHER FILM. REELS = a grid, newest first. FILED = the places panel. The
  description line, Continue editing row and Recently filed are gone.
- GAMES TAB IN APPLE'S LOOK ("too far from the made by Apple look"):
  `GamesUI` (GamesTabDesign.swift) — system grouped cards, SF type, the
  accent colour for a lead, sentence-case titles — on the game tiles, the
  leaders and Against their usual; New Game in the accent. The RECAP and
  QuarterStatsView keep `GamesInk`'s dark page.
- CLIP PICTURES FOR EVERY FILM: the highlight-frame job now takes a picture
  of every cut of every film (it did game films only). `ClipPicture(filmId:
  cutId:)` (HighlightPicture.swift) — the frame, else a tinted film mark.
  ADD CLIPS (ReelAddClipsSheet) is a grid of pictures a film (films with
  clips first), search, a check on what is in the reel, Cut new per film.
- THE REEL STRIP: each clip shows its picture under a wash of its colour
  (`ReelClipColors` — eight, one per first credited player, else per film).
- REEL FRAMING: the editor's picture takes the footage's shape
  (`ReelComposition.shape` — upright when most of the reel is upright film;
  `ReelPlayback.frameSize` / `aspect`); exports place marks on that shape
  (`pictureRect(ratio:)`). Marks drawn on an upright reel before this were on
  a 16:9 box and now sit relative to the upright one.
- FACES ON THE NEW-CLIP BUBBLES: `FilmDeskPerson.photo` (thumbnail via
  ImageIO, `FilmDeskFaces`), initials only without a photo.
- FOLLOW AN ATHLETE (the desk's Reel view; "a spotlight that I can shine on
  an athlete and track him to show his motion"): tool `.follow`
  (`filmDesk.tool.follow`, also the picture menu) — paused, draw a box round
  the athlete; Services/ReelTracker.swift runs Vision's VNTrackObjectRequest
  over the reel's own picture at 12 samples a second, from the playhead to
  the end of the clip (≤ 12 s; stops after four low-confidence frames),
  smoothed. Stored as a SPOTLIGHT with `track: [ReelTrackPoint]` (optional
  key — an older build shows a still spotlight). `ReelDrawing.following(at:)`
  slides the box between samples; drawn as the rest of the picture dimmed
  with a ring on the athlete; the export animates the same (`followLayer`,
  path keyframes). Not on the phone's or old reel editors' strips. Tests:
  ReelTrackerTests (a made-up square followed across). NOT seen on screen:
  simulator taps did not reach the desk; a real player, the export with a
  follow on a device.
- FOUR MORE (20 Dec 2026, Luther, on build 334): the film desk's camera chips
  (bare icons upright, "Gi…" / "Sid el…" on its side) are ONE button
  (`filmDesk.cameras`: "Gimbal 1 · 5 ▾", a menu of every camera — two of a
  kind numbered, the phone under it, "to line up" — and Show Cameras Side by
  Side); the iPad's missing-film message says "Not on This iPad Yet" (it said
  Mac). The Quick Peep and profile's MEDIA card holds the game highlights
  (`GameHighlightsCard(embedded: true)` — a strip of pictures with Share reel;
  the separate card is gone). Level names say where they stand: Top of the
  group · Above average · Average · Below average · Bottom of the group, and
  the pill reads "Level · Above average".
- CARDS IN THE LEVEL'S COLOUR (20 Dec 2026, Luther: "colour cards by
  comparative level to the class they are enrolled in"; every class was the
  default blue): `automaticBackdropHex` = the athlete's skill level in their
  comparison class (slate without one) on BOTH backs, and `accentHex` follows
  the backdrop, so the header, month pill and graph are that colour. This
  REVERSES the 15 Dec choice of the class colour on Progress cards (kept then
  so children would not learn which colour means best) — at his request.

MAC UI CONSISTENCY AUDIT (25 Dec 2026, Luther: "a UI consistency audit on mac
and polish what's still raw"):
- DATES ON SCREEN go through `Date.shown(…)` (HoopwiseMac/Design/MacDates.swift):
  the APP's language and a 24-hour clock. Never `.formatted(.dateTime…)` /
  `.formatted(date:…)` in HoopwiseMac (file names keep `.iso8601`). Every
  window's content has `.macLocale()` so pickers and charts follow; a new
  scene needs it. Still to move: Settings/MacSettings.swift, Film/, the game
  window.
- 900×600 IS THE SMALLEST MAIN WINDOW — look at a changed page there too.
  Rows that do not fit use `ViewThatFits`, never a squeezed label: athlete
  header and figures, drill page, Roll Call summary, Revenue (months become a
  menu; the inspector shows only with a client chosen), Glossary columns, and
  the Phase Plan page (`GuidePhaseGridPlanner(embedded:)`).
- ‹ › in the toolbar is the only pair of chevrons for back/forward; a page's
  own way out is a titled button (All Teams, All Plays, Previous Term).
