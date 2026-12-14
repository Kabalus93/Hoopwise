# HoopWise for Mac, native rebuild: audit

Written 14 Dec 2026, from the code on `claude/player-study` at 6b5f5da (the
`claude/mac-native` branch starts there; see decisions.md D1).

Three questions: what in the shared code depends on UIKit or Catalyst, how the
native app picks up the existing data, and what happens to the Catalyst build
while the native app is being built.

## 1. The code today

| Folder | Swift files | Lines | `import UIKit` | Catalyst `#if` | Mentions `FilmRoom` |
|---|---:|---:|---:|---:|---:|
| Models | 113 | 30,585 | 5 | 1 | 0 |
| Services | 91 | 27,491 | 8 | 8 | 0 |
| Managers | 13 | 7,744 | 1 | 0 | 0 |
| Utilities | 27 | 7,342 | 6 | 3 | 2 |
| Components | 22 | 8,817 | 4 | 1 | 6 |
| Views (all) | 183 | 93,000 | 33 | 14 | 39 |
| **App total** | **460** | **180,077** | | | |

There is ONE app target (`Hoopwise`: iPhone, iPad, Mac Catalyst) plus the widget
extension, the notification-content extension, and the two test targets. Tests
run with the iOS app as their host (`@testable import Hoopwise`).

The logic layer (Models, Services, Managers, most of Utilities) is in good shape
for sharing: 14 of its 244 files import UIKit. An old platform shim from the
retired Mac target is still there (`Utilities/PlatformModifiers.swift`:
`PlatformImage = UIImage / NSImage`).

### 1a. Logic files that use UIKit

| File | What it uses | Native-Mac treatment |
|---|---|---|
| Models/OrganizationIdentity.swift | UIImage (logo prepare) | `PlatformImage` + ImageIO; no UIKit |
| Models/PlayerStudy.swift | UIImage (portrait prepare) | same |
| Models/TeamMascot.swift | UIColor | `Color` / CGColor |
| Models/Student.swift | UIColor | same |
| Models/SyncLogStore.swift | `import UIKit` only | drop the import |
| Services/RollCallPhotos.swift | UIImage | PlatformImage + ImageIO |
| Services/LiveSessionEngine.swift | UIKit (app lifecycle) | platform notification names behind one shim |
| Services/SpotlightIndex.swift | UIGraphicsImageRenderer, UIFont, UIColor | CGContext drawing (works on both) |
| Services/PhotoVault.swift | UIImage | PlatformImage |
| Services/CalendarSync.swift | UIColor (calendar colour) | CGColor |
| Services/VideoPost.swift, ReelComposition.swift | UIKit (orientation, sizes) | AVFoundation only |
| Services/FaceIndex.swift | UIGraphicsImageRenderer | CGContext |
| Managers/ImageCacheManager.swift | UIGraphics* (legacy resize) | ImageIO thumbnailing |
| Utilities/PhotoCaptureManager.swift, DrillMediaStorage.swift | UIGraphics* | ImageIO |
| Utilities/HapticFeedback.swift | feedback generators | no-op on the Mac (NSHapticFeedbackManager for trackpad only where it helps) |
| Utilities/MacPresentation.swift, MacGlass.swift | Catalyst window hacks | DELETED with the Catalyst app (step 5) |
| Components/Theme.swift, AvatarView.swift | UIColor, UIImage | Color, PlatformImage |
| Components/StudentParentReport.swift | UIActivityViewController | ShareLink / NSSharingServicePicker |
| Components/SessionNotesBoard.swift | UIImage | unreferenced; stays out of the Mac app (CLAUDE.md keeps it for the old board notes) |

### 1b. Logic that reaches into view code (real code, comments excluded)

| From | To (lives in Views/Components) | Treatment |
|---|---|---|
| Models/SessionFormat.swift | AppTheme colours | colours move to the shared design tokens |
| Services/AthleteAttendance.swift | AttendanceMark | the enum moves to Models |
| Managers/SwiftDataManager.swift | DrillDrawingMedia | the file-store half moves to Services |
| Models/Session.swift, Services/GameQuarters.swift | GameStatAction | the action model moves to Models (it is data, not view) |
| Services/SpotlightIndex.swift | JournalPlayThumbnail | thumbnail drawing moves to shared rendering |
| Services/ReelExport.swift | ReelDrawingRenderer | renderer moves to shared rendering |
| Services/ReelExport.swift, Managers/+FilmStudy | VaultFileImport | import logic moves to Services |
| Models/ShootingTest.swift | ShotChartLayout | geometry moves to Models |
| Services/ShootingHistory.swift, AthleteCardFacts | ShotZoneValue | value type moves to Models |
| Models/League.swift, SDTeam | TeamMascotType | enum moves to Models |
| Models/ActivityLibraryAttributes.swift | Triangle (a Shape) | replace with Path in the shared drawing code |
| Utilities/BookSpread.swift, MacGlass.swift | FilmRoom, MacFocus, ThemeManager | Catalyst-only; deleted in step 5 |

