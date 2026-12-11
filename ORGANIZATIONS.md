# Two organizations — the plan

Written 11 December 2026, at Luther's request: "plan it. At this point what
matters most is that no data is lost, and that the job is implemented properly
to avoid any errors down the road."

The need: Luther will coach for two organizations at the same time. Each has
its own coaches, athletes, classes, sessions, venues and money. The drills
library and the plays are shared. He wants to see one organization or both
(Settings, and the Sessions page).

## Status — 11 December 2026 (overnight, Luther: "accept all … you're in charge")

Luther accepted every recommendation below and approved the schema change.
Everything that existed belongs to organization 1 (the home organization);
nothing from the second organization exists yet.

BUILT: phases 0–6 (commits on `claude/player-study` — the branch every
session here commits to; a separate branch would have moved the checkout
other sessions use). Phase 0's backup is
`~/HoopwiseBackups/2026-12-11-before-organizations` (the iPhone's Production
store, read-only) with a census file beside it. The Mac's store could not be
copied from the terminal (macOS protects the app group); the iPhone copy is
the same iCloud data.

NOT DONE — PHASE 7, YOURS (the order matters):
1. DONE 11 Dec 2026, 07:20: the Mac debug build ran with
   `HOOPWISE_INIT_CLOUDKIT_SCHEMA=1` and logged "schema: initialized in
   Development — 27 record types" (a temporary empty store; sample records
   written to Development and deleted). Development now has every field,
   the five `organizationId` columns included.
2. DONE 11 Dec 2026: Luther deployed the schema Development → Production in
   CloudKit Console.
3. DONE 11 Dec 2026: TestFlight 3.0 (280) iOS and 3.0 (281) Mac uploaded
   (clean export of 9c6bbbf). Install on the Mac first, then the iPhone and
   iPad.
4. Only when all three run it: Settings → Coaching → Organizations → Add an
   organization.

Known gaps (small, none touch data): notifications and widgets do not yet
name the organization in their text; the video overlay templates and the
game recap page draw no organization logo; Home's pinned teams and the Mac
sidebar's Up Next list show both organizations whatever is selected.

Read the rest top to bottom before changing anything here.

---

## The five rules that keep data safe

1. NO MIGRATION. Nothing that exists today is rewritten. A record whose
   organization field is EMPTY belongs to the HOME organization — the one whose
   name and logo are in Settings today. So on the day the build ships, every
   athlete, class, session, contract and payment is exactly where it was, and
   no record is uploaded again. Only records made for (or moved to) the second
   organization ever carry an id.
2. THE FILTER ONLY HIDES, NEVER WRITES. The lists every writer and every
   background job reads (`cachedStudents`, `cachedSessionEvents`, `programs`,
   `students` …) keep holding EVERYTHING. The switch reads a separate, new
   projection that only screens use. A screen that has not been moved onto it
   yet shows everything — the failure mode is "shows too much", never "hides"
   or "charges".
3. ONE WRITER FOR THE ORGANIZATION FIELD. No whole-record save
   (`updateStudent`, `updateProgram`, `updateTeam`, `updateLocation`,
   `updateStaffCoach`, `updateSessionEvent`) ever writes it. Only
   `setOrganization` does, field by field. A stale copy of an athlete saved
   from an open screen can therefore never move them back.
4. NOTHING IS HIDDEN WITHOUT A WAY BACK. "Both" always shows everything. An id
   that names no organization the app knows reads as HOME and is counted in
   the census. An organization can be deleted only when nothing belongs to it.
5. NO RECORD FOR THE SECOND ORGANIZATION UNTIL EVERY DEVICE RUNS THE NEW BUILD.
   An older build does not know the field. Until the iPhone, iPad and Mac all
   run the build, everything stays HOME and nothing can go wrong.

And the rule from before: backups and a rehearsal on a copy of the real data
come before the build ships.

---

## What the data looks like

### Organizations themselves — no new record type

