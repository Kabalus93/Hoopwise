# Release audit — fixed / deferred / needs your decision

29 November 2026, branch `release/app-store-prep`. Low-risk cleanup only: no
model renames, no schema changes, no refactors. Where I went past that line it
says so (one place: the legal links).

## Release blockers — checked

| Check | Result | How |
|---|---|---|
| No secrets in the bundle | **Pass.** `Configuration.xcconfig` (the three API keys) is the app target's base configuration only; it is in no build phase and no `INFOPLIST_KEY_*` setting reads a key. The built app contains no `.xcconfig`, and a byte search of the whole bundle for the start of the Anthropic key finds nothing. | `ls Hoopwise.app \| grep xcconfig`; `grep -rla "<key prefix>" Hoopwise.app` on the Debug and the Release build. Repeat on the real archive — SUBMISSION.md step 5. |
| Privacy manifest | **Pass.** `Hoopwise/PrivacyInfo.xcprivacy`: no tracking, no collected data; required-reason APIs UserDefaults (CA92.1) and file timestamps (C617.1). Re-read against the code: those are the only two families the app calls. | grep for `UserDefaults`, file-attribute, boot-time, disk-space and keyboard APIs. |
| …and the extensions | **Pass, with one thing I prevented.** The widget and notification extensions call no required-reason API and so need no manifest. My own change to `NotificationCard` first read `UserDefaults` in a file that is also compiled into the notification extension; I moved the read into the app (a closure set at launch) so the extension still has none. | `grep -l UserDefaults SAMWidgets HoopwiseNotifications` → nothing; the two shared files (`WidgetSnapshot`, `NotificationCard`) → nothing. |
| Usage descriptions | **Fixed.** Camera, Photos (read), Photos (add), Calendar are declared, each used, each now bilingual. Microphone and Speech Recognition were declared and used by nothing: removed. | Info.plist against every `requestAuthorization` / capture call. |
| Entitlements | **Pass.** iCloud (CloudKit, container `iCloud.com.hoopwise.Hoopwise`), App Group `group.OKTO.SAMp`, push (`aps-environment` = development, which automatic signing switches to production on export). Nothing forces the CloudKit environment, as CLAUDE.md requires. | Read both entitlements files. |
| Version and build numbers | **Consistent, one mismatch outside the repo.** `MARKETING_VERSION` 3.0 on the app, the widget and the notification extension. `CURRENT_PROJECT_VERSION` is 5 in the project and is passed on the archive command line (last upload 127 iOS / 128 Mac, so the next is ≥ 129). **App Store Connect's version record still says 1.0** — see "needs your decision". | project.pbxproj. |
| App icon | **Pass.** One 1024 × 1024 PNG, no alpha, in `AppIcon.appiconset`. | `sips -g hasAlpha`. |
| Debug-only code excluded from Release | **Pass.** A Release-configuration compile of the whole app succeeds, so nothing outside `#if DEBUG` refers to the debug hooks, the gallery, or the new demo seeder. | `xcodebuild -configuration Release … CODE_SIGNING_ALLOWED=NO` (BUILD SUCCEEDED). |
| Release build without warnings | **Not met — deferred.** 328 (100 distinct) warnings in the Release compile. See "Deferred". | Same build. |
| Third-party content (the 4.1(a) rejection) | **Fixed further.** The stock photos were removed in October. Still in the shipped asset catalog until tonight: `KuxunLogo` (a real business's logo) and a 5 MB unused `AppLogo` image. Both removed. No image in the bundle now comes from a third party. | Asset-by-asset reference count. |

## Fixed

1. **Unused assets removed**: `KuxunLogo.imageset` + a loose `KuxunLogo.png`,
   `AppLogo.imageset` (5.1 MB), `ProfileBackgrounds/` (four empty image sets
   left from the stock-photo days), `HoopwiseLogo.imageset` (its only user
   was dead code), `Resources/breakthrough_drills.json` (nothing loads it).
2. **22 source files deleted, about 5,200 lines**, each one unreferenced in
   its entirety (found by `tools/release/dead_types.py`, confirmed by the
   compiler and the test suite): `Components/` Cards, EnhancedNotesSection,
   LiveSessionBanner, ProgressViews, SAMLogoView, StudentNameView ·
   `Models/` SyncTypes · `Utilities/` DrillImporter ·
   `Views/Coaching/` CalendarMonthlyView, CalendarTimelineView,
   CoachMentionProfileSheet, ProgramDetailView, ReminderCreationSheet,
   SessionsListView · `Views/Components/` AddAthleteFromAttendanceView,
   MediaPickers, ProfileImagePicker, StudentMultiPickerView, SyncErrorBanner,
   TimeoutSpinner · `Views/Playbook/PlaybookView` · `Views/Profile/SyncStatusView`.
3. **Microphone and speech-recognition keys removed** from Info.plist.
4. **Settings → Help / Privacy / Terms** no longer open Apple's own pages
   (DECISIONS.md 3.4).
5. **Debug prints**: none to fix. Every `print` is inside `#if DEBUG`, and
   `debugLog` compiles to nothing in Release.
6. **TODO / FIXME / HACK**: none in the app, the widget or the extension.
7. Everything in LOCALIZATION_AUDIT.md.

## Deferred (safe to ship as is)

1. **Compiler warnings.** 328 (100 distinct) in the Release build. By kind:
   Swift 6 actor-isolation notices ("main actor-isolated … cannot be used in
   nonisolated context"), which come from the project's MainActor-by-default
   setting and would need isolation changes on models to silence; about 36
   uses of `Text + Text`, deprecated in iOS 26; 8 uses of
   `AVMutableVideoComposition`, deprecated in iOS 26 (the video posts). None
   is an error in the Swift 5 language mode the project builds in.
2. **About 170 more unreferenced types** inside files that also hold live
   code (run `python3 tools/release/dead_types.py` for the list with line
   numbers). The big ones: `SessionNotesBoard.swift` (kept on purpose, per
   CLAUDE.md), `TeamMascotLogos.swift` (the drawn mascot faces),
   `MacDesignSystem.swift`, `GlassDesignSystem.swift`, ten unused types in
   `FlightySessionRootView.swift`, the old play-frame renderer
   (`PlayCardDocument`, `FrameCardRenderer`, `RenderStyle` — unreferenced by
   the app but covered by tests).
3. **`loadSampleData()`** in SwiftDataManager is private and never called;
   the `samples` fixtures it reads are used by previews only.
4. **Dates outside the views** (services, relative times, SwiftUI's own
   date styles, date pickers) are still formatted in English whatever the
   app's language (LOCALIZATION_AUDIT.md, "Not done").
5. **The widget extension's bundle display name is "SAMWidgets"** and the
   notification extension's is "HoopwiseNotifications". Neither is shown to
   users in normal use; renaming is a project-file change I left alone.
6. **Root-level leftovers**: `AUDIT_REPORT_FEB2026.md`,
   `ATTENDANCE_PHOTO_FEATURE.md`, `Hoopwise_App_Overview.pptx`,
   `BreakthroughDrillsSample.json`, `DrillImportTemplate.json`,
   `StudentContractTemplate.csv`, and the older `AppStore/` and
   `docs/APP_STORE_RELEASE.md` (October, superseded by `docs/release/`). Not
   in the bundle; I did not delete documents you may still want.
7. **The UI test suite** was not run in full tonight (DECISIONS.md 0.5 and
   2.6). Run tonight: the whole unit suite (578 tests, green before every
   commit), the tour's four UI tests, and the screenshot harness across every
   main screen in both languages on iPhone and iPad, which is itself a walk
   through the app. The rest of the UI suite needs the demo data on the
   shared simulators.

## Needs your decision

| # | Decision | Options | My lean |
|---|---|---|---|
| 1 | ~~**Privacy policy page.**~~ **Done 29 Nov: published.** The app's Privacy link and the listing's Privacy Policy URL should be the same live page. `https://hoopwise.base44.app/Privacy` holds the October policy, which still mentions Unsplash images and measurements. | Publish `docs/release/listing/privacy-policy.md` there (updated tonight: camera, photos, calendar, the Mac's Claude features; microphone removed). | Do it before submitting — it is step 1 of SUBMISSION.md. |
| 2 | ~~**Support page.**~~ **Done 29 Nov.** The placeholder TestFlight buttons are removed, Quick Start and Troubleshooting no longer mention signing in, and the FAQ and closing banner no longer mention a beta. Published. | — | Add the App Store link once the app is live. |
| 3 | **Version number.** The build is 3.0; the App Store Connect record is "1.0 Rejected". | (a) Change the record's version to 3.0. (b) Ship as 1.0 by setting `MARKETING_VERSION` back. | (a). The field is editable on the version page; a first public release numbered 3.0 is fine. |
| 4 | **Chinese on the App Store "Languages" line, and Chinese system controls.** Needs `zh-Hans.lproj` in the bundle. | (a) Leave: the page says "English", the app is fully Chinese inside, system date pickers and dates follow the phone's region. (b) Add the folder: the page says "English, Simplified Chinese", and system pieces (Back, Search, date formats) follow the phone's LANGUAGE — which CLAUDE.md flags as an app-wide behaviour change. | (b) is right for a Chinese-market app, but it deserves an afternoon of looking at every screen, not a blind commit. |
| 5 | ~~**Español in Settings → Language.**~~ **Decided 29 Nov: removed.** | The option is gone from the picker. A device that was set to it keeps working and the picker shows English, which is what it was already displaying. The `spanish` case stays in the code: it is a stored value, and the FEB phase templates carry Spanish text. | Done. |
| 6 | **"Program" in Chinese** (项目 / 班级 / 训练计划) and the other glossary calls. | See LOCALIZATION_AUDIT.md "Unsure". | Have a Chinese-speaking coach read the tables once. |
| 7 | **Mascot names** (Koalas, Strikers…) are English only and are part of stored program names. | Translate for new programs only, or leave. | Leave for 3.0. |
| 8 | **Screenshots without captions or frames** (DECISIONS.md 4.3). | Use as they are, or dress them. | Use as they are for this resubmission. |
| 9 | **The Mac platform** is not on this App Store listing. If you add it, re-read `listing/privacy_labels.md` ("If you later add the Mac platform"). | — | Separate release. |
| 10 | **The legal links** (DECISIONS.md 3.4) — the one change tonight that alters an existing screen beyond adding Chinese. | Keep, or revert. | Keep. |

## Tools left in the repo

`tools/release/`: `l10n_scan.py`, `l10n_scan2.py`, `l10n_pairs.py`,
`l10n_terms.py`, `l10n_apply.py`, `l10n_diff_report.py`, `dead_types.py`.
All read-only except `l10n_apply.py`.