Twelve real crossings. None is hard; each is "move a data type or a drawing
routine down a layer".

### 1c. Documents and drawings: shared, not interface

These render the same picture on every platform, so they belong with the logic,
not the views, even though they are written in SwiftUI today:

- printed / exported documents: player card sheets (AthleteCardRenderer), progress
  report, game stats sheet, game sheet, play sheets, Guide sheets, Parent Guide,
  attendance statement, training agreement, shot-chart share card, posts and team
  posts, video overlays;
- court and play drawing: JournalPlayDiagramView, CourtArtwork, ShotChartMap's
  geometry, octagon, drawn faces.

SwiftUI views can be shared between iOS and macOS. What can't be shared is how a
PDF context is created: `UIGraphicsPDFRenderer` (7 files) becomes a CGContext PDF
writer that both platforms use. `ImageRenderer` (23 files) works on both.
Printing (`UIPrintInteractionController`, 6 files) becomes `NSPrintOperation` on
the Mac, behind a shared "print this PDF" call.

### 1d. Platform services: what the native Mac has

| Today | Native macOS |
|---|---|
| SwiftData + CloudKit (`.private("iCloud.com.hoopwise.Hoopwise")`) | identical |
| App Group `group.OKTO.SAMp` (store, widget files) | identical. The Catalyst app already uses this id on the Mac, so the native app opens the same folder |
| CoreSpotlight, App Intents, EventKit (calendar sync), Network (connector), Keychain, UserNotifications | available, same APIs |
| Vision (cut-outs, faces), AVFoundation, Photos / PhotosPicker | available; Vision runs on the Mac (verified on Catalyst) |
| PencilKit canvas (play ink, annotations, legacy court diagrams) | `PKCanvasView` does not exist on macOS. `PKDrawing` / `PKStroke` do, so stored ink stays readable and writable; the Mac draws ink with its own canvas that writes PKDrawing data (decisions.md D6) |
| Apple Pencil, Scribble, hover, squeeze | not on the Mac. Mouse, trackpad, keyboard replace them (ledger lines marked iPad-only are not Mac lines) |
| Camera (ProfilePhotoCamera, roster Photo swipe) | Continuity Camera / the Mac's camera through AVFoundation; or import a file |
| Haptics | none (the Force Touch trackpad's alignment feedback only where it helps, e.g. snapping) |
| Live Activities | none (already none on Catalyst) |
| Home-screen widgets | the iOS widget extension stays iOS. macOS has desktop widgets: possible later, not in parity (Catalyst has none) |
| Notification content extension | stays iOS |
| UIActivityViewController | `ShareLink` / `NSSharingServicePicker` |
| UIDocumentPicker, fileImporter | `fileImporter` / `NSOpenPanel` |
| Claude Desktop connector (ConnectorServer, port 47720) | compiles today only under `targetEnvironment(macCatalyst)`; the guard becomes `os(macOS) || targetEnvironment(macCatalyst)`. Network.framework listener and sandbox `network.server` work the same |

Note on "Whistle": the in-app Whistle assistant was retired with the old Mac
target (tag `mac-app-final`). What survives is its tool registry, ported into the
Claude Desktop connector. That connector is what the native app keeps.

## 2. One shared module, two apps

The brief: "everything that isn't interface lives in one shared module both apps
compile. A feature's logic is written once; only its Mac view is separate."

Two ways to do it. Both satisfy the brief; they differ in cost.

**A. A shared source folder that both app targets compile (recommended).**
Move Models, Services, Managers, the non-Catalyst Utilities, the document and
court-drawing code into `Shared/`, a synchronized folder that both `Hoopwise`
(iOS) and `HoopwiseMac` (native) are members of. Nothing changes for the iOS
target, the tests (`@testable import Hoopwise` still sees every type) or the
widget's opt-in list. The boundary is enforced by a test, the way
OrganizationScopeTests already guards `scoped`: no file in `Shared/` may import
UIKit or AppKit outside a platform shim, or name a type from the views.

**B. A framework target (`HoopwiseCore`) both apps link.**
A cleaner compile-time wall, but every type and member the views use must become
`public`. That is several thousand declarations in 244 files, plus
`@testable import HoopwiseCore` in every test, plus rebuilding the widget's
membership. A lot of churn, and the extra wall adds little that a lint test
doesn't already give.

Recommendation: A. It is in the question batch.

The move is one commit of `git mv` (history follows files). It can't be done
while another session is editing this checkout: today one is (it committed
build 309/310 work this morning and was archiving build 310 while this audit ran).
See §4.

## 3. How the native app picks up the existing data

- **Same bundle ID, OKTO.SAMp** (the Catalyst Mac app already ships under it,
  `DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER = NO`). A native macOS app may
  replace a Mac Catalyst app under the same bundle ID and app record (Universal
  Purchase stays). To be confirmed on the first upload; it is Apple's documented
  path, but this account hasn't done it before.
- **Same App Group and same CloudKit container**, so the native app opens the
  very files the Catalyst app writes: `<group.OKTO.SAMp>/Library/Application
  Support/production.store` (release) or `default.store` (debug), the support
  folder with photos, widget files, the coach board file, organization rows. Then
  CloudKit keeps it in step with the iPhone and iPad.
- **Release (TestFlight) native build**: reads `production.store` + CloudKit
  Production, exactly like today's Mac TestFlight build. Nothing to migrate.
- **Device-local settings** (UserDefaults: theme, play theme, text size, Home
  pins, remembered setups, rating preset cache…): a native app with the same
  bundle ID and sandbox uses the same container
  (`~/Library/Containers/OKTO.SAMp`), so the existing preferences carry over.
  Keys the Catalyst app wrote and the native app ignores are left as they are.
- **Keychain** (Anthropic key, connector token): same bundle ID and team, so the
  same keychain items.

### Working without touching the live data (brief: "never write to my live data")

The development build must not share the live store, the preferences, or
CloudKit with the coach's own Mac app. A debug build with bundle ID OKTO.SAMp
would share all three; CLAUDE.md records this hurting before, when the demo copy
overwrote his real academy name.

So (decisions.md D3): the **Debug** configuration of `HoopwiseMac` uses bundle ID
`OKTO.SAMp.macdev`, no iCloud entitlement, its own sandbox container. It opens a
COPY of a full store with CloudKit off:

- the full-size copy: `~/HoopwiseBackups/2026-12-11-before-organizations/iphone`
  (the iPhone's Production store, 132 MB with photos, read-only), copied into the
  dev container on first launch;
- the demo store (`screenshots.store` with the sample season) for screenshots,
  because his real athletes' faces and names stay out of the evidence folder.

The **Release** configuration uses OKTO.SAMp with iCloud, as the coach will run
it. Nothing in development ever opens `production.store` or CloudKit Production.

## 4. The Catalyst build during the transition

- It keeps building and shipping until step 5. The coach's Mac keeps running the
  TestFlight Catalyst build; nothing changes for him until a native build is
  ready to replace it.
- The native app is a second target in the same project. iOS builds don't
  compile it; `xcb` builds it separately (one build at a time on this Mac).
- Other sessions keep working on `claude/player-study` (one is active today). The
  rebuild branch merges that branch in regularly so the ledger keeps up with new
  features. Every feature added there after 6b5f5da gets a ledger line when it is
  merged (PROGRESS.md records the last merge).
- The file move (§2) happens in one commit at a moment when no other session is
  editing the checkout, and is merged back promptly, so the other sessions
  continue on the moved layout instead of fighting it.
- Step 5 removes the Catalyst destination (`SUPPORTS_MACCATALYST`, `macosx` from
  `SUPPORTED_PLATFORMS`), FilmRoom, Views/Mac, MacGlass, MacPresentation and the
  Catalyst guards. A tag `catalyst-final` marks the last Catalyst state first, as
  `mac-app-final` did in November.
- Replacing the app on his Mac: upload a native build with a higher build number
  (the counter is shared with iOS; see the TestFlight memory file). TestFlight
  installs it over the Catalyst build. Same container, so his data, settings and
  keychain items carry over.

## 5. Tests

- The test targets stay hosted by the iOS app; they keep testing the shared logic.
  They have to stay green through the move (the move changes paths, not code).
- New: a `HoopwiseMacTests` unit target hosted by the native app for Mac-only
  logic (menus' enabled state, command routing, window restoration models), plus
  a UI test target for the native shell, run on this Mac.
- New lint tests: Shared/ imports no UIKit or AppKit outside the shim; Shared/
  names no view type; every Mac command in the menu has a shortcut entry in the
  spec table and an English and Chinese title.

## 6. Risks

| Risk | Mitigation |
|---|---|
| Other sessions edit the same files while the shared folder is created | Move in one commit when the checkout is quiet; merge back at once |
| 180k lines of iOS views have no Mac twin: parity is large | Ledger-driven, screen by screen, in the agreed order; nothing ticked without evidence |
| PencilKit canvas missing on macOS | Own ink canvas writing PKDrawing (D6); stored ink is unchanged |
| A native app replacing a Catalyst app on the same record has not been done on this account | Check on the first TestFlight upload; fall back: ask the coach (HANDOVER.md) |
| `aps-environment` on macOS is `com.apple.developer.aps-environment` | Separate macOS entitlements file |
| Placeholder badge art (CLAUDE.md: must be replaced before any App Store submission) | Applies to the Mac too; listed in HANDOVER.md |
| Build memory (16 GB, one build at a time) | Everything through `~/.claude/bin/xcb`; never two builds of mine at once |