Each organization is ONE `SDDrillMedia` row with no drill, exactly like the
organization identity is today (`OrganizationIdentity`, caption
`hoopwise-org:` + JSON, logo in `remoteURL`). The HOME organization IS today's
row (`OrganizationStore.recordId`) — it is not copied or renamed. A second
organization is a second row with its own id. The identity JSON gains `color`
use (already stored, unused) and an optional `shortName` is already there —
both are what the switcher and the row tags show.

Media rows are only ever read through their drill, so no screen of this or an
older build lists these rows. They sync like any row. No schema change here.

### The organization field — the schema change (needs Luther's approval, rule 5)

`organizationId: UUID?` — optional, defaults to nil, no unique constraint, not
a relationship — on:

| record | why it needs its own |
|---|---|
| `SDStudent` | an athlete belongs to one organization |
| `SDProgram` | a class belongs to one organization; its sessions, phases and contracts follow it |
| `SDTeam` | a team belongs to one organization |
| `SDLocation` | venues belong to one organization |
| `SDSessionEvent` | ONLY for a session with no class and no team (a one-off). Sessions of a class follow the class and leave it empty |
| `SDStaffCoach` | ALREADY HAS IT (`organizationId`, July 2026 schema, never written — `FlightyCoachProfileView` passes nil). The census checks real data holds no stray values before it is used |

Everything else is DERIVED, never stored, so it can never disagree:

| question | answer, in this order |
|---|---|
| a session | its class's → its team's (`curriculum.teamId`) → its own field → HOME |
| a contract | its class's → its athlete's → HOME |
| a phase | its class's |
| a player record, a reminder tagged to athletes | the athlete's |
| a reminder tied to a session | the session's |
| a reminder tied to nothing | shown in both |
| anything with an unknown id | HOME (and counted) |

### What stays shared (no field, never filtered)

The drills library and personal drills, drill series, plays and their footage,
Film Study and studied players, the Guide, age categories, phase templates, the
coach's own profile (`SDCoach`), app settings, the rating preset (one — it is
how Luther rates, not the organization), the play drawing style.

### The schema deploy

All five new fields in ONE pass (rule 7: one deploy, one release):
1. Add the fields; run the app once in Debug.
2. Run `HOOPWISE_INIT_CLOUDKIT_SCHEMA=1` on the Mac so every field exists in
   Development.
3. Luther deploys Development → Production in CloudKit Console by hand.
4. Only then upload the TestFlight build.

Skipping step 3 makes the release build write fields Production does not know,
which fails without any message. The ship checklist (phase 7) repeats it.

---

## One authority: `OrganizationScope`

`Hoopwise/Services/OrganizationScope.swift` — pure, like `SessionPrivacy`. It is
the ONLY place that answers "which organization does this belong to?" and "is
this visible under the current selection?". Every screen, output and the
connector call it; nothing re-derives the table above. It goes into CLAUDE.md's
canonical session-layer table:

| question | authority |
|---|---|
| which organization? | `OrganizationScope` (empty = home) |

`OrganizationSelection` — `.all` or `.only(id)` — is a DEVICE setting
(UserDefaults `organization.selection`), not synced: the iPad can show one while
the phone shows both. It starts on `.all`, so the first launch looks exactly
like today. It posts `.hoopwiseOrganizationChanged` (not an `@AppStorage` read
in Home — see the Home redraw trap in CLAUDE.md).

Greppable rule for new code, added to CLAUDE.md: NEVER read `organizationId ==
nil` anywhere but `OrganizationScope`.

---

## Where the filter sits (rule 2, built so it cannot be broken)

- `SwiftDataManager` keeps every existing list complete and its meaning
  unchanged.
- NEW: `dataManager.scoped` — a small value (`students`, `programs`,
  `sessionEvents`, `contracts`, `staffCoaches`, `locations`, `teams`,
  `reminders`) worked out from the complete lists and the selection, once per
  cache refresh or selection change, never per read.
