# Submitting Hoopwise 3.0 — your steps, in order

Everything here is yours to do: I did not touch App Store Connect, push,
deploy the CloudKit schema, or change signing. Paths are relative to the repo.
Allow about an hour, most of it waiting for the build to process.

Before you start, read two short things: **DECISIONS.md** (what I chose
without you) and the **"Needs your decision"** table in **AUDIT.md**.
Decision 3 there (the version number) must be settled before you submit.
Decisions 1, 2 and 5 were done on the 29th: privacy page published, support
page fixed, Español removed.

---

## 1. Privacy policy and support page — done

1. ~~Privacy policy~~ — done on 29 November: **https://hoopwise.base44.app/Privacy**
   carries `docs/release/listing/privacy-policy.md` (last updated 29 November
   2026). Keep the two in step if either changes.
2. ~~Support page placeholder~~ — done on 29 November: the placeholder
   "Download TestFlight" buttons are gone, and the support page and FAQ no
   longer mention signing in, a demo mode, TestFlight or a beta.
3. ~~Website screenshots~~ — done on 29 November: the Home page's phone
   mockup and gallery show the new screens (`docs/release/website/`), and no
   old screenshot remains on the site.

## 2. Get the branch (2 min)

In your normal checkout (`~/Developer/hoopwise`), with nothing uncommitted:

```bash
git log --oneline main..release/app-store-prep
```

```bash
git merge release/app-store-prep
```

Seven commits: the tour, the localization, the cleanup, the handoff, the screenshots, a correction to these notes, and the Español option removed.
If another session has work in progress on `main`, merge after it lands.

## 3. Español in the language picker — done

You said to remove it on the morning of 29 November, and it is gone from
Settings → Language (English and 中文 remain). Nothing to do here.

## 4. CloudKit: make sure Production has every field — BEFORE archiving (10 min)

A released build reads the Production database, and Production only knows the
fields that were deployed to it. You deployed on 15 November; nothing since
then was meant to change the schema, and nothing on this branch does. This
step proves it instead of assuming it.

1. Push the full model to Development (the hook CLAUDE.md describes). Build
   the Mac debug app, then run it once as a second copy:

   ```bash
   xcodebuild build -project Hoopwise.xcodeproj -scheme Hoopwise -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath build/dd-mac
   ```

   ```bash
   open -n --env HOOPWISE_INIT_CLOUDKIT_SCHEMA=1 build/dd-mac/Build/Products/Debug-maccatalyst/Hoopwise.app
   ```

   It quits by itself. If it times out the first time, run it again (it did
   on 15 November).
2. Open **https://icloud.developer.apple.com** → CloudKit Database → container
   **iCloud.com.hoopwise.Hoopwise** → **Development** → **Deploy Schema
   Changes…**
3. Read the list it shows.
   - **Nothing to deploy** → Production is current. Continue.
   - **It lists record types or fields** → press **Deploy**. This cannot be
     undone (Production schemas are additive only), which is what you want.

## 5. Archive and upload (20 min)

The last uploads were 3.0 (127) iOS and 3.0 (128) Mac, so use **129** or
higher. Xcode must be the released one in `/Applications`.

```bash
xcodebuild archive -project Hoopwise.xcodeproj -scheme Hoopwise -destination 'generic/platform=iOS' -archivePath build/Hoopwise-129.xcarchive CURRENT_PROJECT_VERSION=129 -allowProvisioningUpdates
```

Check the archive carries no key file and the right version:

```bash
ls build/Hoopwise-129.xcarchive/Products/Applications/Hoopwise.app | grep -i xcconfig
```

(prints nothing)

```bash
plutil -p build/Hoopwise-129.xcarchive/Products/Applications/Hoopwise.app/Info.plist | grep -E "ShortVersion|\"CFBundleVersion|Usage"
```

(3.0, 129, and four usage descriptions: Calendar, Camera, Photos, Photos-add —
no Microphone, no Speech)

Upload: **Xcode → Window → Organizer → the archive → Distribute App → App
Store Connect → Upload**. If you prefer the command line, your usual
`xcodebuild -exportArchive` with the export plist (method
`app-store-connect`, destination `upload`, team `3SGGYH29MQ`) works; if it
says "Failed to Use Accounts", sign out and back in under Xcode → Settings →
Apple Accounts.

Wait for the "build has completed processing" email.

## 6. Try the build once on your own phone (5 min)

TestFlight → install 3.0 (129). Your data is untouched (you are already past
the name step, so the tour does not appear by itself). Check two things:
Settings → About → **Replay the Tour**, and Settings → Language → 中文 → look
at Home, a session and the Hub.

## 7. App Store Connect → Distribution → iOS App (20 min)

Open the version page ("iOS App Version 1.0 — Rejected").

### 7a. Version and build
1. **Version** field (near the bottom of the page): change `1.0` to **`3.0`**.
2. **Build** section: select **3.0 (129)**.

