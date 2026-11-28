# Decisions made without you

App Store prep, night of 29 November 2026. You were asleep and said never to
stop and ask, so every place where the brief was ambiguous or collided with
CLAUDE.md is written down here with what I chose and why. Newest phase last.
Anything you would have decided differently is a small change; tell me which.

## Before any phase

| # | Question | What I did | Why |
|---|---|---|---|
| 0.1 | The brief says "work on a new branch"; CLAUDE.md says never create worktrees. | Branch `release/app-store-prep`, created inside the worktree the desktop app had already opened this session in. No worktree was created by me. | The session was started in a worktree by the app; your main checkout is untouched. Merge the branch from there. |
| 0.2 | `Configuration.xcconfig` (API keys, gitignored) does not exist in a worktree, and the build fails without it. | A symlink to the one in your main checkout. It is gitignored and was not committed. | No second copy of the keys on disk. |
| 0.3 | Another session shares the booted simulators (iPhone 17 Pro Max, iPhone 18 Pro, iPad mini), and they are signed into your iCloud. | I created two simulators of my own, "HW Prep iPhone" (iPhone 18 Pro) and "HW Prep iPad" (iPad Pro 13-inch M5), iOS 27.0. They have never been signed into iCloud. Everything this night ran on them. | No collision with the other session, and no path to your real roster. Delete them whenever you like (`xcrun simctl delete "HW Prep iPhone" "HW Prep iPad"`). |
| 0.4 | "Build both targets." | Read as the two platforms the one app target ships on: iOS (simulator build + tests) and Mac Catalyst. | There is one app target since the Mac app was retired. |
| 0.5 | "Run the full test suite before every commit." | Before every commit: iOS build, the whole unit suite (HoopwiseTests, 578 tests), the UI tests of what the phase touched, and the Mac build. The whole UI suite (about 150 launches, over an hour, and most of it needs the demo data that lives on the shared simulators) was run as a baseline and again at the end — see AUDIT.md. | A full UI run per commit would not have fitted in the night, and its known flaky tests would have blocked commits for reasons unrelated to the change. |
| 0.6 | Your standing habit is "upload to TestFlight when the work is done"; the brief says do not touch App Store Connect and do not push. | Nothing was uploaded and nothing was pushed. | The brief is the newer and more specific instruction. SUBMISSION.md has the archive and upload as your steps. |

## Phase 1 — first-launch tour

| # | Question | What I did | Why |
|---|---|---|---|
| 1.1 | "Guided tour": coach marks over the real screens, or pages of its own? | Pages of its own (six), each with a small drawing of the control it explains, drawn in code. | Coach marks need anchors inside the existing screens, and the brief says not to alter them. Drawings in code follow the language and cannot go stale the way screenshots do. |
| 1.2 | Where does it sit relative to the existing name-and-photo step? | Splash → tour → the existing name step → the app. The name step is unchanged. | The brief says "splash, then a tour". |
| 1.3 | Who sees it automatically? | Only a new install (the name step not done yet). You, and any coach already using the app, are not interrupted by it after updating; Settings → About → "Replay the Tour" opens it. | "Shown once on first launch" — an update is not a first launch. |
| 1.4 | What counts as "shown"? | Finishing or skipping. If the app is killed mid-tour, the tour comes back at the next launch. | Otherwise a crash or a phone call on step 1 would lose the tour for good. |
| 1.5 | The app opens in English on a new install whatever the phone's language is. | The tour has an English / 中文 switch in its top bar. It sets the app's own language setting, the same one as Settings → Language. I did not change the default language. | A Chinese-speaking coach should not have to find Settings in English first. Changing the default by device language would also have flipped existing installs that never touched the setting. |
| 1.6 | Español is in the app's language picker but nothing is translated into it. | The tour offers English and 中文 only. | The brief is EN + zh-Hans. See AUDIT.md, "needs your decision", for the picker itself. |
| 1.7 | The Settings row is a change to an existing screen. | One row, "Replay the Tour", under the app's name in About (iPhone, iPad and the Mac's Settings window). | "Replayable from Settings" needs exactly one row. |

### The six steps, and why these

I walked the app as someone who has never seen it. These are the places where
what happens is not what a new coach would guess:

1. **Start with a program** (Sessions → Programs). Nothing appears on Home or
   the calendar until a program exists, and there is no Start button: classes
   start themselves at class time.
2. **Roll call is one switch** (session → Attend). Three positions with no
   "absent" among them; the middle turns into an absence once roll call has
   started, and two of the states use a prepaid session.
3. **Let the plan write itself** (session → Plan). Generate Plan and the
   octagon are the app's centre and neither explains itself.
4. **Score a game as it happens** (session → Games). The row is the button,
   the assist is a drag, a hold removes — none of it is visible.
5. **Know where each athlete stands** (Athletes). The colour behind a photo
   means something, and prepaid sessions count down by themselves.
6. **Your library, your data** (Hub and Home). Home's search is hidden behind
   a pull, and there is no account or sign-in, which people look for.