- Screens move onto `scoped` ONE AT A TIME. The ~500 places views read the
  lists fall into two kinds, and only the second changes:
  1. LOOKUP BY ID (open this athlete, the class of this session) — unchanged.
     Opening something always works whatever the selection.
  2. LISTS, PICKERS AND TOTALS (the calendar, the classes list, the Athletes
     list, search, Revenue, pickers) — move to `scoped`.
- INSIDE an object, the object decides: Add Athlete on a class offers that
  CLASS's organization, whatever the switcher says. A class's roster, a team's
  roster, a session's pickers follow the record, not the selection.
- A LINT TEST fails if any file under `Managers/` or `Services/` (the writers,
  the automation, the reconciler, redemption, census, export) reads `scoped`.
  The rule is then enforced by the build, not by memory.

---

## The phases

### Phase 0 — the safety net (before any code)

1. Full backups, kept outside the repo in a dated folder, read-only:
   - a `.hoopwise` bundle exported from the app;
   - a copy of the Mac's store files (`production.store`, `-wal`, `-shm` and
     the `.production_SUPPORT/_EXTERNAL_DATA` folder) taken with Hoopwise
     QUIT;
   - the iPhone's store files via `devicectl device copy from
     --domain-type appGroupDataContainer` (Library/Application Support).
2. Baseline census: counts of every record type, plus every athlete's charged
   sessions and payments total, written to a file beside the backup. This is
   what phase 7 compares against.
3. Luther's answers to "Decisions" at the end of this file.

CHECK: the three copies exist and open; the census file exists.

### Phase 1 — the fields and their one writer

1. Add the five `organizationId` fields; the struct models (`Student`,
   `Program`, `Team`, `Location`, `SessionEvent`) carry them; `from(_:)`
   copies them; the hand-listed update functions DO NOT.
2. `setOrganization(_ id: UUID?, ofStudent/ofProgram/ofTeam/ofLocation/
   ofStaffCoach/ofSession:)` — field level, records a revision, one save.
3. Tests:
   - a round trip through `from` keeps the field for each type;
   - REFLECTION GUARDS (like `SessionRoundTripTests`): each whole-record
     update applied with a copy whose organization differs leaves the STORED
     organization unchanged;
   - nil reads as home; an unknown id reads as home.
4. THE REHEARSAL (DEBUG `HOOPWISE_ORG_REHEARSAL=<path to a copied store>`, Mac,
   second instance, like `HOOPWISE_MOVE_REHEARSAL`): copies the store to a
   temporary folder, opens it with the new schema (SwiftData adds the empty
   column), compares every attribute of every row with the source using the
   production move's comparer, counts external-data files, confirms every
   record reads as HOME, logs the report and quits before any real store
   opens. Run on the Mac's AND the iPhone's backup copies.

CHECK: all tests pass; rehearsal reports equal counts, 0 mismatched rows, 0
records outside home, on both copies.

### Phase 2 — `OrganizationScope` and the selection

1. The service, the precedence table above, the selection setting.
2. `OrganizationIntegrity` census (pure, report-only, like `SessionIntegrity`):
   counts per organization per type; unknown ids; stray `SDStaffCoach` values;
   cross-organization links (an athlete of one organization on the roster of
   another's class, a contract whose class is in another organization than its
   athlete, a mixed team roster). DEBUG `HOOPWISE_ORG_CENSUS=1` writes it to the
   App Group caches.
3. Tests for every row of the precedence table.

CHECK: tests pass; the census on the rehearsal copy shows everything home and
no stray staff coach values (if there are, they are listed and decided on
before going further).

### Phase 3 — the projection and the proof that writers never see it

1. `dataManager.scoped`, rebuilt on refresh and on selection change.
2. The lint test (no `scoped` under `Managers/` or `Services/`).
3. AUTOMATION UNDER A SELECTION — tests that select organization B only, then
   run, against data in BOTH organizations:
   - `AttentionEngine.runAutomation` (auto-close and inferred absences);
   - `SessionReconciler` and duplicate detection;
   - `setStudentEnrollment` / `addStudentEnrollment` / `removeStudentEnrollment`;
   - `redeemPrivateAttendance` and the skip / delete refunds;
   - the Guide fill, plan shift, program session sync;
   and assert organization A's records end exactly as they do with `.all`.
4. A ledger of every list / picker / total read site (file:line, kind), so
   nothing is missed and progress is visible.

CHECK: lint test and automation tests pass. Nothing on screen has changed yet.

### Phase 4 — the screens

1. SETTINGS → ORGANIZATIONS (new page): the organizations (name, short name,
   colour, logo — the existing identity editor, per organization), Add, the
   counts in each, Delete only when empty. "Your Organization" on the Staff &
   venues page edits the organization being shown.
2. THE SWITCHER: one control, "Both · <A> · <B>", in Settings and as a chip in
   the headers of Sessions, Athletes and Home (and the Mac sidebar). It is the
   same device setting everywhere. In Both, list rows carry a small dot in the
   organization's colour.
3. Move onto `scoped`, one screen per commit, each looked at on the iPad mini
   simulator: the Sessions calendar and classes list, the Athletes list, Home
   (today's sessions, cards, today's athletes, pinned teams), Home search, Hub
   teams, Staff & venues, Revenue and the Hub's private clients, archived
   classes, the class list sheet.
4. CREATION ASKS WHEN IT CANNOT KNOW. When there are two organizations:
   New Athlete, New Class, New Team, a venue, a staff coach and a one-off
   session take the selected organization, and ASK when the selection is
   Both. A class session takes its class's; a private client's own class is
   made in the athlete's organization (`SessionCreation` gains the organization
   in `plan`; `.unassigned` must state one). Pickers inside a class or team
   offer only its organization's people and venues.
5. MOVE TO ANOTHER ORGANIZATION (for data that already belongs to the second
   organization on the day it ships): on a class, an athlete, a team, a venue,
   a coach. It says first what moves ("U10 Tuesday, its 46 sessions and 12
   athletes who are in no other class of <A>"), goes through `setOrganization`
   only, and can be moved back. Sessions, contracts and phases need no move —
   they follow their class.

CHECK per screen: it shows the right records under A, B and Both; Both is
identical to today; UI tests for the switcher, a create flow and a move.

### Phase 5 — what leaves the app

1. IDENTITY PER ORGANIZATION: `OrganizationStore.identity(for:)` and
   `logo(for:)`. About eighty places in thirty files draw the name or logo
   (`withAcademyLogo`, `AcademyLogo`, `academyName`, `OrganizationStore.`):
   each passes the organization of what it draws — the athlete's for player
   cards, progress reports, posters, shot-chart cards; the team's for team
   posters and play sheets; the session's for game stats sheets; the class's
   for the Parent Guide and Guide sheets; the contract's for statements and
   agreements. A Hub play sheet with no team uses the selected organization,
   else home.
2. ALWAYS BOTH, NEVER FILTERED: notifications, Live Activities, widgets,
   Apple Calendar, and the "needs your attention" list. A class must never be
   missed because the app was showing the other organization. Where it helps,
   they name the organization (the short name before the class).
3. Revenue: each organization's own, and a total in Both.
4. Class list spreadsheet: import asks which organization; export exports the
   one shown.
5. `.hoopwise` bundle export: one organization at a time, so a bundle shared
   with one organization's coaches never carries the other's athletes.
6. The Claude connector: every list returns the organization; create tools
   take `organization` and are refused when it cannot be derived and two
   exist; list tools take an optional filter. Tool descriptions say so.

CHECK: a player card, a progress report, a game stats sheet and a statement
rendered for an athlete of each organization show the right name and logo;
connector verified over HTTP on the Mac demo copy.

### Phase 6 — the audit

1. Every creation path (grep `SessionCreation`, `addStudent`, `addProgram`,
   `addTeam`, `addLocation`, `addStaffCoach`, the connector's create tools,
   the class list import, the bundle importer) lands in the right
   organization. Each has a test.
2. Every cross-organization link the census can report has a defined
   behaviour (refused at the picker, or allowed — see Decisions).
3. An independent review (a reader that did not write the code) of the
   writer / automation split and the precedence table.
4. CLAUDE.md gets its section: the rules above, the authority, the traps met.

CHECK: census on the demo store with two organizations is clean; review
findings fixed.

### Phase 7 — shipping, in this order

1. Backups again, the same day (phase 0, step 1).
2. Rehearsal again on those copies — 0 mismatches.
3. `HOOPWISE_INIT_CLOUDKIT_SCHEMA=1` on the Mac; Luther deploys Development →
   Production in CloudKit Console.
4. Archive and upload iOS and Mac builds (one build number).
5. Install on the Mac first. Settings → Organizations shows every record in
   home; the counts equal the phase 0 census; Revenue for the last months is
   unchanged.
6. Install on the iPhone and the iPad. Same check.
7. Only now create the second organization and start using it (rule 5).
8. For a week, CloudSyncMonitor shows no export errors.

ROLLBACK: nothing was rewritten, so going back to the previous TestFlight
build works. Anything made for the second organization then shows mixed in
with the first (the old build ignores the field) — visible, not lost — and
returns to its place when the new build is reinstalled. The new fields stay in
the schema, unused, which costs nothing.

---

## Risks and what stops each one

| risk | what stops it |
|---|---|
| a background job or writer acts on a filtered list and clears, charges or deletes in the other organization | rule 2; the lint test; the automation-under-a-selection tests |
| a stale screen copy moves a record back to the wrong organization | rule 3; reflection guards |
| data looks lost | nil = home, unknown = home, Both shows everything, census, delete only when empty |
| an older build drops the field | rule 5; nil = home means even a dropped field only moves a record to home, never out of sight |
| the Production schema is not deployed | phase 7 step 3 before step 4 |
| a printed card or statement carries the wrong organization's name | every renderer is given the organization of its subject; phase 5 check |
| a reminder, class alert or widget is hidden by the switch | they never read the selection |
| one organization's data leaves in a bundle shared with the other | export per organization |

---

## Decisions for Luther (my recommendation first)

1. CAN AN ATHLETE BELONG TO BOTH ORGANIZATIONS? Recommended: NO — one
   organization each, and pickers offer only that organization's athletes. If
   it happens, a "Move" puts them where they train. Saying YES is possible but
   touches money: a shared session balance would have to be kept from being
   charged by the other organization's classes, which changes the one
   redemption authority.
2. YOU appear in both organizations' staff lists (your own coach row counts as
   both). Recommended: yes.
3. SCHOOLS (the children's schools) are shared; VENUES belong to one
   organization. Recommended: yes.
4. FILM STUDY and studied players are shared (your own study); clips filed to
   an athlete go into that athlete's vault as now. Recommended: yes.
5. ONE rating preset for both (it is how you rate). Recommended: yes.
6. Alerts, Live Activities, widgets and your calendar always show both.
   Recommended: yes.
7. The switch is one choice per device (Settings and a chip on Sessions,
   Athletes and Home), starting on Both. Recommended: yes.
8. Does any of today's data already belong to the second organization? If so,
   phase 4's Move does it after shipping — nothing is done to it before.

Approval needed before phase 1: the schema change (five optional fields), per
CLAUDE.md rule 5.

---

## How to run the work

- One session, phase by phase, Opus 5.5 at high effort; extra high (xhigh) for
  phase 3 and the rehearsals. No parallel agents: the phases depend on each
  other, and parallel agents have hit the usage limit before.
- A branch `claude/organizations` from `main` once the current branch's work
  has landed. No worktrees (CLAUDE.md). Builds through `~/.claude/bin/xcb`.
- Nothing installed on Luther's devices except TestFlight builds.
- One commit per step, each with its tests. TestFlight only at phase 7.
