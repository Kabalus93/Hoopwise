# Progress

Read LEDGER.md, SPEC.md, decisions.md and this file before doing anything after
a restart or a loss of context.

| Step | State |
|---|---|
| 1. Ledger, audit, spec | Written 14 Dec 2026 (LEDGER.md, AUDIT.md, SPEC.md) |
| 2. One batch of questions | QUESTIONS.md, answered 14 Dec 2026: ok to all |
| 3. Shared module + native shell | DONE 14 Dec 2026 (see below) |
| 4. Screens in order | next: Session (Plan, Roll Call, Notes) |
| 5. Whole-app pass, Catalyst removal | not started |
| 6. HANDOVER.md | not started |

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
