# HoopWise parity ledger

Every feature, screen, action, export and setting the app has today, taken
from the code on 14 Dec 2026 (6b5f5da). Nothing in the native Mac rebuild is
finished until every line here is built on the Mac or the coach has dropped it.

How it was made: two read-only passes over Views/ and Components/ (part A:
app shell, sessions, games, classes, Home, athletes, settings; part B: Hub,
teams, organization, glossary, film, plays, drills, Guide, shared components,
the Catalyst Mac layer) and one over the services (part C). Every row names
the file it was confirmed in. Big files were scanned for their controls rather
than read line by line (each part's Coverage table says which), so a few
nested details may surface during the screen work; they are added here when
they do.

## Status column

| Status | Meaning |
|---|---|
| open | to be built on the Mac |
| open (Mac today) | exists only in the Catalyst Mac layer today; the native app needs its native equivalent |
| open (Mac form) | the capability is needed on the Mac, in a Mac form (a context menu instead of a swipe, a window instead of a sheet) |
| not on Mac? | phone-only, iPad-Pencil, or iOS-system feature; proposed not to be a Mac line (QUESTIONS.md, drops) |
| dead | defined but never shown; not rebuilt |
| built | done on the Mac, with evidence in evidence/ (filled in during step 4) |
| dropped | dropped by the coach (Q18, 14 Dec 2026) |

Platforms column: all = every device today; phone = compact width only;
iPad / regular-width = wide layouts; Mac-catalyst = only in today's Mac layer.

# Part C — app-wide services

## App-wide services and wiring

These have no screen of their own (or only a settings row). They live in the shared code and come to the Mac with it, but each needs wiring in the native app and must be seen working there.

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| SVC-001 | SwiftData + CloudKit private DB, one store per build type (production.store / default.store) | service | Managers/SwiftDataManager.swift, Services/ProductionMove.swift | all | same App Group and container on the native Mac | done (Mac) |
| SVC-002 | iCloud sync status (account, activity, last sync, readable error) | service | Services/CloudSyncMonitor.swift | all | shown in Settings ▸ Sync & Data | done (Mac) |
| SVC-003 | Local-only fallback when CloudKit fails, with the startup failure shown | state | SwiftDataManager init | all | must surface on the Mac too | done (Mac): startup failure alert in MainWindow |
| SVC-004 | Backup and restore of the store (restore copied in before the store opens) | action | Services/DataBackup.swift | all | | done (Mac) |
| SVC-005 | Production move ("Bring over your data") | action | Services/ProductionMove.swift | all | switched off (`isOffered` false); no Mac UI needed | dropped |
| SVC-006 | Claude Desktop connector: MCP server on 127.0.0.1:47720, access key, 64 tools | service | Services/ClaudeConnector/* | Mac-catalyst | guard becomes os(macOS); started at launch | done (Mac) |
| SVC-007 | Connector setup: copy config, install bridge script | action | ConnectorBridgeScript.swift + Settings | Mac-catalyst | | done (Mac) |
| SVC-008 | Claude in the app (Anthropic key in Keychain): describe-a-drill search, New Drill writes steps, drill rating | service | DrillFinder, DrillWriter, DrillRater, AnthropicKeyStore | Mac-catalyst | | done (Mac) |
| SVC-009 | Spotlight index (athletes, clients, classes, sessions, teams, coaches, plays, drills, glossary, studied players, films, reels) | service | Services/SpotlightIndex.swift | all | CoreSpotlight on macOS; switch in Settings | done (Mac) |
| SVC-010 | Siri / Shortcuts: Open Athlete / Class / Play / Drill, Next Class, Open Today's Session | service | Services/HoopwiseAppIntents.swift | all | App Intents on macOS | done (Mac): App Intents compiled into the Mac app, routed in the window |
| SVC-011 | Deep links hoopwise://athlete|client|session|class|team|coach|play|drill|lexicon|study|film|reel | service | Services/AppRoute.swift, SAMApp.onOpenURL | all | open in the right place / window on the Mac | done (Mac): MacOpenURL → WindowModel.show(route) |
| SVC-012 | Spotlight taps (CSSearchableItemActionType) route to the item | service | SAMApp.onContinueUserActivity | all | | done (Mac): Spotlight activity → route |
| SVC-013 | .hoopwise bundle import (open file) and export | action | Services/HoopwiseBundle*.swift | all | document type; per organization | done (Mac): Share & Import sheets; .hoopwise opened from Finder → import sheet |
| SVC-014 | Class list (上课名单.xlsx) import preview / apply / undo, export | action | Services/ClassListImport.swift, Utilities/XLSX.swift | all | | done (Mac) |
| SVC-015 | Apple Calendar sync ("Hoopwise" calendar, one-way) | service | Services/CalendarSync.swift | all | EventKit on macOS | done (Mac): Calendar re-sync on the real Mac app (dev copy never) |
| SVC-016 | Session reminders and stamped notifications (upcoming, started, completed, reminder, next cycle) | service | Models/NotificationCard.swift, SessionStatusMonitor | all | content extension is iOS-only; Mac shows standard banners | done (Mac): session start notifications on the real Mac app |
| SVC-017 | Sessions start by themselves (30 s tick) | service | Services/SessionStatusMonitor.swift | all | | done (Mac) |
| SVC-018 | Auto-close after end + 12 h; inferred absences charged 1 h after class | service | Services/AttentionEngine.swift, AttendanceInference | all | | done (Mac) |
| SVC-019 | Reconciler (dangling pointers), integrity census | service | SessionReconciler, SessionIntegrity | all | | done (Mac) |
| SVC-020 | Group contracts consolidation | service | Services/ContractConsolidation.swift | all | | done (Mac) |
| SVC-021 | Plans move on / make-up offer after a skip | service | SessionPlanShift + makeUpOffer alert | all | the alert must have a Mac host | done (Mac) |
| SVC-022 | Skill levels, blends, badges rebuilt after each refresh | service | SkillTier, SkillBlend, PlayerArchetype | all | | done (Mac) |
| SVC-023 | Activity library seeded / refreshed every launch | service | syncActivityLibrary | all | | done (Mac) |
| SVC-024 | Organization scope (two organizations, the switch only hides) | service | Services/OrganizationScope.swift | all | switcher in the Mac sidebar | done (Mac) |
| SVC-025 | Roll-call photos kept in Photos; older ones upgraded | service | Services/RollCallPhotos.swift | all | | done (Mac): roll-call photos into Photos (real Mac app) |
| SVC-026 | Coach photo cut-outs once per photo | service | Services/CoachPhotoCutout.swift | all | Vision runs on the Mac | done (Mac): CoachPhotoCutout 6 s after launch |
| SVC-027 | Widget snapshot writer | service | Services/WidgetSnapshotWriter.swift | all | the Mac writes its own snapshot for its desktop widgets (HoopwiseMacWidgets, 24 Dec 2026) | done (Mac) |
| SVC-028 | Live Activities | service | Services/SessionLiveActivityManager.swift | phone / iPad | none on the Mac | dropped |
| SVC-029 | Background refresh that ends a finished Live Activity | service | SAMApp BGTask | phone / iPad | none on the Mac | dropped |
| SVC-030 | Language: English / Chinese in-app switch, plus Languages by Area | setting | LocalizationManager, AreaLanguage | all | | done (Mac) |
| SVC-031 | Haptics | service | Utilities/HapticFeedback.swift | phone | none on the Mac | dropped |
| SVC-032 | Startup failure / iCloud unavailable message | state | SwiftDataManager.startupFailure | all | | done (Mac): startup failure alert |

# Part A — app shell, sessions, games, classes, Home, athletes, settings


Built from the code (read-only), 14 Dec 2026. Paths relative to `Hoopwise/`. "regular" = regular-width (iPad, also open Duo / Pro Max landscape); "Mac-catalyst" = `FilmRoom.isOn` or `targetEnvironment(macCatalyst)`.

## App shell · launch, windows, menus, routing

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| APP-001 | Splash (blue screen, white logo, spinner) while data loads | screen | SAMApp.swift splashView | all | shown until `loadAllData` + SessionStatusMonitor start | done (Mac) |
| APP-002 | Onboarding gate: shows OnboardingView until `hasOnboarded` (UserDefaults) | state | SAMApp.swift body | all | see ONB-* | done (Mac): welcome only while no coach is named |
| APP-003 | Main window = MainTabView | screen | SAMApp.swift mainAppContent | all | | done (Mac) |
| APP-004 | Open `hoopwise://…` links (widgets, Spotlight, Shortcuts, Siri) → AppRouter | action | SAMApp.swift onOpenURL | all | AppRoute: session, athlete, client, class, team, coach, play, drill, lexicon, study, film, reel | done (Mac): hoopwise:// routes open in the window |
| APP-005 | Open a `.hoopwise` bundle file (AirDrop/Mail/Files) → posts bundle-open request (OrganizationView shows import preview) | action | SAMApp.swift onOpenURL | all | import UI lives in Hub (other ledger) | done (Mac): bundle file → BundleImportSheet |
| APP-006 | Spotlight result tapped → opens its route | action | SAMApp.swift onContinueUserActivity | all | | done (Mac): Spotlight → route |
| APP-007 | Background task: end a finished class's Live Activity | state | SAMApp.swift .backgroundTask(appRefresh) | phone/iPad (not Catalyst) | `SessionLiveActivityManager.cleanupTaskId` | dropped |
| APP-008 | Refresh all caches when app becomes active | state | SAMApp.swift onChange(scenePhase) | all | | done (Mac): refresh on activate (≥ 60 s) |
| APP-009 | Claude Desktop connector server started at launch when enabled | state | SAMApp.swift init | Mac-catalyst | `ConnectorSetup.isEnabled`; 127.0.0.1 MCP | done (Mac) |
| APP-010 | Mac popups/glass installed at launch (MacGlass, MacPopups) | state | SAMApp.swift init | Mac-catalyst | window-sized popups, frosted glass | n/a (Mac): Catalyst window layer |
| APP-011 | Second window: Coach Board (`FilmRoom.boardWindowId`, 1500×1000) | screen | SAMApp.swift WindowGroup | Mac-catalyst (scene exists everywhere) | CoachBoardWindow (Views/Mac/FilmRoom.swift) | done (Mac) |
| APP-012 | Settings window (`settingsWindowId`, fixed size) | screen | SAMApp.swift WindowGroup | Mac-catalyst | MacSettingsWindow (Views/Mac/FilmRoom.swift) | done (Mac) |
| APP-013 | Menu Hoopwise ▸ Settings… ⌘, | shortcut | SAMApp.swift commands | Mac-catalyst | posts hoopwiseOpenSettingsWindow | done (Mac) |
| APP-014 | File ▸ New Session… ⌘N | shortcut | SAMApp.swift commands | Mac-catalyst | → Sessions tab → Add Session sheet | done (Mac) |
| APP-015 | File ▸ New Athlete… ⇧⌘N | shortcut | SAMApp.swift commands | Mac-catalyst | → Athletes tab → Add athlete | done (Mac) |
| APP-016 | File ▸ New Class… ⌥⌘N | shortcut | SAMApp.swift commands | Mac-catalyst | MacMenuAction.newProgram | done (Mac) |
| APP-017 | File ▸ New Drill… ⇧⌘D | shortcut | SAMApp.swift commands | Mac-catalyst | MacMenuAction.newDrill (Drills page answers) | done (Mac) |
| APP-018 | File ▸ New Play… ⇧⌘P | shortcut | SAMApp.swift commands | Mac-catalyst | MacMenuAction.newPlay | done (Mac) |
| APP-019 | File ▸ New Team… | menu | SAMApp.swift commands | Mac-catalyst | MacMenuAction.newTeam | done (Mac) |
| APP-020 | File ▸ Reload Data ⌘R | shortcut | SAMApp.swift commands | Mac-catalyst | refreshAllCaches | done (Mac) |
| APP-021 | Edit ▸ Search Everything… ⌘K | shortcut | SAMApp.swift commands | Mac-catalyst | Home search (replaces system Find group) | done (Mac) |
| APP-022 | Edit ▸ Find Athlete ⌘F | shortcut | SAMApp.swift commands | Mac-catalyst | Athletes tab, search field focused | done (Mac): Find Athlete ⌥⌘F |
| APP-023 | View ▸ Coach Board Window ⇧⌘B | shortcut | SAMApp.swift commands | Mac-catalyst | | done (Mac) |
| APP-024 | Go ▸ Today ⌘T | shortcut | SAMApp.swift commands | Mac-catalyst | Sessions calendar jumps to today | done (Mac) |
| APP-025 | Go ▸ Next Session ⇧⌘T | shortcut | SAMApp.swift openNextClass | Mac-catalyst | session on now, else next to start; skips didNotHappen | done (Mac) |
| APP-026 | Go ▸ Home ⌘1 / Sessions ⌘2 / Athletes ⌘3 / Revenue ⌘4 | shortcut | SAMApp.swift commands | Mac-catalyst | sidebar places 0–3 | done (Mac) |
| APP-027 | Go ▸ Plays ⌘5 / Drills ⌘6 / Glossary ⌘7 / Guide ⌘0 / Film Study (no key) | shortcut | SAMApp.swift commands | Mac-catalyst | places 4,5,6,9,10 | done (Mac) |
| APP-028 | Go ▸ Teams ⌘8 / Staff & venues ⌘9 | shortcut | SAMApp.swift commands | Mac-catalyst | places 7,8 | done (Mac) |
| APP-029 | Help ▸ Set Up Claude Desktop and Claude in the App… | menu | SAMApp.swift commands | Mac-catalyst | opens Settings window | done (Mac) |
| APP-030 | Tab bar: Home · Sessions · Athletes · Hub (bottom bar on iPad too, forced compact) | screen | Views/MainTabView.swift body | phone/iPad | `@SceneStorage("selectedTab")`; selection haptic | n/a (Mac): iPhone/iPad tab bar; the Mac has a sidebar |
| APP-031 | Mac shell: sidebar (FilmRoomShell) instead of tab bar; places Sessions/Athletes/Hub(Revenue)/Home… | screen | Views/MainTabView.swift body | Mac-catalyst | sidebar itself is Views/Mac (other ledger) | done (Mac) |
| APP-032 | Theme: preferredColorScheme from ThemeManager.isDarkMode | setting | Views/MainTabView.swift | all | Mac follows MacFocus (light in front, dark behind) | n/a (Mac): the Mac follows the system appearance |
| APP-033 | "Data problem" alert when the store failed to open / a save failed | state | Views/MainTabView.swift .alert | all | dataManager.errorMessage | done (Mac): Data Problem alert |
| APP-034 | Roll-call photo prompt at 5 min before class end (global sheet) | screen | Views/MainTabView.swift sheet(showingRollCallFromBanner) | phone/iPad (not Mac) | RollCallPhotoSheet reason .endingSoon; saves photo ALONE (setSessionAttendancePhoto) then into Photos | dropped |
| APP-035 | Route sheet: session page | screen | MainTabView.deepLinkPage | phone/iPad | on Mac a session opens in the work area instead | done (Mac) |
| APP-036 | Route sheet: athlete profile (StudentDetailView) | screen | MainTabView.deepLinkPage | all | | done (Mac) |
| APP-037 | Route sheet: private client → ContractPage | screen | MainTabView.deepLinkPage | all | | done (Mac): client route → contract page |
| APP-038 | Route sheet: coach profile (CoachProfileDetailView) | screen | MainTabView.deepLinkPage | all | Views/Hub | done (Mac): coach route → Staff & Venues |
| APP-039 | Route sheets with Done: class, team, play, drill, lexicon entry, studied player, film, reel | screen | MainTabView.routedPage | all | missing record = dropped | done (Mac): class/team/play/drill/lexicon/study/film/reel routes |
| APP-040 | Make-up class offer alert host (`.makeUpOfferAlert()`) | screen | MainTabView body | all | Components/MakeUpOfferAlert.swift; accept creates make-up session | done (Mac) |
| APP-041 | Launch jobs: roll-call photos upgraded into Photos (8 s), coach photo cut-outs (6 s) | state | MainTabView.handleAppear | all | never asks Photos permission | done (Mac): cut-outs 6 s, photo upgrade 8 s (real app) |
| APP-042 | Mac window configuration (MacWindow.configure) | state | MainTabView.handleAppear | Mac-catalyst | hides title/toolbar, 900×680 min | n/a (Mac): Catalyst window chrome |
| APP-043 | `openLiveSession` notification opens the live session's page | action | MainTabView onReceive | all | | done (Mac) |

## Sessions tab · header, classes list, archived

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| SES-001 | Sessions tab page: Classes ⇄ Calendar (opens on Calendar) | screen | Coaching/FlightySessionRootView.swift FlightySessionRootView | all | | done (Mac) |
| SES-002 | Phone header: Classes / Calendar glass switch with counts (active classes; today's sessions) | action | FlightySessionRootView.phoneHeader | phone/iPad | | dropped |
| SES-003 | Phone header "+" New Class (only on Classes) → New Class flow | action | FlightySessionRootView.phoneHeader | phone/iPad | AddProgramOnboardingView; lands on Classes | done (Mac) |
| SES-004 | Organization switcher in header (only with two organizations) | action | FlightySessionRootView headers | all | OrganizationSwitcher (Views/Organizations) | done (Mac) |
| SES-005 | Mac header: "Sessions", quiet Calendar/Classes switch with counts | action | FlightySessionRootView.macHeader | Mac-catalyst | ids sessions.part.programs / sessions.part.calendar | n/a (Mac): the Mac has Calendar and Classes as sidebar places |
| SES-006 | Mac header button New Class / New Session (follows part shown) | action | FlightySessionRootView.macHeader | Mac-catalyst | id sessions.new | done (Mac) |
| SES-007 | Menu answer: New Class (⌥⌘N) opens New Class flow; Today switches to calendar | shortcut | FlightySessionRootView onMacMenu | Mac-catalyst | | done (Mac) |
| SES-008 | Classes list grouped by first weekday, then Private lessons, No fixed day; count per section | screen | FlightySessionRootView.swift FlightyProgramsListView | all | ProgramListGroup | done (Mac) |
| SES-009 | Row "Private clients · N" → PrivateClientsListView | action | FlightyProgramsListView.programsList | all | Views/Hub/FlightyHubView.swift (other ledger) | done (Mac) |
| SES-010 | Class row → Class page (FlightyProgramDetailView) | action | FlightyProgramsListView | all | row: age badge, name, org tag, "+ other days" chip, subtitle, next session relative ("Today", "3d", "2w") | done (Mac) |
| SES-011 | Search classes (name, display name, venue) | action | FlightyProgramsListView .searchable | all | SearchText.matches (tone/space-free) | done (Mac) |
| SES-012 | Row "Archived · N" → Archived classes sheet | action | FlightyProgramsListView | all | | done (Mac) |
| SES-013 | Empty state "No Classes Yet — tap +" | state | FlightyProgramsListView.emptyState | all | | done (Mac): No Classes Yet |
| SES-014 | All-archived state with View Archived button | state | FlightyProgramsListView.allArchivedState | all | | done (Mac) |
| SES-015 | Archived Classes sheet (Done) | screen | FlightySessionRootView.swift ArchivedProgramsView | all | empty state when none | done (Mac) |
| SES-016 | Archived row: Restore (status → Active) | action | ArchivedProgramRow | all | updateProgram | done (Mac) |
| SES-017 | Archived row: Delete Forever → alert "Permanently Delete?" | action | ArchivedProgramRow | all | deleteProgram (cascades phases+sessions, refunds) | done (Mac) |

## Sessions · Calendar

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CAL-001 | Calendar: week strip + day's session list | screen | FlightySessionRootView.swift FlightySessionsCalendarView | all | | done (Mac): Day · Week · Month, class filter pane, inspector |
| CAL-002 | Mac wide layout (≥ 820 pt): month grid on the left, day list on the right | screen | FlightySessionsCalendarView.calendarMaster | Mac-catalyst | id calendar.macLayout; arrows step by month | done (Mac): replaced by Day/Week/Month + mini-month |
| CAL-003 | Month/year title button toggles week strip ⇄ full month grid | action | calendarHeader | all | | done (Mac): scale picker, ⌥⌘1–3 |
| CAL-004 | "Today" button (shown when another day selected) | action | calendarHeader goToToday | all | | done (Mac): Today ⌥⌘T |
| CAL-005 | ‹ › previous/next week (month on Mac wide) | action | calendarHeader navigateWeek | all | | done (Mac): ‹ › and ⌘← ⌘→ |
| CAL-006 | Week strip is a paged horizontal scroll (±520 weeks); swipe moves the selected day by a week | gesture | weekStrip | all | id calendar.weekScroll | done (Mac): ‹ › / ⌘← ⌘→ (no swipe strip) |
| CAL-007 | Day cell tap selects day; up to 3 format-coloured dots + "+" | action | appleDayCell | all | today filled circle | done (Mac): month cells list the day's sessions |
| CAL-008 | Day list header: date · Today · "N sessions" | state | sessionsListView | all | | done (Mac): Day view and the inspector |
| CAL-009 | Empty day "No Sessions — Nothing scheduled…" | state | sessionsListView ContentUnavailableView | all | | done (Mac): empty days stay empty; double-click adds |
| CAL-010 | "Add Session" row → Add Session flow (date preset to selected day) | action | sessionsListView | phone/iPad (hidden on Mac) | AddSessionOnboardingView | done (Mac): New Session sheet; double-click an empty day or hour |
| CAL-011 | ⌘N / Mac New Session button opens Add Session sheet | shortcut | onReceive hoopwiseOpenAddSession | Mac-catalyst | | done (Mac): ⌘N (from anywhere: opens the calendar) |
| CAL-012 | Session row → Session page | action | sessionListRow | all | CompactSessionRow: colour bar, status (NOW pulse, ended-open, completed, SKIPPED, CANCELLED strike), notes icon (calendar.row.notes), class name only if title lacks it, expected headcount | done (Mac): double-click opens; Open in New Window |
| CAL-013 | Swipe (trailing): Delete | gesture | sessionListRow swipeActions | phone/iPad | confirms first | done (Mac): menu ▸ Delete Session… |
| CAL-014 | Swipe (trailing): Delete Upcoming (series, >1 ahead) | gesture | sessionListRow swipeActions | phone/iPad | | done (Mac): Delete Upcoming in Series (asks) |
| CAL-015 | Context menu: Delete Session / Delete Upcoming in Series (N) | menu | sessionListRow contextMenu | all | | part (Mac): Delete Session; Delete Upcoming in Series next |
| CAL-016 | Delete confirmation dialog: says what goes (attendance/games/notes, refund) or "held sessions stay" for series | state | sessionListRow confirmationDialog | all | deleteSessionEvent / deleteRecurringSeries (only unstarted scheduled) | part (Mac): the single-session words |
| CAL-017 | Mac right-click menu on row: Open, Mark Everyone Present (confirmed), Copy Details | menu | `.sessionMacMenu` Views/Components/MacMenus.swift | Mac-catalyst | via setStudentAttendanceStates | part (Mac): Open, Open in New Window, Copy Details |
| CAL-018 | Menu "Today" (⌘T) resets selected day | shortcut | FlightySessionsCalendarView onMacMenu(.today) | Mac-catalyst | | done (Mac) |

## Session page · frame, header, ⋯ menu, lifecycle

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| SPG-001 | Session page (hero card + CTA + tab selector + tab content) | screen | Coaching/FlightySessionPageView.swift FlightySessionPageView | all | opens on Attend by default; scrimmage → Games; team practice/game/game prep/assessment → Plan (`openingTab`) | done (Mac) · Plan · Roll Call · Notes; Games lands with the live game |
| SPG-002 | Hero card: title (strike if cancelled), venue, phase line ("Guide phase n · …" / "Phase n · …"), status pill (pulses live), format badge, Bonus badge, date and time pills over a court of the session type | state | heroCard, heroStatusPill, heroMapBackground | all | CourtArtStyle(sessionType) | done (Mac) |
| SPG-003 | Floating Back button | action | page overlay | phone/iPad | hidden when embedded in split | dropped |
| SPG-004 | Tab selector Plan · Attend · Games · Notes (system segmented) | action | systemTabSelector | phone/iPad | Games only when the type has games or the session holds games | done (Mac): toolbar segmented, ⌥⌘1–3 |
| SPG-005 | Mac tab selector: 44 pt capsule with sliding pill | action | macTabSelector | Mac-catalyst (when not workspace) | | n/a (Mac): Catalyst tab capsule |
| SPG-006 | Mac WORKSPACE (≥ 860 pt): compact header; Plan / Games / Notes on the left; fixed roster column (CTA + stats + attendance) on the right | screen | macWorkspace | Mac-catalyst | ids session.workspace, session.workspace.tab.N, session.workspace.roster; roster 340/400 pt | done (Mac): replaced by the toolbar tabs + Table |
| SPG-007 | Book spread (open iPhone Duo): same workspace, roster on the right page, bookHeader | screen | macWorkspace + bookHeader | phone (Duo) | session.spread (suspended work; keep or drop) | dropped |
| SPG-008 | CTA "Didn't Happen" (scheduled & past) → Skip sheet | action | primarySessionCTA | all | canEdit | done (Mac): ⋯ and Session menu |
| SPG-009 | CTA "Mark Completed" (scheduled & past) | action | primarySessionCTA completeSession | all | start→complete; roll-call photo prompt after (not Mac) | done (Mac) |
| SPG-010 | CTA "Complete Session" (in progress) | action | primarySessionCTA | all | ends live engine + Live Activity; RollCallPhotoSheet .completed unless photo exists (not Mac) | done (Mac): no roll-call photo prompt (Q11) |
| SPG-011 | ⋯ menu button | menu | page overlay Menu | all | id session.more | done (Mac): toolbar ⋯ + menu bar Session menu |
| SPG-012 | ⋯ Edit Details → Edit Session sheet | action | ⋯ menu | all | see SPG-030 | done (Mac): ⌘E |
| SPG-013 | ⋯ Manage Students → Manage Students sheet | action | ⋯ menu | all | id session.manageStudents | done (Mac): Add Athletes + Remove (Roll Call) + Use the Class Roster… |
| SPG-014 | ⋯ Mark All Present (confirmed; money line differs billed vs never-billed) | action | allPresentMenuItem / allPresentConfirmation | all | id attendance.allPresent; excused stay excused; one batched write | done (Mac): ⌥⌘P |
| SPG-015 | ⋯ Print Player Cards (A4) → card print setup → PDF → share sheet | export | ⋯ menu, CardBackdropSheet, exportPlayerCards | all | AthleteCardRenderer.printSheet; "No players to export"/"Export Failed" alerts; spinner overlay | done (Mac) |
| SPG-016 | ⋯ Mark Completed (scheduled & past) / Complete Session (in progress) | action | ⋯ menu | all | | done (Mac) |
| SPG-017 | ⋯ Skip Session / "Didn't Happen — Skip" (from completed) | action | ⋯ menu | all | SessionLifecycle.isAllowed(.skip); id session.skip | done (Mac) |
| SPG-018 | ⋯ Mark Scheduled / "It Did Happen — Reopen" | action | ⋯ menu resetToScheduled | all | hidden when auto-close would undo it; plans pulled back | done (Mac) |
| SPG-019 | ⋯ Add Session Photos to Athletes → SessionPhotosSheet | action | ⋯ menu | all | Views/Components/AthleteMediaViews.swift; id session.photos | done (Mac): session ⋯ Add Session Photos… |
| SPG-020 | ⋯ Restore Earlier Version → versions sheet | action | ⋯ menu | all | see SPG-034 | done (Mac): ⋯ and Session menu |
| SPG-021 | ⋯ Delete Session → alert | action | ⋯ menu / deleteSession | all | deleteSessionEvent (refunds) | done (Mac): ⌘⌫, asks |
| SPG-022 | Skip sheet: reason list (SkipReason), Skip button, Cancel | screen | FlightySessionPageView.swift SkipSessionSheet | all | medium detent; writes "Skipped: reason"; refunds; plan moves on | done (Mac) |
| SPG-023 | Make-up class offer alert after skip | state | `.makeUpOfferAlert()` | all | Components/MakeUpOfferAlert.swift | done (Mac): alert on the main window that was key last (words shared) |
| SPG-024 | Live refresh from store (another device) keeping unsaved marks / notes | state | refreshSessionFromStore | all | | done (Mac): page reads the store; pending marks kept |
| SPG-025 | Notes autosave 2 s after typing, on blur, tab leave, page close, app background | state | notesEdited / flushNotes | all | setSessionNotes | done (Mac) |
| SPG-026 | Attendance marks batched 0.6 s, flushed on leave/background | state | setAttendanceState / flushAttendanceMarks | all | setStudentAttendanceStates → redemption | done (Mac): SessionMarks, one undo step a change |
| SPG-027 | Whole-session saves keep live fields (games, marks, photo) | state | saveSession | all | updateSessionEvent(keepLiveFields: true) | done (Mac) |
| SPG-028 | Remove-from-session alert (shared by swipe, menus) | state | .alert "Remove from this session?" | all | message from RosterImpact; clears mark + refunds; games kept; id attendance.confirmRemove | done (Mac) |
| SPG-029 | Swipe-back gesture enabled with hidden nav bar | gesture | EnableSwipeBackGesture | phone/iPad | | dropped |
| SPG-030 | Edit Session sheet: Name (one-offs only), Date, Starts, Ends, Venue, Type (5 own types), Save/Cancel | screen | Coaching/SessionPageView.swift EditSessionDetailsView | all | moving the date moves start/end the same day; Save off when end ≤ start; ids editSession.type/.save | done (Mac) |
| SPG-031 | Manage Students sheet: search, tick athletes, "Back to the class roster", Done/Cancel | screen | FlightySessionPageView.swift ManageSessionStudentsSheet | all | opens on who is expected; Done off when emptying a class session; ids sessionRoster.* | done (Mac): as SPG-013 |
| SPG-032 | Manage Students: removal confirmation (mark cleared, refunded, games kept) | state | ManageSessionStudentsSheet alert | all | setSessionRoster; id sessionRoster.confirmRemove | done (Mac) |
| SPG-033 | Player of the Session picker sheet (tap to select/deselect, Done) | screen | Coaching/SessionPageView.swift SessionStudentPickerView | all | lists present once roll call started, else expected | done (Mac) |
| SPG-034 | Restore Earlier Version sheet: Now + last 10 revisions (games, stat lines, points, present/excused/absent, photo, shooting) | screen | Coaching/SessionVersionsSheet.swift | all | | done (Mac) |
| SPG-035 | Versions: tap a revision → "Restore this version?" alert | action | SessionVersionsSheet | all | restoreSession (keeps current first) | done (Mac): double-click or Restore…, asks |
| SPG-036 | Versions: "Bring back the shooting results only" | action | SessionVersionsSheet | all | id versions.restoreShooting | done (Mac) |
| SPG-037 | Session photo viewer (full screen, pinch zoom to 5×, close) | screen | FlightySessionPageView.swift SessionPhotoViewer | all | "Unable to load photo · Close" fallback | done (Mac): RollCallPhotoViewer (zoom to 5×) |

## Session page · Plan tab

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PLN-001 | Plan tab layout by type: game → game plan card; team practice → team plan card; Guide session → Guide card; else Generate Plan | screen | planTab | all | | done (Mac): Plan by type: Game Day / team practice sections |
| PLN-002 | Game plan card (game sessions): opponent, score, keys, lineup, rotation, opponent, Game sheet, Edit | screen | SessionGamePlanCard (Views/Hub/TeamGameDay.swift) | all | other ledger lists internals | done (Mac): GameDaySection |
| PLN-003 | Team practice card: Working on, Build/Rebuild plan from team, who does what | screen | SessionTeamPlanCard (Views/Hub/TeamScreens.swift) | all | | done (Mac): TeamPracticeSection |
| PLN-004 | Guide session card: Following the Guide bar, Session sheet, checks, coach rating | screen | GuideSessionCard (Views/Guide/GuideViews.swift) | all | | part (Mac): Guide bar, phase checks, coach rating table — the printable Session sheet waits for the shared PDF pages (exports pass) |
| PLN-005 | Generate Plan button (empty plan) → Generate sheet | action | generatePlanButtonContent | all | canEdit, non-Guide | done (Mac) |
| PLN-006 | Plan rationale line + Regenerate (planned) | action | generatePlanButtonContent | all | id plan.rationale | done (Mac) |
| PLN-007 | Generate sheet: Build it around (8 skill chips, preselected = phase gaps) | action | Coaching/PlanGenerateSheet.swift | all | ids generate.skill.<axis> | done (Mac) |
| PLN-008 | Generate sheet: athletes' common focus chips "+ skill · N athletes" | action | PlanGenerateSheet | all | ids generate.focus.<axis> | done (Mac) |
| PLN-009 | Generate sheet: Warm-up minutes stepper 5–60 / Skills 5–90 | action | PlanGenerateSheet | all | generate.warmup / generate.skills | done (Mac) |
| PLN-010 | Generate sheet: Level 1–5 segmented (footer names engine pick) | action | PlanGenerateSheet | all | generate.level | done (Mac) |
| PLN-011 | Generate sheet: Mix Auto/All new/Half/Mostly review; Don't repeat last session; Keep what's planned (when planned) | action | PlanGenerateSheet | all | generate.mix / generate.keep | done (Mac) |
| PLN-012 | Generate (keeps notes, plays, rules, coaches, team, game plan, prep, bonus, tracked drills + results, Guide ratings, clips) | action | generatePlanFromLibrary | all | id generate.go | done (Mac): generatePlan (shared) |
| PLN-013 | Game Prep card: pick a coming game (keys, defense, opponent, plays) or type opponent / keys / notes; Clear | screen | Coaching/SessionTypeCards.swift GamePrepCard | all | ids gamePrep.choose/.opponent/.addPlays | done (Mac): Preparing For section |
| PLN-014 | Game Prep: "Add them to this plan" (the game's plays) | action | GamePrepCard | all | | done (Mac) |
| PLN-015 | Assessment card: tick tests (Guide checks, tracked shooting, your tracked drills) → into Skills | action | SessionTypeCards.swift AssessmentCard | all | id assessment.test | done (Mac): tests as checkboxes |
| PLN-016 | Assessment: Evaluate everyone → sheet, one athlete at a time with sliders, Previous/Next | screen | EvaluateEveryoneSheet | all | AthleteSkillsEvaluationCard(startsEditing); ids assessment.evaluate, evaluate.next | done (Mac): Evaluate Everyone sheet; saveEvaluation shared |
| PLN-017 | Plan balance dashboard: octagon plan vs target, Leans on, Neglected with "Find drills" | screen | Coaching/SessionPlanDashboard.swift SessionPlanDashboard | all | not on private sessions / types without skills; ids plan.dashboard, plan.find.<axis>, plan.groupWeakest | done (Mac): inspector ⌥⌘B |
| PLN-018 | Find drills → library picker on that skill | action | onFind → DrillPickerRequest(attribute) | all | | done (Mac) |
| PLN-019 | Blocks: WARM-UP (or LIGHT WORK for recovery; "BLOCK 1" on Guide), SKILLS ("BLOCK 2"), GAME · BLOCK 3 (Guide only), PRE-GAME WARM-UP (games) | screen | curriculumSection | all | header minutes = sum of drills | done (Mac) |
| PLN-020 | Guide notes "Then a small game…" / "Look for: …" | state | guideNote | all | | done (Mac): Look for line on Block 3 |
| PLN-021 | Block "+" → library picker (multi-add) | action | curriculumSection | all | ids plan.add.warmup/skills/game | done (Mac): ⇧⌘A |
| PLN-022 | Block "+" long-press → Quick Text inline field (Return/✓ adds a quick-note drill, ✕ closes) | gesture | curriculumSection contextMenu + addInlineTextDrill | all | creates private quick-note drill | done (Mac): a Quick text line in each block, Return adds |
| PLN-023 | Library picker sheet: DrillsLibraryView(pick:) — add/remove taps, "Done · N added" | screen | FlightySessionPageView.swift SmartDrillPickerSheet | all | Views/Drills; id drillPicker.done | done (Mac): library sheet, multi-select, Space |
| PLN-024 | Drill row: thumbnail, name, preference mark, Guide step label, done check; tap expands | action | drillRow | all | id guide.step | done (Mac): name, preference mark, Guide step, kind icon |
| PLN-025 | Drill row grip: drag to reorder within its block | gesture | planReorderGesture | all | high-priority drag; saves on release; id plan.drag | done (Mac): drag within a block; menu moves between |
| PLN-026 | Expanded row: media carousel (photo/video → full-screen viewer; drawing → drawing sheet) | action | drillRow DrillMediaCarousel | all | DrillMediaViewer / DrillDrawingSheet | done (Mac): photos and videos in Quick Look |
| PLN-027 | Expanded row: description, first 3 steps | state | drillRow | all | | done (Mac): Space / double-click |
| PLN-028 | Expanded row: Details → drill page sheet | action | drillRow | all | DrillDetailView | done (Mac) |
| PLN-029 | Expanded row: move up / move down | action | drillRow moveDrill | all | | done (Mac) |
| PLN-030 | Expanded row: Rate menu (Use more/Normal/Use less/Never) + "Never use, and take it out" | menu | drillRow Menu | all | setDrillPreference; id plan.rateDrill | done (Mac) |
| PLN-031 | Expanded row: Remove | action | drillRow removeDrill | all | | done (Mac): ⌫ |
| PLN-032 | Guide ladder box: step n of m, Now/Next, "Group has it · next step" | action | guideLadderBox | all | moveGuideSeries; ids guide.ladder, guide.ladder.next | done (Mac) |
| PLN-033 | Media drill row: clips line → coaching player | action | MediaClipsLine (Views/Drills/MediaDrillViews.swift) | all | | done (Mac): media drill clips line |
| PLN-034 | Tracked shooting drill row: tracker line (setup, n/N logged, group result ↑↓, Log / Round N) → Shooting station | action | Coaching/ShootingStation.swift ShootingTrackerLine | all | id shooting.tracker.<drill> | done (Mac): tracker line on the row; double-click opens the station |
| PLN-035 | Coach's tracked drill row: tracker line → custom station | action | Coaching/CustomTrackStation.swift CustomTrackerLine | all | id track.line | done (Mac): tracker line; double-click / Log Results… opens its station |
| PLN-036 | "Shooting results" rows for tracked drills with results that left the plan | state | shootingAddOns | all | | done (Mac) |
| PLN-037 | Plays & Rules card (non-private): plays picker by category, + menu Add Plays / Add a Rule, move/remove; game = Calls by situation + defense line | screen | SessionPlanPlaysSection (Views/Plays/SessionPlanPlays.swift) | all | other ledger lists internals | done (Mac): Plays & Rules section (game calls with Game Day) |
| PLN-038 | Clips card (private sessions): + from Photos (Files on Mac), numbered thumbnails, missing count, Allow access | screen | Coaching/SessionClipsViews.swift ClipsCard | all | ids session.clips, .clip, .missing; VaultAddButton | done (Mac): Photos picker, Files (imported into Photos), drop files; missing count |
| PLN-039 | Clip viewer: clip large (video loops, muted), "What to look for" note, ‹ › and thumbnail strip, Done | screen | SessionClipsViews.swift ClipViewer | all | note saved on leave/Return/Done | done (Mac): viewer, note, ‹ › ⌘[ ⌘] |
| PLN-040 | Clip viewer ⋯: Move earlier / Move later / Save as a media drill… / Remove from this session (confirm; stays in Photos) | menu | ClipViewer toolbar | all | id <owner>.more | part (Mac): move earlier / later and remove in the list menu; Save as a media drill comes with Drills |
| PLN-041 | Coaching player: scrub bar, frame back/forward (, .), play Space, speed ⅛ ¼ ½ 1×, loop A/B (keys A B, ✕), pinch zoom ≤5× + pan, double-tap zoom, mute M, drag across picture scrubs | gesture | Views/Components/CoachingVideoPlayer.swift | all | used by every clip viewer | done (Mac): Space , . A B Esc M 1–4, scrub both ways, drag across the picture; pinch zoom not on the Mac |
| PLN-042 | Clip study bar: Trim menu (Start here / End here / Trim to A–B / Show whole / Back to trimmed / Remove trim) | menu | Coaching/ClipMomentsViews.swift ClipStudyBar | all | ids <owner>.player.trim.* | done (Mac): Trim menu (start / end here, to the loop, remove) |
| PLN-043 | Moment button (key K) → New Moment form | shortcut | ClipStudyBar markButton | all | id <owner>.moment.add | done (Mac): K |
| PLN-044 | Moment chips (tap = go to; long-press/right-click Edit…/Delete) + detail line with pencil | gesture | ClipMomentChips / ClipMomentDetail | all | | part (Mac): moments listed, click to go, delete; edit in place later |
| PLN-045 | Moment form: name, note, place, Move to frame on screen, Use marked loop, Keep only first frame, Delete (confirm), Add/Save | screen | ClipMomentForm | all | ids <owner>.momentForm.* | part (Mac): name (and the A–B stretch) |
| PLN-046 | "This clip is trimmed · Show the whole clip" / back (read-only viewers) | action | ClipStudyBar | all | | done (Mac): Show the Whole Clip / back |

## Session page · Shooting & tracked drills (station)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| SHT-001 | Shooting station page (Done) | screen | Coaching/ShootingStation.swift ShootingStationSheet | all | page-sized; id shooting.station.done | done (Mac): station sheet, Done ⏎ |
| SHT-002 | Round bar: Round 1 | Round 2…, + New round, ⋯ Delete round | action | ShootingStation.swift RoundBar | all | ids round.N, round.add, round.more; later round compares with the one before | done (Mac): Rounds menu (New / Delete) + round picker; later round compares with the one before |
| SHT-003 | Table card (non-court drills): header Setup + Log makes, summary (logged n/N, group vs last time, best) | screen | Coaching/ShootingAddOnCard.swift | all | | done (Mac): grid + logged / group footer |
| SHT-004 | Table: sort menu (roster / best first / still to log) | menu | ShootingAddOnCard table | all | id shooting.sort; UserDefaults `shooting.sort` | done (Mac): shooting sort menu |
| SHT-005 | Table cell tap → floating number pad popping from the cell; ✓ logs and moves on; ⌫ clears | gesture | ShootingAddOnCard cell .cellNumberPad | all | FloatingNumberPad (Views/Components); id shooting.cell / shooting.keys | done (Mac): type in the cell, Return/Tab moves on (Q20) |
| SHT-006 | Log makes = opens pad on next empty cell | action | ShootingHeaderButtons onLog | all | id shooting.log | done (Mac): focus starts on the first cell |
| SHT-007 | Setup button → Setup sheet (locked once results exist) | action | Coaching/SpotClock.swift ShootingHeaderButtons | all | id shooting.setup | done (Mac) |
| SHT-008 | Setup sheet: scoring mode (makes out of reps / makes in time / target makes; Shot Chart: made-attempted / same shots), shots stepper 1–500 + chips, time minute/second wheels 5 s–20 min + chips, range (twos), dribble-to (half/full) | screen | Coaching/ShootingSetupSheet.swift | all | remembered per drill (`shooting.setup.<drill>`) | done (Mac) |
| SHT-009 | Per-spot clock: ‹ spot ›, start/stop, reset, buzzer | action | Coaching/SpotClock.swift SpotClock | all | id shooting.clock | done (Mac): SpotClock, sound at zero |
| SHT-010 | Court card (Shot Chart, 5-Spot Twos/Threes): athlete strip + Group, court zones, zone tap → pad with made/attempted boxes | gesture | Coaching/ShotChartAddOnCard.swift | all | ids shotchart.group/.athlete, shotchart.zone.<i>; numbers up to 999 | part (Mac): zones as made / attempted columns; the court map comes with the athlete shot chart |
| SHT-011 | Court card: colour By % / Vs own average; Vs last time / vs round toggle | setting | ShotChartAddOnCard | all | | done (Mac): court panel: By % / Vs own average, Vs last time |
| SHT-012 | Court card breakdown: total, made of shots, range tiles, best/to work on, zone bars | state | ShotChartBreakdown (Views/Components) | all | | done (Mac): ShotChartBreakdown (Shared) |
| SHT-013 | Share This Chart → light 600 pt card image → share sheet | export | ShotChartAddOnCard sharing | all | SessionShotChartShareCard; id shotchart.share | done (Mac): Save Chart Image… / Share |
| SHT-014 | Custom tracked-drill station: summary, table cells with number pad, Log, zone map (shooting kind), stopwatch for time-to-finish | screen | Coaching/CustomTrackStation.swift CustomTrackStationSheet | all | ids track.log, track.cell, track.zoneMap, track.stopwatch, track.station.done | part (Mac): grid, rounds, stopwatch; the zone map for shooting kinds with the shot chart |

## Session page · Attend tab

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| ATT-001 | Stats strip: Present · Expected · Rate | state | attendanceStats | all | expected = AttendanceMath.expectedIds ∪ anyone marked | done (Mac) |
| ATT-002 | Roster as a List (rows: photo, names Chinese-first, medical flag, status caption, focus chips, 3-position control) | screen | attendanceList / attendanceRow | phone (compact) & Mac workspace | List so swipes fire; height-sized, scroll disabled | done (Mac): sortable Table, P/E/⌫, ⌘A |
| ATT-003 | Roster as two-column cards (56 pt photo, names, status, focus, control; stacks under ~420 pt) | screen | attendanceGrid / attendanceCard | iPad (regular, not workspace) | id attendance.card | done (Mac): the Table |
| ATT-004 | Attendance control: system segmented Excused · — · Present (absent = inferred middle, captioned "Absent") | action | AttendanceMarkControl (Components/AttendanceMarkControl.swift) | all | writes present/excused/unmarked only; batched | done (Mac) |
| ATT-005 | Row/card tap → Quick Peep of the athlete | action | attendanceRow / attendanceCard | all | `.quickPeep` (Components/StudentQuickPeepView.swift); growing stage on iPad/Mac | done (Mac): Space / double-click / menu → Quick Peep panel |
| ATT-006 | Long-press / right-click menu: mark Present / Excused / Clear, Remove from This Session | menu | contextMenu AttendanceMarkMenu + removeFromSessionButton | all | | done (Mac): selection menu |
| ATT-007 | Leading swipe "Photo" → masked back camera, replaces profile photo (+ level backdrop) | gesture | swipeActions(.leading) + ProfilePhotoCamera | phone (list) | card menu "Photo" on iPad (not Catalyst) | n/a (Mac): iPhone swipe and back camera |
| ATT-008 | Trailing swipe "Remove" → remove-from-session alert | gesture | swipeActions(.trailing) | phone (list) | id attendance.remove | done (Mac): menu ▸ Remove from This Session |
| ATT-009 | Coaches on roster (scrimmage/game prep): rows with Coach tag, ⋯ Remove from session | action | coachesOnRoster | all | no attendance mark; id session.coachRow(.more) | done (Mac): Coaches in Add Athletes; "Coaches playing" line with remove |
| ATT-010 | Add Athlete button ("Add to this session, or to the class" / private: "this session only") → AthletePickerSheet with banner; coaches listed first on scrimmage/game prep | action | addAthleteButton + sheet | all | Views/Components/AthletePickerSheet.swift | done (Mac): Add Athletes… (Roll Call bar, ⋯, Session menu) |
| ATT-011 | After picking (group session): dialog "This session only" / "This session and the class" with what each does | state | confirmationDialog addScopeTitle | all | ids addAthlete.sessionOnly/.class; marked present only once started | done (Mac) |
| ATT-012 | Private session add = this session only, charged to their own bundle | action | addToThisSessionOnly | all | addStudentsToSessionOnly | done (Mac) |
| ATT-013 | Roll-call photo section: Take photo (empty) | action | sessionPhotoSection | all | RollCallPhotoSheet reason .manual | done (Mac): Roll-Call Photo strip: Add Photo |
| ATT-014 | Roll-call photo: thumbnail → full screen viewer | action | sessionPhotoSection | all | RollCallPhotoLoader (Photos/iCloud) | done (Mac): thumbnail → viewer |
| ATT-015 | Roll-call photo: Replace | action | sessionPhotoSection | all | | done (Mac): Replace… |
| ATT-016 | Roll-call photo: Export → watermarked image to Photos (Chinese band: count present, when photo taken, coach·venue, names) + toast | export | exportSessionPhotoToLibrary / AttendanceWatermarkOverlay | phone/iPad (iOS block) | always Chinese | done (Mac): Save with Names… / Share (Chinese band, shared) |
| ATT-017 | Roll-call photo: Remove (photo stays in Photos) | action | removeSessionPhoto | all | | done (Mac): Remove… (stays in Photos) |
| ATT-018 | Roll-call photo save: local file then into Photos album Hoopwise › Roll calls | state | sheet(showingSessionPhotoCapture) | all | setAttendancePhotoReferences | done (Mac): saved on this Mac, then Photos (real app only) |

## Session page · Notes tab

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| NTS-001 | Layout: < 600 pt switch Reminders | Notes (Reminders default); 600–1100 notebook then reminders; ≥ 1100 side by side | screen | notesTab | all | id notes.pane | done (Mac): side by side ≥ 880 pt, stacked below |
| NTS-002 | Session notes: ruled notebook editor (grows with text, class-colour margin) | action | notebookCard + RuledNotebookEditor | all | id notes.notebook; autosaves | done (Mac) |
| NTS-003 | Older coach reflection card (only while it has text) | action | notebookColumn | all | id notes.reflection | done (Mac) |
| NTS-004 | Previous session's notes (fold/unfold) | action | previousNotesIndentSection | all | | done (Mac) |
| NTS-005 | HOW DID IT GO: 1–5 stars, tap same star clears, word for rating | action | ratingSection | all | id notes.rating | done (Mac) |
| NTS-006 | PLAYER OF THE SESSION: choose / Change → picker | action | manOfTheMatchSection | all | hidden with one athlete; id notes.player | done (Mac) |
| NTS-007 | Reminders: one quiet "Add a reminder" field; Return saves | action | sessionRemindersPane | all | id reminders.quickAdd | done (Mac) |
| NTS-008 | Reminder options while composing: due menu (Before next session / Tomorrow / In a week / Choose a date… → graphical date popover) | menu | quickReminderOptions | all | id reminders.due | done (Mac): due menu + On a date… |
| NTS-009 | Reminder options: athlete multi-select (photos), priority menu, note field toggle | menu | quickReminderOptions | all | id reminders.quickNote | done (Mac): athletes, priority, note |
| NTS-010 | "@" mention suggestions (session's athletes first) tags the athlete | action | mentionSuggestions | all | id reminders.mention; "Type @ to tag" tip until used (`reminders.mentionTipSeen`) | done (Mac) |
| NTS-011 | Reminder row: circle toggles done; tap edits (AddReminderSheet); context menu Edit/Delete | action | sessionReminderRow | all | Components/SessionReminderView.swift; id reminders.row | done (Mac): double-click edits |
| NTS-012 | DONE folded list (show/hide) | action | sessionRemindersPane | all | | done (Mac) |

## Session page · Games tab

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| GMS-001 | Games tab: records → leaderboard → "this session vs usual" window | screen | Coaching/SessionGamesTabView.swift | all | iOS-compiled (incl. Catalyst) | done (Mac): Games tab — tiles, leaderboard table, against their usual |
| GMS-002 | Mac wide (≥ 1000 pt): records column beside leaderboard | screen | SessionGamesTabView macWide | Mac-catalyst | | done (Mac) |
| GMS-003 | Header: "GAMES"/"THE GAME", "N games · N final" | state | gamesHeader | all | | done (Mac) |
| GMS-004 | Export stats sheet (all games) | export | gamesHeader | all | id games.export → GameStatsShareSheet | done (Mac): Export Stats Sheet… (shared page) |
| GMS-005 | New Game / Start the game → Create Game (full-screen cover) | action | gamesHeader | all | team game first adds team coaches to session; id games.new | done (Mac): New Game ⌃⌘G → Create Game sheet |
| GMS-006 | Empty state: "Why Play Games?" random coaching tip | state | emptyGamesState | all | | done (Mac) |
| GMS-007 | Game tile (status FINAL/LIVE/READY, G#, teams with top performer, scores, ▸ winner); tap = recap if final, else live game | action | Coaching/GamesTabDesign.swift GameTile | all | id games.row; two across ≥ 690 pt | done (Mac): tiles; double-click opens the game (recap when final) |
| GMS-008 | Game tile ⋯: Game Recap / Keep Scoring, Export Stats Sheet, Delete Game | menu | GameTile | all | id games.row.menu | done (Mac): Open Recap / Keep Scoring, Export Stats Sheet…, Delete |
| GMS-009 | Delete Game alert | state | SessionGamesTabView .alert | all | deleteSessionGame | done (Mac) |
| GMS-010 | Live game writes batched (0.6 s) and flushed on close / background | state | LiveGameWrites | all | updateSessionGame per game | done (Mac): LiveGameWrites shared |
| GMS-011 | Leaderboard card: scope This session / <month> / Class, Per game | Totals, category chips, top five with photos | screen | Coaching/GameLeaderboardView.swift | all | `games.leaderboard.perGame`, `.sort`; ids games.leaderboard.* | part (Mac): scope + per game / totals as a table; the leaders card not |
| GMS-012 | Leaderboard: "Full table · N players" fold (GP MIN PTS REB AST STL BLK TO PF FG%), sortable columns, Show all | action | GameLeaderboardView tableToggle | all | `games.leaderboard.table`; MIN = average a timed game | done (Mac): sortable full table |
| GMS-013 | Leaderboard row tap → Quick Peep | action | GameLeaderboardView open | all | | done (Mac): leaderboard row → Quick Peep |
| GMS-014 | This session vs usual: cards ABOVE / BELOW usual, in-line line, not-enough-games line | screen | Coaching/SessionGamesSummaryView.swift | all | id games.thisSession(.row) | done (Mac): table with the usual under each number |
| GMS-015 | "Present, not played: N" chip (names on tap) | action | SessionGamesSummaryView | all | id games.thisSession.notPlayed | done (Mac) |
| GMS-016 | "Class insights →" chip → class insights sheet | action | SessionGamesSummaryView | all | ClassInsightsSheet; id games.thisSession.insights | done (Mac): Class Insights → under This Session |
| GMS-017 | DEAD: quickStartGameButton / createStarterGame (defined, never called) | state | SessionGamesTabView | — | DEAD | dropped |

## Games · Create Game (setup)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CGM-001 | Create Game page (Cancel / Create) | screen | Coaching/CreateGameSheet.swift | all | full-screen cover | done (Mac): Create Game sheet |
| CGM-002 | Mac wide (≥ 1000 pt): settings + roster column left, teams side by side as columns right | screen | CreateGameSheet.macLayout | Mac-catalyst | id setup.macLayout | done (Mac) |
| CGM-003 | Game Day: Opponent vs <opponent> | Among ourselves | action | CreateGameSheet | all | ids setup.opponent.vs / .scrimmage; opponent card (no players) | done (Mac) |
| CGM-004 | Game type picker | setting | CreateGameSheet | all | Battle Royal etc. | done (Mac) |
| CGM-005 | Chip FORMAT 2v2–5v5 | setting | settingChip setup.format | all | `game.playersPerSide` | done (Mac) |
| CGM-006 | Chip TIME (minutes) | setting | settingChip setup.duration | all | hidden with quarters | done (Mac) |
| CGM-007 | Chip BASKET 1/2/3 pts (standard value) | setting | settingChip setup.basket | all | `SessionGame.basketValueDefaultsKey` | done (Mac) |
| CGM-008 | Chip PLAYERS Present (n) / All (n) | setting | settingChip | all | "No one is marked present — use the full roster" button | done (Mac) |
| CGM-009 | Chip SHOTS Makes only / Makes and misses | setting | settingChip setup.shots | all | `game.tracksShots` | done (Mac) |
| CGM-010 | Chip BENCH Each team's own / Common | setting | settingChip setup.bench | all | `game.commonBench` | done (Mac) |
| CGM-011 | Chip PLAYER ORDER Lineup / Predicted fixed / Predicted live | setting | settingChip setup.floorOrder | all | FloorOrder.defaultsKey | done (Mac) |
| CGM-012 | Quarters row: One game · 4 quarters by time · by points; Each quarter [min] / [points]; explanation line | setting | CreateGameSheet quarters | all | `game.periods.mode/minutes/points`; ids setup.quarters.* | done (Mac) |
| CGM-013 | Teams header: Last game's teams toggle, Team colours toggle | setting | CreateGameSheet | all | ids setup.reuse, setup.teamBackdrop (`game.teamPhotoBackground`) | part (Mac): no Last game's teams / team colours toggle yet |
| CGM-014 | Team row: colour/animal picker menu (taken colours disabled), name, starters/bench count, ✕ remove team | action | teamHeader / colorPickerMenu | all | | done (Mac) |
| CGM-015 | Team slots: starter slots + bench slots with photos; level/team-colour backdrop | screen | teamRow / slot | all | ids setup.slot.<key> | done (Mac): starters / bench columns |
| CGM-016 | Player badge on photo corner (archetype animal) | state | slot | all | id setup.badge.<raw> | done (Mac) |
| CGM-017 | Tap a player → options popover: Make a starter / Move to the bench / To the bench / To <team> / Back to the roster | menu | optionsPopover | all | | done (Mac): player context menu |
| CGM-018 | Hold (0.35 s) and carry a player: drop on player = swap, empty slot/team = join, roster = off, bench = bench | gesture | pageCarryGesture / carryGesture | all | in-app carry (not system DnD); edge auto-scroll | done (Mac): drag and drop |
| CGM-019 | Roster grid of photos; "Quick assign…" menu: Balance by skill / Distribute randomly | menu | roster section | all | id setup.roster(.player) | part (Mac): roster grid; Balance Teams is the quick assign |
| CGM-020 | Common bench card (drop target) | screen | CreateGameSheet bench | all | id setup.bench(.player) | part (Mac): Common bench setting; no bench card |
| CGM-021 | Add Team | action | teamsButtons | all | | done (Mac) |
| CGM-022 | Balance teams + Undo | action | teamsButtons | all | ids setup.balance, setup.balance.undo; TeamBalance (blend + badges) | done (Mac): shared TeamBalance, Undo |
| CGM-023 | Team octagon per team vs others' average, Strength, "N of M with data" | state | teamRow octagon | all | id setup.team.<i>.octagon | done (Mac): team octagons, Strength, n of m with data |
| CGM-024 | Verdict line (Evenly matched / who is stronger) + badge gaps warning | state | CreateGameSheet verdict | all | ids setup.balance.verdict / .badges | part (Mac): team counts line |
| CGM-025 | Prediction line "On past results: X favoured by ~N baskets" | state | CreateGameSheet prediction | all | id setup.prediction | done (Mac): prediction line |

## Games · Live game

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| LIV-001 | Live game screen (Done; title "Game N" / "Battle Royal N") | screen | Coaching/LiveGameScoringView.swift | all | full-screen cover; screen kept awake while clock runs | done (Mac): its own window |
| LIV-002 | Next Game (principal toolbar) → saves this, opens new game; >2 teams → "Who plays next?" chooser | action | nextGameTapped / NextTeamsChooser | all | ids live.nextGame, live.next.team, live.next.start | done (Mac) |
| LIV-003 | End Game | action | toolbar endGame | all | | done (Mac) |
| LIV-004 | ⋯ menu: Gesture scheme picker (court), Reset clock, Team colour behind photos toggle, Stats by quarter, End Qn now, Game history, Reset game (confirm), Delete game (confirm) | menu | toolbar Menu | all | ids live.more, live.quarters, live.endQuarter, live.resetGame, live.deleteGame | part (Mac): scheme, reset clock, end quarter, history, reset, delete |
| LIV-005 | Court board (iPad regular or Mac, two teams): scoreboard with team animals, scores, team fouls, waiting teams | screen | courtScoreboard | iPad / Mac-catalyst | ids live.court.score.N, live.teamFouls | done (Mac) |
| LIV-006 | Clock = play/pause button (Space); quarter badge menu (End quarter, Stats by quarter) | shortcut | CourtClock (Coaching/LiveCourt.swift) | iPad / Mac | ids live.clock, live.period(.end/.stats) | done (Mac): Space, quarter badge |
| LIV-007 | Basket value strip +1/+2/+3 (keys 1 2 3); returns to standard after basket or miss | shortcut | basketValueStrip | all | ids live.value.N | done (Mac): ⌥1–3 |
| LIV-008 | Who's up: team score menu swaps a waiting team in (before the clock runs) | menu | teamScoreSwitchLabel / teamScoreSwitch | all | id live.team.N | done (Mac): Who's up instead? (team name menu) |
| LIV-009 | Court cards per player (photo outer edge, name, points, figures); hold fills green and arms "✓ +2" = basket; release early = miss (Tap=miss scheme) | gesture | LiveTeamPanel + CourtCard + CourtTouchLayer | iPad / Mac | ids live.card, live.card.armed; UIKit touch layer | done (Mac): hold fills the card |
| LIV-010 | Tap card = miss → "REBOUND?" 5 s window; next card tapped = rebound; empty tap = no rebound | gesture | courtEntry / CourtFooterLine | iPad / Mac | id live.rebound | done (Mac) |
| LIV-011 | Drag card onto teammate = basket + assist; onto opponent = lost ball (steal + turnover); onto opponent's score pad = turnover to that team | gesture | CourtBoard / CourtDragOverlay | iPad / Mac | | part (Mac): assist and steal drags; no drop on the score pad |
| LIV-012 | Stat island chips REB · BLK · STL · TO · FOUL (MISS in Classic) — drag onto a player | gesture | CourtStatIsland | iPad / Mac | ids live.island, live.chip.<raw> | done (Mac): drag a chip |
| LIV-013 | Footer line: rebound stripe, last message, gesture hint (first 3 games) | state | CourtFooterLine | iPad / Mac | id live.hint | done (Mac): footer with the typed command |
| LIV-014 | Phone layout: scoreboard (team switcher), one team's rows; row tap = basket, drag to teammate = assist | gesture | liveScoreboard / liveEntry / LiveTeamPanel rows | phone | id live.row; StatPressButton REB/MISS/STL/BLK/TO (hold removes one) | dropped |
| LIV-015 | Phone: "Taken from?" after a steal (other team's floor players / skip) | action | LiveTeamPanel steal ask | phone | ids live.steal.ask/.from/.skip | dropped |
| LIV-016 | Bench strip: drag bench player onto floor player = sub; tap → "<name> in for…" popover | gesture | LiveTeamPanel bench | all | ids live.bench, live.bench.player, live.sub.out | done (Mac): drag or menu |
| LIV-017 | Planned subs prompts (Game Day): chip makes the sub, ✕ skips; orange NOW when due | action | LiveTeamPanel planned | all | ids live.planned(.sub/.skip) | done (Mac): planned subs prompts (make / skip, NOW) |
| LIV-018 | Opponent score pad: +1/+2/+3, Take 1 back, tap number → type score on number pad | action | LiveTeamPanel opponent | all | ids live.opponent.add.N / .minus / .score / .typed | done (Mac) |
| LIV-019 | Last action bar: text; long-press → Game history; Undo (⌘Z) | gesture | lastActionBar | all | ids live.last, live.undo | done (Mac): ⌘Z |
| LIV-020 | Game history sheet: every event; tap → edit (player, value, assist, other player) / Delete; swipe Delete | screen | Coaching/GameHistorySheet.swift | all | ids history.row, history.edit.* | part (Mac): history list; editing an entry not yet |
| LIV-021 | Stats by quarter sheet (score line Q1…T, pick quarter, each team's players) | screen | Coaching/QuarterStatsView.swift | all | ids quarters.* | done (Mac): Stats by Quarter sheet |
| LIV-022 | Battle Royal: compact header (play/pause, reset) and ranked player rows with +1/+2/+3 REB STL BLK (undoable) | screen | battleRoyalCompactHeader / battleRoyalPlayersList | all | | done (Mac) |
| LIV-023 | Quarter buzzer: clock stops at quarter end, alarm sound, message; points-mode milestones; expiry alarm | state | onReceive(timer) | all | | done (Mac) |
| LIV-024 | Court time and plus-minus recorded while clock runs | state | flushCourtSeconds / onChange(teamScores) | all | | done (Mac) |
| LIV-025 | Player order: busiest first (fixed or live re-order) | state | LiveTeamPanel orderedPlayers | all | CourtOrder | part (Mac): the stored lineup order |
| LIV-026 | DEAD: battleRoyalHeader, compactGameHeader, gameHeader, sideBySideTeamsView, playersList (+ their rows), statButton; StealLineOverlay (LiveTeamPanel.swift) | state | LiveGameScoringView / LiveTeamPanel | — | DEAD | dropped |

## Games · Recap and stats sheet export

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| RCP-001 | Game recap page (dark): scoreboard with records, game strip, Records & standouts, each team's leaders, team comparison, box score; quarters card when periods | screen | Coaching/GameRecapView.swift | all | id game.recap; from 900 pt two columns | done (Mac): recap pane in the game window (Recap | Board) |
| RCP-002 | Recap Export → stats sheet for that game | export | GameRecapView recap.export | all | | done (Mac) |
| RCP-003 | Recap Done | action | GameRecapView | all | | done (Mac): the window closes |
| RCP-004 | Stats sheet share page: game chips to add/leave out, preview, Image (JPEG), PDF, Print | export | Coaching/GameStatsSheet.swift GameStatsShareSheet | all | ids gameStats.*; UIPrintInteractionController | done (Mac): game toggles, preview, Save PDF / Picture, Copy, Print, Share |
| RCP-005 | Stats sheet Options: Advanced stats / Photos / Dark page | setting | GameStatsShareSheet options | all | `gameStats.sheet.advanced/.photos/.dark` | done (Mac): advanced, photos, dark page, by quarter |

## Classes · class page

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CLS-001 | Class page (hero, cards, roster) | screen | Coaching/FlightyProgramDetailView.swift FlightyProgramDetailView | all | opened from Classes list, routes, search | done (Mac): Classes place, list by weekday + class page |
| CLS-002 | Mac wide (≥ 860 pt): plan column (schedule, insights, Guide, phases, balance, level, objectives) beside people column (athletes, group fit) | screen | page | Mac-catalyst | id program.macLayout | done (Mac): plan | people columns from 1000 pt |
| CLS-003 | Hero: name, age group, format badge, schedule line, age-category tile (custom icon wins) | state | heroHeader / mascotTile | all | | done (Mac): header (name, age, kind, schedule, venue, coach) |
| CLS-004 | Stats: Athletes · Phases · Sessions (tap → sessions list) · Avg rating · Recent sessions ★ | action | heroHeader | all | id program.classRating | done (Mac): figures |
| CLS-005 | Coach + venue row | state | heroHeader | all | | done (Mac) |
| CLS-006 | ⋯ Skill Targets → targets sheet | menu | toolbar Menu | all | | done (Mac): Skill Targets sheet (ClassTargetsLevel) |
| CLS-007 | ⋯ Share with Parents → Parent Guide | menu | toolbar Menu | all | | done (Mac): Share with Parents (ParentGuideSheet) |
| CLS-008 | ⋯ Print Player Cards (A4) → CardBackdropSheet → PDF → share | export | toolbar Menu | all | disabled with no athletes | done (Mac) |
| CLS-009 | ⋯ Edit Class → Edit Class sheet | menu | toolbar Menu | all | | done (Mac): Edit Class in the inspector (⌘L) |
| CLS-010 | ⋯ Move to Another Organization… → OrganizationMoveSheet | menu | toolbar Menu | all | only with two organizations; id program.moveOrganization | done (Mac): class ⋯ Move… |
| CLS-011 | ⋯ Clean up duplicates (N) → confirm → result alert | menu | toolbar Menu | all | only when duplicates exist; SessionDedupe rule | done (Mac): Clean Up Duplicates (asks, result) |
| CLS-012 | ⋯ Delete Class → alert | menu | toolbar Menu | all | deleteProgram cascades + refunds | done (Mac): ⋯ Delete Class… (cascade + refunds) |
| CLS-013 | Schedule card: next session (tap opens), "N ahead · scheduled through <date>", All sessions | action | Coaching/ClassScheduleCard.swift | all | ids program.schedule(.next/.all/.none/.through) | done (Mac) |
| CLS-014 | Schedule card: Add the N sessions the Guide phases need | action | ClassScheduleCard | all | extendSchedule; id program.schedule.addGuide | done (Mac): Add the N the Guide needs |
| CLS-015 | Schedule card: Add weeks menu 4/8/12, One session… | menu | ClassScheduleCard | all | for Guide / no-phase classes; id program.schedule.addWeeks | done (Mac): Add Weeks 4/8/12, One Session… |
| CLS-016 | Add a Session sheet: date, start, length stepper 15–240; footer names phase | screen | ClassScheduleCard.swift AddClassSessionSheet | all | id classSession.add; Guide class refilled | done (Mac): New Session sheet with the class preset |
| CLS-017 | Insights card: GROUP FOCUS rows (rated bar + data tick, trained, sample) → class skill sheet | action | Coaching/ClassInsightsCard.swift | all | group classes ≥ 3; ids program.insights, insights.focus.<axis> | done (Mac): group focus table |
| CLS-018 | Insights: PRIVATE SESSION CANDIDATES (+ behind & missing sessions) → evidence sheet | action | ClassInsightsCard | all | ids insights.candidate, insights.absentees | done (Mac): candidates (double-click opens) |
| CLS-019 | Insights: YOUR RATING AGAINST THE DATA rows → evidence; Re-rate → ReRateSheet | action | ClassInsightsCard | all | ids insights.disagreement, insights.rerate | done (Mac): Re-rate… opens the evaluation |
| CLS-020 | Insights: Advanced stats → ClassDataSheet (sortable table) | action | ClassInsightsCard | all | Views/Components/AthleteDataViews.swift; id insights.advanced | done (Mac): Insights ▸ Advanced Stats… |
| CLS-021 | Class skill sheet: athletes on one skill → their evidence | screen | ClassInsightsCard.swift ClassSkillSheet | all | id insights.skill.sheet | done (Mac): one skill across the class (ClassSkillSheet) |
| CLS-022 | Class insights sheet (from Games tab) | screen | ClassInsightsCard.swift ClassInsightsSheet | all | | done (Mac): ClassInsightsSheet |
| CLS-023 | Guide card (follow the Guide / pathway, phase, series ladders, phase sheet, ⋯ change/fill/stop/match) | screen | GuideProgramCard (Views/Guide/GuideViews.swift) | all | not private classes; other ledger | done (Mac) |
| CLS-024 | Phases card: header with "From the Guide" tag / Generate sessions / Manage / Add | action | phasesSection | all | ids program.managePhases, program.phases.fromGuide | part (Mac): Add Phase…; Generate sessions / Manage with the next pass |
| CLS-025 | Phases empty state: Plan a cycle (when templates) / Add Phase | action | phasesEmptyState | all | | done (Mac): phases empty state |
| CLS-026 | Phase row (NOW tag, "Guide phase n", focus, dates/weeks) → phase page | action | phase row NavigationLink | all | id program.phase.now | done (Mac): phase rows (NOW, Guide) → phase sheet |
| CLS-027 | "Plan the next cycle" → cycle planner | action | phasesSection | all | not Guide/private; id cycle.planNext | done (Mac): Plan the Next Cycle… |
| CLS-028 | Phase balance card: one phase (menu to switch), octagon vs target, neglected | screen | Coaching/SessionPlanDashboard.swift PhaseCoverageCard | all | ids program.coverage(.phase) | done (Mac): octagon vs target, phase menu |
| CLS-029 | Training level card: slider 1–5 + suggestion "Use" | action | Coaching/ProgramLevelCard.swift | all | hidden on Guide/private classes; id program.level | done (Mac): training level card, undo |
| CLS-030 | Objectives list | state | objectivesSection | all | | done (Mac) |
| CLS-031 | Athletes: grid of cards (photo, name, age) → athlete profile; folds after 6 (Show all) | action | athletesSection / AthleteCard | all | `program.roster.showAll`; id program.roster.toggle | done (Mac): roster Table (level, grade, attendance, balance) |
| CLS-032 | Athletes: Add/Manage → AthletePickerSheet (enrolled students) | action | athletesSection | all | | done (Mac): Add… multi-select |
| CLS-033 | Roster removal alert (upcoming sessions left, held kept, games kept) + result message | state | alert rosterRemovalTitle | all | setClassRoster; ids program.roster.confirmRemove/.message | done (Mac): removal alert + message (shared words) |
| CLS-034 | Group fit card: older than band / could move up / bottom → athlete profile | action | Coaching/GroupFitCard.swift | all | group classes; ids program.groupFit(.row) | done (Mac) |
| CLS-035 | Class sessions list (all sessions, opens on the next) → session page | screen | FlightyProgramDetailView.swift ProgramSessionsListView | all | | part (Mac): the phase sheet lists its sessions; next session from Schedule |
| CLS-036 | Skill Targets sheet: overall target, eight sliders each unset until moved, ✕ remove, athletes comparison, Save | screen | ProgramSkillTargetsSheet | all | ids targets.slider/value.<axis> | done (Mac): Skill Targets sheet, eight targets, undo |
| CLS-037 | Parent Guide sheet: PDF preview, Edit Wording, share PDF / Long Image | export | Coaching/ParentProgramSummaryView.swift | all | ProgramGuideDocument; UIActivityViewController | done (Mac): Parent Guide: pages, Save PDF / long image, Share, Print |
| CLS-038 | Parent Guide wording editor: academy name, phase names/summaries, intro, notes; Done | screen | ParentProgramSummaryView.swift ProgramGuideEditor | all | device-local (ProgramGuideStore) | done (Mac): wording sheet |
| CLS-039 | Edit Class sheet: Name (auto preview), short name, schedule (weekdays, time, length, "Add a regular weekly slot" for private), Kind, Age group (locked on Guide), Venue, School, Lead coach, Start/End dates, Status Active/Archived | screen | Coaching/AddProgramView.swift EditProgramView | all | id editClass.addSlot | done (Mac) |
| CLS-040 | Edit Class: weekday change dialog — Move <day> sessions / Generate new day / Cancel removed days / Do both / Skip | state | EditProgramView confirmationDialog | all | reflowPlans / moveSessions / addDaySessions | done (Mac): weekday dialog (shared applyWeekdayChange) |
| CLS-041 | Edit Class: archive with sessions ahead — remove them / keep them / cancel | state | EditProgramView confirmationDialog | all | | done (Mac) |
| CLS-042 | Edit Class: date move — remove sessions outside / Add sessions up to end / Do both / leave | state | EditProgramView confirmationDialog | all | extendSchedule(until:) | done (Mac): date dialog (shared classDateChange) |

## Classes · phases & cycle

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PHS-001 | Phase page: header (Guide phase tag), stats Weeks · Sessions · Held · Planned, sessions list, focus, objectives | screen | FlightyProgramDetailView.swift FlightyMicroCycleDetailView | all | id phase.fromGuide | done (Mac): phase sheet (figures, sessions, focus, objectives) |
| PHS-002 | Phase page: Edit Phase (not Guide phases) | action | toolbar | all | id phase.edit | done (Mac): Edit Phase… (not Guide phases) |
| PHS-003 | Phase page: + Add a session → AddClassSessionSheet | action | toolbar / sessionsSection | all | | done (Mac): Add a Session… from the phase |
| PHS-004 | Phase session row → session page | action | sessionsSection | all | FlightyPhaseSessionRow | done (Mac) |
| PHS-005 | Manage Phases (Training Phases): list, Edit (multi-select), Delete selected (alert), drag reorder (held phases locked), swipe delete, search, Add Phase | screen | Coaching/PhasesListView.swift | all | reorderPhases (only upcoming move by whole weeks); empty "No Phases" | done (Mac): Manage Phases (held locked, multi-select, undo) |
| PHS-006 | Edit Phase sheet: name, summary, dates note, focus chips, numbered objectives (+ add), Save | screen | Coaching/EditPhaseSheet.swift | all | ids phase.edit.*, phase.focus.<raw> | part (Mac): name, summary, focus, objectives; the phase drills and series with the Drills screen |
| PHS-007 | Edit Phase: drills in this phase (dot strip per upcoming session, n/m) – remove → chooser | action | EditPhaseSheet | all | id phase.drill.remove | done (Mac): drills in this phase, Remove… |
| PHS-008 | Edit Phase: Add a recurring drill → library picker → chooser (Warm-up/Skills, sessions ticked) | action | EditPhaseSheet + PhaseDrillChooser | all | applies at once; ids phase.drill.add, phase.chooser.* | done (Mac): Add a Recurring Drill… |
| PHS-009 | Edit Phase: Add a series → series list → spread sheet (block, overflow, preview, Apply) | action | EditPhaseSheet + SeriesSpreadSheet | all | ids phase.series.*, series.overflow/apply | done (Mac): Add a Series… spread |
| PHS-010 | Add Phase flow: template, name, weeks 1–12, focus, objectives (suggestions), review | screen | Coaching/AddPhaseOnboardingView.swift | all | trilingual strings in code | done (Mac): Add Phase… (shared addPhase) |
| PHS-011 | Plan a cycle: Starts, Deliver by, overlap warning + "Start after the last phase", level slider, emphasis chips, phase preview, Create | screen | Coaching/CyclePlannerSheet.swift | all | ids cycle.create/.target/.overlap/.phase; result message on class page | done (Mac): cycle planner sheet, one undo step |

## Sessions · New Class flow and Add Session flow

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| NCL-001 | New Class flow (progress bar, Back/Continue, Cancel); steps follow kind | screen | Coaching/AddProgramOnboardingView.swift | all | ids newClass.step/.back/.continue/.blocked | done (Mac): one New Class sheet (⌃⌘C), shared ClassCreation |
| NCL-002 | Step kind: group / school / private / camp-clinic / coach workshop | action | typeStep | all | | done (Mac) |
| NCL-003 | Organization row (two orgs) | action | AddProgramOnboardingView | all | id newClass.organization | done (Mac): organization row in New Class |
| NCL-004 | Step age group chips | action | ageStep | all | ids newClass.age.<g> | done (Mac) |
| NCL-005 | Step dates: start, optional end (camp: two dates) | action | datesStep | all | | done (Mac) |
| NCL-006 | Step weekly schedule: day chips, time, length chips, count of sessions it will make | action | scheduleStep | all | ids newClass.day.N, newClass.time, newClass.length.N, newClass.count; group must pick a day | done (Mac): days, time, length, the count |
| NCL-007 | Step venue: pick or add a new venue | action | locationStep | all | id newClass.newVenue | part (Mac): pick a venue (adding a new one with Staff & Venues) |
| NCL-008 | Step athletes → AthletePickerSheet | action | athletesStep | all | id newClass.athletes.choose | done (Mac): athlete chooser |
| NCL-009 | Step plan: Follow the Guide (recommended, levels C·B·A with suggestion from evaluations) / Your own phases (preview) / Session by session | action | planStep | all | ids newClass.track.<t>, newClass.track.suggestion | done (Mac): Guide with level + suggestion / own phases (preview) / session by session |
| NCL-010 | Step review: name (optional), rows jump back to their step; Create | action | reviewStep / createProgram | all | id newClass.name; creates sessions, then followGuide or CyclePlanner | done (Mac): name (auto name as prompt), Create |
| ASN-001 | Add Session flow: type → class (or team for team practice) → when → length → venue → repeat → review | screen | Coaching/AddSessionOnboardingView.swift | all | game type not offered | done (Mac) |
| ASN-002 | Step type: training / scrimmage / game prep / recovery / assessment / team practice | action | typeStep | all | purpose line per type | done (Mac): Team Practice in New Session |
| ASN-003 | Step class: pick a class (fills time, length, venue, weekdays) or none; organization picker | action | programStep | all | id addSession.organization | done (Mac) |
| ASN-004 | Step team (team practice): Which team? | action | teamStep | all | id addSession.team | done (Mac): Which team? (addTeamPractices, shared) |
| ASN-005 | Step when: date + time; past date note in orange | action | whenStep | all | id addSession.pastNote | done (Mac) |
| ASN-006 | Step length, venue (class's venue offered, or new name) | action | lengthStep / locationStep | all | id addSession.classVenue | done (Mac) |
| ASN-007 | Step repeat: Repeat every week toggle + weeks stepper 1–52 | action | recurringStep | all | one series; never doubles an existing session | done (Mac) |
| ASN-008 | Review + Create (through SessionCreation; team practices; Guide class refilled) | action | reviewStep / createSessions | all | | done (Mac) |

## Home

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| HOM-001 | Home page: greeting title (large), cards; two columns (the day | what needs doing) in regular width | screen | Dashboard/FlightyActionableDashboard.swift | all | | done (Mac): Today (one column, ≤ 760 pt) |
| HOM-002 | Mac header: greeting, date, Search ⌘K field-button, coach button | action | macHeader | Mac-catalyst | id home.search.button; nav bar hidden | done (Mac): greeting + date; search is ⌘K in the toolbar |
| HOM-003 | Coach avatar (toolbar) → Profile/Settings full-screen cover (Mac: Settings window) | action | profileToolbarButton | all | FlightyCoachProfileView | done (Mac) |
| HOM-004 | Organization switcher in toolbar (two orgs) | action | toolbar | all | | done (Mac) |
| HOM-005 | Live session card (engine running): LIVE/PAUSED, title, current drill n of m, time left → opens session | action | LiveSessionActivityCard | all | posts openLiveSession | done (Mac): Now / Next card with countdown and roll-call progress |
| HOM-006 | Today's briefing card: tap folds/unfolds (open by default on regular, shut on phone) | action | todayBriefingCard | all | | done (Mac): today's sessions list |
| HOM-007 | Briefing session rows (now / past styling) → session page | action | briefingSessionRow | all | pushed | done (Mac) |
| HOM-008 | Briefing reminder rows: circle toggles done; tagged athletes, source, creator | action | briefingReminderRow | all | toggleReminderCompletion | done (Mac): Reminders with quick add and @ tags |
| HOM-009 | Live League game alert (LIVE, scores) → League LiveScoringView sheet | action | liveGameAlert | all | Views/League/LiveScoringView.swift (retired League, still reachable when a game is live) | dropped |
| HOM-010 | Play card (pinned step / last edited / last studied): court, name, steps, "in N upcoming plans" → play page | action | Dashboard/HomeTeamPlayCards.swift HomePlayCard | all | id home.play; PlayActivity | done (Mac): play card on Today |
| HOM-011 | ATTENTION REQUIRED card: count, most urgent row → that category's sheet; "See everything" | action | attentionRequiredCard | all | AttentionEngine (5 rules + next cycle) | done (Mac): Needs You rows with their one action |
| HOM-012 | Attention category sheet: rows by kind (session / student / class / reminder) open the target | screen | Dashboard/AttentionFocusedSheet.swift | all | "All clear" empty | done (Mac): rows open their target (session, athlete) |
| HOM-013 | Attention close-out swipe: Mark complete / Cancel (through SessionLifecycle) | gesture | AttentionFocusedSheet sessionRow | all | | done (Mac): Mark Completed / Didn’t Happen on close-out rows |
| HOM-014 | Attention reminder row: tap toggles complete | action | AttentionFocusedSheet reminderRow | all | | done (Mac) |
| HOM-015 | All attention items sheet: sessions by relative date (swipe Delete / Skip), Classes without phases, Expiring contracts | screen | FlightyActionableDashboard.swift AllAttentionItemsSheet | all | "You're all set" empty | done (Mac) |
| HOM-016 | Today's athletes card: hero (photo, name, reason chip, level, focus) → Quick Peep | action | todaysPlayersCard | all | id home.hero.level | done (Mac): selection shows the athlete in the inspector |
| HOM-017 | Roster cluster bubbles (8, jitter) → Quick Peep; "+N" → all players | action | Dashboard/TodaysRosterCluster.swift | all | id today.cluster.athlete | done (Mac): Today's Athletes grid (double-click opens) |
| HOM-018 | "See all N players" → Today's Athletes sheet (rows → profile) | action | todaysPlayersCard / AllPlayersSheet | all | | done (Mac) |
| HOM-019 | Pinned team cards: badge, name, roster cluster, next practice, focus, nudge → team page | action | HomeTeamPlayCards.swift HomeTeamCard | all | id home.team.open; pins device-local `home.pinnedTeams` | part (Mac): pinned teams with next session; opening a team with Teams |
| HOM-020 | Pull Home down → search slides in with the finger; let go past 28 pt opens it | gesture | homeStack onScrollGeometryChange / HomeSearchOverlay | all | HomePull | n/a (Mac): iPhone pull-down; the Mac has ⌘K |
| HOM-021 | ⌘K toggles search (keyboard) | shortcut | body hidden button / onMacMenu(.search) | iPad keyboard / Mac | | done (Mac): ⌘K palette |
| HOM-022 | Search page: field, clear, Cancel/Esc; groups Athletes, Private clients, Sessions, Classes, Teams, Coaches, Plays, Drills, Lexicon (5 each, "+N more"); Return opens top hit | screen | Dashboard/HomeSearchView.swift | all | ids home.search.field/.cancel/.result; NameIndex matching | done (Mac): ⌘K palette (actions, places, athletes, sessions) |
| HOM-023 | Search result routing: athlete → profile sheet; client → ContractPage; coach → profile; drill/lexicon/session/class/team/play pushed | action | openSearchResult | all | | done (Mac): palette results route |
| HOM-024 | Menu Settings ⌘, / Search ⌘K answered here | shortcut | onMacMenu | Mac-catalyst | | done (Mac) |
| HOM-025 | Birthday reason chip on today's athletes ("Birthday 🎂") | state | heroPick | all | reads birthdate | done (Mac): birthday chip on Today |
| HOM-026 | DEAD: attentionCategoryChip (defined, unused) | state | FlightyActionableDashboard | — | DEAD | dropped |

## Athletes · list

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| ATL-001 | Athletes list grouped by school grade (No grade last), "N athletes" per section | screen | Students/StudentIntelligenceListView.swift studentListSection | all | phone title "Student Intelligence", iPad/Mac "Athletes" | done (Mac): groups + A–Z list |
| ATL-002 | Phone: tap row → athlete profile sheet | action | selectStudent | phone | rows: photo, Chinese-first name, age, sessions left, next session | dropped |
| ATL-003 | iPad: Contacts-style list beside the profile (NavigationSplitView, balanced, list 340–560) | screen | body shouldUseSplitView | iPad (≥ 900 pt) | id athletes.row; selected row accent | done (Mac): Contacts columns |
| ATL-004 | iPad mini upright / Mac: page lays out list ≤ 340 (Mac 280–360) + profile itself | screen | body HStack branch | iPad < 900 / Mac-catalyst | Mac rows: filmItemExpression (others drained) | done (Mac): groups fold into a menu below 1020 pt |
| ATL-005 | Empty detail "Choose an athlete · N athletes" | state | athleteDetail | iPad / Mac | | done (Mac) |
| ATL-006 | Search athletes (pinyin, tones/spaces ignored, hanzi, initials) | action | .searchable | all | debounced 0.3 s; ⌘F focuses (Mac via MacSearch) | done (Mac): ⌘F search, shared name rule |
| ATL-007 | Organization switcher (two orgs) | action | toolbar | all | | done (Mac) |
| ATL-008 | + menu: Add Student → EditStudentView (create) | action | toolbar Menu | all | id athletes.add; ⇧⌘N on Mac | done (Mac): ⇧⌘N New Athlete |
| ATL-009 | + menu: Select Multiple → tap rows to tick; Delete (alert "cannot be undone") / Done | action | toolbar isSelecting | all | performBulkDelete | done (Mac): multi-select, Delete… |
| ATL-010 | + menu: Remove Photo Backgrounds… → PhotoBackgroundBatchSheet (cut out all, undo puts originals back) | action | toolbar Menu | all | Services/ProfileBackgroundBatch.swift; id athletes.photoBatch | done (Mac): Remove Photo Backgrounds… (AthleteTools) |
| ATL-011 | + menu: Evaluate Levels and Set Backgrounds… → LevelEvaluationSheet | action | toolbar Menu | all | id athletes.levels | done (Mac): Evaluate Levels and Set Backgrounds… |
| ATL-012 | + menu: Export… → choose students (search, select all) → ShareLink JSON bundle | export | Students/StudentTransferView.swift TransferExportView | all | "Hoopwise-Students-<stamp>.hoopwise.json" | done (Mac): Export Athletes… (Save, Share) |
| ATL-013 | + menu: Import… → choose JSON file → preview "Will be imported" → Import / Cancel → result | action | StudentTransferView.swift TransferImportView | all | fileImporter (.json/.data) | done (Mac): Import Athletes… (preview, undo) |
| ATL-014 | + menu: Import Class List (Excel)… → choose .xlsx → plan preview (check these, no-class list, schedule-through date) → Import; Undo this import | action | Students/ClassListImportView.swift | all | asks organization first with two | done (Mac): Athletes toolbar ▸ Class List |
| ATL-015 | + menu: Export Class List (Excel)… → share sheet (上课名单 xlsx in coach's layout) | export | exportClassList / ClassListExport | all | | done (Mac) |
| ATL-016 | Mac right-click on row: Open Profile, Edit, Copy Name | menu | `.athleteMacMenu` (Views/Components/MacMenus.swift) | Mac-catalyst | | done (Mac): list context menu |
| ATL-017 | Deleted athlete closes its profile / selection | state | onReceive hoopwiseStudentDeleted | all | | done (Mac) |
| ATL-018 | DEAD: summary cards, filter pills (StudentFilter), recently added, grade sidebar, scroll list, nba/instagram rows, custom search bar | state | StudentIntelligenceListView | — | DEAD (defined, unused; filters have no UI) | dropped |

## Athletes · profile

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| ATH-001 | Profile page (scroll) | screen | Students/StudentDetailView.swift | all | | done (Mac): Athletes card |
| ATH-002 | Player card (tap to flip, front/back as shared) + level pill (→ level path sheet) + badge pill (→ badge sheet) | action | AthleteCardFlip / SkillLevelMark / PlayerBadgeMark | phone/iPad | Views/Components; ids athlete.levelMark, athlete.badge | part (Mac): level pill → level path sheet, badge menu; player card with Exports |
| ATH-003 | Mac: glass header instead of the card | screen | MacAthleteHeader (Views/Mac) | Mac-catalyst | no card share / report on Mac | done (Mac): the card header |
| ATH-004 | Quick stats: Age · Left · Done · Games | state | quickStatsRow | all | Left = headline contract (∞ PAYG) | done (Mac): figures row |
| ATH-005 | Toolbar: Player card → AthleteCardShareSheet (image PNG / A4 print sheet, coach's word, photo background, month) | export | toolbar | phone/iPad | id athlete.shareCard | done (Mac) |
| ATH-006 | Toolbar: Progress report → ProgressReportSheet (period, focus chips, words, PDF/Image/Print) | export | toolbar | phone/iPad | id athlete.report | done (Mac): athlete Share menu ▸ Progress Report… |
| ATH-007 | Toolbar: Edit → EditStudentView | action | toolbar | all | | done (Mac): ⌘L edit in place |
| ATH-008 | Medical note banner | state | MedicalNoteBanner | all | | done (Mac) |
| ATH-009 | Why this graph row → page (skills, evidence sheets, All data) | action | WhyThisGraphCard (Views/Components/WhyThisGraph.swift) | all | | part (Mac): Why This Graph section (rows, evidence words); evidence sheets / All data later |
| ATH-010 | Skills evaluation card (8 sliders, Evaluate/Edit/Save, focus picker) | action | AthleteSkillsEvaluationCard | all | id athlete.evaluation | done (Mac): Skills + Evaluate… + Focus |
| ATH-011 | Contracts card: each contract line (ring/dial, kind, headline) → ContractPage; group enrolment row; Add | action | Students/ContractViews.swift AthleteContractsCard | all | ids contract.row, athlete.groupEnrollment, contracts.add | done (Mac): lines open the contract page; Add Contract ▸ kind |
| ATH-012 | Contracts card: Attendance History link | action | AthleteContractsCard | all | id athlete.attendanceHistory | done (Mac): Attendance on the card |
| ATH-013 | Reminders card (tagged reminders, one-line add) | action | StudentRemindersCard (Views/Components) | all | | done (Mac) |
| ATH-014 | Skill growth card (sparklines per skill) | state | SkillGrowthCard | all | | done (Mac): start mark + change per skill |
| ATH-015 | Shooting in games card (%, made/taken, last five) | state | Students/ShootingProfileSection.swift AthleteGameShootingCard | all | id athlete.gameShooting | done (Mac): shooting in games on the card |
| ATH-016 | Shooting section: shot chart card (All sessions / Last session) + trend graph 3PT·2PT·FT | state | ShootingProfileSection + ShootingTrendView | all | ids athlete.shooting, athlete.shootingTrend | done (Mac): ten-zone map with FT, 3PT · 2PT · FT trend chart |
| ATH-017 | Shot chart card → full screen (scope, colour By % / own average) → Share image | export | Students/AthleteShotChart.swift | all | `shotChart.scope`, `shotChart.colour`; id shotChart.share | part (Mac): By % / own average switch; full screen + share image with Exports |
| ATH-018 | Tracked drills section (last 3, best, sessions, same-grade rank, chart) | state | Students/CustomTrackProfileSection.swift | all | id athlete.tracked | done (Mac) |
| ATH-019 | Guide ratings section | state | GuideRatingsProfileSection (Views/Guide) | all | | done (Mac) |
| ATH-020 | Media vault card (Photos-indexed photos/videos, + add, Post) | action | AthleteMediaCard (Views/Components/AthleteMediaViews.swift) | all | other ledger lists internals | done (Mac): media section on the card |
| ATH-021 | Team workout section | state | TeamWorkoutProfileSection (Views/Hub) | all | | done (Mac): list per team (drills, roles) |
| ATH-022 | Coach notes, parent/guardian (tel link, WeChat), second guardian (tel) | action | notesSection / parentSection | all | id athlete.secondGuardian | done (Mac) |
| ATH-023 | Contact with the family card (last contacts, Log) | action | ParentContactCard (Views/Components/AthleteSafetyViews.swift) | all | | done (Mac): Log Contact… |
| ATH-024 | About this athlete: private/excluded from export, origin bundle, Version History (count) | action | StudentDetailView.swift AboutAthleteCard | all | | done (Mac) |
| ATH-025 | Version history sheet: revisions, Restore (confirm) | screen | StudentDetailView.swift StudentVersionHistorySheet | all | restoreStudent | done (Mac) |
| ATH-026 | DEAD: InfoRow, SectionHeader only used internally; ContentUnavailableViewCompat | state | StudentDetailView.swift | — | InfoRow DEAD | dropped |

## Athletes · contracts and attendance

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CON-001 | Contract page: where it stands (dial, kind, headline, detail, Expired tag) | screen | Students/ContractViews.swift ContractPage | all | id contract.balance | done (Mac) |
| CON-002 | Contract page: Schedule a session (private) → SchedulePrivateSessionSheet | action | ContractPage | all | Views/Hub/FlightyHubView.swift; id contract.schedule | done (Mac) |
| CON-003 | Contract page: Share statement (PDF) | export | ContractPage shareStatement | all | AttendanceStatementDocument; id contract.statement | done (Mac) |
| CON-004 | Contract page: Training agreement menu — From the contract / Blank, for signing | export | ContractPage | all | TrainingAgreementDocument; id contract.agreement | done (Mac) |
| CON-005 | Contract page: Edit terms → AddEditContractSheet | action | ContractPage | all | id contract.edit | done (Mac) |
| CON-006 | Contract page: Add a prepaid balance (enrolment with none) | action | ContractPage | all | id contract.addBalance | done (Mac) |
| CON-007 | NOT MARKED rows (ended, expected, no mark) with mark control | action | ContractPage | all | id contract.unmarked | done (Mac) |
| CON-008 | ATTENDANCE history (latest 12, Show all), rows with control, "1 session used · Refund", Bonus tag; tap opens session | action | ContractPage + AthleteAttendanceRow | all | ids contract.history, contract.showAll, attendance.refund | done (Mac) |
| CON-009 | Used with no session on record → Refund | action | ContractPage | all | id contract.unresolved(.refund) | done (Mac) |
| CON-010 | Attendance row long-press: mark menu + "Return the session to the balance" | menu | Students/AthleteAttendanceViews.swift | all | id attendance.row | done (Mac) |
| CON-011 | Edit terms sheet: kind picker, start/purchase/joined dates, bundle size 1–50, prepaid sessions toggle + left 0–500, counts for (class/shared), price per session (number pad), payments add (amount, date), travel fee + basis, notes, Delete (confirm says what goes), Save/Cancel | screen | Students/AddEditContractSheet.swift | all | saves in place; ids contract.price/.payment/.travel/.delete | done (Mac) |
| CON-012 | Attendance History page: period menu, summary (Attended/Excused/Absent/Not marked, rate), Show filter, month sections with editable rows | screen | Students/AttendedSessionsListView.swift | all | ids attendance.range, attendance.show, attendance.summary | done (Mac): period, mark filter, summary, editable rows on the card |
| CON-013 | Document share sheet (UIActivityViewController for a file URL) | export | Students/DocumentShareSheet.swift | all | | done (Mac) |

## Athletes · Add / Edit athlete

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| EDA-001 | Add/Edit Athlete page (Cancel/Save) | screen | Students/AddStudentView.swift EditStudentView | all | create mode = fresh record; Chinese name alone ok | done (Mac): edit in place + New Athlete sheet |
| EDA-002 | Profile photo: Take Photo (masked back camera) / Choose from Library dialog | action | profilePhotoSection + confirmationDialog | all | ProfilePhotoCamera / ImagePicker | done (Mac): file / Photos / drop (no camera) |
| EDA-003 | After capture: background picker (Cut out / Original over level colour) | screen | ProfileBackgroundPicker (Views/Components) | all | Vision device-only | done (Mac): cut out on import when Remove Photo Backgrounds is on |
| EDA-004 | Remove Background (existing photo), Remove photo | action | profilePhotoSection | all | id editStudent.removeBackground | done (Mac) |
| EDA-005 | Drawn face row → face builder; "Use instead of the photo · <places>" popover (places toggles, All/None) | action | drawnFaceSection | all | ids editStudent.drawnFace, editStudent.facePlaces | done (Mac): Drawn face row, Edit Face…, places popover |
| EDA-006 | Name, Chinese name, School Grade menu (K/Primary/Secondary, Clear) | action | basicInfoSection | all | Student.setSchoolGrade | done (Mac) |
| EDA-007 | Organization card: picker (new) / Move… sheet (existing) | action | organizationCard | all (two orgs) | ids editStudent.organization/.moveOrganization | part (Mac): new athletes take the organization shown; Move later |
| EDA-008 | Parent/Guardian (expandable): name, relationship chips, phone, email, WeChat; second guardian name + phone | action | parentInfoSection | all | id editStudent.parent2.name | done (Mac) |
| EDA-009 | Health and safety: medical note | action | health section | all | id editStudent.medical | done (Mac) |
| EDA-010 | Sharing: Exclude from organization exports toggle | setting | sharingSection | all | | done (Mac) |
| EDA-011 | Delete Athlete (confirm lists what goes) | action | deleteAthleteSection | all | id athlete.delete | done (Mac) |
| EDA-012 | DEAD: assignmentSection (category/coach/class menus); CameraPicker used only by RollCallPhotoSheet | state | AddStudentView.swift | — | DEAD | dropped |

## Settings · profile (iPhone/iPad sheet; Mac Settings window)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| SET-001 | Settings (Form, Done): profile, stats, notifications, Claude (Mac), preferences, coaching, sync, about, legal | screen | Profile/FlightyCoachProfileView.swift | phone/iPad | full-screen cover from Home avatar | done (Mac): Settings window |
| SET-002 | Mac Settings window: categories General · Profile · Notifications · Claude · Coaching · Sync and Data · Keyboard Shortcuts · About | screen | macSettings | Mac-catalyst | ids settings.pane.<p>; hand-drawn rows (Views/Mac/MacSettingsForm.swift) | done (Mac): Settings window |
| SET-003 | Mac Text size: Small · Default · Large · Larger · Largest | setting | macTextSizeSection | Mac-catalyst | `mac.textScale`; id settings.textSize | done (Mac): Settings window |
| SET-004 | Keyboard Shortcuts list (Create, Find, Go, Window) | state | macShortcutsSections | Mac-catalyst | | n/a (Mac): the Mac has Help ▸ Keyboard Shortcuts (⌘/) |
| SET-005 | Profile header: photo (PhotosPicker), name, experience, certs; Edit Profile | action | profileHeaderSection | all | | done (Mac): Settings window |
| SET-006 | Edit Profile sheet: photo, Name, 中文名, Email, Phone, About (text), Years of experience ±, Certifications / Specializations / Achievements lists (add/remove) | screen | FlightyEditCoachProfileView | all | Cancel/Save | done (Mac): Settings window |
| SET-007 | Stats: Athletes · Classes · Sessions | state | statsSection | all | | done (Mac): Settings window |
| SET-008 | Push Notifications toggle (denied → alert with Open Settings) | setting | notificationsSection | all | appSettings.notificationsEnabled | done (Mac): Settings window |
| SET-009 | Session Reminders toggle + minutes before stepper 5–120 | setting | notificationsSection | all | removes only its own requests when off | done (Mac): Settings window |
| SET-010 | Add Sessions to Calendar toggle (Hoopwise calendar; off removes it) | setting | notificationsSection | all | `calendarSync.enabled`; id profile.calendarSync | done (Mac): Settings window |
| SET-011 | Claude Desktop: connector switch (consent alert), Save bridge script (fileExporter .py), Copy setup | setting | claudeDesktopSection | Mac-catalyst | ids profile.connectorSwitch, profile.copyClaudeSetup | done (Mac): Settings window |
| SET-012 | Claude in the app: Anthropic API key (Keychain) — set / Change / Remove | setting | claudeKeySection | Mac-catalyst | id profile.anthropicKey | done (Mac): Settings window |
| SET-013 | Language: English / 中文 / Español | setting | preferencesSection | all | LocalizationManager | done (Mac): Settings window |
| SET-014 | Languages by Area → per area Same as app / English / 中文 | setting | Profile/AreaLanguageSettingsView.swift | all | `language.area.<area>`; id profile.areaLanguages | done (Mac): Settings window |
| SET-015 | Currency picker | setting | preferencesSection | all | appSettings.currency | done (Mac): Settings window |
| SET-016 | Play Drawing Style: HoopWise / Classic | setting | preferencesSection | all | PlayThemeStore `plays.theme`; id profile.playTheme | done (Mac): Settings window |
| SET-017 | Haptic Feedback toggle | setting | preferencesSection | phone/iPad (not Mac) | | dropped |
| SET-018 | Remove Photo Backgrounds toggle | setting | preferencesSection | all | ProfileBackgroundRemoval.enabledKey | done (Mac): Settings window |
| SET-019 | Show in Spotlight & Siri toggle (off deletes index) | setting | preferencesSection | all | `spotlight.enabled`; id profile.spotlight | done (Mac): Settings window |
| SET-020 | Coaching → Organizations (OrganizationsSettingsView) | action | coachingSection | all | Views/Organizations; id profile.organizations | done (Mac): Settings window |
| SET-021 | Coaching → Rating Preset page: three presets, who changes level, Use <preset>; data sources, what feeds each skill, floors | setting | Profile/RatingPresetView.swift | all | organization record; ids ratingPreset.* | done (Mac): Settings window |
| SET-022 | Coaching → Game Scoring: gesture scheme (Tap=miss / Classic), hold duration slider, haptics | setting | Coaching/GameScoringSettingsView.swift | all | GameScoringSettings keys; ids gameScoring.* | done (Mac): Settings window |
| SET-023 | Coaching → Phase Templates: list per age (tap edit, swipe delete, add); template editor (name, phases with weeks, reorder, delete, add) | setting | Profile/PhaseTemplatesEditorView.swift | all | PhaseTemplateStore | done (Mac): Settings window |
| SET-024 | Sync: iCloud account, last synced, error, Reload Data | action | syncSection | all | CloudSyncMonitor | done (Mac): Settings window |
| SET-025 | Export a Full Backup (zip, fileExporter) | export | backupRows | all | id profile.backup.export | done (Mac): Settings window |
| SET-026 | Restore from a Backup… (zip importer → confirm "Restore and Close Hoopwise") + report | action | backupRows | all | id profile.backup.restore/.report | done (Mac): Settings window |
| SET-027 | Check for Charges Made in Error → sheet listing possible wrong charges | action | ChargeAuditSheet | all | id profile.chargeAudit | done (Mac): Settings window |
| SET-028 | Bring over your data (production move) + move report | action | productionMoveRows | all | offer switched off (`isOffered` false); report still shown | dropped |
| SET-029 | About: name, tagline, version (build) | state | aboutSection | all | | done (Mac): Settings window |
| SET-030 | Help / Privacy / Terms links | action | legalSection | all | open URL | done (Mac): Settings window |

## Onboarding

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| ONB-001 | Welcome screen: add photo (PhotosPicker), your name, Continue (disabled until a name) | screen | Onboarding/OnboardingView.swift | all | writes coach name/photo; sets `hasOnboarded` | done (Mac): Welcome sheet (photo, name) |

## Presented from this scope, living elsewhere (listed once; internals for the other ledger)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| EXT-001 | Quick Peep: card flip, Edit Student, Done, Player card, Progress report, evaluation, focus, reminders, contract, insights; grows to full screen by dragging the handle | screen | Components/StudentQuickPeepView.swift (`.quickPeep`) | all | from roster, Home, leaderboard; stage on iPad/Mac, sheet on phone; ids peep.* | done (Mac) |
| EXT-002 | Roll Call photo sheet (camera / library, Skip) | screen | Views/Components/RollCallPhotoSheet.swift | phone/iPad | reasons manual / completed / endingSoon | done (Mac): Add Photo from Photos or a file (no camera on a Mac) |
| EXT-003 | Athlete picker sheet (search, tick, banner, coaches section, Clear, Cancel/confirm) | screen | Views/Components/AthletePickerSheet.swift | all | Add Athlete, class roster, New Class | done (Mac) |
| EXT-004 | Session photos → athletes sheet (class window photos, Choose from Library, tag who is in them) | screen | Views/Components/AthleteMediaViews.swift SessionPhotosSheet | all | | done (Mac): session photos sheet |
| EXT-005 | Card print setup (who gets a card, month, photo background, copies, flip, lighten, back shift, Print N) | screen | Views/Components/AthleteCardShareSheet.swift CardBackdropSheet | all | | done (Mac) |
| EXT-006 | Add/Edit Reminder sheet | screen | Components/SessionReminderView.swift AddReminderSheet | all | | done (Mac) |
| EXT-007 | Profile photo camera (masked circle, back camera) | screen | Views/Components/ProfilePhotoCamera.swift | phone/iPad | | dropped |
| EXT-008 | Drill page (Details) / drill drawing sheet / media viewer | screen | Views/Drills/* | all | | done (Mac) |
| EXT-009 | Coach board window (Mac) / FilmRoomShell sidebar / Mac Settings window chrome | screen | Views/Mac/FilmRoom.swift | Mac-catalyst | | done (Mac) |
| EXT-010 | League live scoring (Home live game alert) | screen | Views/League/LiveScoringView.swift | all | only while a League game is live | dropped |
| EXT-011 | Private clients list (Classes tab row) | screen | Views/Hub/FlightyHubView.swift PrivateClientsListView | all | | done (Mac) |
| EXT-012 | Schedule / Log private session sheet (contract page) | screen | Views/Hub/FlightyHubView.swift SchedulePrivateSessionSheet | all | | done (Mac) |

## DEAD in scope (constructed nowhere)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| DED-001 | CalendarMonthlyView | state | Coaching/CalendarMonthlyView.swift | — | DEAD | dead |
| DED-002 | CalendarTimelineView, CalendarDateHeader, SessionLayout | state | Coaching/CalendarTimelineView.swift | — | DEAD | dead |
| DED-003 | CoachMentionProfileSheet | state | Coaching/CoachMentionProfileSheet.swift | — | DEAD | dead |
| DED-004 | ReminderCreationSheet | state | Coaching/ReminderCreationSheet.swift | — | DEAD | dead |
| DED-005 | SessionsListView | state | Coaching/SessionsListView.swift | — | DEAD | dead |
| DED-006 | GameInsightsView, StatDirectionChip | state | Coaching/GameInsightsView.swift | — | DEAD (replaced by SessionGamesSummaryView) | dead |
| DED-007 | ProgramDetailView (legacy wrapper) | state | Coaching/ProgramDetailView.swift | — | DEAD | dead |
| DED-008 | StealLineOverlay | state | Coaching/LiveTeamPanel.swift | — | DEAD (CourtDragOverlay draws the line) | dead |
| DED-009 | SyncStatusView | state | Profile/SyncStatusView.swift | — | DEAD (sync rows live in Settings) | dead |
| DED-010 | ScrollOffsetPreferenceKey | state | Views/MainTabView.swift | — | DEAD | dead |
| DED-011 | InfoRow | state | Students/StudentDetailView.swift | — | DEAD | dead |
| DED-012 | DrillLibraryVisibility.shared case (only privateOnly used) | state | Coaching/FlightySessionPageView.swift | — | partly DEAD | dead |

## DEBUG hooks seen

- HOOPWISE_SHOT (SheetGalleryDebug root) — SAMApp.swift
- HOOPWISE_CONNECTOR_TOKEN — SAMApp.swift
- HOOPWISE_NOTIFY_DEMO, HOOPWISE_LIVE_ACTIVITY_DEMO — SAMApp.swift
- HOOPWISE_MAC_COMMAND — MainTabView.swift
- SampleSeason / ScreenshotStore demo store marker — SAMApp.swift, MainTabView.swift
- ProfileBackgroundDebugShot.importDemoCutouts, ProfileBackgroundBatch.debugRunIfAsked — MainTabView.swift
- HOOPWISE_NOTES_WIDE_AT — FlightySessionPageView.swift
- macPopupTrace / macCommandTrace logging — FlightySessionPageView.swift, SAMApp.swift

## Coverage

"Full" = every line read. "Partly" = read through an affordance scan (every Button/Menu/sheet/alert/gesture/shortcut/toggle/identifier line plus the body structure), styling skipped. "DEAD" = never constructed.

| File | Coverage |
|---|---|
| SAMApp.swift | full (body, commands, init); DEBUG helpers skimmed |
| Views/MainTabView.swift | full |
| Views/Coaching/AddPhaseOnboardingView.swift | partly |
| Views/Coaching/AddProgramOnboardingView.swift | partly |
| Views/Coaching/AddProgramView.swift (EditProgramView, FlowLayout) | partly |
| Views/Coaching/AddSessionOnboardingView.swift | partly |
| Views/Coaching/CalendarMonthlyView.swift | DEAD |
| Views/Coaching/CalendarTimelineView.swift | DEAD |
| Views/Coaching/ClassInsightsCard.swift | partly |
| Views/Coaching/ClassScheduleCard.swift | partly |
| Views/Coaching/ClipMomentsViews.swift | partly |
| Views/Coaching/CoachMentionProfileSheet.swift | DEAD |
| Views/Coaching/CreateGameSheet.swift | partly |
| Views/Coaching/CustomTrackStation.swift | partly |
| Views/Coaching/CyclePlannerSheet.swift | partly |
| Views/Coaching/EditPhaseSheet.swift | partly |
| Views/Coaching/FlightyProgramDetailView.swift | partly (body, menu, sections read; targets sheet internals skimmed) |
| Views/Coaching/FlightySessionPageView.swift | partly (all 5,081 lines passed through the lean reader; styling and helper bodies skipped) |
| Views/Coaching/FlightySessionRootView.swift | full (lean) |
| Views/Coaching/GameClock.swift | full (logic only, no UI) |
| Views/Coaching/GameHistorySheet.swift | partly |
| Views/Coaching/GameInsightsView.swift | DEAD |
| Views/Coaching/GameLeaderboardView.swift | partly |
| Views/Coaching/GameRecapView.swift | partly |
| Views/Coaching/GameScoringSettingsView.swift | full |
| Views/Coaching/GameStatsSheet.swift | partly |
| Views/Coaching/GamesTabDesign.swift | partly |
| Views/Coaching/GroupFitCard.swift | partly |
| Views/Coaching/LiveCourt.swift | partly |
| Views/Coaching/LiveGameScoringView.swift | partly (several internal views DEAD, see LIV-026) |
| Views/Coaching/LiveTeamPanel.swift | partly |
| Views/Coaching/ParentProgramSummaryView.swift | partly |
| Views/Coaching/PhasesListView.swift | partly |
| Views/Coaching/PlanGenerateSheet.swift | full (lean) |
| Views/Coaching/ProgramDetailView.swift | DEAD |
| Views/Coaching/ProgramLevelCard.swift | partly |
| Views/Coaching/QuarterStatsView.swift | partly |
| Views/Coaching/ReminderCreationSheet.swift | DEAD |
| Views/Coaching/SessionClipsViews.swift | partly |
| Views/Coaching/SessionGamesSummaryView.swift | partly |
| Views/Coaching/SessionGamesTabView.swift | partly (body read) |
| Views/Coaching/SessionPageView.swift (EditSessionDetailsView, SessionStudentPickerView) | full (lean) |
| Views/Coaching/SessionPlanDashboard.swift | partly |
| Views/Coaching/SessionTypeCards.swift | partly |
| Views/Coaching/SessionVersionsSheet.swift | full (lean) |
| Views/Coaching/SessionsListView.swift | DEAD |
| Views/Coaching/ShootingAddOnCard.swift | partly |
| Views/Coaching/ShootingSetupSheet.swift | partly |
| Views/Coaching/ShootingStation.swift | partly |
| Views/Coaching/ShotChartAddOnCard.swift | partly |
| Views/Coaching/SpotClock.swift | partly |
| Views/Dashboard/AttentionFocusedSheet.swift | partly |
| Views/Dashboard/AttentionInbox.swift | partly (model/adapter, no UI) |
| Views/Dashboard/FlightyActionableDashboard.swift | partly |
| Views/Dashboard/HomeSearchView.swift | partly |
| Views/Dashboard/HomeTeamPlayCards.swift | partly |
| Views/Dashboard/TodaysRosterCluster.swift | partly |
| Views/Students/AddEditContractSheet.swift | partly |
| Views/Students/AddStudentView.swift (EditStudentView, ImagePicker, CameraPicker) | partly |
| Views/Students/AthleteAttendanceViews.swift | partly |
| Views/Students/AthleteShotChart.swift | partly |
| Views/Students/AttendedSessionsListView.swift | partly |
| Views/Students/ClassListImportView.swift | partly |
| Views/Students/ContractViews.swift | partly |
| Views/Students/CustomTrackProfileSection.swift | partly |
| Views/Students/DocumentShareSheet.swift | full |
| Views/Students/ShootingProfileSection.swift | partly |
| Views/Students/StudentDetailView.swift | partly |
| Views/Students/StudentIntelligenceListView.swift | partly (many internal sections DEAD, see ATL-018) |
| Views/Students/StudentTransferView.swift | partly |
| Views/Profile/AreaLanguageSettingsView.swift | full |
| Views/Profile/FlightyCoachProfileView.swift | partly |
| Views/Profile/PhaseTemplatesEditorView.swift | partly |
| Views/Profile/RatingPresetView.swift | partly |
| Views/Profile/SyncStatusView.swift | DEAD |
| Views/Onboarding/OnboardingView.swift | full |

# Part B — Hub, teams, organization, glossary, film, plays, drills, Guide, components, Mac layer


Built from the code at branch `claude/player-study` (HEAD 6b5f5da), 14 Dec 2026. Paths are relative to `Hoopwise/`. "zh" = the screen is bilingual (English / Chinese by app language). Accessibility identifiers in `backticks` where they exist — useful as rebuild anchors.

## Hub · Landing page

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| HUB-001 | Hub page (large "Hub" title, nav bar hidden, ≤1100 pt column) | screen | Views/Hub/FlightyHubView.swift `FlightyHubView` | all | Header · Coach board hero · Study · Clients · Reference. On Mac the Hub page is NOT a sidebar place (sidebar ⌘4 = Revenue) — see MAC | n/a (Mac): the Mac has sidebar places and Today instead of the Hub page |
| HUB-002 | Search button (magnifier) opens Home's search over the page | action | FlightyHubView.swift:224 `hub.search` | all | Overlay `HomeSearchView`; results route to athlete sheet, contract page, session, class, team, coach sheet, play, drill, glossary entry | done (Mac): ⌘K palette covers plays, classes, teams, clients, coaches, drills, glossary |
| HUB-003 | ⌘K toggles Hub search | shortcut | FlightyHubView.swift:232 | iPad/Mac keyboard | | done (Mac) |
| HUB-004 | Theme switch (light/dark) | setting | FlightyHubView.swift:239 | phone/iPad | Hidden on Mac (`FilmRoom.isOn`) — Mac theme follows app focus | dropped |
| HUB-005 | Coach board hero: last step of the board drawn as thumbnail; "CONTINUE · COACH BOARD / Drawing in progress" or "A blank court" | screen | FlightyHubView.swift ~260–325 | all | Reads CoachBoardStore on appear | n/a (Mac): the board is its own window |
| HUB-006 | Resume / Open board → full-screen Coach board | action | FlightyHubView.swift:294 `hub.board` | all | fullScreenCover CoachBoardScreen | done (Mac) |
| HUB-007 | New board → confirm "Start a new board?" (Clear and start, destructive) | action | FlightyHubView.swift:301,128 `hub.board.new` | all | Clears CoachBoardStore then opens | done (Mac) |
| HUB-008 | STUDY card: Film Study (newest film frame dimmed, play glyph, its cuts as blue stretches on a timeline) | action | FlightyHubView.swift:338 `hub.study`, `FilmPreview`:654 | all | Pushes FilmStudyScreen | n/a (Mac): Film is a sidebar place |
| HUB-009 | STUDY card: Plays (pinned / last-edited / last-opened play's first step, else first drawn play; "N plays") | action | FlightyHubView.swift:345 `hub.plays` | all | Pushes JournalPlaysScreen | n/a (Mac): Plays is a sidebar place |
| HUB-010 | STUDY card: Drills (coach's newest drawn drill, else a 4–6 player library diagram; "N drills") | action | FlightyHubView.swift:356 `hub.drills`, `HubDrillPreview`:710 | all | Pushes DrillsLibraryView | n/a (Mac): Drills is a sidebar place |
| HUB-011 | CLIENTS header "N active bundles ›" → Revenue page | action | FlightyHubView.swift:419 `hub.revenue` | all | Revenue is pushed (full page) | n/a (Mac): Revenue & Clients is a sidebar place |
| HUB-012 | Client row: photo inside BundleRing, name, "N sessions left" (orange ≤2), two across in regular width | screen | FlightyHubView.swift:485 | all | List = ContractStanding.privateClients (running, PAYG, used up ≤30 d dimmed "Renew?") ; top 5 | done (Mac) |
| HUB-013 | Client row tap → athlete profile sheet (StudentDetailView) | action | FlightyHubView.swift:511 `hub.client` | all | Falls back to contract page if no student | done (Mac) |
| HUB-014 | Client "Contract" button → ContractPage sheet | action | FlightyHubView.swift:530 `hub.client.contract` | all | | done (Mac) |
| HUB-015 | Client "Log session" → SchedulePrivateSessionSheet(logging:true) | action | FlightyHubView.swift:536 `hub.client.log` | all | | done (Mac) |
| HUB-016 | "Show all N clients" → Revenue | action | FlightyHubView.swift:465 | all | when >5 | n/a (Mac): the Mac table lists every client |
| HUB-017 | Empty clients state "No private bundles running." | state | FlightyHubView.swift ~437 | all | | done (Mac) |
| HUB-018 | REFERENCE grid: Glossary (N terms) → LexiconScreen | action | FlightyHubView.swift:568 `hub.lexicon` | all | 2×2 glass grid; one column on phone | n/a (Mac): Glossary is a sidebar place |
| HUB-019 | REFERENCE: Guide (N age groups · N pathways) → AgeCategoriesScreen | action | FlightyHubView.swift:572 `hub.ages` | all | | n/a (Mac): Guide is a sidebar place |
| HUB-020 | REFERENCE: Teams (N teams) → TeamsScreen | action | FlightyHubView.swift:577 `hub.teams` | all | | n/a (Mac): Teams is a sidebar place |
| HUB-021 | REFERENCE: Staff & venues (N coaches) → OrganizationView | action | FlightyHubView.swift:581 `hub.organization` | all | | n/a (Mac): Staff & Venues is a sidebar place |
| HUB-022 | Organization switcher on the Hub | setting | FlightyHubView.swift (header) | all | Only when 2+ organizations (OrganizationSwitcher) | done (Mac) |

## Hub · Revenue

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| REV-001 | Revenue page (pushed from Hub; sheet elsewhere with Done) | screen | FlightyHubView.swift:772 `MonthlyRevenueHistoryView(pushed:)` | all | Title "Revenue"; large title on Mac | done (Mac): Revenue & Clients place |
| REV-002 | Month step ‹ / › | action | FlightyHubView.swift:986,1013 | all | `shiftMonth` | done (Mac): months list + chart bars |
| REV-003 | Month menu: Jump to month (last 12) · Reclassify contracts… | menu | FlightyHubView.swift:1332 | all | toolbar leading | done (Mac): months list; Reclassify in toolbar ⋯ |
| REV-004 | Summary: month total, vs previous month (delta, %), projection for current month | screen | FlightyHubView.swift `summarySection`, `projectionLine`:1093 | all | Organization-scoped (`coachRevenue(in:organization:)`) | done (Mac) |
| REV-005 | Breakdown rows by kind (bundles, PAYG, group…) with counts and amounts | screen | FlightyHubView.swift:1155 | all | shown when total>0 | done (Mac) |
| REV-006 | Trend (recent months bars + average) | screen | FlightyHubView.swift `trendSection` | all | | done (Mac): twelve-month chart + average |
| REV-007 | Top athletes this month → athlete profile sheet | action | FlightyHubView.swift:1285 | all | | done (Mac): Paid Most → athlete window |
| REV-008 | Private clients section (ContractClientRow) → ContractPage | action | FlightyHubView.swift:1199 | all | running / PAYG / used-up | done (Mac): clients table → inspector contract page |
| REV-009 | Month's revenue events list; row → contract page (bundle/PAYG) or athlete | action | FlightyHubView.swift:1395 | all | | done (Mac) |
| REV-010 | Empty month state (ContentUnavailableView "No revenue") | state | FlightyHubView.swift:1369 | all | | done (Mac): one-line empty month |
| REV-011 | Mac two-column layout ≥1100 pt (summary/breakdown/trend/top · clients/events) | screen | FlightyHubView.swift:903 | Mac-catalyst | | done (Mac): months | month over clients | contract inspector |
| REV-012 | Reclassify Contracts sheet (pick private clients to keep; others flipped to group billing) | screen | FlightyHubView.swift:1817 `ReclassifyContractsSheet` | all | Cancel / Apply | done (Mac) |
| REV-013 | Reclassify keeper picker (searchable multi-select of athletes, Done) | screen | FlightyHubView.swift:2054 `ReclassifyKeeperPicker` | all | | done (Mac): checkbox list with search in the sheet |
| REV-014 | Reclassify confirmation alert "Reclassify N contracts?" (Apply destructive) | action | FlightyHubView.swift:1886 | all | moves students to group billing | done (Mac) |
| REV-015 | Remove keeper (×) / Edit selection | action | FlightyHubView.swift:1955,1964 | all | | done (Mac) |

## Hub · Log / schedule private session

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| LOG-001 | Log Session / Schedule sheet | screen | FlightyHubView.swift:1486 `SchedulePrivateSessionSheet` | all | From Hub client row and ContractPage | done (Mac) |
| LOG-002 | Client header + one line "Uses 1 session · 3 left → 2" (orange ≤2) / PAYG "Counts as a paid session" | state | FlightyHubView.swift ~1640 `logSession.client` | all | | done (Mac) |
| LOG-003 | Kind: Regular session · Bonus shooting | setting | FlightyHubView.swift:1659 `logSession.kind` | all | Bonus = 60/90 min only, not deducted, plan preloaded | done (Mac) |
| LOG-004 | Start date+time | setting | FlightyHubView.swift:1707 `logSession.start` | all | logging: now−length on quarter hour | done (Mac) |
| LOG-005 | Length segmented 30·45·60·75·90·120 | setting | FlightyHubView.swift:1710 `logSession.length` | all | | done (Mac) |
| LOG-006 | Venue menu + "Other place…" text field | setting | FlightyHubView.swift:1729,1737 `logSession.venue` | all | defaults from last private session | done (Mac) |
| LOG-007 | "Attended" toggle (booking in the past) | setting | FlightyHubView.swift:1580 | all | logging always marks present | done (Mac) |
| LOG-008 | Note (optional) | setting | FlightyHubView.swift:1586 | all | | done (Mac) |
| LOG-009 | Cancel / Log or Schedule | action | FlightyHubView.swift:1594,1598 `logSession.save` | all | creates via SessionCreation | done (Mac) |

## Hub · Private clients list (Sessions tab entry)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PCL-001 | Private clients list (ContractClientRow per line) → ContractPage sheet | screen | FlightyHubView.swift:1770 `PrivateClientsListView` | all | Opened from FlightySessionRootView | done (Mac) |
| PCL-002 | Empty state | state | FlightyHubView.swift:1780 | all | | done (Mac) |

## Coach board

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| BRD-001 | Coach board (full-screen cover = step editor in BOARD mode) | screen | Views/Hub/CoachBoardScreen.swift:83 `CoachBoardScreen` | all | From Hub hero; Mac also a separate window (MAC-0xx) | done (Mac): its own window (⇧⌘B, sidebar Tools), the shared editor in drill mode |
| BRD-002 | Board autosaves every change to a device-local file | state | CoachBoardScreen.swift `CoachBoardStore` (App Support/CoachBoard/board.json) | all | Not synced | done (Mac): CoachBoardStore moved to Shared |
| BRD-003 | Court Half / Full (converts steps, rebuilds editor) | action | CoachBoardScreen.swift:143 `changeCourt` | all | via BoardActions.setCourt | done (Mac) |
| BRD-004 | Clear → "Clear the board?" (destructive) → empty one-step court | action | CoachBoardScreen.swift:125 `board.confirmClear` | all | | done (Mac) |
| BRD-005 | Save ▾ → Save as Play (JournalNewPlaySheet with the drawing) | action | CoachBoardScreen.swift:115 | all | toast "Saved as the play …" | done (Mac): Board ▸ / File ▸ Save Board as Play… |
| BRD-006 | Save ▾ → Save as Drill (AddDrillView with the drawing as first visual) | action | CoachBoardScreen.swift:121 | all | | done (Mac): a short Save as Drill form (the full form with Drills) |
| BRD-007 | Saved toast overlay | state | CoachBoardScreen.swift:104 | all | | done (Mac) |

## Teams · List and editor

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| TEM-001 | Teams screen: grid of team cards | screen | Views/Hub/TeamScreens.swift:67 `TeamsScreen` | all | adaptive ≥300 pt (≥400 Mac) | done (Mac) |
| TEM-002 | Team card (badge, name, players, cluster); Mac adds facts: next practice/game, focus plays, playbook sections | screen | TeamScreens.swift:118 `TeamCard` / `macFacts` | all / Mac-catalyst | `teams.row` | done (Mac) |
| TEM-003 | Empty state "No teams" + New Team button | state | TeamScreens.swift:78 | all | | done (Mac) |
| TEM-004 | + New Team (toolbar) | action | TeamScreens.swift:107 `teams.new` | all | | done (Mac) |
| TEM-005 | File ▸ New Team menu command reaches the Teams page | shortcut | TeamScreens.swift:112 `.onMacMenu(.newTeam)` | Mac-catalyst | | done (Mac): File ▸ New Team |
| TEM-006 | Team editor sheet (New / Edit Team): name, short name (≤3), home venue, colour swatches, head coach, organization picker | screen | Views/Hub/TeamsViews.swift:36 `TeamEditorSheet` | all | `team.form.name`, `team.form.save`; Create disabled until name + organization chosen | done (Mac) |
| TEM-007 | TeamBadge (colour + short name) | screen | TeamsViews.swift:14 | all | reused widely | done (Mac) |

## Teams · Team page

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| TEM-010 | Team page (blocks; two columns in regular width) | screen | TeamScreens.swift:204 `TeamDetailView` | all | Order: hero, Focus now, Playbook, Standards · Roster, Media, Game Day, Practices | done (Mac) |
| TEM-011 | Hero: team colour + roster cluster; Mac = glass header with colour wash | screen | TeamScreens.swift:329 `team.macHeader` | all / Mac-catalyst | | done (Mac) |
| TEM-012 | "Team deleted" state | state | TeamScreens.swift:234 | all | | done (Mac) |
| TEM-013 | ⋯ menu: Pin to Home / Unpin from Home | action | TeamScreens.swift:267 `team.pin` | all | HomePins (UserDefaults `home.pinnedTeams`) | done (Mac) |
| TEM-014 | ⋯ Edit Team | action | TeamScreens.swift:275 | all | TeamEditorSheet | done (Mac) |
| TEM-015 | ⋯ Move to Another Organization… | action | TeamScreens.swift:277 `team.moveOrganization` | all | only with 2+ orgs; OrganizationMoveSheet | done (Mac): team ⋯ Move… |
| TEM-016 | ⋯ Delete Team → alert "Delete this team?" | action | TeamScreens.swift:282,316 `team.menu` | all | deleteTeam | done (Mac) |
| TEM-017 | FOCUS NOW block: focus plays (roles · drills / "Not broken down yet") → PlayBreakdownView; skills they need | screen | TeamScreens.swift:397 `team.focus.play` | all | | done (Mac) |
| TEM-018 | Choose plays / Change focus → TeamFocusSheet (tick plays from playbook, Save) | action | TeamScreens.swift:444,787 `team.focus.edit`, `team.focus.option`, `team.focus.save` | all | | done (Mac) |
| TEM-019 | PLAYBOOK tiles per filled section → TeamSectionView | action | TeamScreens.swift:461 `team.section.<kind>` | all | kinds: base offense, transition, vs zone, BLOB, SLOB, press break, defense, other | done (Mac) |
| TEM-020 | "Add a section" menu (empty kinds) → play picker | action | TeamScreens.swift:468 `team.addSection` | all | SessionPlayPicker | done (Mac) |
| TEM-021 | STANDARDS block ("Our system leans on") → TeamStandardsView | action | TeamScreens.swift:520,1367 `team.standards` | all | skill demands across roles | done (Mac) |
| TEM-022 | ROSTER block row: photo, name, Coach tag, roles, drill count → TeamWorkoutView | action | TeamScreens.swift:563 `team.athlete`/`team.coach` | all | | done (Mac) |
| TEM-023 | Roster row ⋯: View profile (athlete → StudentDetailView sheet; coach → CoachProfileDetailView) | action | TeamScreens.swift:592 `team.member.menu` | all | | done (Mac) |
| TEM-024 | Roster row ⋯: Remove from team (destructive) | action | TeamScreens.swift:596 | all | | done (Mac) |
| TEM-025 | Add Players → AthletePickerSheet (athletes + org coaches, same organization) | action | TeamScreens.swift:608,849 `team.addPlayers` | all | | done (Mac) |
| TEM-026 | GAME DAY block: next game (vs/@, when, where, starters' photos), other upcoming + played with result | screen | TeamScreens.swift:622 `team.gameDay.next`, `team.gameDay.row` | all | | done (Mac) |
| TEM-027 | Schedule a game → GameDaySheet | action | TeamScreens.swift:642 `team.gameDay.schedule` | all | | done (Mac) |
| TEM-028 | Next game: Plan (edit GameDaySheet) / Open (session page) | action | TeamScreens.swift:687,695 `team.gameDay.plan`, `team.gameDay.open` | all | | done (Mac) |
| TEM-029 | PRACTICES block: team practice sessions → session page; empty hint "create Team Practice in Sessions" | screen | TeamScreens.swift:734 | all | | done (Mac) |
| TEM-030 | MEDIA block (TeamMediaBlock) | screen | Views/Hub/TeamMediaViews.swift:12 `team.media` | all | see TMD | done (Mac) |

## Teams · Playbook section, breakdown, roles

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| TEM-040 | Playbook section page: plays with thumbnails → PlayBreakdownView | screen | TeamScreens.swift:883 `TeamSectionView` `team.play` | all | | done (Mac) |
| TEM-041 | Swipe to Remove a play from the section | action | TeamScreens.swift:922 | all | | done (Mac): right-click Remove |
| TEM-042 | Reorder plays (onMove) | gesture | TeamScreens.swift:928 | all | List edit | done (Mac): Move Left / Right |
| TEM-043 | Add plays → SessionPlayPicker | action | TeamScreens.swift:931,957 | all | | done (Mac) |
| TEM-044 | Section notes field (saved 0.7 s after typing and on leaving) | setting | TeamScreens.swift:938,964 | all | | done (Mac) |
| TEM-045 | Play breakdown page: step player of the play + numbered roles | screen | TeamScreens.swift:973 `PlayBreakdownView` | all | With TeamPlayCastBar (faces/follow) | done (Mac) |
| TEM-046 | Edit play (opens step editor on the step on screen, full-screen) | action | TeamScreens.swift:1003,1070 `team.play.edit` | all | | done (Mac) |
| TEM-047 | Play page (sheet with Done) | action | TeamScreens.swift:1011,1073 `team.play.open` | all | | done (Mac): Edit Play opens the editor window; the play page is in Plays |
| TEM-048 | Break it down (creates roles from step-1 offense numbers, else 1–5) | action | TeamScreens.swift:1039,1135 `breakdown.start` | all | | done (Mac) |
| TEM-049 | Role card → RoleEditorSheet | action | TeamScreens.swift:1029 `breakdown.role.<n>` | all | | done (Mac) |
| TEM-050 | Share play sheet from breakdown (PlaySheetShareSheet with team + followed player) | export | TeamScreens.swift:1064 | all | | done (Mac) |
| TEM-051 | Role editor: standard line | setting | TeamScreens.swift:1170 `role.standard` | all | | done (Mac) |
| TEM-052 | Role editor: skill chips (library ActivityTypes) | setting | TeamScreens.swift:1183 | all | | done (Mac) |
| TEM-053 | Role editor: drills list (delete swipe) + Add drills → SkillDrillPicker | action | TeamScreens.swift:1209,1210 `role.addDrills` | all | | done (Mac) |
| TEM-054 | Role editor: who plays it (team roster toggles) | setting | TeamScreens.swift:1229 `role.player` | all | | done (Mac) |
| TEM-055 | Role editor Cancel / Save | action | TeamScreens.swift:1250 `role.save` | all | | done (Mac) |
| TEM-056 | SkillDrillPicker: searchable library drills tagged for the skill + personal; multi-select; Done | screen | TeamScreens.swift:1278 `drillPick.row`, `drillPick.done` | all | | done (Mac) |
| TEM-057 | Standards page (skills by how many roles need them) | screen | TeamScreens.swift:1367 `TeamStandardsView` | all | | done (Mac) |

## Teams · Player on a team

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| TEM-060 | Team player page: colour header (photo, names, Roles · Plays · Drills · Minutes) | screen | Views/Hub/TeamPlayerPage.swift:16 `TeamWorkoutView` `team.player.header` | all | Shows AthleteMediaCard for athletes | done (Mac) |
| TEM-061 | Schedule a workout → PositionWorkoutSheet | action | TeamPlayerPage.swift:154 `team.player.schedule` | all | athletes only | done (Mac) |
| TEM-062 | Export plays → PlayerPlaysShareSheet | action | TeamPlayerPage.swift:164 `team.player.export` | all | | done (Mac) |
| TEM-063 | SKILLS NEEDED chips (×n) | screen | TeamPlayerPage.swift:198 | all | | done (Mac) |
| TEM-064 | ROLES list → PlayBreakdownView | action | TeamPlayerPage.swift:226 `team.player.role` | all | | done (Mac) |
| TEM-065 | WORKOUT numbered drills → drill page sheet | action | TeamPlayerPage.swift:274 `team.player.drill` | all | | done (Mac) |
| TEM-066 | POSITION WORKOUTS already scheduled → session page | action | TeamPlayerPage.swift:315 `team.player.session` | all | | done (Mac) |
| TEM-067 | Position workout sheet: when, length, venue, which drills, include plays toggle; Schedule | screen | TeamPlayerPage.swift:350 `workout.date`, `workout.drill`, `workout.save` | all | Creates a never-billed team practice with only that athlete | done (Mac) |
| TEM-068 | Player plays export sheet: preview, Faces on the court toggle, Defenders Show/Hide (must answer), PDF / Print / Image | export | TeamPlayerPage.swift:483 `playerPlays.preview`, `playerPlays.defenders`, `playerPlays.sharePDF` | all | One PDF, a player sheet per play the player has a role in; UIPrintInteractionController | done (Mac) |

## Teams · Practice record (profile sections)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| TEM-070 | Team practice record row on athlete profile/contract card → TeamPracticeRecordView | action | TeamScreens.swift:1582 `profile.teamPractices` | all | | done (Mac): team practices row on the card |
| TEM-071 | Team practices list (date, team, time, present) | screen | TeamScreens.swift:1612 `TeamPracticeRecordView` | all | | done (Mac): team practices Table |
| TEM-072 | Team workout section on athlete profile → TeamWorkoutView | action | TeamScreens.swift:1639 `profile.teamWorkout` | all | | done (Mac) |
| TEM-073 | SessionTeamPlanCard on a team practice's Plan: badge, "Working on", skills, who does what | screen | TeamScreens.swift:1398 `session.teamPlan`, `session.teamPart` | all | two columns regular width | done (Mac): TeamPracticeSection |
| TEM-074 | Build plan / Rebuild (alert) from team focus | action | TeamScreens.swift:1439,1512 `session.buildFromTeam` | all | icon-only on phone | done (Mac): Build / Rebuild (asks) |
| TEM-075 | "Team" → team page sheet | action | TeamScreens.swift:1454 `session.openTeam` | all | | done (Mac): Team → the team page |

## Teams · Game Day

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| GDY-001 | Game Day sheet (Schedule a game / Game plan) | screen | Views/Hub/TeamGameDay.swift:9 `GameDaySheet` | all | Creates/edits a `.game` session | done (Mac) |
| GDY-002 | Opponent, Home/Away, Tip-off, Length, Venue | setting | TeamGameDay.swift:98–115 `gameDay.opponent`, `gameDay.date` | all | | done (Mac) |
| GDY-003 | Quarters: One game / by time / by points; minutes or points per quarter | setting | TeamGameDay.swift:116–129 `gameDay.quarters` | all | GamePlan.periods | done (Mac) |
| GDY-004 | Lineup: tap players to start in tap order | action | TeamGameDay.swift:149 `gameDay.player` | all | includes team coaches | done (Mac) |
| GDY-005 | Rotation: planned subs — In, Out (or "whoever needs a rest"), When text + presets menu, Prompt period/minute; delete; Add a sub | setting | TeamGameDay.swift:166–227 `gameDay.sub*`, `gameDay.addSub` | all | | done (Mac) |
| GDY-006 | Our defense picker (man, 2-3, 3-2, press, mixed) + how note | setting | TeamGameDay.swift:237,242 `gameDay.defense`, `gameDay.defenseNote` | all | | done (Mac) |
| GDY-007 | Plays to run (tick from team playbook) | setting | TeamGameDay.swift:258 `gameDay.play` | all | | done (Mac) |
| GDY-008 | Keys to the game (list; add; delete) | setting | TeamGameDay.swift:287–302 `gameDay.key`, `gameDay.addKey` | all | | done (Mac) |
| GDY-009 | Opponent notes | setting | TeamGameDay.swift:308 `gameDay.opponentNotes` | all | | done (Mac) |
| GDY-010 | Their players: number, note, guarded by; add; delete | setting | TeamGameDay.swift:321–340 `gameDay.threat.*`, `gameDay.addThreat` | all | | done (Mac) |
| GDY-011 | Delete this game → confirm | action | TeamGameDay.swift:347,366 `gameDay.delete` | all | deleteSessionEvent | done (Mac) |
| GDY-012 | Cancel / Save | action | TeamGameDay.swift:357,361 `gameDay.save` | all | writes onto stored session | done (Mac) |
| GDY-013 | Lineup strip (starters' photos) on the team page | screen | TeamGameDay.swift:484 `GameDayLineupStrip` | all | | done (Mac) |
| GDY-014 | Session game plan card (game Plan tab): opponent, score, KEYS, Edit, Game sheet | screen | TeamGameDay.swift:513 `gameDay.planCard`, `gameDay.score` | all | | done (Mac): GameDaySection |
| GDY-015 | Game plan card Edit → GameDaySheet | action | TeamGameDay.swift:615 `gameDay.editPlan` | all | | done (Mac): Edit Game… → GameDayEditor |
| GDY-016 | LINEUP AND ROTATION card (starters, bench, "Not here", planned subs) | screen | TeamGameDay.swift ~650 `game.lineup`, `game.sub` | all | | done (Mac): lineup and rotation |
| GDY-017 | THE OPPONENT card (notes, their players with matchups) | screen | TeamGameDay.swift ~740 `game.opponent`, `game.threat` | all | side by side ≥700 pt | done (Mac): the opponent |
| GDY-018 | Game sheet → GameSheetShareSheet | action | TeamGameDay.swift:602 `gameDay.sheet` | all | | done (Mac): Game Sheet… |
| GDY-019 | Game sheet share: preview, PDF / Image / Print | export | Views/Hub/GameSheetDocument.swift:301 `gameSheet.preview`, `gameSheet.pdf`, `gameSheet.image`, `gameSheet.print` | all | One A4 page: starters, bench, subs, warm-up, keys, defense, calls, opponent, ruled notes; language = Exported PDFs | done (Mac): GameSheetDocument in Shared; preview, Save, Print |

## Teams · Media

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| TMD-001 | Team MEDIA block: count, strip of photos (Photos library refs) | screen | Views/Hub/TeamMediaViews.swift:12 `team.media` | all | stored in team playbook JSON | done (Mac) |
| TMD-002 | + add photos (PhotosPicker; Mac menu From Photos / From Files) | action | TeamMediaViews.swift `VaultAddButton` `team.media.add` | all / Mac-catalyst | Files imported into Photos on Mac | done (Mac) |
| TMD-003 | Allow access to Photos button | state | TeamMediaViews.swift:48 | all | | done (Mac): Photos asks when first used |
| TMD-004 | Empty hint text | state | TeamMediaViews.swift ~42 | all | | done (Mac) |
| TMD-005 | Photo → TeamPhotoView (full photo, Done) | screen | TeamMediaViews.swift:55,109 `team.media.photo` | all | | done (Mac) |
| TMD-006 | Photo ⋯ Share (ShareLink) / Remove from the team (stays in Photos) → confirm | action | TeamMediaViews.swift:139–150 | all | | done (Mac) |
| TMD-007 | Make a post with this photo / Make a team post → TeamPostComposer (full screen) | action | TeamMediaViews.swift:66,126 `team.media.makePost`, `team.media.photo.makePost` | all | | done (Mac): team media ▸ Make a Team Post… |
| TMD-008 | Team post composer: kind Final score / Game day / Season; game picker; template bar + swipe + grid; aspect 4:5 / 1:1; Share image | export | TeamMediaViews.swift:195 `teamPost.kind`, `teamPost.game`, `teamPost.preview`, `teamPost.share` | all | Templates: Score bar, Big score, Matchup, Tip-off, Season collage, Record (TeamPostTemplates.swift); Vision lift of players | done (Mac) |
| TMD-009 | No-games state in composer | state | TeamMediaViews.swift:262 | all | | done (Mac) |

## Staff & venues (Organization page)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| ORG-001 | Staff & venues page (inset-grouped list, centred ≤860 pt column) | screen | Views/Hub/OrganizationView.swift:45 `OrganizationView` | all | Title "Staff & venues", large | done (Mac) |
| ORG-002 | Mac two-column layout ≥1100 pt (identity, tiles, coaches · venues, schools, share) | screen | OrganizationView.swift:123 | Mac-catalyst | | done (Mac) |
| ORG-003 | Search coaches, venues, schools (one field filters every section) | action | OrganizationView.swift:191 | all | ContentUnavailableView.search when nothing | done (Mac) |
| ORG-004 | Organization switcher in toolbar | setting | OrganizationView.swift:189 | all | only with 2+ orgs | done (Mac) |
| ORG-005 | YOUR ORGANIZATION card (logo, name, tagline) → identity editor | action | Views/Hub/OrganizationIdentityViews.swift:9 `organization.identity` | all | | done (Mac) |
| ORG-006 | Summary tiles Coaches · Venues · Schools (tap scrolls to section) | action | OrganizationView.swift:265 | all | | done (Mac) |
| ORG-007 | COACHES section: you first, head coaches next; row → CoachProfileDetailView sheet | action | OrganizationView.swift:323, OrganizationRows.swift `OrgCoachRow` | all | Chinese name first in zh | done (Mac) |
| ORG-008 | Add coach row → AddEditCoachView | action | OrganizationView.swift:311 | all | | done (Mac) |
| ORG-009 | VENUES section row → LocationDetailView sheet | action | OrganizationView.swift:338, `OrgVenueRow` | all | | done (Mac) |
| ORG-010 | Add venue → AddEditLocationView | action | OrganizationView.swift:194 | all | | done (Mac) |
| ORG-011 | SCHOOLS section row → AddEditSchoolView (edit) ; Add school | action | OrganizationView.swift:353,196 `OrgSchoolRow` | all | | done (Mac) |
| ORG-012 | SHARE & IMPORT: Export (.hoopwise bundle) → share sheet | export | OrganizationView.swift:377,488 | all | ActivityShareSheet; with Both orgs shown it asks to choose first; "Export Failed" alert | done (Mac) |
| ORG-013 | Import a .hoopwise bundle (fileImporter) → Review Import sheet | action | OrganizationView.swift:401,218,517 `BundleImportPreviewSheet` | all | diff counts; Import / Done / Cancel; "Import Failed" / "Import Complete" alerts | done (Mac) |
| ORG-014 | Inactive tag on rows | state | OrganizationRows.swift:29 `OrgInactiveTag` | all | | done (Mac) |
| ORG-020 | Organization identity sheet: logo (Photos / From Files… / Remove logo), name, Chinese name, short name, tagline, brand colour toggle + picker, address, city, phone, email, website, WeChat, notes | screen | OrganizationIdentityViews.swift:86 `organization.logo.photos`, `organization.logo.files`, `organization.save` | all | logo kept as PNG ≤1024 px ≤300 KB; synced via drill-less media row | done (Mac) |
| ORG-030 | Add / Edit Location: name, address (MapKit autocomplete), city, courts stepper 1–10, court type, max capacity, active, contact phone, amenities (add/remove), organization picker | screen | OrganizationView.swift:876 `AddEditLocationView`, `AddressAutocompleteField`:1666 | all | English-only labels | done (Mac): address typed (Apple Maps finds it on the card); no autocomplete list |
| ORG-031 | Delete Location | action | OrganizationView.swift:1115 | all | | done (Mac) |
| ORG-032 | Location detail: map (geocoded address) or "No address added", name, address, courts, type, capacity, amenities, phone; Edit | screen | OrganizationView.swift:1743 `LocationDetailView` | all | map snapshot cache | done (Mac) |
| ORG-040 | Add / Edit School: name, Chinese name, contact name, phone, email, address, notes, active | screen | Views/Hub/SchoolsManagementView.swift:4 `AddEditSchoolView` | all | | done (Mac) |
| ORG-041 | Delete school → alert | action | SchoolsManagementView.swift:63,87 | all | | done (Mac) |
| ORG-050 | Reassign Class sheet (pick another coach) | screen | OrganizationView.swift:722 `ReassignProgramSheet` | all | From coach form's classes | done (Mac) |

## Coaches · Profile and form

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| COA-001 | Coach profile (sheet, Done / Edit): header photo, names, role/position/You/Inactive tags | screen | Views/Hub/CoachProfileViews.swift:89 `CoachProfileDetailView` `coach.edit` | all | | done (Mac) |
| COA-002 | Game stats by format: All · 3v3 · 5v5 … picker | setting | Views/Hub/CoachGameStats.swift:42 `coach.format` | all | only formats played | done (Mac) |
| COA-003 | Stat tiles (games W–L, PTS/REB/AST a game), PER GAME (STL BLK TO PF MIN, FG made/taken %) | screen | CoachGameStats.swift:54 `coach.statTiles` | all | | done (Mac) |
| COA-004 | ADVANCED rows (PPS, usage, AST/TO, eff, +/- …) each with basis | screen | CoachGameStats.swift:102 `coach.advanced.<id>` | all | | done (Mac) |
| COA-005 | On the floor: position, tendency chips, last played; empty hint | screen | CoachProfileViews.swift ~194–230 | all | | done (Mac) |
| COA-006 | Teams section: Team practices "N of M" → TeamPracticeRecordView; per team workout → TeamWorkoutView | action | CoachProfileViews.swift:243,252 `profile.teamPractices` | all | | done (Mac): coach Teams section |
| COA-007 | Recent games (5) | screen | CoachProfileViews.swift:267 | all | | done (Mac): games by format; recent games list with the athlete page pass |
| COA-008 | Coaching: classes (N athletes), age groups, specialties / "No classes assigned" | screen | CoachProfileViews.swift:298 | all | | done (Mac) |
| COA-009 | Contact: tap to call / mail | action | CoachProfileViews.swift:328 | all | | done (Mac) |
| COA-010 | Notes | screen | CoachProfileViews.swift:135 | all | | done (Mac) |
| COA-020 | Add / Edit Coach form: photo (PhotosPicker, Remove photo), organization picker, English name (required), Chinese name, phone, email | screen | CoachProfileViews.swift:361 `AddEditCoachView` `coach.form.name`, `coach.form.save` | all | Draft of stored coach; photo cut out (Vision) on pick | done (Mac) |
| COA-021 | Role, Access level, Active toggle (+ access description footer) | setting | CoachProfileViews.swift:424–434 | all | | done (Mac) |
| COA-022 | On the floor: Position segmented PG SG SF PF C; tendency chips (shooter, high IQ, rebounder, all-around, defender, playmaker, slasher) | setting | CoachProfileViews.swift:523,534 `coach.form.position` | all | stored as tags in specializations | done (Mac) |
| COA-023 | Coaching: age-group chips; specialties list (delete, add with Return/+) | setting | CoachProfileViews.swift:563–590 | all | | done (Mac) |
| COA-024 | Classes with Reassign… | action | CoachProfileViews.swift:450 | all | ReassignProgramSheet | done (Mac) |
| COA-025 | Notes | setting | CoachProfileViews.swift:462 | all | | done (Mac) |
| COA-026 | Delete Coach → alert (permanent, every device) | action | CoachProfileViews.swift:468,489 | all | edit only | done (Mac) |

## Organizations (multi-organization)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| MOR-001 | Organization switcher menu: Show Both / one organization | setting | Views/Organizations/OrganizationViews.swift:15 `organization.switcher` | all | Device setting `organization.selection`; hidden with one org. On Home, Sessions, Athletes, Hub, Staff & venues, class list import, Mac sidebar | done (Mac) |
| MOR-002 | Organization tag on rows (colour dot + name) | state | OrganizationViews.swift:69 `organization.tag` | all | | done (Mac): tags on class, calendar and team rows |
| MOR-003 | Organization picker row in create forms (athlete, class, team, venue, coach, one-off) | setting | OrganizationViews.swift:91 `organization.picker` | all | required when Both shown and several orgs | done (Mac): picker in New Class, New Session (one-off), New Team |
| MOR-004 | Settings → Organizations page: Show picker, rows → identity sheet | screen | OrganizationViews.swift:116 `OrganizationsSettingsView` `organizations.show`, `organizations.row` | all | Opened from FlightyCoachProfileView | done (Mac) |
| MOR-005 | Add an organization | action | OrganizationViews.swift:166 `organizations.add` | all | | done (Mac) |
| MOR-006 | Delete organization (swipe / context menu) → confirm; refused with "Not deleted" alert unless empty | action | OrganizationViews.swift:151,158,185,197 | all | home never deletable | done (Mac) |
| MOR-007 | Move to another organization sheet (says what moves) → Move | action | OrganizationViews.swift:251 `organization.move.to`, `organization.move.confirm` | all | for athlete, class, team | done (Mac): MacOrganizationMoveSheet |

## Glossary (Lexicon)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| LEX-001 | Glossary home: section tiles (adaptive grid; Mac ≥240 pt tiles naming first four terms) | screen | Views/Hub/LexiconViews.swift:50 `lexicon.screen`, `lexicon.section` | all / Mac-catalyst | read-only bundled JSON | done (Mac) |
| LEX-002 | Search all terms (term, other names, definition) | action | LexiconViews.swift:63 `lexicon.result` | all | | done (Mac) |
| LEX-003 | Sources (N) → LexiconSourcesView | action | LexiconViews.swift:86,338 | all | | done (Mac) |
| LEX-004 | Section page: grouped list, notes, search within section | screen | LexiconViews.swift:182,218 `lexicon.entry` | all | | done (Mac) |
| LEX-005 | "See the comparison table" (FIBA·NBA·NCAA grid) | action | LexiconViews.swift:196,358 `LexiconCompareView` | all | compare groups | done (Mac) |
| LEX-006 | Entry page: definition, by-rulebook values, "This term means more than one thing" → disputed entry, Terms it mentions, Sources as links | screen | LexiconViews.swift:233 `lexicon.definition`, `lexicon.related` | all | | done (Mac) |
| LEX-007 | Source rows open URL | action | LexiconViews.swift:315 `LexiconSourceRow` | all | | done (Mac) |

## Film Study · Home

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| FLM-001 | Film Study home (intro line; main column + "Where your clips live" panel beside it ≥900 pt) | screen | Views/Hub/FilmStudyViews.swift:29 `FilmStudyScreen` | all | From Hub card, Mac sidebar place 10, deep link | done (Mac) |
| FLM-002 | Import film (videos from Photos; refs only, never copied) | action | FilmStudyViews.swift:114 `film.import` | all | | done (Mac) |
| FLM-003 | Mac: Import menu From Photos… / From Files… (files imported into Photos) | action | FilmStudyViews.swift:101 | Mac-catalyst | | done (Mac): Import Film ▸ From Photos / From Files |
| FLM-004 | Empty state with Import film | state | FilmStudyViews.swift:133 `film.import.empty` | all | | done (Mac) |
| FLM-005 | Films grid (FilmCard: frame, title, kind, length, cut count badges) → cutting screen | action | FilmStudyViews.swift:147,294 `film.card` | all | | done (Mac) |
| FLM-006 | Recently filed cuts list → film's cutting screen | action | FilmStudyViews.swift:158 `film.recent` | all | | done (Mac) |
| FLM-007 | Continue editing: reel cards → reel editor/watch | action | FilmStudyViews.swift:190,255 `reel.card` | all | | done (Mac) |
| FLM-008 | New reel | action | FilmStudyViews.swift:178 `reel.new` | all | | done (Mac) |
| FLM-009 | WHERE YOUR CLIPS LIVE panel: segmented Players · Athletes · Plays · Drills | setting | FilmStudyViews.swift:392 `film.places.tab` | all | @AppStorage `film.places.tab` | done (Mac) |
| FLM-010 | Players tab: studied players → StudyPlayerPage; Add a player | action | FilmStudyViews.swift:436,443 `film.places.player`, `study.new` | all | | done (Mac) |
| FLM-011 | Athletes / Plays / Drills tabs: rows with clip counts → profile / play page / drill page | action | FilmStudyViews.swift:462,477,493 | all | empty text per tab | done (Mac) |
| FLM-012 | Film tag chip (kind colour + label) | state | FilmStudyViews.swift:337 `FilmTagChip` | all | | done (Mac) |
| FLM-013 | Photos access prompt (thumbnails need access) | state | FilmStudyViews.swift (access) | all | | done (Mac) |

## Film Study · Cutting screen

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| FLM-020 | Cutting screen (film picture + panel) | screen | Views/Hub/FilmCutScreen.swift:19 `FilmCutScreen` | all | Also opened from reel ("Cut a clip here", re-trim) with reelId/startAt | done (Mac) |
| FLM-021 | "This film was removed" state | state | FilmCutScreen.swift:68 | all | | done (Mac) |
| FLM-022 | ⋯ Name and kind… → FilmDetailsSheet (title; kind game/player/practice/reference) | action | FilmCutScreen.swift:78,807 `film.more`, `film.details.*` | all | | done (Mac) |
| FLM-023 | ⋯ Remove from Film Study → confirm | action | FilmCutScreen.swift:81,97 | all | footage stays in Photos | done (Mac) |
| FLM-024 | Picture: tap / play-pause, mute toggle | action | FilmCutScreen.swift:177,211 `film.picture`, `film.play` | all | | done (Mac) |
| FLM-025 | Speed menu (⅛×…2×) | setting | FilmCutScreen.swift:223 `film.speed` | all | | done (Mac) |
| FLM-026 | −5 s / +5 s | action | FilmCutScreen.swift:208,222 `film.back5`, `film.forward5` | all | | done (Mac) |
| FLM-027 | Frame back / forward, hold to repeat | gesture | FilmCutScreen.swift:209,758 `RepeatStepButton` | all | | done (Mac) |
| FLM-028 | [ Mark in / Mark out ] | action | FilmCutScreen.swift:240,241 `film.markIn`, `film.markOut` | all | | done (Mac) |
| FLM-029 | Whole-film overview bar (blue = cuts, yellow = this clip); drag to seek | gesture | FilmCutScreen.swift:570 `film.overview` | all | | done (Mac) |
| FLM-030 | Zoomed filmstrip (10 frames) with yellow in/out handles to drag | gesture | FilmCutScreen.swift:620 `film.strip` | all | AVAssetImageGenerator | done (Mac) |
| FLM-031 | Keys: I mark in, O mark out, K play/pause, J −5 s, L +5 s, , / . frame step | shortcut | FilmCutScreen.swift:474–480 | iPad/Mac keyboard | | done (Mac) |
| FLM-032 | Clip form: In / Out time boxes, name, New clip | setting | FilmCutScreen.swift:257–282 `film.newClip`, `film.clip.name` | all | | done (Mac) |
| FLM-033 | File under: tag chips (tap ✕ to remove) + "+" → FilmTagPicker | action | FilmCutScreen.swift:287,296 `film.tag`, `film.tag.add` | all | | done (Mac) |
| FLM-034 | Result chips Make / Miss / TO / Foul (filter tag) | setting | FilmCutScreen.swift:315 `film.result.<raw>` | all | | done (Mac) |
| FLM-035 | Add clip / Save changes / Add to the reel | action | FilmCutScreen.swift:330 `film.clip.save` | all | Plays/drills/studied aspects get a LINKED clip; athletes get a COPY exported into Photos + vault | done (Mac) |
| FLM-036 | Delete clip | action | FilmCutScreen.swift:340 `film.clip.delete` | all | | done (Mac) |
| FLM-037 | Copy status per athlete: "Couldn't save to X's media · Retry" | action | FilmCutScreen.swift:362,371 | all | | done (Mac) |
| FLM-038 | Clips already cut list → load into form | action | FilmCutScreen.swift:386 `film.cut` | all | | done (Mac) |
| FLM-039 | File-under picker: kind segmented (Plays · Athletes · Drills · Players), search, toggle rows, starter aspects added on the spot, Done | screen | FilmCutScreen.swift:855 `FilmTagPicker` `film.picker.*` | all | also used by Send reel | done (Mac) |

## Film Study · Reel editor (regular width)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| FLM-050 | Reel screen router: editor in regular width, watch screen in compact | screen | Views/Hub/ReelEditor.swift:27 `ReelScreen` | all | | done (Mac): the editor in its own window (D13) |
| FLM-051 | Reel editor (picture, transport, right panel, timeline) | screen | ReelEditor.swift:42 `ReelEditorScreen` | regular-width | panel goes under the timeline below 1000 pt | done (Mac) |
| FLM-052 | "This reel was deleted" state | state | ReelEditor.swift:109 | all | | done (Mac) |
| FLM-053 | Undo / Redo (⌘Z / ⇧⌘Z), 50 steps | shortcut | ReelEditor.swift:169,173 | regular-width | | done (Mac) |
| FLM-054 | Films → Add clips sheet (cuts of every film; "Cut a new clip from this film…") | action | ReelEditor.swift:177,827 `reel.films`, `reel.add.cut`, `reel.add.cutNew` | regular-width | mixing films | done (Mac) |
| FLM-055 | Export → ReelExportSheet | export | ReelEditor.swift:179 `reel.export` | all | | done (Mac) |
| FLM-056 | Send reel… → ReelSendSheet | action | ReelEditor.swift:182 `reel.send` | all | | done (Mac) |
| FLM-057 | ⋯ Delete reel → confirm | action | ReelEditor.swift:185,134 `reel.more` | regular-width | films and clips stay | done (Mac) |
| FLM-058 | Picture with drawings, mute, empty "Add clips" | screen | ReelEditor.swift:197–265 `reel.picture`, `reel.addClips.empty` | regular-width | | done (Mac) |
| FLM-059 | Transport: frame steps, play/pause (Space), Split (⌘B), + Moment (K), Loop, Voice | action | ReelEditor.swift:287–328 `reel.play`, `reel.split`, `reel.moment`, `reel.loop`, `reel.voice` | regular-width | | done (Mac) |
| FLM-060 | Moment name alert ("At 0:07") | action | ReelEditor.swift:127 | all | | done (Mac) |
| FLM-061 | Reel panel: title field, counts, Add clips, moments list | screen | ReelEditor.swift:484,640 `reel.title`, `reel.addClips` | regular-width | | done (Mac) |
| FLM-062 | Clip panel: name, speed ⅛×…2×, Film sound toggle, filed-under tags, Split at playhead (⌘B), Freeze here (F), Add a moment (K), Re-trim in cutting screen, Move earlier/later, Delete clip (gap closes) | action | ReelEditor.swift:666 `reel.clip.*` | regular-width | | done (Mac) |
| FLM-063 | Moment panel: name, note, Save, Delete | action | ReelEditor.swift:785 | regular-width | | done (Mac) |
| FLM-064 | Timeline lanes Moments · Draw · Film · Voice; zoom −/+; ruler drag seeks | gesture | ReelEditor.swift:883 `reel.timeline` | regular-width | | done (Mac) |
| FLM-065 | Timeline: moment chip / freeze block / drawing bar (drag to move timing) / clip block select | gesture | ReelEditor.swift:984–1077 `reel.moment.chip`, `reel.freeze.block`, `reel.drawing.block`, `reel.clip.block` | regular-width | | done (Mac) |
| FLM-066 | Trim handles on selected clip (drag) | gesture | ReelEditor.swift:1098 `reel.trim.start`, `reel.trim.end` | regular-width | | done (Mac) |
| FLM-067 | Voice lane block | screen | ReelEditor.swift:1120 `reel.voice.block` | regular-width | | done (Mac) |
| FLM-068 | Microphone needed alert | state | ReelEditor.swift:152 | all | | done (Mac) |
| FLM-069 | Text drawing alert ("What it says") | action | ReelEditor.swift:139 | regular-width | | done (Mac) |

## Film Study · Mark-up and voice

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| FLM-080 | Tool strip floating over paused picture: select, pen, arrow, line, circle, spotlight, text, zoom; colour menu; Done | action | Views/Hub/ReelMarkup.swift:160 `reel.tool.<tool>`, `reel.tool.color`, `reel.tool.done` | regular-width | | done (Mac) |
| FLM-081 | Draw on the picture (drag); select and drag a mark | gesture | ReelMarkup.swift:220 `ReelDrawingInput` `reel.canvas` | regular-width | over a freeze = joins it; over moving film = timed 2 s | done (Mac) |
| FLM-082 | Freeze panel: hold length − / +, marks list reorder up/down, "Arrow draws itself on" toggle, Delete freeze | action | ReelMarkup.swift:299 `reel.freeze.hold`, `reel.freeze.drawing`, `reel.freeze.delete` | regular-width | | done (Mac) |
| FLM-083 | Drawing style: arrow meaning Cut/Pass/Dribble/Screen; text; colour swatches | setting | ReelMarkup.swift:394 `reel.drawing.arrow`, `reel.drawing.text` | regular-width | | done (Mac) |
| FLM-084 | Timed drawing panel: Start here / End here / Delete | action | ReelMarkup.swift:440 `reel.drawing.delete` | regular-width | | done (Mac) |
| FLM-085 | Voice-over recording from playhead (reel plays muted), ≤180 s | action | ReelEditor.swift:318,463 `ReelVoiceRecorder` | all | AAC mono; Mac needs audio-input entitlement | done (Mac) |
| FLM-086 | Voice panel: Record again / Delete voice-over | action | ReelMarkup.swift:495 `reel.voice.again`, `reel.voice.delete` | regular-width | | done (Mac) |

## Film Study · Watch (phone), send, export

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| FLM-090 | Reel watch screen: picture with drawings, scrub bar with moment ticks | screen | ReelEditor.swift:1179 `ReelWatchScreen` | phone | bare minimum by design | dropped |
| FLM-091 | Speed ¼ ½ 1×, play, frame steps, loop a clip | action | ReelEditor.swift:1222–1243 `reel.watch.play` | phone | | done (Mac) |
| FLM-092 | Cut a clip here (opens film's cutting screen at that film second) | action | ReelEditor.swift:1253 `reel.watch.cut` | phone | | done (Mac) |
| FLM-093 | + Moment (name alert); moment list rows seek | action | ReelEditor.swift:1261,1275 `reel.watch.moment` | phone | | done (Mac) |
| FLM-094 | Send reel… (toolbar) | action | ReelEditor.swift:1311 | phone | | done (Mac) |
| FLM-095 | Send sheet: destinations (Choose where… via FilmTagPicker, delete swipe), "Send to N" | action | Views/Hub/ReelSendViews.swift:15 `reel.send.choose`, `reel.send.go` | all | LINKED to studied aspect/play/drill (`sentTo`); COPY (16:9 export) into athlete's Photos + vault | done (Mac) |
| FLM-096 | Export sheet: aspect 16:9 / 9:16 / 1:1; Save to Photos (Hoopwise › Film Study); Share… | export | ReelSendViews.swift:137 `reel.export.aspect`, `reel.export.photos`, `reel.export.share` | all | Drawings burned in (CA layers), voice mixed; simulator exports plain | done (Mac) |
| FLM-097 | REELS card on a play / drill / studied aspect page → reel | action | ReelSendViews.swift:212 `reels.sent`, `reels.sent.row` | all | | done (Mac): reels listed on the studied aspect; plays and drills with the Plays / Drills pass |

## Film Study · Studied players (Player Study)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| STU-001 | Studied player page: header (portrait, name, detail, signature line / "Add what makes this player's game theirs") | screen | Views/Hub/PlayerStudyViews.swift:188 `StudyPlayerPage` `study.header`, `study.signature*` | all | | done (Mac) |
| STU-002 | "This player is no longer here" state | state | PlayerStudyViews.swift:205 | all | | done (Mac) |
| STU-003 | ⋯ Edit player / Delete player (confirm; footage stays in Photos) | action | PlayerStudyViews.swift:235–264 `study.player.more` | all | | done (Mac) |
| STU-004 | Aspect section: name, skill chip, ClipsCard (study clips), cues card, REELS card | screen | PlayerStudyViews.swift:384 `study.aspect` | all | | done (Mac) |
| STU-005 | Aspect ⋯: Name and skill…, Move up, Move down, Delete this aspect (confirm) | action | PlayerStudyViews.swift:411–433,253 `study.aspect.more` | all | | done (Mac) |
| STU-006 | Cues: edit in place (empty = removed), add a cue (Return adds, keeps line open) | action | PlayerStudyViews.swift:448,519 `study.cues`, `study.cue`, `study.cue.add` | all | | done (Mac) |
| STU-007 | Add aspect card: starter chips not yet present, "Other…" | action | PlayerStudyViews.swift:328,334 `study.aspect.suggestion`, `study.aspect.new`, `study.aspect.add` | all | starters: Jump shot, Footwork, Finishing, Handle, Passing, Playmaking, Off-ball movement, Defense, Pace & deception | done (Mac) |
| STU-008 | Player form (Add a Player / Edit): name, team/position, signature, portrait (PhotosPicker, remove), starter aspects ticks (new player) | screen | PlayerStudyViews.swift:557 `study.form.*` | all | portrait JPEG ≤480 px | done (Mac) |
| STU-009 | Aspect form: name + skill (eight skills or none) | screen | PlayerStudyViews.swift:724 `study.aspectForm.*` | all | | done (Mac) |
| STU-010 | PlayerStudyScreen (cards list) — DEAD: only the DEBUG gallery constructs it; Film Study's Players tab replaced it | screen | PlayerStudyViews.swift:89 | — | DEAD | n/a (Mac): dead iOS screen |

## Plays · Library

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PLY-001 | Plays library (title "Plays") | screen | Views/Plays/JournalPlaysScreen.swift:47 `JournalPlaysScreen` | all | 1 / 2 (≥680) / 3 (≥1080) / 4 (Mac ≥1500) columns | done (Mac): grid / list |
| PLY-002 | Filter dropdown "All plays 25 ⌄": All plays · OFFENSE (All offense + groups) · DEFENSE (All defense + groups) · Other, with counts | menu | JournalPlaysScreen.swift:192 `plays.filter`, `plays.filter.<key>` | all | pinned bar on iPhone/iPad, scrolls with page on Mac | done (Mac): toolbar menu with counts |
| PLY-003 | All view: Offense / Defense big titles (tap = that half) and group headers with descriptions (tap = that group) | action | JournalPlaysScreen.swift:263,303 `plays.side.header.*`, `plays.group.header.*` | all | groups: Transition, Set series, Triggers, Actions, Concepts, Motion, Against a zone, Dead ball · Man, Zone, Press · Other | done (Mac): side titles, group headers with blurbs |
| PLY-004 | Phone: group split under kind headers; columns: cards name their kind | state | JournalPlaysScreen.swift ~330 | all | | done (Mac): tiles name their kind where a shelf holds several |
| PLY-005 | Search plays (name, situation, concept) across library | action | JournalPlaysScreen.swift:126 | all | ContentUnavailableView.search | done (Mac) |
| PLY-006 | Play row/card (thumbnail of first step, name, contents: steps · wrinkles · variations, film mark + count when footage) → play page | action | JournalPlaysScreen.swift:409,628,672 `plays.row.<key>` | all | JournalPlayThumbnail | done (Mac): tile and row; hover plays the first step |
| PLY-007 | Row context menu: Move to (grouped kinds) | menu | JournalPlaysScreen.swift:419,430 | all | sets category, Undo | done (Mac): right-click Move to ▸, undo |
| PLY-008 | Row context menu: Delete play → confirm (undo toast a few seconds) | action | JournalPlaysScreen.swift:421,159 | all | JUndoToastView | done (Mac): confirm; ⌘Z restores |
| PLY-009 | ⋯ menu: Play drawing style (HoopWise / Classic) | setting | JournalPlaysScreen.swift:133 `PlayThemeMenu` | all | `plays.theme` | done (Mac): View Options and Play ▸ Drawing Style |
| PLY-010 | ⋯ menu: Add the starter plays again → result alert | action | JournalPlaysScreen.swift:136,166 | all | seven starters in app language | done (Mac) |
| PLY-011 | New play (toolbar) | action | JournalPlaysScreen.swift:144 `plays.new` | all | | done (Mac) |
| PLY-012 | File ▸ New Play menu command | shortcut | JournalPlaysScreen.swift:150 `.onMacMenu(.newPlay)` | Mac-catalyst | | done (Mac): File ▸ New Play… ⌃⌘P |
| PLY-013 | Empty group: New play (starts in that group) | action | JournalPlaysScreen.swift:479 `plays.group.empty.new` | all | | done (Mac): New Play starts in the group shown |
| PLY-014 | Empty library: Add the starter plays | state | JournalPlaysScreen.swift:520 | all | | done (Mac) |
| PLY-015 | Footnote "N plays placed by their name" | state | JournalPlaysScreen.swift:499 `plays.placedByName` | all | | done (Mac) |
| PLY-016 | Undo toast "Play deleted · Undo" | action | Views/Plays/JournalPlaysDesign.swift:244 `JUndoToastView` | all | | done (Mac): Edit ▸ Undo instead of a toast |
| PLY-020 | New play sheet: name, "What it does" kind picker (grouped, fills from name), court Half/Full, Cancel/Create | screen | Views/Plays/JournalPlayEditors.swift:6 `JournalNewPlaySheet`, `plays.kindPicker` | all | also from Coach board with a drawing | done (Mac) |
| PLY-021 | Play details sheet: name, kind, court (converts), when you run it, the idea, source, source URL | screen | JournalPlayEditors.swift:86 `JournalPlayDetailsSheet` | all | | done (Mac) |
| PLY-022 | Part sheet (new / rename wrinkle or variation): name, one-line notes | screen | JournalPlayEditors.swift:138 `JournalPlayPartSheet` | all | | done (Mac) |

## Plays · Play page

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PLY-030 | Play page: hero step player, game footage, reels sent, about, wrinkles, variations, source | screen | Views/Plays/JournalPlayScreen.swift:14 | all | also opened with teamId (faces/follow) | done (Mac): reels with Film |
| PLY-031 | Hero = step player (caption, Step N of M, court fitted to window, ‹ ▶ ›, step text); undrawn play = Draw hero → study screen editing first step | screen | JournalPlayScreen.swift:296–327 `plays.hero` | all | | done (Mac): undrawn play opens on its step (drawing with the editor) |
| PLY-032 | Hero context menu Rename | action | JournalPlayScreen.swift:287,328 | all | | done (Mac): part right-click Rename |
| PLY-033 | Toolbar: Legend (sheet) | action | JournalPlayScreen.swift:90 | all | JournalPlayLegendSheet | done (Mac): popover |
| PLY-034 | Toolbar: Draw this step (pencil) → step editor full-screen on that step | action | JournalPlayScreen.swift:93,123 | all | | done (Mac) |
| PLY-035 | ⋯ Edit details | action | JournalPlayScreen.swift:187 | all | | done (Mac): ⌘L |
| PLY-036 | ⋯ Play drawing style | setting | JournalPlayScreen.swift:190 | all | | done (Mac) |
| PLY-037 | ⋯ Advantage map toggle | setting | JournalPlayScreen.swift:192 `plays.advantageMap.menu` | all | `plays.advantageMap` device setting | done (Mac): View Options |
| PLY-038 | ⋯ Edit steps → step screen (add/move/delete) | action | JournalPlayScreen.swift:197 | all | | done (Mac) |
| PLY-039 | ⋯ Show this step on Home / Remove from Home | action | JournalPlayScreen.swift:203,207 `plays.pinStep` | all | `home.play.pinned` | done (Mac): Show This Step on Today |
| PLY-040 | ⋯ Export play sheet → PlaySheetShareSheet | export | JournalPlayScreen.swift:217 `plays.exportSheet` | all | | done (Mac): ⇧⌘E, Play ▸ Export Play Sheet… |
| PLY-041 | ⋯ Add a wrinkle / Add a variation | action | JournalPlayScreen.swift:223,226 | all | | done (Mac) |
| PLY-042 | ⋯ Delete play → confirm (undo toast) | action | JournalPlayScreen.swift:230,139 | all | | done (Mac) |
| PLY-043 | "When and the idea" summary card → details sheet | action | JournalPlayScreen.swift:349 | all | | done (Mac): facts beside the court |
| PLY-044 | Wrinkle / variation rows → study screen autoplaying | action | JournalPlayScreen.swift:379 `plays.part.<kind>.<i>` | all | | done (Mac): a part plays in place |
| PLY-045 | Part context menu: Rename, Move up, Move down, Delete (confirm) | menu | JournalPlayScreen.swift:396–409,144 | all | | done (Mac) |
| PLY-046 | GAME FOOTAGE card (ClipsCard owner .play) | screen | JournalPlayScreen.swift:68 | all | see CMP clips | done (Mac): ClipsList |
| PLY-047 | REELS card | screen | JournalPlayScreen.swift:72 | all | FLM-097 | done (Mac): Reels sent here (play) |
| PLY-048 | Team cast bar when opened from a team (see PLY-080) | screen | JournalPlayScreen.swift | all | | done (Mac) |
| PLY-049 | Records play opened (Home "Last studied") | state | JournalPlayScreen.swift | all | PlayActivity device-local | done (Mac) |

## Plays · Step screen (study)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PLY-050 | Step screen for a part (step player full page) | screen | Views/Plays/JournalPlayStudyScreen.swift:7 | all | | done (Mac): the steps strip on the play page |
| PLY-051 | Empty part: Add a step | state | JournalPlayStudyScreen.swift:50 | all | | done (Mac) |
| PLY-052 | Legend button; Edit (pencil) step → step editor | action | JournalPlayStudyScreen.swift:73,80 | all | | part (Mac): legend; drawing with the editor |
| PLY-053 | ⋯ Add a step after this one, Move step earlier/later, Rename part, Delete step (confirm, undo) | menu | JournalPlayStudyScreen.swift:114–133 | all | | done (Mac): strip right-click; caption / words in place |
| PLY-054 | Legend sheet (line kinds, end spot, key action; Classic drops End spot) | screen | JournalPlayStudyScreen.swift:188, JournalPlayCourt.swift:1083 `JournalPlayLegend` | all | | done (Mac) |

## Plays · Step player (viewer)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PLY-060 | Step player: caption, Step N of M, court, ‹ ▶ ›, step's text; swipe steps; VoiceOver adjustable | screen | Views/Plays/JournalPlayStepPlayer.swift:16 | all | Used by play page, step screen, drill drawings, team breakdown, home card; `init(drawing:)` for values | done (Mac): PlayPlayer |
| PLY-061 | Play / Pause playback (timeline in drawing order, defense simulated) | action | JournalPlayStepPlayer.swift:305 `plays.player.play` | all | | done (Mac): Space, ⌘↩ |
| PLY-062 | Previous / Next step | action | JournalPlayStepPlayer.swift ~303 | all | | done (Mac): ← →, ⌥⌘← → |
| PLY-063 | Scrub bar for the whole play (ticks per step; drag holds frame; ▶ resumes from hold) | gesture | Views/Plays/PlayScrubBar.swift:37 `plays.scrub` | all | VoiceOver adjustable ±5 % | done (Mac): shared PlayScrubBar |
| PLY-064 | Apple Pencil mark-up ink over each step (red pen, never saved); double-tap/squeeze = eraser | gesture | Views/Plays/PlayInkLayer.swift | iPad | PencilKit `.pencilOnly`; fingers still page | dropped |
| PLY-065 | Clear ink / Reset ink button | action | JournalPlayStepPlayer.swift:187 `plays.player.clearInk` | iPad | | n/a (Mac): Pencil ink is iPad; freehand drawing is the Coach Board on the Mac |
| PLY-066 | Scribble toggle: court shows formation; strokes read 2 s after rest → cut / pass / dribble / screen; replays batches; hint line | action | JournalPlayStepPlayer.swift:213 `plays.player.scribble` | iPad (not Mac) | JournalPlayScribble | dropped |
| PLY-067 | Advantage map heat overlay during playback | state | PlayBubbles env `playShowsAdvantage` | all | when `plays.advantageMap` on | done (Mac) |

## Plays · Team cast, play sheets, assigning people

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PLY-080 | Team cast bar: Numbers / Players on the court | setting | Views/Plays/TeamPlaySharing.swift:21 `teamPlay.marks` | all | device-local per team `team.play.people.<team>` | done (Mac) |
| PLY-081 | Cast bar Share button → play sheet share | action | TeamPlaySharing.swift:44 `teamPlay.share` | all | | done (Mac) |
| PLY-082 | Role chip follows a player (their lines orange, rest faint); "Everyone" chip | action | TeamPlaySharing.swift:128 | all | | done (Mac) |
| PLY-083 | Role with several players: menu "Who's on" | menu | TeamPlaySharing.swift:98 `teamPlay.follow.<n>` | all | `team.play.lineup.<team>.<play>` | done (Mac): Who's on at N (follow menu) |
| PLY-084 | Share Play sheet: live first-page preview | screen | TeamPlaySharing.swift:153 `PlaySheetShareSheet` `playSheet.preview` | all | | done (Mac): preview of the first page |
| PLY-085 | PLAYERS ON THE COURT: per number assign anyone (photo shows on courts); ✕ back to number | action | TeamPlaySharing.swift:366,392 `playSheet.assign.<n>`, `playSheet.assign.clear.<n>` | all | device-local `playSheet.assigned.<team-or-hub>.<play>` | done (Mac): Choose… per number, ✕ back to the number |
| PLY-086 | Person picker: By name / By class / By coach, search, "on N" marker, Back to the number | screen | Views/Plays/PlayPersonPicker.swift:35 `playPerson.*` | all | @AppStorage `playPerson.arrangement` | part (Mac): by name / by class, search, "on N"; by coach with Staff & Venues |
| PLY-087 | For: the team / one role's player / Sheets for everyone (one file per player note) | setting | TeamPlaySharing.swift:227 `playSheet.kind`, `playSheet.everyoneNote` | all | | done (Mac): sheets for everyone into a folder, one file each |
| PLY-088 | On the court Numbers / Players; Include photos toggle (consent count footer) | setting | TeamPlaySharing.swift:246,252 `playSheet.photos` | all | | done (Mac) |
| PLY-089 | Style HoopWise / Classic (starts on Classic) | setting | TeamPlaySharing.swift:269 `playSheet.style` | all | | done (Mac) |
| PLY-090 | Defenders Show / Hide (no default; actions disabled until answered) | setting | TeamPlaySharing.swift:283 `playSheet.defenders` | all | | done (Mac): nothing saves until answered |
| PLY-091 | PDF / Print / Image (long JPEG) | export | TeamPlaySharing.swift:414–428 `playSheet.sharePDF`, `playSheet.print`, `playSheet.shareImage` | all | Several sheets = one file each; Print = one job | done (Mac): Save PDF / Save Picture / Print / Share |
| PLY-092 | Play sheet document: A4 vector; logo, title, courts 2×2 with step numbers, words under; player sheet "Your job", legend; wrinkles flow onto same page | export | Views/Plays/PlaySheetDocument.swift | all | language = Exported PDFs | done (Mac): the shared document (Shared/Documents, D8) |

## Plays · Session plan plays & rules

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| PLY-100 | PLAYS & RULES card on a session's Plan (non-game) / CALLS on a game | screen | Views/Plays/SessionPlanPlays.swift:9 | all | private sessions show none | done (Mac) |
| PLY-101 | + menu: Add Plays / Add a Rule | menu | SessionPlanPlays.swift:161 `plan.plays.add.play`, `plan.plays.add.rule` | all | | done (Mac) |
| PLY-102 | Play row → play page sheet (Done) | action | SessionPlanPlays.swift:125 | all | | done (Mac): double-click → play sheet |
| PLY-103 | Play row ⋯: Move Up / Move Down / Remove from Plan | menu | SessionPlanPlays.swift:266 `plan.plays.row.<i>` | all | no move in Calls mode | done (Mac) |
| PLY-104 | Rule row remove | action | SessionPlanPlays.swift:216 `plan.rule.remove` | all | | done (Mac) |
| PLY-105 | Game calls: defense line, plays grouped by team playbook situations, "Other plays" | screen | SessionPlanPlays.swift ~60 `game.calls.defense` | all | | done (Mac): calls grouped by playbook situations |
| PLY-106 | Play picker: by category, search, multi-select, Done | screen | SessionPlanPlays.swift:318 `plan.plays.pick.*`, `plan.plays.done` | all | also used by team sections | done (Mac) |
| PLY-107 | Rule sheet: type a rule, common rules, library rule options (this age first) | screen | SessionPlanPlays.swift:419 `rule.field`, `rule.addTyped`, `rule.common`, `rule.library` | all | | done (Mac) |

## Plays · Step editor (plays, Coach board, drill drawings)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| EDT-001 | Step editor (full-screen cover) editing a part's steps as drafts; Done writes all; Cancel discards (asks if changed) | screen | Views/Plays/JournalStepEditor.swift:24 `JournalPlayStepEditor` | all | modes: play part (`step:court:`), drawing (`drawing:onSave:`), board (`board:`) | done (Mac): own window, changes kept as made (D9) |
| EDT-002 | Layouts: phone compact (tools grid + steps bar), regular-width board layout (rail + court + docks), Mac desktop layout (named palette + inspector) | screen | JournalStepEditor.swift:689 | phone / regular-width / Mac-catalyst | inspector "workspace" layout kept but not reached for plays | done (Mac): palette | court | inspector |
| EDT-003 | Cancel → "Discard your changes to these steps?" | action | JournalStepEditor.swift:780,810 | all | Esc deselects first | dropped (Mac): nothing to discard — Edit ▸ Undo (D9) |
| EDT-004 | Undo / Redo (⌘Z / ⇧⌘Z), per-step stacks | shortcut | JournalStepEditor.swift:786,792 | all | | done (Mac): the window's undo manager, one step a change |
| EDT-005 | Done (⌘↩ in regular width) | shortcut | JournalStepEditor.swift:800 | all | | dropped (Mac): no Done — kept as made (D9) |
| EDT-006 | Tools: Move(V) Cut(C) Dribble(D) Pass(P) Hand-off(F) Shot(H) Screen(S) Defender(X) Ball(B) Area(A) Erase(E); drill mode adds Player(O) Cone(K) | action | JournalStepEditor.swift:218,1435 `plays.editor.tool.<tool>` | all | single-letter keys (stand down while typing) | done (Mac): palette, single keys, Play ▸ Tools |
| EDT-007 | Tool rail hover shows name + keycap instantly | state | JournalStepEditor.swift:1460 | iPad pointer / Mac | | done (Mac): named rows with keycaps, hover, tooltips |
| EDT-008 | Draw a line from a player (cut/dribble/screen follow the stroke; pass/hand-off snap to receiver; shot to nearest rim) | gesture | JournalStepEditor.swift ~2350 `handle(_:size:)` | all | via CourtInputLayer (UIKit) | done (Mac) |
| EDT-009 | Ball rule: pass/dribble/shot/hand-off start only from a player holding a ball at that point | state | JournalStepEditor.swift `mayStart` | all | | done (Mac): self-test |
| EDT-010 | Dribble hand-off: hand-off tool drawn from far adds a dribble then the hand-off | gesture | JournalStepEditor.swift | all | | done (Mac) |
| EDT-011 | Line shape Straight / Curved switch (live shaping) | setting | JournalStepEditor.swift:850,2039 `plays.editor.lineShape` | all | @AppStorage `plays.lineShape` | done (Mac): palette under a line tool |
| EDT-012 | Move tool: drag player/defender/cone/area/line end/bend dot; on phone tap a line toggles its shape | gesture | JournalStepEditor.swift | all | | done (Mac): Move selects; the inspector changes the shape |
| EDT-013 | Arrow keys nudge selection on screen (⇧ = 0.5 m); ⌫ delete; Esc deselect | shortcut | Views/Plays/JournalEditorKeys.swift:63 | iPad keyboard / Mac | UIKit key catcher | done (Mac): onKeyPress on the court |
| EDT-014 | Selection inspector — player: Has a ball, Erase their lines, (drill) delete player | action | JournalStepEditor.swift:2054,2059 | regular-width | | done (Mac) |
| EDT-015 | Selection — defender: "The one to read", Delete | action | JournalStepEditor.swift:2091 | regular-width | | done (Mac) |
| EDT-016 | Selection — line: Kind picker, Straight/Curved, Key action toggle ("prints blue"), Delete | action | JournalStepEditor.swift:2110,2139 `plays.editor.highlight` | regular-width | | done (Mac) |
| EDT-017 | Selection — area: Covered by (offense n / defender / Nobody) | setting | JournalStepEditor.swift:2073 | regular-width | | done (Mac) |
| EDT-018 | Delete selection button (⌫) | action | JournalStepEditor.swift:2158 | all | | done (Mac) |
| EDT-019 | Area tool: draw a loop or tap a player for a ring; Move/nudge; Erase removes | gesture | JournalStepEditor.swift | all | stored per step | done (Mac) |
| EDT-020 | Defender cut (Cut tool from a hand-drawn defender, By hand only) | gesture | JournalStepEditor.swift | all | | done (Mac) |
| EDT-021 | This step: caption and words fields | setting | JournalStepEditor.swift:831,862 | all | | done (Mac): inspector |
| EDT-022 | Steps: phone steps bar ‹ "Step N of M ▾" › + Add a step; menu lists steps, Add after, Move earlier/later, Delete | menu | JournalStepEditor.swift:585–617 `plays.editor.steps`, `plays.editor.addStep` | phone | | done (Mac): play bar + strip right-click |
| EDT-023 | Steps filmstrip (104×74 thumbnails, number, caption; current ringed; dashed Add a step) + move menu + delete | action | JournalStepEditor.swift:997–1076 `plays.editor.step.<n>`, `plays.editor.deleteStep` | regular-width | | done (Mac) |
| EDT-024 | ⌘[ / ⌘] previous/next step | shortcut | JournalStepEditor.swift:1082 | iPad keyboard / Mac | | done (Mac): ⌥⌘← → (⌘[ ] is Go Back / Forward) |
| EDT-025 | Delete step → confirm (Cancel brings it back) | action | JournalStepEditor.swift:805 | all | never the last step | done (Mac): undoable instead of a confirm |
| EDT-026 | Board steps tile at rail's foot → popover (filmstrip, words, tool options, selection) | action | JournalStepEditor.swift:1098 `plays.editor.steps` | regular-width (not Mac) | | done (Mac): steps strip under the court |
| EDT-027 | Wrinkle / variation from here (branch menu) → name alert → editor switches to new part | action | JournalStepEditor.swift:441–466,814 `plays.editor.branch*` | all | plays only | done (Mac): inspector ▸ Wrinkle / Variation from Here… |
| EDT-028 | OFFENSE dock → popover of presets (5-Out, 4-Out 1-In, Horns, 1-4 High/Low, Box, 1-3-1, 4-Out, 3-Out 1-In, 3-Out, 2-Out 1-In, Top and wing, Wing and post, 1v1) | action | JournalStepEditor.swift:1732,1795 `plays.editor.offenseDock`, `plays.editor.preset.<id>` | regular-width | one undo step; Mac = inspector section | done (Mac): inspector ▸ Offense set |
| EDT-029 | DEFENSE dock → popover: mode None / By hand / Man / 2-3 / 3-2 (zones need five) + explanation | setting | JournalStepEditor.swift:1823,1912 `plays.editor.defenseDock`, `plays.editor.defense` | regular-width | phone: under Defender tool; Mac: inspector | done (Mac): inspector ▸ Defense |
| EDT-030 | Man coverage: On the ball (Contain/No middle…), One pass away (Gap/Deny), Ball screens (Switch/Drop/Hedge/Trap/Chase), Help and rotate toggle | setting | JournalStepEditor.swift:1587,1699 `plays.editor.defense.onBall/offBall/screens/help` | all | | done (Mac) |
| EDT-031 | Through screens (Fights through / Average / Gets caught) | setting | JournalStepEditor.swift `plays.editor.defense.screenFight` | all | zones too | done (Mac) |
| EDT-032 | Situation (Auto / Live ball / Inbound) and Inbounder's defender (Pressure the pass / Protect the rim) | setting | JournalStepEditor.swift `plays.editor.defense.situation/inbounder` | all | | done (Mac) |
| EDT-033 | Defense colour (default X + 7 colours) | setting | JournalStepEditor.swift:1989,2001 `plays.editor.defense.color.*` | all | | done (Mac) |
| EDT-034 | Advantage map toggle (READ THE FLOOR / top bar) | setting | JournalStepEditor.swift:1268 `board.advantageMap` | all | `plays.advantageMap` | done (Mac) |
| EDT-035 | Scrub bar in editor (shows step at that moment; court takes no input until tap/edit) | gesture | JournalStepEditor.swift:2725 | all | | done (Mac) |
| EDT-036 | Board transport bar: Scribble (iPad), ‹, ▶/❚❚ (plays in place), ›, + add step | action | JournalStepEditor.swift:1156–1196 `board.scribble`, `board.previous`, `board.play`, `board.next`, `board.addStep` | regular-width | | part (Mac): ‹ ▶ › + (Scribble dropped, iPad only) |
| EDT-037 | Board top controls: Court Half/Full menu | action | JournalStepEditor.swift:1240 `board.court` | all | board + drill drawings | done (Mac): Board ▸ Court |
| EDT-038 | Play drawing style menu | setting | JournalStepEditor.swift:1257 | all | | done (Mac): inspector, Play ▸ Drawing Style |
| EDT-039 | Lanes toggle (four dashed lines, all steps) | setting | JournalStepEditor.swift:1258 `board.lanes` | all | | done (Mac): inspector, Play ▸ Lanes |
| EDT-040 | Annotate menu: Annotate toggle, Keep annotations, Clear this step's annotations | menu | JournalStepEditor.swift:1275–1299 `board.annotate`, `board.keepAnnotations`, `board.annotations` | all | @AppStorage `plays.keepAnnotations` | done (Mac): palette ▸ Annotate, Keep annotations, Clear this step's annotations |
| EDT-041 | Annotation palette: Pen / Highlighter, 5 colours each, Done; ink canvas | action | JournalStepEditor.swift:1353–1392 `board.annotate.*`, `board.inkCanvas` | all | `plays.annotate.pen/penColor/highlighterColor` | done (Mac): Pen / Highlighter, five colours each; ink is PKDrawing data (D6) |
| EDT-042 | Clear (board) | action | JournalStepEditor.swift:1301 `board.clear` | all | | done (Mac) |
| EDT-043 | Save ▾ Save as Play / Save as Drill (board only) | menu | JournalStepEditor.swift:1308 `board.save*` | all | | done (Mac): Board section and File menu |
| EDT-044 | Phone: board controls folded into "More" menu at top left | menu | JournalStepEditor.swift:769 `board.more` | phone | | dropped |
| EDT-045 | Apple Pencil: Pencil draws, finger moves toggle (section appears once a Pencil is seen) | setting | JournalStepEditor.swift:1545 `plays.editor.pencilDraws` | iPad | @AppStorage `plays.pencilDraws` | dropped |
| EDT-046 | Pencil hover ring on what a stroke would use | state | JournalStepEditor.swift:2407 | iPad (Pencil hover) / Mac pointer | | done (Mac): pointer hover ring |
| EDT-047 | Pencil double-tap / squeeze: eraser toggle, previous tool, or tool palette at tip | gesture | Views/Plays/CourtInputLayer.swift:85, JournalStepEditor.swift:2436 | iPad | not Catalyst | dropped |
| EDT-048 | Two-finger tap = undo, three-finger tap = redo | gesture | CourtInputLayer.swift:67,74 | iPad/phone | | dropped |
| EDT-049 | Mac desktop editor: named tool palette (LINES / ON THE COURT, tooltips), named control strip (Court, Style, Lanes, Annotate, Clear, Save), play bar, 320 pt inspector (Steps, This step, selection, tool, Offense sets, Defense) | screen | JournalStepEditor.swift:2822+ (`isMacLayout`), 2929, 3040 | Mac-catalyst | icon rail below 1100 pt | done (Mac): native editor window |
| EDT-050 | JournalPlayPartEditor (host that swaps to a new part after branching) | screen | JournalStepEditor.swift:2822 | all | | done (Mac): the window turns to the new part; Part picker |
| EDT-051 | Tool icons drawn (EditorToolGlyph) | state | Views/Plays/EditorToolGlyph.swift | all | | done (Mac): glyphs moved to Shared |
| EDT-052 | Court drawing engine: themes HoopWise / Classic, upright full court, bubbles/faces, follow focus, hidden defense, advantage map | state | Views/Plays/JournalPlayCourt.swift, Views/Plays/PlayBubbles.swift | all | rebuild target | done (Mac): renderer moved to Shared |

## Drills · Library (page and plan picker)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| DRL-001 | Drills library page ("Drills"; opens on every drill) | screen | Views/Drills/DrillsLibraryView.swift:11 `DrillsLibraryView` | all | From Hub card; Mac uses MacDrillsBrowser | done (Mac): filter column | list | drill |
| DRL-002 | Same view as plan picker `DrillsLibraryView(pick:)` "Add to Warm-up / Skills": add button per row (green check once in section; second tap removes one added this visit), Done · N added | action | DrillsLibraryView.swift:269–282 `drillPicker.add` | all | starts on class age and section's block; own keys `planPicker.age/.skill/.sort` | done (Mac) |
| DRL-003 | Search all drills (every word in name, Chinese name, how it runs, instructions); filters step aside; results grouped Personal, then by age, then rule options | action | DrillsLibraryView.swift:827 | all | ContentUnavailableView.search | done (Mac) |
| DRL-004 | Return in search → "Claude suggests" section (≤6 picks with why) or on-device "Closest drills" fallback | action | DrillsLibraryView.swift:830,908 `library.suggestion` | all (Claude needs key — set only on Mac) | | done (Mac): Return asks Claude, else on-device |
| DRL-005 | Skill chips: All skills + eight octagon skills (keeps drills scoring ≥2, ●●○ dots) | setting | DrillsLibraryView.swift:596,601 `library.skill.*` | all | @AppStorage skill choice | done (Mac): skill rows with ●●○ |
| DRL-006 | Removable filter pills (menu + ✕): Age, Block, Type (with counts, Rule options), Source (All/Library/Personal), Sort (Suggested/Name/Age/Duration); Clear all | setting | DrillsLibraryView.swift:614–684 `library.filter.clear` | all | `library.ageFilter` etc. | done (Mac): pickers; Clear all filters |
| DRL-007 | Mac ≥1000 pt: filters as a 240 pt side panel (skill rows, labelled menus, Clear all filters) | setting | DrillsLibraryView.swift:484–542 `library.panel*` | Mac-catalyst | env `macDrillFilterPanel` | done (Mac): column from 980 pt, toolbar menu below |
| DRL-008 | No results for filters: Clear filters | state | DrillsLibraryView.swift:704 | all | | done (Mac) |
| DRL-009 | MEDIA DRILLS section (first clip, name, N clips) + New media drill | action | DrillsLibraryView.swift:416,419 `library.media`, `library.media.new` | all | New only on library page | done (Mac): Show ▸ Media drills, + ▸ New Media Drill |
| DRL-010 | Tracked shooting section (nine built-in tracked drills) | screen | DrillsLibraryView.swift:330 `library.tracked` | all | filtered by skill | done (Mac): Show ▸ Tracked |
| DRL-011 | Guide checks section | screen | DrillsLibraryView.swift:356 `library.guideCheck` | all | | done (Mac): Show ▸ Guide checks |
| DRL-012 | My tracked drills section | screen | DrillsLibraryView.swift:384 `library.myTracked` | all | | done (Mac): Show ▸ Tracked |
| DRL-013 | Series · N row → DrillSeriesListView | action | DrillsLibraryView.swift:440 `library.series` | all | not in pick mode | done (Mac): toolbar Series |
| DRL-014 | Drill row (thumbnail, name, age · block · type, skill dots, preference mark, badges) → drill page | action | DrillsLibraryView.swift:1070,1313 `library.row` | all | | done (Mac) |
| DRL-015 | Leading swipe: Favourite | gesture | DrillsLibraryView.swift:228,775,1015 | all | | done (Mac): right-click / heart in the toolbar |
| DRL-016 | Rule option row → LibraryRuleSheet (how it runs; Done) | action | DrillsLibraryView.swift:252,1144 `library.rule` | all | | done (Mac): rule options → sheet |
| DRL-017 | ⓘ Age guidance sheet + "Include earlier ages" toggle | setting | DrillsLibraryView.swift:865,1233 `library.info`, `library.includeEarlier` | all | @AppStorage `library.includeEarlier`; note row with Turn off `library.earlierNote` | done (Mac): age guidance + Include earlier ages |
| DRL-018 | + Add Drill → AddEditDrillSheet (AddDrillView) | action | DrillsLibraryView.swift:871 | all | hidden in pick mode | done (Mac) |
| DRL-019 | File ▸ New Drill (⇧⌘D) menu command | shortcut | DrillsLibraryView.swift:823 | Mac-catalyst | | done (Mac): File ▸ New Drill… ⇧⌘D |
| DRL-020 | Mac row selects into detail pane instead of pushing | action | DrillsLibraryView.swift:287 | Mac-catalyst | env `macDrillSelect` | done (Mac) |

## Drills · Drill page

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| DRL-030 | Drill page hero: block colour card over court, "U10 · ROUTINE"/"PERSONAL DRILL", name, Chinese name, pills (type, minutes, players; personal: difficulty, visibility) | screen | DrillsLibraryView.swift:1384 `DrillDetailView` `drill.hero` | all | | done (Mac) |
| DRL-031 | Toolbar: Edit | action | DrillsLibraryView.swift:1635 | all | AddDrillView(editing:) | done (Mac): ⌘L |
| DRL-032 | Toolbar: Favourite heart | action | DrillsLibraryView.swift:1643 | all | | done (Mac) |
| DRL-033 | Toolbar: Add to session (from plan picker; check when in, tap again removes) | action | DrillsLibraryView.swift:1654 `drill.addToSession` | all | env `drillSessionPick` | done (Mac): Add to Plan in Quick Look |
| DRL-034 | Media drill: "MEDIA DRILL" over name, ClipsCard first | screen | DrillsLibraryView.swift ~1515 | all | | done (Mac) |
| DRL-035 | REELS card | screen | DrillsLibraryView.swift:1543 | all | | done (Mac): Reels sent here (drill) |
| DRL-036 | Library diagram card (bundled diagram until coach draws one) | screen | Views/Drills/DrillDrawingMedia.swift:319 `drill.libraryDiagram` | all | | done (Mac) |
| DRL-037 | Visuals: + Add (draw) / Reorder (≥2 visuals) glass capsules | action | DrillsLibraryView.swift:1775,1788 `drill.visual.add`, `drill.visual.reorder`, empty `drill.addVisual` | all | | done (Mac): Add Drawing opens the editor window |
| DRL-038 | Drawing cards: player per drawing (caption, Step N of M, ‹ ▶ ›), Edit, ⋯ Rename / Delete (confirm) | action | DrillDrawingMedia.swift:114 `drill.drawing.edit`, `drill.drawing.more` | all | | done (Mac): player, Edit Drawing…, Delete Drawing |
| DRL-039 | Several drawings: side by side ≥900 pt, else segmented/menu switch | setting | DrillDrawingMedia.swift:193 `drill.drawings.sideBySide`, `drill.drawings.switch` | all | | done (Mac): a switch between drawings |
| DRL-040 | Photo/video carousel (thumb → viewer; context menu Open / Edit diagram / Delete) | action | Views/Drills/DrillMediaCarousel.swift:125 `drill.visual` | all | legacy media | done (Mac): thumbnails, open, delete |
| DRL-041 | Media viewer full screen: pages, zoomable image (pinch, drag, double-tap), video, YouTube embed, close | screen | Views/Drills/DrillMediaViewer.swift:13 | all | photos/videos only | done (Mac): image / video / link viewer |
| DRL-042 | Manage Visuals sheet: reorder (onMove), delete, caption edit | screen | Views/Drills/DrillMediaEditorList.swift:13 `DrillMediaEditorSheet` | all | | done (Mac): Manage Visuals (reorder, rename, delete) |
| DRL-043 | Legacy PencilKit court diagram editor (Clear / Save / Cancel) | screen | Views/Drills/CourtDiagramEditor.swift:17 | all | only for old .pkdrawing visuals | n/a (Mac): legacy PencilKit editor; the Mac draws in the drill drawing window |
| DRL-044 | Drill drawing editor = step editor (board layout) titled "Drill drawing", Court + Clear (confirm), Cancel/Done; Player and Cone tools | screen | Views/Drills/DrillDrawingEditor.swift:11 | all | | done (Mac): its own window, the shared editor in drill mode |
| DRL-045 | Drawing popup from a session plan (DrillDrawingSheet: name, player, Done) | screen | DrillDrawingMedia.swift:274 | all | | done (Mac): drawing in the plan’s Quick Look |
| DRL-046 | Source line (linked), unverifiable flag, "Chinese not yet reviewed" | state | DrillsLibraryView.swift:1190 `drill.source.unverifiable`, `drill.zh.unreviewed` | all | | done (Mac) |
| DRL-047 | Description: inline edit (tap to add/edit, Save) | action | DrillsLibraryView.swift:2102–2155 | all | | done (Mac): double-click to edit |
| DRL-048 | Series card: "Series · Level N of M", Previous / Next level → drill; series → series page | action | Views/Drills/DrillSeriesViews.swift:244 `drill.seriesCard` | all | | done (Mac) |
| DRL-049 | WHAT IT DEVELOPS octagon card (main axes, Also, source) + Adjust sheet (8 rows None·Touched·Worked·Main; Save; Go back to Claude's rating) | action | Views/Components/AttributeOctagon.swift:200,260 `drill.attributes`, `drill.attributes.adjust`, `drill.attributes.save` | all | | done (Mac): OctagonChart + Adjust… |
| DRL-050 | "In my plans" preference: Use more · Normal · Use less · Never + reason chips (Too easy, Too hard, Boring, No one at that stage) | setting | Views/Drills/DrillPreferenceViews.swift:6 `drill.preference`, `drill.preference.<reason>` | all | stored in tags | done (Mac) |
| DRL-051 | Tracked card (kind, measure, zones, main/some skills) | screen | DrillsLibraryView.swift:3315 `drill.tracking` | all | | done (Mac) |
| DRL-052 | Steps: inline edit (pencil, per-step fields, remove, add with Return, Done) | action | DrillsLibraryView.swift:2184–2246 | all | | done (Mac) |
| DRL-053 | Key points: inline edit (same pattern) | action | DrillsLibraryView.swift:2293–2355 | all | | done (Mac) |
| DRL-054 | Tags (skill-rating tags hidden) + inline add suggestions | action | DrillsLibraryView.swift:2548 | all | | done (Mac): read; tags added in the form later |
| DRL-055 | Equipment and variations sections | screen | DrillsLibraryView.swift ~1600 | all | when present | done (Mac) |
| DRL-056 | Quick-note drill: info chips + completion count; Delete Drill (alert) | action | DrillsLibraryView.swift:2017,1706 | all | coach's own drills deletable only as quick notes on iPhone | done (Mac): Delete for the coach's own drills |

## Drills · New / Edit drill form

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| DRL-070 | New Drill / Edit Drill form (Cancel / Create or Save onto a copy) | screen | DrillsLibraryView.swift:2647 `AddDrillView`; wrapper `AddEditDrillSheet`:3365 | all | also from Coach board with a drawing | done (Mac) |
| DRL-071 | Basic info: name, category, difficulty, duration stepper 1–60, min players 1–20 | setting | DrillsLibraryView.swift:2716–2731 | all | | done (Mac) |
| DRL-072 | Description; Return asks Claude to write steps, key points, skills, tracking (spinner beside Description) | action | DrillsLibraryView.swift:2735–2749 `newDrill.description`, `newDrill.writing` | all (needs key; Mac) | fills only blank lists | done (Mac): Return asks Claude (only fills blanks) |
| DRL-073 | WHAT IT DEVELOPS: octagon + 8 skill rows None/Touched/Worked/Main | setting | DrillsLibraryView.swift:3202 `newDrill.skills.octagon`, `newDrill.skill.<axis>` | all | | done (Mac) |
| DRL-074 | Instructions steps list + Add Step; Key points + Add Point | setting | DrillsLibraryView.swift:2756–2769 | all | | done (Mac) |
| DRL-075 | Tracking: Track results toggle, "Claude suggests tracking — Use", kind chips (shooting, finishing, ball handling, passing, conditioning, defense, other) | setting | DrillsLibraryView.swift:2827–2874 `newDrill.track*` | all | | done (Mac) |
| DRL-076 | Tracking: measure picker, amount stepper 1–500, what is counted, unit, better is higher/lower, course, zones on shot map (Clear), main/some skill cycle, spots list (add/remove) | setting | DrillsLibraryView.swift:2881–3085 `newDrill.track.*` | all | ShotZonePicker | done (Mac) |
| DRL-077 | Series: Add to a series picker / New series name | setting | DrillsLibraryView.swift:3101,3111 `newDrill.series`, `newDrill.seriesName` | all | | done (Mac) |
| DRL-078 | Visual: Draw on the court (drill drawing editor), Edit / Remove (new drills only) | action | DrillsLibraryView.swift:3137–3159 `newDrill.draw` | all | saved as first visual | done (Mac) |

## Drills · Series and media drills

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| DRL-090 | Series list (rows) + New Series (name alert) | screen | Views/Drills/DrillSeriesViews.swift:9 `series.row`, `series.new` | all | "No series yet" state | done (Mac) |
| DRL-091 | Series page: name, summary, Plans into Warm-up/Skills, numbered levels → drill | screen | DrillSeriesViews.swift:79 `series.name`, `series.level` | all | | done (Mac) |
| DRL-092 | Reorder (EditButton/onMove) and swipe delete levels | gesture | DrillSeriesViews.swift:131,132,157 | all | | done (Mac): move up / down, remove |
| DRL-093 | Add a level → library picker | action | DrillSeriesViews.swift:133,163 `series.addLevel` | all | | done (Mac) |
| DRL-094 | Delete Series → confirm (drills kept) | action | DrillSeriesViews.swift:146,183 | all | | done (Mac) |
| DRL-095 | Library series (read-only) page | screen | DrillSeriesViews.swift ~200 `series.library` | all | | done (Mac) |
| DRL-096 | New Media Drill form: name, description, clips from Photos (remove), Allow Photos, diagram (Draw/Edit/Remove), Create | screen | Views/Drills/MediaDrillViews.swift:13 `mediaDrill.*` | all | also "Save as a media drill…" from a clip | done (Mac): name and summary; clips on its page |
| DRL-097 | Plan row "N clips" line with thumbnails → clip viewer (read-only) | action | MediaDrillViews.swift:204 `plan.media`, `plan.media.clip` | all | | done (Mac): media drill clips line |

## Guide · Age categories and Guide pages (read-only curriculum)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| GDE-001 | Guide home = age category list (cards with each level's span drawn; grid ≥380 pt on Mac) | screen | Views/Guide/AgeCategoryGuideViews.swift:215 `AgeCategoriesScreen` `ages.screen`, `ages.row` | all | From Hub "Guide", Mac sidebar | done (Mac) |
| GDE-002 | Add Age Category → AddEditCategoryView | action | AgeCategoryGuideViews.swift:244 `ages.add` | all | | done (Mac) |
| GDE-003 | Age category editor: name, short name, min/max age steppers, ball size, rim height, mascot name, custom icon image (pick/remove), colour swatches (eight age colours + spares, taken ones labelled), active, Delete Category | screen | Views/Hub/OrganizationView.swift:1183 `AddEditCategoryView` | all | device-local (UserDefaults `age_categories_data`); English labels | done (Mac) |
| GDE-004 | Age category page: header, Edit; "Which level fits your group?" C·B·A cards on 8-stage bar; how a season runs; what a session looks like; age rules; skill map; your classes | screen | AgeCategoryGuideViews.swift:320 `AgeCategoryScreen` `ageCategory.edit`, `ageCategory.screen` | all | two columns on Mac ≥1000 pt | done (Mac) |
| GDE-005 | Level card → pathway page; "Not written yet" when none; Draft badge | action | AgeCategoryGuideViews.swift:447 `ageCategory.track.<t>` | all | GuideDraftBadge `guide.draft` | done (Mac) |
| GDE-006 | Skill map link → rung map | action | AgeCategoryGuideViews.swift:513 `ageCategory.rungMap` | all | | done (Mac) |
| GDE-007 | Pathway page: summary + phases as numbered timeline → phase page | screen | AgeCategoryGuideViews.swift:555 `guidePathway.phase.<n>` | all | | done (Mac) |
| GDE-008 | Phase page: one session's three blocks in plain words (targets, routine, game), end checks | screen | AgeCategoryGuideViews.swift:658 `guidePhase.screen` | all | | done (Mac) |
| GDE-009 | Phase sheet (printable) from phase page | export | AgeCategoryGuideViews.swift:678 `guidePhase.sheet` | all | no class | done (Mac) |
| GDE-010 | Skill map (tiles per stage) → skill page | screen | AgeCategoryGuideViews.swift:810 `guideRungMap.screen` | all | | done (Mac) |
| GDE-011 | Skill (rung) page: what the player learns, closed tactics, drill ladder numbered (→ drill), the game, other tagged items, empty places, sources last | screen | AgeCategoryGuideViews.swift:899 `guideRung.screen`, `guideRung.item` | all | | done (Mac) |

## Guide · Class and session cards

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| GDE-020 | Class page Guide card: not following → "Follow the Guide" | action | Views/Guide/GuideViews.swift:31,76 `program.guide`, `guide.follow` | all | group classes only | done (Mac) |
| GDE-021 | "How this works" fold toggle | setting | GuideViews.swift:57 `guide.how` | all | @AppStorage `guide.card.explains` | done (Mac) |
| GDE-022 | Following: pathway, phase, n of 20 held, team skills (your ratings, GuideStandingBar) | screen | GuideViews.swift:173,221 `guide.pathway`, `guide.teamSkills` | all | | done (Mac) |
| GDE-023 | Drill ladders: step N of M, tick track, Now/Next; Back / "Group has it · Next" | action | GuideViews.swift:243–262 `guide.series.*` | all | moveGuideSeries | done (Mac) |
| GDE-024 | Phase sheet button | export | GuideViews.swift:223 `guide.phaseSheet` | all | | done (Mac) |
| GDE-025 | ⋯ Change pathway or phase; Fill upcoming sessions again; Match the phases to the Guide (confirm); Stop following (confirm) | menu | GuideViews.swift:140–161,106,114 `guide.menu`, `guide.alignPhases*` | all | | done (Mac) |
| GDE-026 | Result message line | state | GuideViews.swift:85 `guide.message` | all | | done (Mac) |
| GDE-027 | Follow sheet: age group, track C/B/A (suggested), phase, "Replace the N plans already there" toggle, Follow | screen | GuideViews.swift:292 `guide.track`, `guide.replace`, `guide.follow.confirm` | all | | done (Mac) |
| GDE-028 | Session Guide bar: "Following the Guide · U8 B · Phase 3 · Session 1 of 20", Session sheet, blocks explained, changed note, empty places | screen | GuideViews.swift:444 `session.guide`, `guide.session.title`, `guide.sessionSheet`, `guide.empty` | all | | done (Mac) |
| GDE-029 | Phase checks: Add the phase checks / Remove; test-week calendar note; check rows | action | GuideViews.swift:538–578 `guide.checks*` | all | | done (Mac) |
| GDE-030 | Coach rating row ("n of N rated") → Rate | action | GuideViews.swift:603,607 `guide.rating.open` | all | | done (Mac) |
| GDE-031 | Coach rating sheet: one row per child, skills side by side, Not yet / Sometimes / Most of the time (tap again clears), what it's for, standing per skill | screen | GuideViews.swift:630 `guide.rating.row`, `guide.rating.<value>`, `guide.rating.done` | all | | done (Mac) |
| GDE-032 | Group standing bar (READY marker) | state | GuideViews.swift:790 `guide.standing` | all | | done (Mac) |
| GDE-033 | Athlete profile Guide ratings section (latest word, date, last six dots) | screen | GuideViews.swift:840 `athlete.guideRatings` | all | | done (Mac): athlete card Guide ratings section |
| GDE-040 | Guide sheet share: preview, PDF, Print | export | Views/Guide/GuideSheets.swift:555 `guideSheet.pdf`, `guideSheet.print` | all | A4 vector, English with Chinese under | done (Mac) |
| GDE-041 | Phase sheet document (purpose, format, Goal/Items/Details rows, checks) | export | GuideSheets.swift:355,627 | all | | done (Mac) |
| GDE-042 | Session sheet document (overview + one page per activity: how it runs, steps/points EN/中文, harder versions, diagram) | export | GuideSheets.swift:426,471,649 | all | | done (Mac) |

## Components · Player card

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-001 | Player card FRONT (cream stock, CAPS name over court header w/ radial gradient from photo bg, photo, age diamond, school grade, month pill, corner month number, six stats PPG APG RPG / STL BLK GAMES; private client: 3PT 2PT FT / FG% SHOTS SESSIONS) | screen | Views/Components/AthleteCardViews.swift:77 `AthleteCardFront` | all | square, no frame; language = Player card area | done (Mac) |
| CMP-002 | Player card BACK (month, name, skill octagon athlete vs class average ring, legend, THIS MONTH line, STRENGTHS ruled table, coach's line, academy + logo) | screen | AthleteCardViews.swift:343 `AthleteCardBack` | all | private client: shot chart hero + 3PT/2PT/FT trend `AthleteCardShooting`:606 | done (Mac) |
| CMP-003 | Card flip (tap to flip) in profile and Quick Peep | gesture | AthleteCardViews.swift:729 `athleteCard.flip` | all | | done (Mac): the Mac shows both sides side by side (no flip) |
| CMP-004 | Card share sheet: spread preview, month picker (last month / this month), photo background (Keep level colour · 8 petals), "A word from the coach" (not stored) | screen | Views/Components/AthleteCardShareSheet.swift:97 `athleteCard.preview`, `cardPrint.month`, `cardBackdrop.*`, `athleteCard.coachLine` | all | from profile `athlete.shareCard` (not Mac) and peep `peep.shareCard` | done (Mac) |
| CMP-005 | Share image (PNG spread for WeChat) | export | AthleteCardShareSheet.swift:144 `athleteCard.shareImage` | all | | done (Mac) |
| CMP-006 | A4 print sheet (PDF) for one athlete | export | AthleteCardShareSheet.swift:151 `athleteCard.print` | all | | done (Mac) |
| CMP-007 | Printing settings & print-shop notes sheet | action | AthleteCardShareSheet.swift:161,502 `athleteCard.printOptions` | all | | done (Mac) |
| CMP-008 | Print options: Flip short/long edge, Cut guide dashed/marks, Lighten off/a little/lighter, Copy instructions | setting | AthleteCardShareSheet.swift:354 `cardPrint.flip`, `cardPrint.cutGuide`, `cardPrint.lighten`, `cardPrint.copy`, `cardPrint.instructions` | all | UserDefaults `cards.print.flip/.lighten/.cutGuide` | done (Mac) |
| CMP-009 | Move the backs: X/Y ± 0.5 mm to ±5, Reset | setting | AthleteCardShareSheet.swift:437 `cardPrint.shift.*` | all | `cards.print.backShiftX/Y` | done (Mac) |
| CMP-010 | Class print setup sheet (session ⋯ / class ⋯ Print Player Cards (A4)): month, who, photo background, print options; Print N | screen | AthleteCardShareSheet.swift:524 `CardBackdropSheet` `cardBackdrop.print` | all | | done (Mac) |
| CMP-011 | Who gets a card: only athletes who (played a game / came in the card's month / have a photo / evaluated) with counts | setting | AthleteCardShareSheet.swift:590 `cardPrint.only.<c>` | all | `cards.print.only` | done (Mac) |
| CMP-012 | Choose by name (folded): ticks with photo faces, dimmed reason, Tick all / Untick all | action | AthleteCardShareSheet.swift:656–691 `cardPrint.names*`, `cardPrint.athlete` | all | | done (Mac) |
| CMP-013 | Copies of each card 1–4 | setting | AthleteCardShareSheet.swift:701–707 `cardPrint.copies*` | all | | done (Mac) |
| CMP-014 | Summary "9 of 11 athletes · 18 cards · 3 sheets of A4" | state | AthleteCardShareSheet.swift:636 `cardPrint.summary` | all | | done (Mac) |
| CMP-015 | A4 card sheet PDF: 8 cards edge to edge, second row head down, bleed, dashed cut lines, crosses, 50 mm rule, grey/colour patches | export | AthleteCardViews.swift `AthleteCardRenderer` ~840–1150 | all | | done (Mac) |
| CMP-016 | "Couldn't make the card" alert | state | AthleteCardShareSheet.swift:189 | all | | done (Mac) |

## Components · Progress report

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-020 | Progress report sheet: period (1 month · 3 months · This term · All time), live preview | screen | Views/Components/ProgressReportViews.swift:258 `report.period`, `report.preview` | all | from profile `athlete.report` and peep `peep.report` (not Mac) | done (Mac) |
| CMP-021 | Focus skill chips override for this report | setting | ProgressReportViews.swift:324 `report.focus.<axis>` | all | | done (Mac) |
| CMP-022 | Words for parents (not saved) | setting | ProgressReportViews.swift:338 `report.words` | all | | done (Mac) |
| CMP-023 | PDF / Image / Print (logs "Report sent" contact once) | export | ProgressReportViews.swift ~354 `report.pdf`, `report.image`, `report.print` | all | A4 page: photo, attendance, games, player of session, skills then→now, worked on, tracked results, next, coach words | done (Mac) |

## Components · Quick Peep

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-030 | Quick Peep (athlete summary) — phone: sheet 62 %/large with handle | screen | Components/StudentQuickPeepView.swift:5, `QuickPeepHost`:1307 | phone | `.quickPeep(item:)` from roster, Home, Games leaderboard | n/a (Mac): phone sheet |
| CMP-031 | Quick Peep stage — iPad/Mac: centred peep that drags to full screen; tap outside / Done / drag down closes; tap handle toggles | gesture | StudentQuickPeepView.swift:1347 `peep.handle`, `peep.stage`, `peep.stage.full` | regular-width | header bar also drags; pull down when full settles back | n/a (Mac): drag-to-full stage; the Mac peep is a fixed panel |
| CMP-032 | Layout 1 / 2 / 3 columns by its own width | state | StudentQuickPeepView.swift:17 | all | | n/a (Mac): width-adaptive peep; the Mac peep is fixed and the card ≤860 pt |
| CMP-033 | Toolbar: Edit Student → EditStudentView | action | StudentQuickPeepView.swift:435 | all | | done (Mac): Quick Peep Edit… (⌘L) |
| CMP-034 | Toolbar: Player card / Progress report | action | StudentQuickPeepView.swift:448,454 `peep.shareCard`, `peep.report` | phone/iPad (not Mac) | | done (Mac): athlete Share menu |
| CMP-035 | Done | action | StudentQuickPeepView.swift:439 | all | | done (Mac): Done |
| CMP-036 | Contents: medical banner, card flip (Mac: MacAthleteHeader), level mark, badge mark, skills evaluation card + focus picker, Why this graph row, shooting section, tracked drills, coach insights, notes, reminders card, contract card, media card, parent contact card, about | screen | StudentQuickPeepView.swift 480–1100 | all | components listed separately | done (Mac): Quick Peep contents (card sections) |
| CMP-037 | Coach insights (chemistry readings, Player of the Session ×N, scoring rank) | screen | StudentQuickPeepView.swift `insightsSection` | all | | done (Mac): coach insights (StudentInsights, Shared) |

## Components · Level, badge, growth, focus, safety

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-040 | Level mark pill (dot + level name; "No level yet") → Level path sheet | action | Views/Components/SkillLevelMark.swift:15 `athlete.levelMark` | all | coach-only words; under card on profile and peep | done (Mac) |
| CMP-041 | Level path sheet: level, group, five-band bar, what it's made of, to reach next (gap, ratings route, lowest skills), cushion; missing requirements | screen | SkillLevelMark.swift:51 `level.sheet`, `level.header`, `level.value`, `level.gap`, `level.missing` | all | | done (Mac) |
| CMP-042 | Skill growth card (sparkline per skill, then → now, change) | screen | Views/Components/SkillGrowthCard.swift:30 `athlete.skillGrowth` | all | profile | done (Mac) |
| CMP-043 | Focus line on roster rows (orange chips with skill icons) | state | Views/Components/AthleteFocusViews.swift:10 `athlete.focus` | all | | done (Mac) |
| CMP-044 | Focus picker menu (one or two skills) + Back to the suggestion | setting | AthleteFocusViews.swift:44 `peep.focus.choose`, `peep.focus` | all | | done (Mac) |
| CMP-045 | Medical flag (red cross beside name on roster) | state | Views/Components/AthleteSafetyViews.swift:11 `athlete.medicalFlag` | all | | done (Mac) |
| CMP-046 | Medical note banner (profile, peep) | state | AthleteSafetyViews.swift:26 `athlete.medicalNote` | all | | done (Mac) |
| CMP-047 | Contact with the family card: last three contacts, All N / Show fewer | screen | AthleteSafetyViews.swift:52 `contact.card`, `contact.row` | all | | done (Mac) |
| CMP-048 | Log contact menu (call, message, in person, email, report sent, parent meeting) → note alert → Save | action | AthleteSafetyViews.swift:74,120 `contact.log` | all | logParentContact | done (Mac) |
| CMP-049 | Skills evaluation card (profile + peep): eight skills, "—" unrated, Evaluate / Edit / Save / Cancel, 1–10 sliders (unrated stays unrated until moved), change since first evaluation, baseline mark | action | Components/AthleteSkillsEvaluationCard.swift:12 `peep.evaluate`, `peep.skill.slider.<axis>`, `peep.skill.value.<axis>`, `peep.skill.change` | all | writes history via recordEvaluation | done (Mac) |

## Components · Why this graph and all data

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-050 | "Why this graph" row (Work on … · Strongest …) on profile and peep → page sheet | action | Views/Components/WhyThisGraph.swift:105,154 `athlete.why` | all | | done (Mac) |
| CMP-051 | Why this graph page: class, Work on, Strongest, every skill row (You · Graph · Vs class · Trend + evidence) | screen | WhyThisGraph.swift:74 `why.page`, `why.workOn`, `why.strongest`, `why.row.<axis>` | all | | done (Mac) |
| CMP-052 | All data button → AthleteDataSheet | action | WhyThisGraph.swift:217 `athlete.allData` | all | | done (Mac): All Data… |
| CMP-053 | Skill evidence sheet: You · Data · Weight · Graph · Class strip, ratings with dates, every number with count/dates/"too few", latest ten games; Re-rate | screen | WhyThisGraph.swift:333,400 `evidence.sheet`, `evidence.rerate` | all | | done (Mac): skill evidence sheet, Re-rate |
| CMP-054 | Re-rate sheet (evaluation card in edit) | screen | WhyThisGraph.swift:380 | all | | done (Mac) |
| CMP-055 | All data sheet: Recent form / All games; game numbers per game (OREB/DREB when known); ADVANCED rows (tap → formula/meaning); who took the ball; evaluation; what speaks for the graph by source; the graph | screen | Views/Components/AthleteDataViews.swift:85 `athleteData.*` | all | @AppStorage `athleteData.scope` | done (Mac): All data sheet |
| CMP-056 | Class advanced stats table: athletes × PPS, USG, AST/TO, TO%, PASS, STK, STK/PF, OREB, DREB, EFF, +/−; tap column to sort; tap athlete → their page; class average | screen | AthleteDataViews.swift:473 `classData.*` | all | @AppStorage `classData.sort`; from class Insights "Advanced stats" | done (Mac): class advanced stats Table |

## Components · Media vault and posts

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-060 | Athlete MEDIA card: count, See all, +, strip of newest 12, Post (newest photo) | screen | Views/Components/AthleteMediaViews.swift:45 `athlete.media`, `media.all`, `media.quickPost` | all | refs into Photos; synced index | done (Mac): media card |
| CMP-061 | + add from Photos (images and videos); Mac menu From Photos… / From Files…; drop files from Finder onto the card | action | Views/Components/VaultFileImport.swift:101 `VaultAddButton`, `.vaultFileImport` | all / Mac-catalyst | Mac imports files into Photos + Hoopwise album | done (Mac): Add from Photos / Files (Files real app only), drop |
| CMP-062 | Photos access prompt | state | AthleteMediaViews.swift:89 | all | | done (Mac): Photos access prompt |
| CMP-063 | Media vault grid (all) | screen | AthleteMediaViews.swift:182 `media.vault.photo` | all | | done (Mac): See All grid |
| CMP-064 | Vault photo page: photo, face boxes (pick the athlete's face) | action | AthleteMediaViews.swift:219,326 `media.face`, `media.face.chosen`, `media.face.hint` | all | face index (Vision, device only) | done (Mac): photo page, face boxes |
| CMP-065 | Vault photo ⋯: Share (ShareLink) / Remove from vault (stays in Photos) confirm | action | AthleteMediaViews.swift:279–291 `media.photo.more` | all | | done (Mac): Share / Remove (asks, undo) |
| CMP-066 | Make a post with their stats → AthletePostComposer | action | AthleteMediaViews.swift:264 `media.makePost` | all | | done (Mac): athlete Share menu ▸ Make a Post… |
| CMP-067 | Post composer: Game stats / Birthday; template bar (‹ name ›, swipe, grid of all drawn small); Stats range (Last game / This month / All games) or Turning age menu (No age · 4–18); aspect 4:5 / 1:1; consent line; Share image | export | AthleteMediaViews.swift:370 `post.kind`, `post.preview`, `post.source`, `post.age`, `post.consent`, `post.share`; Views/Components/PostTemplatePicker.swift `post.template.*` | all | 14 stat templates (Game line, Stat card, Poster, Duotone, Scoreboard, Cover, Holo card, Diagonal, Big number, Scrapbook, Film, Swiss, Neon, Torn paper) + 3 birthday (Confetti, Balloons, Party card); language = Player card | done (Mac): strip of small posts in place of swipe |
| CMP-068 | Post templates (render code) | state | Views/Components/AthletePostTemplates.swift, AthletePostTemplatesMore.swift, AthletePostTemplatesBirthday.swift | all | Vision lift on device | done (Mac) |
| CMP-069 | Vault video page: plays; Make a video with their stats; ⋯ Remove from vault | action | Views/Components/VideoPostViews.swift:16 `media.makeVideo` | all | | done (Mac): video page, Make a Video |
| CMP-070 | Video post composer: six animated overlays (Lower third, Score bug, Title card, Count-up, Cinema, Neon), stats range, 9:16 · 4:5 · 1:1, start slider + length menu (≤60 s), export & share .mp4 | export | VideoPostViews.swift:94 `videoPost.template.<t>`, `videoPost.source`, `videoPost.aspect`, `videoPost.start`, `videoPost.length`, `videoPost.share`, `videoPost.preview` | all | refuses export in Simulator; overlay layers in VideoOverlayTemplates.swift | done (Mac): video post composer, Save Video… / Share |
| CMP-071 | Session photos sheet (session ⋯ "Add Session Photos to Athletes"): class-window photos, Choose from Library, pick photos, pick athletes, "Add N photos to M athletes" | action | AthleteMediaViews.swift:581 `classPhotos.library`, `classPhotos.photo`, `classPhotos.athlete`, `classPhotos.add` | all | access / empty states | done (Mac): Add Session Photos to Athletes… |

## Components · Coaching video player (all clip viewers)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-080 | Coaching video player: picture (tap play/pause), opens muted | screen | Views/Components/CoachingVideoPlayer.swift:327 `<id>.picture` | all | used by ClipViewer (sessions, media drills, plays, studied aspects) | done (Mac) |
| CMP-081 | Mute / unmute (M) | shortcut | CoachingVideoPlayer.swift:402 `<id>.mute` | all | | done (Mac) |
| CMP-082 | Scrub bar (drag either direction; stops on frame; loop marks drawn) | gesture | CoachingVideoPlayer.swift:576 `<id>.scrub` | all | | done (Mac) |
| CMP-083 | Time label to the tenth | state | CoachingVideoPlayer.swift:465 `<id>.time` | all | | done (Mac) |
| CMP-084 | Frame back / forward (, / .; hold repeats); Play (Space) | shortcut | CoachingVideoPlayer.swift:471–486 `<id>.back`, `<id>.play`, `<id>.forward` | all | | done (Mac) |
| CMP-085 | Speed ⅛× ¼× ½× 1× | setting | CoachingVideoPlayer.swift:535 `<id>.speed.*` | all | | done (Mac) |
| CMP-086 | Loop A (key A) / B (key B) / clear ✕ | shortcut | CoachingVideoPlayer.swift:495–510 `<id>.loop.*` | all | | done (Mac) |
| CMP-087 | Drag across picture scrubs 4 s per width; pinch zoom to 5× and pan; double-tap 2.5× / back | gesture | CoachingVideoPlayer.swift:353–380 | all | | done (Mac): drag scrub, pinch zoom, double-click (CoachingPlayer) |

## Components · Shot chart, number pad, attendance control

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-090 | Shot chart map: ten zones (FIBA metres, basket at bottom), % and made/att per zone, bands or vs own average, ↑/↓ deltas, free-throw pill on the line, dimmed zones, layouts full / threes / twos | screen | Views/Components/ShotChartMap.swift:220 `shotchart.zone.<i>`, `shotchart.freeThrows` | all | tap a zone opens the number pad popover from that zone | done (Mac) |
| CMP-091 | Shot chart legend | state | ShotChartMap.swift:429 | all | | done (Mac) |
| CMP-092 | Shot zone picker (tap zones to choose, numbered in logging order) | action | ShotChartMap.swift:448 `zonepicker.zone.<i>` | all | New/Edit Drill tracking | done (Mac) |
| CMP-093 | Shot chart breakdown: total (52 pt), made of shots, ↑/↓, range tiles, best / to work on, each zone bar | screen | Views/Components/ShotChartBreakdown.swift:47 `shotchart.breakdown`, `shotchart.total` | all | | done (Mac): ShotChartBreakdown on the station |
| CMP-094 | Session shot chart share card (light 600 pt at 3×: name, date, map, legend, numbers, academy) | export | ShotChartBreakdown.swift:170 | all | from ShotChartAddOnCard "Share this chart" | done (Mac): SessionShotChartShareCard (Shared) |
| CMP-095 | Floating number pad (1–9, ✓ / → / ., 0, ⌫); first key replaces, later append; pops from the cell | action | Views/Components/FloatingNumberPad.swift:68 `<id>.key.*` | all | every tracked-drill log; shot chart zones | n/a (Mac): touch number pad; the Mac types in the station tables |
| CMP-096 | Number pad field (form field opening the pad as a popover) | action | FloatingNumberPad.swift:181 `NumberPadField` | all | contract price, payments, travel fee | n/a (Mac): touch number-pad field |
| CMP-097 | Attendance mark control: native segmented Excused · — · Present; caption "Absent" when inferred | action | Components/AttendanceMarkControl.swift:89 `attendanceControl` | all | session roster, contract attendance rows | done (Mac) |
| CMP-098 | Attendance mark menu (context/long-press items) | menu | AttendanceMarkControl.swift:157 | all | | done (Mac) |
| CMP-099 | StatPressButton (tap adds, hold removes one; drag variant; hit glow light) | gesture | Components/StatPressButton.swift:73 | all | live game | n/a (Mac): touch stat button; the Mac game window scores by click and keys |

## Components · Pickers, reminders, photos

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-110 | Athlete picker sheet: search, sort (Recently added / Name / Age), multi-select, Clear, banner, optional "Coaches" section, confirm | screen | Views/Components/AthletePickerSheet.swift:18 | all | Add Athlete, Team Add Players, etc. | done (Mac) |
| CMP-111 | Athlete reminders card (profile; peep when there are some / always with add line): rows toggle done, context Edit / Delete; one-line add tagging the athlete (due tomorrow 09:00) | action | Views/Components/StudentRemindersCard.swift:8 `athlete.reminders`, `athlete.reminders.add` | all | | done (Mac) |
| CMP-112 | Add / Edit Reminder sheet: text, quick presets, due DatePicker, tag students (picker), priority buttons, note; Cancel / Save | screen | Components/SessionReminderView.swift:127 `AddReminderSheet` | all | | done (Mac) |
| CMP-113 | Tag students picker (searchable multi-select) | screen | SessionReminderView.swift:469 `ReminderStudentPicker` | all | | done (Mac) |
| CMP-114 | Profile photo camera: back camera, avatar circle mask, flip, shutter, cancel | screen | Views/Components/ProfilePhotoCamera.swift:36 | phone/iPad | multi-lens virtual device; from Add/Edit Student, roster Photo swipe, roll call | dropped |
| CMP-115 | Background picker after capture: Cut out / Original (level colour behind), Retake/Cancel, Use Photo | action | Views/Components/ProfileBackgroundPicker.swift:17 `backgroundPicker.*` | all (Vision device/Mac only) | setting `profilePhoto.removeBackground` | done (Mac) |
| CMP-116 | Roll call photo sheet: Take photo / Choose from library / Use; Skip | screen | Views/Components/RollCallPhotoSheet.swift:9 | phone/iPad | never on Mac (FilmRoom) | n/a (Mac): camera roll-call photo, never on the Mac |
| CMP-117 | Make-up session offer alert ("Add make-up session" / "No, drop the last plan") | action | Components/MakeUpOfferAlert.swift:21 `.makeUpOfferAlert()` | all | hosted on main tab, session page, attention sheet | done (Mac) |
| CMP-118 | League live scoring (legacy league game marked live; opened from Home): teams, quarter, next quarter/overtime, per-player score buttons, stats, plays log, Undo, End Game | screen | Views/League/LiveScoringView.swift:5 | all | only reachable for old League data | dropped |

## Components · Badges, avatars, faces, artwork

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| CMP-130 | Student avatar (thumbnail, level colour or team colour behind cut-outs, drawn face per place, initials) | state | Components/AvatarView.swift:80 `StudentAvatarView` | all | env `skillLevelProgram`, `photoBackdropOverride` | done (Mac) |
| CMP-131 | Format badge (Group/Private/School/Game… colour+icon) and Bonus badge | state | Views/Components/FormatBadge.swift:6,93 `session.bonus` | all | | done (Mac) |
| CMP-132 | Age badge (age colour, shrinks to fit) | state | Components/AgeBadge.swift:8 | all | AgePalette | done (Mac) |
| CMP-133 | Court artwork per session type (half court, full, tactics board, recovery circle, assessment spots, broadcast) + card court background | state | Views/Components/CourtArtwork.swift, Components/CardCourtBackground.swift | all | session headers, drill hero, hub | done (Mac) |
| CMP-134 | Team mascot badges (animal artwork; tiger line glyph) | state | Models/TeamMascot.swift via `TeamMascotBadge` | all | not in this folder | done (Mac): TeamMark in New Game, live game, recap, quarters |
| CMP-135 | Drawn face builder: preview on level colour, Shuffle, Use the automatic face, part chips, variant grid, Cancel / Done | screen | Views/Faces/DrawnFaceBuilder.swift:9 `faceBuilder.*` | all | from Edit Athlete "Drawn face" | done (Mac): drawn face builder |
| CMP-136 | "Use instead of the photo" places popover: card shared, report, plays, widgets, card in app, app photos; All / None | setting | Views/Faces/DrawnFacePlacesMenu.swift:7 `facePlaces.*` | all | stored per athlete in media JSON | done (Mac): places popover |
| CMP-137 | Ruled notebook editor (session notes) | screen | Views/Components/RuledNotebookEditor.swift:10 | all | used by session Notes tab | done (Mac) |

## Mac (Catalyst) layer — what the Mac adds today

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| MAC-001 | Film-room shell replaces the tab bar: glass sidebar + work area; pages opened stay alive | screen | Views/Mac/FilmRoom.swift:188 `FilmRoomShell` | Mac-catalyst | `FilmRoom.isOn` (Catalyst; DEBUG env on iPad sim) | n/a (Mac): Catalyst film-room shell |
| MAC-002 | Sidebar places: Home, Sessions, Athletes, Revenue ("Hub" place → revenue page), LIBRARY Plays · Drills · Glossary · Guide · Film Study, PEOPLE Teams · Staff & venues | action | FilmRoom.swift:143–179, 447 `filmRoom.place.<n>` | Mac-catalyst | NB: the Hub page itself (board hero, clients, study cards) is not reachable on Mac | done (Mac) |
| MAC-003 | Sidebar TOOLS: Coach board (new window) | action | FilmRoom.swift:412 `filmRoom.board` | Mac-catalyst | | done (Mac) |
| MAC-004 | Sidebar organization switcher | setting | FilmRoom.swift:398 | Mac-catalyst | with 2+ orgs | done (Mac) |
| MAC-005 | Sidebar academy name (wraps, hidden when empty) and date | state | FilmRoom.swift ~380 | Mac-catalyst | | n/a (Mac): Catalyst sidebar chrome |
| MAC-006 | UP NEXT: next six plannable sessions (weekday + time; click opens the session in the window) | action | FilmRoom.swift:462 `filmRoom.today` | Mac-catalyst | | done (Mac) |
| MAC-007 | Drag a drill row or play row onto an Up Next session → joins its plan (routine → Warm-up, else Skills; play → plays); row lights; note "Added to Skills" / "Already in the plan" | gesture | FilmRoom.swift:491, Views/Mac/FilmRoomDrag.swift `filmRoom.dropNote` | Mac-catalyst | athletes deliberately not draggable | done (Mac): Up Next drop target (PlanDrop) |
| MAC-008 | Hover highlight on rows, tiles and sidebar | state | FilmRoom.swift:104 `.filmRoomHover()` | Mac-catalyst | | n/a (Mac): Catalyst hover glass |
| MAC-009 | Coach board window (second window, 1500×1000) | screen | FilmRoom.swift:541 `CoachBoardWindow`; SAMApp.swift:215 | Mac-catalyst | View ▸ Coach Board Window ⇧⌘B | done (Mac) |
| MAC-010 | Settings window (fixed size; categories General · Profile · Notifications · Claude · Coaching · Sync and Data · Keyboard Shortcuts · About) | screen | FilmRoom.swift:571 `MacSettingsWindow`; SAMApp.swift:225 | Mac-catalyst | ⌘, ; hand-drawn rows Views/Mac/MacSettingsForm.swift | done (Mac) |
| MAC-011 | Mac settings rows: switch style, picker row, link chevron | state | Views/Mac/MacSettingsForm.swift:16,132 | Mac-catalyst | | n/a (Mac): Catalyst settings rows |
| MAC-012 | Text size (Small 0.9 … Largest 1.3) zooms every window | setting | Views/Mac/MacTextSize.swift | Mac-catalyst | `mac.textScale` | done (Mac) |
| MAC-013 | In front: white panes; behind another app: dark drained glass; window behind: desaturated 80 % | state | Views/Mac/MacActiveExpression.swift, Views/Mac/FilmGlass.swift, Utilities/MacGlass.swift | Mac-catalyst | MacFocus follows app active | n/a (Mac): Catalyst glass look |
| MAC-014 | Selected-row expression (others drained) in Athletes / Drills lists | state | MacActiveExpression.swift:58 `.filmItemExpression` | Mac-catalyst | | n/a (Mac): Catalyst drained rows |
| MAC-015 | Frosted-glass windows, clear layers, top page only, no push animation | state | Utilities/MacGlass.swift, Views/Mac/FilmRoomNavigation.swift | Mac-catalyst | NavigationLink wrapper | n/a (Mac): Catalyst frosted glass |
| MAC-016 | Drills three panes: filters · list · drill (≥1000 pt; two panes ≥900) | screen | Views/Mac/MacDrillsBrowser.swift:43 `drills.macLayout`, `drills.macEmpty` | Mac-catalyst | "Choose a drill" empty | done (Mac) |
| MAC-017 | Athlete glass header (replaces trading card on Mac profile and peep) | screen | Views/Mac/MacAthleteHeader.swift:11 `athlete.macHeader` | Mac-catalyst | no share card / report buttons on Mac | n/a (Mac): Catalyst header; the native card has its own |
| MAC-018 | Right-click on calendar session rows: Open, Mark Everyone Present (confirm), Copy Details | menu | Views/Components/MacMenus.swift:65 `.sessionMacMenu` | Mac-catalyst | used in FlightySessionRootView | done (Mac) |
| MAC-019 | Right-click on athlete rows: Open Profile, Edit (EditStudentView), Copy Name | menu | MacMenus.swift:123 `.athleteMacMenu` | Mac-catalyst | | done (Mac) |
| MAC-020 | Menu: Hoopwise ▸ Settings… ⌘, | shortcut | SAMApp.swift:144 | Mac-catalyst | | done (Mac) |
| MAC-021 | Menu: File ▸ New Session ⌘N, New Athlete ⇧⌘N, New Class ⌥⌘N, New Drill ⇧⌘D, New Play ⇧⌘P, New Team, Reload Data ⌘R | shortcut | SAMApp.swift:148–166 | Mac-catalyst | MacMenuAction → page `.onMacMenu` | done (Mac) |
| MAC-022 | Menu: Edit ▸ Search Everything ⌘K, Find Athlete ⌘F (focuses search field) | shortcut | SAMApp.swift:170–175, MacMenus.swift:155 `MacSearch` | Mac-catalyst | | done (Mac) |
| MAC-023 | Menu: View ▸ Coach Board Window ⇧⌘B | shortcut | SAMApp.swift:178 | Mac-catalyst | | done (Mac) |
| MAC-024 | Menu: Go ▸ Today ⌘T, Next Session ⇧⌘T, Home ⌘1, Sessions ⌘2, Athletes ⌘3, Revenue ⌘4, Plays ⌘5, Drills ⌘6, Glossary ⌘7, Teams ⌘8, Staff & venues ⌘9, Guide ⌘0, Film Study | shortcut | SAMApp.swift:185–202 | Mac-catalyst | | done (Mac) |
| MAC-025 | Menu: Help ▸ Set Up Claude Desktop and Claude in the App… | shortcut | SAMApp.swift:205 | Mac-catalyst | opens Settings | done (Mac) |
| MAC-026 | Every popup window-sized, unanimated; Esc / ⌘W close; Done added to popups lacking one | state | Utilities/MacPresentation.swift `MacPopups`, `OutsideClickDismiss`, `PopupDoneButton` | Mac-catalyst | | n/a (Mac): Catalyst popup patch |
| MAC-027 | Window minimum 900×680, hidden title / toolbar strip | state | Utilities/MacPresentation.swift:332 `MacWindow` | Mac-catalyst | | done (Mac) |
| MAC-028 | Mac-only page layouts listed in their areas: Revenue two columns (REV-011), Staff & venues two lists (ORG-002), Teams cards facts (TEM-002), Glossary tiles (LEX-001), Plays 4 columns (PLY-001), drills filter panel (DRL-007), step editor desktop (EDT-049), age categories grid (GDE-001) | state | various | Mac-catalyst | | done (Mac) |
| MAC-029 | No roll-call prompts on the Mac; no theme switch; no Live Activities | state | various | Mac-catalyst | | n/a (Mac): Catalyst omissions |

## DEAD (defined, never constructed — do not rebuild)

| ID | Item | Kind | Where | Platforms | Notes | Status |
|---|---|---|---|---|---|---|
| DEAD-001 | PlaybookView, AddPlayView (+ PlaybookView's FilterChip use) | screen | Views/Playbook/PlaybookView.swift | — | only self-references | dead |
| DEAD-002 | PlayerStudyScreen (cards list) | screen | Views/Hub/PlayerStudyViews.swift:89 | — | DEBUG gallery only | dead |
| DEAD-003 | AddAthleteFromAttendanceView | screen | Views/Components/AddAthleteFromAttendanceView.swift | — | #Preview only | dead |
| DEAD-004 | StudentMultiPickerView | screen | Views/Components/StudentMultiPickerView.swift | — | | dead |
| DEAD-005 | ProfileImagePicker / ProfileImageView | screen | Views/Components/ProfileImagePicker.swift | — | | dead |
| DEAD-006 | MediaImagePicker / MediaVideoPicker | screen | Views/Components/MediaPickers.swift | — | | dead |
| DEAD-007 | SyncErrorBanner / FailedOperationsSheet | screen | Views/Components/SyncErrorBanner.swift | — | | dead |
| DEAD-008 | TimeoutSpinner | screen | Views/Components/TimeoutSpinner.swift | — | | dead |
| DEAD-009 | NumberPadTextField | action | Views/Components/FloatingNumberPad.swift:228 | — | | dead |
| DEAD-010 | AttendanceStudentRow (old roster row) | screen | Components/AttendanceMarkControl.swift:187 | — | | dead |
| DEAD-011 | ReminderRow, ReminderBadge; ReminderCoachPicker unreachable (its sheet flag is never set) | screen | Components/SessionReminderView.swift:4,686,566 | — | coach tagging removed from UI | dead |
| DEAD-012 | SessionNotesBoard (+ CoachMentionPickerSheet, StudentTagPickerSheet, QuickReminderSheet) | screen | Components/SessionNotesBoard.swift | — | kept on purpose: only reader of old `session_notes_board_v1` notes | dead |
| DEAD-013 | EnhancedNotesSection, PreviousSessionNotesSummary | screen | Components/EnhancedNotesSection.swift | — | | dead |
| DEAD-014 | LiveSessionBanner / LiveSessionBannerCompact | screen | Components/LiveSessionBanner.swift | — | | dead |
| DEAD-015 | SlideInPanel, PanelSection, PanelTextField, PanelButton | screen | Components/SlideInPanel.swift | — | | dead |
| DEAD-016 | StudentNameView / Inline / Card | screen | Components/StudentNameView.swift | — | | dead |
| DEAD-017 | CourtView (CourtBackgroundView is live via CourtDiagramEditor) | screen | Components/CourtView.swift | — | | dead |
| DEAD-018 | ProgressViews (SkillBar, SessionProgressBar, CircularProgressView, RatingStarsView, DifficultyIndicator, LinearProgress, StepIndicator) | screen | Components/ProgressViews.swift | — | | dead |
| DEAD-019 | SAMLogoView (HoopwiseLogoView/Compact/WithText) | screen | Components/SAMLogoView.swift | — | only a comment mentions it | dead |
| DEAD-020 | MacDesignSystem panels except PanelSectionCard and PanelAvatar (PanelInfoRow, PanelListRow, PanelStatPill, PanelSkillRow, PanelSearchBar, PanelHeader, PanelDividerWithLabel, PanelEmptyState, PanelColumnContainer, PanelActionButton, PanelBadge) | screen | Components/MacDesignSystem.swift | — | | dead |
| DEAD-021 | GlassDesignSystem views (AmbientBackgroundView, GlassTextField, GlassSectionHeader, GlassEmptyStateView, GlassAvatar, FloatingOrb) and Theme card styles/buttons used only by dead code | state | Components/GlassDesignSystem.swift, Components/Theme.swift | — | ThemeManager itself is live | dead |
| DEAD-022 | TeamMascotLogo + animal faces (old league logos; TeamMascotType enum still used by League model) | screen | Components/TeamMascotLogos.swift | — | | dead |
| DEAD-023 | QuickPeepRadarView | screen | Components/StudentQuickPeepView.swift:1108 | — | | dead |
| DEAD-024 | StudentImageView, AvatarGroupView, IconAvatar | screen | Components/AvatarView.swift | — | | dead |
| DEAD-025 | FilterChip, MiniTeamLogo, VisualEffectBlur | screen | Views/Components/SharedSmallViews.swift | — | | dead |
| DEAD-026 | CategoryChip (drills library) | screen | Views/Drills/DrillsLibraryView.swift:1278 | — | | dead |

## DEBUG hooks seen (not features)

- HOOPWISE_SHOT (gallery shots: playerStudy, athletePost, videoPost, statsSheet, playSheet, coachProfile …)
- HOOPWISE_FILM_ROOM, HOOPWISE_FILM_OPEN, HOOPWISE_FILM_PLACE, HOOPWISE_TEXT_SCALE
- HOOPWISE_FILM_DEMO, HOOPWISE_FILM_EDIT, HOOPWISE_REEL_OPEN, HOOPWISE_REEL_EXPORT_CHECK
- HOOPWISE_STUDY_DEMO, HOOPWISE_STUDY_OPEN, HOOPWISE_DEMO_CLIPS, HOOPWISE_CLIPS_OPEN
- HOOPWISE_BOARD_DEMO, HOOPWISE_BOARD_ANNOTATE
- HOOPWISE_PLAYS_OPEN, HOOPWISE_PLAYS_PLAY, HOOPWISE_PLAYS_PART, HOOPWISE_PLAYS_STEP, HOOPWISE_PLAYS_GROUP, HOOPWISE_PLAYS_DEFENSE, HOOPWISE_PLAYS_DEFENSE_BALL, HOOPWISE_PLAYS_SCRIBBLE, HOOPWISE_DEMO_PLAYS
- HOOPWISE_PLAYSHEET_EXPORT, HOOPWISE_PLAYSHEET_DEFENSE
- HOOPWISE_LIBRARY_SEARCH, HOOPWISE_DRILLPICKER_SEARCH, HOOPWISE_NEWDRILL_DESCRIPTION, HOOPWISE_DELETE_DRILLS_NAMED
- HOOPWISE_POST_SAMPLE, HOOPWISE_COACH_GAMES
- `#if DEBUG` demo writers: FilmStudyDemo, PlayerStudyDemoPage, CoachBoardStore.debugScene, LexiconSectionDebug (FilmRoom.swift)

## Coverage

Method: every in-scope file was scanned with a pattern digest (buttons, menus, sheets, alerts, toolbars, shortcuts, gestures, pickers, toggles, text fields, search, share/print, AppStorage/UserDefaults, accessibility ids, size-class/Catalyst gates), with targeted full reads of bodies where the digest was ambiguous. No file of 3,000+ lines was read line by line. Reachability was checked by grepping each View type across Hoopwise/ and SAMWidgets/.

| File | Status |
|---|---|
| Components/AgeBadge.swift | partly (render/helper code; controls digested) |
| Components/AthleteSkillsEvaluationCard.swift | partly (full control digest + targeted reads) |
| Components/AttendanceMarkControl.swift | partly (control+menu live; AttendanceStudentRow DEAD) |
| Components/AvatarView.swift | partly (StudentAvatarView live; StudentImageView/AvatarGroupView/IconAvatar DEAD) |
| Components/CardCourtBackground.swift | partly (render/helper code; controls digested) |
| Components/CourtView.swift | DEAD |
| Components/EnhancedNotesSection.swift | DEAD |
| Components/GlassDesignSystem.swift | mostly DEAD styling |
| Components/LiveSessionBanner.swift | DEAD |
| Components/MacDesignSystem.swift | partly DEAD (PanelSectionCard, PanelAvatar live) |
| Components/MakeUpOfferAlert.swift | partly (full control digest + targeted reads) |
| Components/ProgressViews.swift | DEAD |
| Components/SAMLogoView.swift | DEAD |
| Components/SessionNotesBoard.swift | DEAD |
| Components/SessionReminderView.swift | partly (AddReminderSheet live; ReminderRow/Badge DEAD; coach picker unreachable) |
| Components/SlideInPanel.swift | DEAD |
| Components/StatPressButton.swift | partly (render/helper code; controls digested) |
| Components/StudentNameView.swift | DEAD |
| Components/StudentParentReport.swift | skimmed (ShareSheet + radar metrics helpers, no screens) |
| Components/StudentQuickPeepView.swift | partly (full control digest + targeted reads) |
| Components/TeamMascotLogos.swift | DEAD |
| Components/Theme.swift | skimmed (tokens; ThemeManager live) |
| Views/Components/AddAthleteFromAttendanceView.swift | DEAD |
| Views/Components/AthleteCardShareSheet.swift | partly (full control digest + targeted reads) |
| Views/Components/AthleteCardViews.swift | partly (full control digest + targeted reads) |
| Views/Components/AthleteDataViews.swift | partly (full control digest + targeted reads) |
| Views/Components/AthleteFocusViews.swift | partly (full control digest + targeted reads) |
| Views/Components/AthleteMediaViews.swift | partly (full control digest + targeted reads) |
| Views/Components/AthletePickerSheet.swift | partly (full control digest + targeted reads) |
| Views/Components/AthletePostTemplates.swift | partly (render/helper code; controls digested) |
| Views/Components/AthletePostTemplatesBirthday.swift | partly (render/helper code; controls digested) |
| Views/Components/AthletePostTemplatesMore.swift | partly (render/helper code; controls digested) |
| Views/Components/AthleteSafetyViews.swift | partly (full control digest + targeted reads) |
| Views/Components/AttributeOctagon.swift | partly (full control digest + targeted reads) |
| Views/Components/CoachingVideoPlayer.swift | partly (full control digest + targeted reads) |
| Views/Components/CourtArtwork.swift | partly (render/helper code; controls digested) |
| Views/Components/DrawnFaceView.swift | partly (render/helper code; controls digested) |
| Views/Components/FloatingNumberPad.swift | partly (full control digest + targeted reads) |
| Views/Components/FormatBadge.swift | partly (render/helper code; controls digested) |
| Views/Components/MacMenus.swift | partly (full control digest + targeted reads) |
| Views/Components/MediaPickers.swift | DEAD |
| Views/Components/PostTemplatePicker.swift | partly (full control digest + targeted reads) |
| Views/Components/ProfileBackgroundPicker.swift | partly (full control digest + targeted reads) |
| Views/Components/ProfileImagePicker.swift | DEAD |
| Views/Components/ProfilePhotoCamera.swift | partly (full control digest + targeted reads) |
| Views/Components/ProgressReportViews.swift | partly (full control digest + targeted reads) |
| Views/Components/RollCallPhotoSheet.swift | partly (full control digest + targeted reads) |
| Views/Components/RuledNotebookEditor.swift | partly (render/helper code; controls digested) |
| Views/Components/SharedSmallViews.swift | DEAD (all three types) |
| Views/Components/ShotChartBreakdown.swift | partly (full control digest + targeted reads) |
| Views/Components/ShotChartMap.swift | partly (full control digest + targeted reads) |
| Views/Components/SkillGrowthCard.swift | partly (full control digest + targeted reads) |
| Views/Components/SkillLevelMark.swift | partly (full control digest + targeted reads) |
| Views/Components/StudentMultiPickerView.swift | DEAD |
| Views/Components/StudentRemindersCard.swift | partly (full control digest + targeted reads) |
| Views/Components/SyncErrorBanner.swift | DEAD |
| Views/Components/TeamPostTemplates.swift | partly (render/helper code; controls digested) |
| Views/Components/TimeoutSpinner.swift | DEAD |
| Views/Components/VaultFileImport.swift | partly (full control digest + targeted reads) |
| Views/Components/VideoOverlayTemplates.swift | partly (render/helper code; controls digested) |
| Views/Components/VideoPostViews.swift | partly (full control digest + targeted reads) |
| Views/Components/WhyThisGraph.swift | partly (full control digest + targeted reads) |
| Views/Drills/CourtDiagramEditor.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillDrawingEditor.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillDrawingMedia.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillMediaCarousel.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillMediaEditorList.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillMediaViewer.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillPreferenceViews.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillSeriesViews.swift | partly (full control digest + targeted reads) |
| Views/Drills/DrillsLibraryView.swift | partly (full control digest + targeted reads) |
| Views/Drills/MediaDrillViews.swift | partly (full control digest + targeted reads) |
| Views/Faces/DrawnFaceBuilder.swift | partly (full control digest + targeted reads) |
| Views/Faces/DrawnFacePlacesMenu.swift | partly (full control digest + targeted reads) |
| Views/Guide/AgeCategoryGuideViews.swift | partly (full control digest + targeted reads) |
| Views/Guide/GuideSheets.swift | partly (render/helper code; controls digested) |
| Views/Guide/GuideViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/CoachBoardScreen.swift | partly (full control digest + targeted reads) |
| Views/Hub/CoachGameStats.swift | partly (full control digest + targeted reads) |
| Views/Hub/CoachProfileViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/FilmCutScreen.swift | partly (full control digest + targeted reads) |
| Views/Hub/FilmStudyViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/FlightyHubView.swift | partly (full control digest + targeted reads) |
| Views/Hub/GameSheetDocument.swift | partly (render/helper code; controls digested) |
| Views/Hub/HubGlyphs.swift | partly (render/helper code; controls digested) |
| Views/Hub/LexiconViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/OrganizationIdentityViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/OrganizationRows.swift | partly (full control digest + targeted reads) |
| Views/Hub/OrganizationView.swift | partly (full control digest + targeted reads) |
| Views/Hub/PlayerStudyViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/ReelDrawingRenderer.swift | partly (render/helper code; controls digested) |
| Views/Hub/ReelEditor.swift | partly (full control digest + targeted reads) |
| Views/Hub/ReelMarkup.swift | partly (full control digest + targeted reads) |
| Views/Hub/ReelSendViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/SchoolsManagementView.swift | partly (full control digest + targeted reads) |
| Views/Hub/TeamGameDay.swift | partly (full control digest + targeted reads) |
| Views/Hub/TeamMediaViews.swift | partly (full control digest + targeted reads) |
| Views/Hub/TeamPlayerPage.swift | partly (full control digest + targeted reads) |
| Views/Hub/TeamScreens.swift | partly (full control digest + targeted reads) |
| Views/Hub/TeamsViews.swift | partly (full control digest + targeted reads) |
| Views/League/LiveScoringView.swift | partly (full control digest + targeted reads) |
| Views/Mac/FilmGlass.swift | partly (render/helper code; controls digested) |
| Views/Mac/FilmRoom.swift | partly (full control digest + targeted reads) |
| Views/Mac/FilmRoomDrag.swift | partly (full control digest + targeted reads) |
| Views/Mac/FilmRoomNavigation.swift | partly (render/helper code; controls digested) |
| Views/Mac/MacActiveExpression.swift | partly (render/helper code; controls digested) |
| Views/Mac/MacAthleteHeader.swift | partly (full control digest + targeted reads) |
| Views/Mac/MacDrillsBrowser.swift | partly (full control digest + targeted reads) |
| Views/Mac/MacSettingsForm.swift | partly (full control digest + targeted reads) |
| Views/Mac/MacTextSize.swift | partly (render/helper code; controls digested) |
| Views/Organizations/OrganizationViews.swift | partly (full control digest + targeted reads) |
| Views/Playbook/PlaybookView.swift | DEAD |
| Views/Plays/CourtInputLayer.swift | partly (render/helper code; controls digested) |
| Views/Plays/EditorToolGlyph.swift | partly (render/helper code; controls digested) |
| Views/Plays/JournalEditorKeys.swift | partly (render/helper code; controls digested) |
| Views/Plays/JournalPlayCourt.swift | partly (render/helper code; controls digested) |
| Views/Plays/JournalPlayEditors.swift | partly (full control digest + targeted reads) |
| Views/Plays/JournalPlayScreen.swift | partly (full control digest + targeted reads) |
| Views/Plays/JournalPlayStepPlayer.swift | partly (full control digest + targeted reads) |
| Views/Plays/JournalPlayStudyScreen.swift | partly (full control digest + targeted reads) |
| Views/Plays/JournalPlaysDesign.swift | partly (render/helper code; controls digested) |
| Views/Plays/JournalPlaysScreen.swift | partly (full control digest + targeted reads) |
| Views/Plays/JournalStepEditor.swift | partly (full control digest + targeted reads) |
| Views/Plays/PlayBubbles.swift | partly (render/helper code; controls digested) |
| Views/Plays/PlayInkLayer.swift | partly (full control digest + targeted reads) |
| Views/Plays/PlayPersonPicker.swift | partly (full control digest + targeted reads) |
| Views/Plays/PlayScrubBar.swift | partly (full control digest + targeted reads) |
| Views/Plays/PlaySheetDocument.swift | partly (render/helper code; controls digested) |
| Views/Plays/SessionPlanPlays.swift | partly (full control digest + targeted reads) |
| Views/Plays/TeamPlaySharing.swift | partly (full control digest + targeted reads) |

Also consulted outside scope (read partly, to place Mac-layer items): SAMApp.swift (`.commands`, windows), Utilities/MacPresentation.swift, Utilities/MacGlass.swift, Views/MainTabView.swift (routes), Models/JournalPlays/PlayTheme.swift.