### 7b. English (U.S.) — paste each file's contents

| Field | Paste from |
|---|---|
| Promotional Text | `docs/release/listing/en/promotional_text.txt` |
| Description | `docs/release/listing/en/description.txt` |
| Keywords | `docs/release/listing/en/keywords.txt` |
| Support URL | keep `https://hoopwise.base44.app/Support` |
| Copyright | keep `© 2026 Hoopwise` |

Subtitle (App Information page → Subtitle): `docs/release/listing/en/subtitle.txt`.
The name stays "Hoopwise". Character counts are in `docs/release/listing/COUNTS.md`.

### 7c. Screenshots — replace all of them
The eight that are there now are the ones the rejection was about.

1. Tab **App Previews and Screenshots** → **Remove All** on every device tab.
2. **iPhone with Dynamic Island (medium display)** → drag in, in name order,
   everything in `docs/release/screenshots/iphone-6.3/en/` (1206 × 2622).
3. **iPad 13" display** → everything in `docs/release/screenshots/ipad-13/en/`
   (2064 × 2752).
4. Leave **iPhone Duo** and **Apple Watch** empty (Duo screenshots are not
   required until April 2027; there is no Watch app).

The header image ("Every session. With purpose.") can stay.

### 7d. Add Chinese
1. Language menu at the top right ("English (U.S.)") → **Add Languages** →
   **Chinese (Simplified)**.
2. Paste from `docs/release/listing/zh-Hans/`: `promotional_text.txt`,
   `description.txt`, `keywords.txt`, and on App Information `subtitle.txt`.
   Have a Chinese speaker read the description once first — it is marketing
   copy and nobody native has seen it (LOCALIZATION_AUDIT.md, "Unsure").
3. Screenshots, same two device tabs:
   `docs/release/screenshots/iphone-6.3/zh-Hans/` and
   `docs/release/screenshots/ipad-13/zh-Hans/`.

### 7e. App Review Information
1. **Sign-in required**: leave unticked.
2. **Notes**: replace what is there with the contents of
   `docs/release/listing/review_notes.txt` (a Chinese copy for your own
   reading is beside it; App Review reads the English).
3. Contact information: as it is.

### 7f. App Privacy (left sidebar → App Privacy)
1. Data collection: **No, we do not collect data from this app**
   (the reasoning, line by line, is `docs/release/listing/privacy_labels.md`).
2. **Privacy Policy URL**: `https://hoopwise.base44.app/Privacy`.

### 7g. Reply to the rejection, then resubmit
1. Sidebar → **App Review** → open the rejected submission → **Reply**:

   > Thank you. The screenshots that showed stock photographs have been
   > removed and retaken, and the images themselves have been removed from the
   > app: headers are now drawn in code, and the screenshots use fictional
   > demo data with illustrated avatars drawn by the app. The listing text has
   > been rewritten. A new build, 3.0 (129), is attached.

2. **Save**, then **Update Review** / **Resubmit to App Review**.

## 8. After it is approved

- "Automatically release this version" is selected on your page, so it goes
  live when approved.
- Put the App Store link on the support page.
- Nothing of mine is left on the Mac: I deleted the simulators I created
  ("HW Prep …") and my build folders when I finished, because the disk was
  nearly full.

---

## Retaking the screenshots later

```bash
xcodebuild build-for-testing -project Hoopwise.xcodeproj -scheme Hoopwise -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build/dd-ios
```

```bash
TEST_RUNNER_HOOPWISE_RELEASE_SCREENS=1 TEST_RUNNER_HOOPWISE_LANG=en xcodebuild test-without-building -project Hoopwise.xcodeproj -scheme Hoopwise -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build/dd-ios -only-testing:HoopwiseUITests/ReleaseScreens -resultBundlePath build/screens.xcresult
```

```bash
xcrun xcresulttool export attachments --path build/screens.xcresult --output-path build/screens
```

`TEST_RUNNER_HOOPWISE_LANG=zh` for Chinese; an iPad Pro 13-inch simulator for
the iPad set. The run uses the fictional demo academy
(`Hoopwise/DemoAcademy.swift`) in its own store with iCloud off, and the
harness refuses to capture anything unless Home is greeting the demo coach, so
it is safe on a simulator signed into your iCloud. All the same, I ran it only
on simulators I created for the night, which were never signed in. The first
launch on a simulator seeds the academy and takes about a minute.

Known blemishes in tonight's set, if you retake: the live card on Home shows
whichever drill the clock has reached, and one library drill's name carries a
German parenthetical ("Shooting in Pairs (Wurf zu zweit)"); the Games shot's
headline is whatever the made-up results produce ("Maya Chen's teams have
lost 5 of 8").

---

# Summary of the night

## Done

- **First-launch tour** (Phase 1): six skippable steps after the splash, in
  English and Chinese with a language switch on the tour itself, shown once
  to a new install, replayable from Settings → About. Unit tests for the
  shown-once rule, UI tests for the walk, Skip, the language switch and the
  replay.
- **Localization** (Phase 2): 438 strings that had no Chinese now have it —
  among them the whole Revenue page, the Organization forms, the three
  wizards, athlete transfer, sync status and the Edit Profile sheet. 116
  existing strings moved to one term per concept (GLOSSARY.md). Session
  status and type names, the home-screen widgets, the notification card and
  the permission prompts follow the app's language; dates on the app's own
  screens do too. Every change is listed with its English in
  LOCALIZATION_AUDIT.md. Proof in Chinese: `evidence/zh/`.
- **Cleanup** (Phase 3): a real business's logo and other unused images out
  of the bundle; 22 unreferenced files deleted; the unused microphone and
  speech permissions removed; the placeholder legal links fixed; secrets,
  privacy manifest, entitlements, icon and version checked (AUDIT.md).
- **Assets** (Phase 4): a fictional demo academy seeded from nothing, with
  faces drawn in code; iPhone (1206 × 2622) and iPad (2064 × 2752) screenshot
  sets in both languages; name, subtitle, promotional text, description,
  keywords, what's new, review notes, privacy answers and an updated privacy
  policy, all inside Apple's limits (COUNTS.md).
- **Handoff** (Phase 5): this file.

Seven commits on `release/app-store-prep`. Every commit that touches app code
was made only after the iOS build, the whole unit suite (578 tests), the
tour's UI tests and the Mac build passed. Nothing was pushed, uploaded or deployed.

## Not done

- **A warning-free Release build.** 328 warnings, nearly all actor-isolation
  notices that only a refactor would silence (AUDIT.md, Deferred 1).
- **The whole UI test suite.** Only the tour's tests and the screenshot
  harness were run (AUDIT.md, Deferred 7).
- **A native read of the Chinese.** Nobody who coaches in Chinese has read
  the new strings or the Chinese listing.
- **`zh-Hans.lproj`.** Left for you (AUDIT.md decision 4): the App Store page
  will list the app as English, and relative times, date pickers and system
  buttons stay English inside the Chinese app.
- **Dead code inside live files** (about 170 types) and the compiler-warning
  cleanup.
- **Captions or device frames on the screenshots.**
- **The Mac app's look with these changes** was built, not looked at.

## Decisions made without you

All 32 are in DECISIONS.md with reasons. The ones most worth a second look:

1. The tour is pages of its own, not coach marks over the real screens, and
   only new installs see it automatically.
2. Program is 项目, Drill is 训练, Present is 到场 (GLOSSARY.md).
3. Settings → Help / Privacy / Terms now open your own support and privacy
   pages and Apple's standard licence — a change to an existing screen.
4. Microphone and speech-recognition permissions were removed because only
   dead code used them.
5. Dates on the app's screens are formatted in the app's language.
6. Screenshots come from a fictional academy built by new debug-only code,
   not from the pruned copy of your roster.

## Risks

1. **The privacy page is an empty stub today.** If you submit before
   publishing the policy there, the app's Privacy link and the listing's
   Privacy Policy URL both lead to nothing. Step 1.
2. **The Chinese has not been read by a native speaker.** Wrong tone is more
   likely than wrong meaning, but the glossary choices are judgment calls.
3. **Version 3.0 against a record that says 1.0.** One field (step 7a); if it
   is left, the build cannot be selected.
4. **CloudKit.** I believe Production already has every field, but only the
   Console can confirm it (step 4). A missing field fails silently on your
   coaches' devices, which is why that step comes before the archive.
5. **The usage-limit stall.** Nine parallel workers exhausted the account's
   limit at about 04:20 and everything stopped until 08:00. Their edits
   compiled and passed the tests, but their own notes were lost, so roughly
   half of the new Chinese strings were written by workers whose reasoning I
   could not review — they are in the audit tables like the rest.
6. **Your Mac's disk is nearly full.** A build failed mid-morning with "No
   space left on device" (about 300 MB free). I deleted my own build folders
   to continue. An archive needs a few GB; check before step 5.
7. **Shared simulators and another session.** I worked only on simulators I
   created, in a worktree, on my own branch; if the other session has
   uncommitted work on `main`, merge after it lands (step 2).

## Done — 29 November 2026, 15:55

Resubmitted from App Store Connect: version 3.0 with build 3.0 (129), status
**Waiting for Review**. Done on the way:
- English and Chinese (Simplified) listings: text, review notes, and iPhone
  6.3" + iPad 13" screenshots, Home · Roll Call · Session Plan first.
- Chinese (Simplified) Privacy Policy URL set (it blocked "Add for Review").
- **China mainland removed from availability (174 regions).** Distribution
  there needs an ICP filing (a mainland company or a mainland ID), plus the
  Security Assessment and AI-content declaration App Store Connect asks for.
  Turn it back on under Pricing and Availability once there is a filer.
- Reply sent to App Review on the 4.1(a) thread (the text in step 7 above).
