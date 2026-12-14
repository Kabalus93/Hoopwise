# HoopWise for Mac, native: design spec

Draft 1, 14 Dec 2026. Open forks are marked **[Q n]** and listed in
QUESTIONS.md. The recommended answer is what this spec draws.

The aim: a coach opening this app should believe Apple made it. That means
system components, system materials and current macOS conventions first:
`NavigationSplitView` with a real source list, a unified customisable toolbar,
`.inspector`, `Table`, `Settings`, `Commands`, `WindowGroup(for:)`, `ShareLink`,
`NSPrintOperation`, Quick Look. AppKit only where SwiftUI can't reach the
standard: the court and timeline canvases' pointer and key handling, the print
panel, the window-tab and restoration details, the sharing picker.

## 1. What came from where

| Reference | What was taken | Where it goes |
|---|---|---|
| Calendar | Day / Week / Month / Year views, events coloured by calendar, double-click an empty slot for a quick event, drag to move or resize, an inspector for the selection, ⌘T for today (standard there) | Calendar |
| Contacts | Groups column → indexed list → card; Edit mode on the card (⌘L) that commits on Done; groups as smart filters | Athletes, Staff & Venues |
| Stocks | Dense rows readable at a glance (name, figure, sparkline); list + detail + chart; numbers in monospaced digits; one colour for up and one for down | Revenue & clients; athlete numbers; class Insights; leaderboards |
| TV | Shelves of large, media-forward tiles; a hero for the thing to resume; hover previews | Hub (as Library home), Film library, Plays library, Teams |
| Maps | The content fills the window and panels float over it, collapsible, translucent; the window is the map | Coach Board, play page, court views |
| Pixelmator Pro / Motion | Canvas first; a tool palette with single-key tools; an inspector that follows the selection; nothing modal; a timeline under the canvas | Play editor, drill drawing, film cutting and reels |
| Journal | Calm writing; entries on a timeline with dates in the margin | Session notes, recaps, contact log |
| Linear | ⌘K command palette that does everything; keyboard first; speed; shortcuts shown in menus and tooltips | Command palette; roll call and live scoring by keyboard |
| Things 3 | Quick entry that never interrupts; restraint (few colours, lots of space, nothing shouts) | Quick add (reminders, notes, sessions); overall restraint |
| FastDraw | Speed of drawing a play: pick a formation, draw lines straight from players, auto-number, print a sheet in one step | Play editor defaults, sheet export |
| Hudl | How coaches work film: mark in/out with keys, tag clips as you go, filter clips by tag, send a reel to a player | Film cutting, clip tags, reels, "Send to" |

Nothing is copied: no layouts, artwork or names from these apps.

## 2. Window model

| Window | Scene | Opens from | Restored on relaunch |
|---|---|---|---|
| Main window | `WindowGroup`, tabs allowed (⌘T new tab) | launch, ⌥⌘N | yes: sidebar place, selection, column widths, inspector state |
| Session | `WindowGroup(for: SessionID)` | double-click / "Open in New Window" on any session | yes |
| Athlete | `WindowGroup(for: AthleteID)` | same | yes |
| Class, Team | `WindowGroup(for:)` each | same | yes |
| Play editor | `WindowGroup(for: PlayKey)` | "Edit" on a play, double-click a play | yes, with the step on screen |
| Drill | `WindowGroup(for: DrillID)` | same | yes |
| Film editor / Reel editor | `WindowGroup(for:)` each | same | yes, with playhead position |
| Coach Board | `Window` (single) | ⇧⌘B, sidebar, palette | yes |
| Live Game | `WindowGroup(for: GameRef)`, full screen capable | Start / Resume game | yes (resumes the game; clock paused) |
| Settings | `Settings` (tabbed) | ⌘, | standard |
| Command palette | a panel over the key window | ⌘K | no |
| Quick Add | a small floating panel | ⌥⌘R (reminder) / toolbar + | no |

Minimum sizes: main 900 × 600; session 760 × 560; editor windows 960 × 640;
live game 900 × 600. Every window supports full screen (⌃⌘F). Item windows open
at the size they were last closed at.

Selection in the main window shows the item in the detail column; double-click
or ⌥⏎ opens it in its own window (like Mail). Dragging an item out of a list onto
the desktop of the app (tab bar, empty space) opens it in a new window.

## 3. Main window

### Sidebar (source list, collapsible ⌃⌘S)

```
[Organization ▾]            (only with two organizations)
TODAY
  ◉ Today                ⌘1
  ◉ Calendar             ⌘2
PEOPLE
  ◉ Athletes             ⌘3
  ◉ Classes              ⌘4
  ◉ Teams                ⌘5
  ◉ Revenue & Clients    ⌘6
  ◉ Staff & Venues
LIBRARY
  ◉ Plays                ⌘7
  ◉ Drills               ⌘8
  ◉ Film                 ⌘9
  ◉ Guide                ⌘0
  ◉ Glossary
UP NEXT                    (next six sessions; drop drills / plays onto them)
  Tue 17:00 U10 Development
  …
PINNED                     (anything pinned: a team, a play, an athlete)
```

SF Symbols, system sidebar rows, counts as trailing badges where a number
helps (Today: things needing you; Calendar: sessions today). Up Next rows are
drop targets (the film room's best idea, kept). Sections collapse; the sidebar
width is remembered. **[Q 10]** on ⌘-number assignments.

### Toolbar (unified, customisable)

Left: sidebar toggle, back / forward (history per window), the place's title.
Centre: a context control for the place (Calendar: Day | Week | Month | Year;
Plays: grid / list; Athletes: none). Right: + (New, with a menu of everything
newable), Share, the inspector toggle, Search (system `.searchable` in the
toolbar with suggestions: recent searches, then athletes, classes, plays,
drills, sessions as tokens). Users can rearrange via View ▸ Customize Toolbar.

### Inspector (⌥⌘I)

`.inspector` on the right, follows the selection, remembers its width and
whether it is shown, per place.

## 4. Screens

Every screen below gets: an empty state (what it is, one button to make the
first thing), a loading state for anything over 200 ms, an error state with a
retry and what went wrong in plain words. Every list supports Shift / ⌘
multi-select with batch actions in the context menu and the menu bar.

### 4.1 Today
Journal + Calendar's day. One calm column, max 760 pt, centred:
- NOW / NEXT: the live or next session, its time, venue, roll-call progress
  ("6 of 12 marked"), Open (⏎). A live session shows its countdown.
- NEEDS YOU: the attention rules as plain rows with a reason and a deadline,
  each with its one action; snooze / dismiss in the context menu (the Mac
  already had them; the phone never did).
- REMINDERS: a Things-style list, checkbox, due date, tagged athletes;
  quick-add line at the bottom (Return saves, "@" tags).
- TODAY'S ATHLETES: the roster cluster of the next session, small.
- Pinned team and play cards when pinned.
Inspector: the selected row's detail (athlete, session).

### 4.2 Calendar
Calendar.app's model. Toolbar: Day | Week | Month | Year, ‹ Today ›.
Left pane inside the content (collapsible): mini-month + CLASSES list with
checkboxes to show / hide each class, plus Private lessons, Team practices,
Games, One-offs. Sessions are drawn as events in the class colour, with format
icon, a strike for skipped, a dot when roll call is incomplete.
Double-click empty time = quick new session popover (class, time, length,
venue prefilled from the class); drag an event = move (asks when the class's
rule would move other sessions too); drag its edge = change length.
Inspector: the selected session (when, where, class, phase, type, roster count,
plan summary, games, notes excerpt) with Open.

### 4.3 Session (detail column or its own window)
Header: title (derived), class colour bar, status · format · date · time ·
venue, Guide place when following the Guide.
Toolbar segmented: Plan · Roll Call · Games · Notes (⌥⌘1–4).
- PLAN (Things + Pixelmator): blocks (Warm-up · Skills · Game, or the Guide's
  Blocks 1–3) as sections of a list; rows = drill, minutes, tracked-drill line,
  rating mark; drag to reorder within and between blocks; Delete removes;
  ⌘D duplicates. "Add drills" opens a library browser sheet with multi-select
  (Space = Quick Look the drill). Plays & rules, clips (private), game-day
  lineup / calls / opponent, game-prep, assessment tests, recovery: the cards
  the session type calls for. Generate Plan sheet. Inspector: plan balance
  octagon, rationale, phase gaps.
- ROLL CALL (Stocks density + keyboard): a `Table` — photo, name, second name,
  mark (Excused · — · Present), focus, contract (balance ring + "3 left"),
  medical flag. Keys: ↑ ↓ move, P present, E excused, Delete / ⌫ clear,
  ⌘A select all, then P marks every selected; ⌥⌘P All present (asks, with the
  money consequence). Marks batch exactly as today (pendingMarks → one write).
  Space = Quick Peep of the athlete (a popover card, not a sheet).
- GAMES: games as rows (Final / Live / Ready, score, top performers); the
  leaderboard `Table` (sortable columns, Per game / Totals, scope); this
  session against their usual; analytics. New Game = setup sheet; Start /
  Resume opens the Live Game window.
- NOTES (Journal): a writing column (autosaves as today) beside REMINDERS
  for this session; previous session's notes; How did it go; Player of the
  session.

### 4.4 Live Game (own window, full-screen first)
The iPad court board, rebuilt for pointer and keys. Two team panels, the
scoreboard and clock on top, the stat island between.
- Pointer: click = miss (Tap = miss scheme) / basket (Classic); press and hold
  with the fill = basket; drag onto a teammate = assist; onto an opponent =
  turnover / steal; drag an island chip onto a player.
- Keyboard (Linear): every floor player has a number (left team 1–5, right
  6–0), shown on the card. Select with the number, then: Return basket,
  M miss, R rebound, A then a number = assist, S steal, B block, T turnover,
  F foul. 1 / 2 / 3 with ⌥ = basket value. Space = clock. ⌘Z undo. Esc cancels
  a half-typed command. The footer line shows the command being typed.
- Player order modes, quarters, subs, planned subs, team fouls, the opponent
  score pad: as today.

### 4.5 Athletes (Contacts)
Three columns: GROUPS (All · each class · each team · Private clients · levels ·
smart groups: no photo, no contract, not evaluated, low balance) | the
indexed list (A–Z by pinyin with the index rail; Chinese first in Chinese) |
the card.
The card: header (photo, names, class, level pill, badge, school grade);
a Stocks-style figures row (attendance %, sessions left, PPG / RPG / APG, games,
rating average) with sparklines; then sections: Contracts · Player card ·
Skills (octagon + the eight ratings; growth) · Why this graph · Shooting (map +
trend) · Tracked drills · Games (table) · Attendance (history table) · Guide
ratings · Media (grid) · Reminders · Contact with the family · Notes · Health
and safety. Edit (⌘L) turns the card's fields editable in place; Done commits
(one undo step); Esc cancels.

### 4.6 Classes
List grouped by weekday (Private lessons, No fixed day after) | detail:
header, Schedule (next session, ahead, Add weeks), Phases as a horizontal
timeline across weeks (Motion), Phase balance, Roster `Table`, Insights
(Stocks table), Guide card, Group fit. Inspector: the class's settings (the
Edit Class form) and the selected phase.

### 4.7 Teams (TV)
A shelf of team tiles (badge, colour, roster cluster, next game). Team detail:
hero, Focus now, Playbook shelves (one per section), Roster `Table`, Game Day,
Practices, Media.

### 4.8 Revenue & Clients (Stocks)
Left: months as rows (total, a sparkline of the year, change vs the month
before). Detail: the month's chart, breakdown (bundles, pay as you go, group
balances), the clients table (ringed photo, bundle left, last session, next
session, renew flag), classes. Inspector: the selected client's contract page.

### 4.9 Staff & Venues (Contacts)
Groups: Coaches · Venues · Schools · Organizations | list | card, Edit mode.

### 4.10 Plays (TV + Pixelmator)
Library: shelves by group (Offense: Transition, Set series, Triggers, Actions,
Concepts, Motion, Against a zone, Dead ball; Defense: Man, Zone, Press; Other)
with large thumbnails; hover plays the first step silently; grid / list.
Play page: the step player fills the detail (Maps: the court is the content),
floating step bar, the play's facts and footage in the inspector.
PLAY EDITOR (own window): canvas fills the window; TOOL PALETTE floating at the
left (tools with their single-key shortcuts: V C D P F H S X B A O K E);
INSPECTOR on the right following the selection (step, line, player, defender,
area, tool options, defense scheme, offense sets); STEPS strip + scrub bar +
transport at the bottom (Motion's timeline). Nothing modal: wrinkle /
variation from here, presets, defense mode are inspector controls.

### 4.11 Drills
Filter column (skills, age, block, type, source, order) | grid or list (Finder
view styles) | drill page. Space = Quick Look of the drill (diagram + how it
runs). Drawing a drill opens the play editor in drill mode.

### 4.12 Film (TV + Motion + Hudl)
Library: shelves (Continue editing · Films · Reels · Players studied · Recently
filed). Film cutting window: viewer, whole-film bar, zoomed strip, I / O to
mark, tags as you go (Hudl), clips list with filters. Reel editor: viewer,
tracks timeline (Moments · Draw · Film · Voice), inspector, mark-up tools over
the paused picture. Player Study pages under "Players studied".

### 4.13 Guide
Finder column browsing: Ages | Levels (C · B · A) | Phases | Skills, the page
on the right. Sheets via Print / Export.

### 4.14 Glossary
Dictionary-style: search field, sections list, the entry; related terms as
links.

### 4.15 Coach Board (Maps)
Its own window. The court fills it; the tool palette, steps strip and
inspector float as panels that collapse (⌥⌘I, ⌥⌘T for tools). Autosaves
(device-local, as today). Save as Play / Save as Drill in the File menu.

### 4.16 Settings (tabbed)
General (appearance follows the system, language, text size, Spotlight,
notifications) · Coaching (rating preset, game scoring, plan defaults, photo
backgrounds) · Plays (drawing style, pencil-free defaults, advantage map) ·
Organizations · Sync & Data (iCloud status from CloudSyncMonitor, backup,
import / export, class list) · Claude (Claude in the app key, Claude Desktop
connector setup, data minimisation) · About.

### 4.17 Command palette (⌘K)
Linear's model: one field; results grouped Actions · Go to · Athletes ·
Sessions · Classes · Teams · Plays · Drills · Glossary; ↑ ↓ ⏎; ⌘⏎ opens in a new
window; ">" filters to actions only; the shortcut of every action shown at the
right. Every menu command is also a palette action.

## 5. Menu bar

Every action in the app is a command here, enabled only when it applies to the
key window's selection. Contextual menus (Session, Athlete, Play, Film…) appear
in the menu bar only when their kind of item is key.

**HoopWise**: About HoopWise · Settings… ⌘, · Services · Hide ⌘H · Hide Others
⌥⌘H · Quit ⌘Q

**File**: New Session ⌘N · New Athlete ⇧⌘N · New Window ⌥⌘N · New Tab ⌘T ·
New ▸ (Class ⌃⌘C, Team, Play ⌃⌘P, Drill, Reminder ⌥⌘R, Film import…) · Open in
New Window ⌥⏎ · Close ⌘W · Close Window ⇧⌘W · Import ▸ (Class list…, HoopWise
bundle…, Film…, Photos…) ⇧⌘I · Export ▸ (Class list, HoopWise bundle, Player
cards, Stats sheet, Play sheet, Progress report, Statement, Agreement…) ·
Share ▸ · Export as PDF… · Page Setup… ⇧⌘P · Print… ⌘P

**Edit**: Undo ⌘Z · Redo ⇧⌘Z · Cut / Copy / Paste / Paste and Match Style ·
Delete ⌫ · Duplicate ⌘D · Select All ⌘A · Find ▸ (Find ⌘F, Find Next ⌘G, Find
Previous ⇧⌘G, Use Selection for Find ⌘E) · Search Everything ⌘K · Spelling,
Substitutions, Speech, AutoFill, Emoji (system)

**View**: Show / Hide Sidebar ⌃⌘S · Show / Hide Inspector ⌥⌘I · Show / Hide
Toolbar ⌥⌘T · Customize Toolbar… · as Grid / as List · Day / Week / Month /
Year (Calendar, ⌥⌘1–4) · Plan / Roll Call / Games / Notes (session, ⌥⌘1–4) ·
Zoom In ⌘+ · Zoom Out ⌘− · Actual Size ⌘0 (canvases) · Enter Full Screen ⌃⌘F

**Go**: Back ⌘[ · Forward ⌘] · Today … Film ⌘1–⌘9 · Guide ⌘0 · Go to Today
⌥⌘T (Calendar) · Next Session ⇧⌘T · Open Quickly ⌘K

**Session**: Mark Present P · Mark Excused E · Clear Mark ⌫ · All Present ⌥⌘P ·
Add Athlete… · Manage Roster… · Generate Plan… ⌥⌘G · Add Drills… · New Game ⌃⌘G
· Resume Game · Complete Session · Skip Session… · Mark Scheduled · Edit
Details… ⌘L · Restore Earlier Version… · Print Player Cards… · Add Session
Photos to Athletes… · Delete Session

**Athlete**: Edit ⌘L · Evaluate… · Set Focus ▸ · Log Contact… · Player Card… ·
Progress Report… · Add to Class… · Add to Session… · Media ▸ · Drawn Face… ·
Delete Athlete…

**Play** (editor key): Tools ▸ (single keys) · Previous Step ⌘[ · Next Step ⌘] ·
Add Step ⇧⌘= · Delete Step · Play /
Pause Space · Wrinkle from Here · Variation from Here · Defense ▸ · Offense Set ▸
· Drawing Style ▸ · Advantage Map · Lanes · Export Play Sheet…

**Film** (editor key): Mark In I · Mark Out O · Add Clip ⏎ · Split ⌘B · Add
Moment K · Play / Pause Space · J / K / L shuttle · Frame Back , · Frame
Forward . · Speed ▸ · Loop Selection ⇧L ·
Record Voice… · Send Reel… · Export Video…

**Game** (live key): Clock Start / Stop Space · Basket Value 1 / 2 / 3 (⌥1–3) ·
Undo ⌘Z · Who's Up ▸ · Substitute… · End Quarter · Next Game · Stats by Quarter ·
Recap · Export Stats Sheet…

**Window**: Minimize ⌘M · Zoom · Tile ▸ · Coach Board ⇧⌘B · Show Previous Tab
⌃⇧⇥ · Show Next Tab ⌃⇥ · Move Tab to New Window · Merge All Windows · Bring All
to Front · the open windows

**Help**: HoopWise Help · Keyboard Shortcuts ⌘/ · Set Up Claude Desktop… ·
What's New

(Shortcut conflicts above are resolved in §6; the table there is the source
of truth.)

## 6. Shortcut map (source of truth)

| Keys | Command | Scope |
|---|---|---|
| ⌘N | New Session | app |
| ⇧⌘N | New Athlete | app |
| ⌥⌘N | New Window | app |
| ⌘T | New Tab | app (standard) |
| ⌃⌘C | New Class | app |
| ⌃⌘P | New Play | app |
| ⌥⌘R | New Reminder (quick add) | app |
| ⌘K | Command palette / Search Everything | app |
| ⌘F | Find in the current list | list |
| ⌘, | Settings | app |
| ⌘1 … ⌘9, ⌘0 | Sidebar places | main window |
| ⌘[ / ⌘] | Back / Forward; Previous / Next step in editors | context |
| ⌃⌘S | Sidebar | window |
| ⌥⌘I | Inspector | window |
| ⌥⌘1–4 | Calendar Day/Week/Month/Year; session Plan/Roll Call/Games/Notes | context |
| ⌥⌘T | Go to Today (Calendar) | Calendar |
| ⇧⌘T | Next Session | app |
| ⇧⌘B | Coach Board | app |
| ⌘L | Edit (athlete card, session details, class) | item |
| ⌘D | Duplicate | item |
| ⌫ | Delete / Clear mark | item |
| ⏎ | Open selection | list |
| ⌥⏎ | Open in New Window | list |
| Space | Quick Look / Quick Peep; Play / Pause in canvases and film; clock in live game | context |
| ⌘P / ⇧⌘P | Print / Page Setup | document |
| ⌘Z / ⇧⌘Z | Undo / Redo | everywhere |
| ⌘W / ⇧⌘W | Close / Close Window | window |
| ⌃⌘F | Full Screen | window |
| P / E / ⌫ | Mark present / excused / clear | Roll Call |
| ⌥⌘P | All present | session |
| ⌥⌘G | Generate Plan | session |
| ⇧⌘A | Add Drills (Plan) | session |
| ⌥⌘B | Plan Balance inspector | session |
| ⇧⌘↩ | Complete Session | session |
| P / E / ⌫ | Present / Excused / clear the mark (Roll Call selection) | session |
| ⌃⌘G | New Game (⇧⌘G stays Find Previous) | session |
| ⇧⌘= | Add Step | editors |
| ⇧L | Loop selection | film |
| V C D P F H S X B A O K E | Editor tools | play / drill / board editors |
| 1–5, 6–0, ⏎ M R A S B T F | Live scoring by keyboard | Live Game |
| ⌥1 / ⌥2 / ⌥3 | Basket value | Live Game |
| I / O / ⏎ / K / J K L / , . | Mark in / out / add clip / moment / shuttle / frames | Film |
| ⌘B | Split | Reel editor |
| ⌘/ | Keyboard Shortcuts window | app |

Tooltips show the shortcut ("Generate Plan ⌥⌘G"). Single-letter keys act only
when no text field has focus (as JournalEditorKeys already does).

## 7. Context menus (right-click)

Same commands as the menu bar; destructive items last, separated, with "…" when
they ask first. Multi-selection shows the batch form ("Mark 6 Present").

| Object | Menu |
|---|---|
| Session (list, calendar, Up Next) | Open · Open in New Window · Mark Everyone Present · Roll Call · New Game · Generate Plan… · Edit Details… · Copy Details · Duplicate · Skip… · Mark Scheduled · Print Player Cards… · Delete… |
| Calendar empty slot | New Session Here · New Team Practice Here · Paste |
| Athlete (any list, roster row, card photo) | Open · Open in New Window · Quick Peep · Mark Present / Excused / Clear (in a session) · Evaluate… · Set Focus ▸ · Log Contact… · Player Card… · Progress Report… · Add to Class ▸ · Add to Session ▸ · Copy Name · Remove from This Session… · Delete Athlete… |
| Class | Open · Open in New Window · New Session in This Class · Add Weeks ▸ · Follow the Guide… · Print Player Cards… · Parent Guide… · Export Class List · Archive… · Delete… |
| Phase (timeline) | Open · Edit Phase… · Add a Recurring Drill… · Spread a Series… · Delete… |
| Team | Open · Open in New Window · Schedule a Game… · Schedule Practice… · Pin to Today · Edit… · Delete… |
| Contract | Open · Schedule a Session… · Log Session… · Share Statement… · Training Agreement ▸ · Edit Terms… · Delete… |
| Play (library) | Open · Edit · Open in New Window · Move To ▸ · Add to Session ▸ · Export Play Sheet… · Duplicate · Pin to Today · Delete… |
| Drill | Open · Open in New Window · Add to Session ▸ · Rate ▸ (Use more … Never) · Add to Series ▸ · Duplicate · Delete… (personal) |
| Plan row | Open Drill · Quick Look · Move Up / Down · Move to Warm-up / Skills · Rate ▸ · Remove from Plan |
| Game | Open Recap · Resume · Export Stats Sheet… · Delete… |
| Reminder | Mark Done · Edit… · Tag Athlete ▸ · Delete |
| Film / clip / reel | Open · Cut · Add to Reel ▸ · File Under ▸ · Send To ▸ · Export… · Show in Photos · Delete… |
| Canvas: player | Give / Take Ball · Erase Lines · Delete Player |
| Canvas: line | Straight / Curved · Key Action · Delete |
| Canvas: defender | Guards ▸ · Delete |
| Canvas: area | Covered by ▸ · Delete |
| Canvas: empty court | Paste · Offense Set ▸ · Clear Step… |
| Empty list area | New … (what the list holds) · Paste |

## 8. Drag and drop

| Drag | Drop on | Result |
|---|---|---|
| Drill, play (any list) | Up Next session, session window's Plan | Added to the plan (as the film room does today) |
| Athlete | Class (sidebar or list) | Enrol (asks: class only / class + upcoming sessions) |
| Athlete | Session roster | Add to this session only (no mark — marks still need roll call) |
| Session | Calendar day / time | Move (asks when it moves a series) |
| Plan row | Plan (between blocks) | Reorder / move block |
| Photo / video file from Finder or Photos | Athlete card media, team media, film library, play footage | Imported into Photos and filed (as VaultFileImport does) |
| CSV / XLSX from Finder | Athletes or Classes | Class list import preview |
| .hoopwise file | anywhere in the main window | Bundle import preview |
| Play / stats sheet / card sheet / report | Finder, Mail, Messages | The PDF (file promise) |
| Film clip | Finder | The cut as a movie file (export) |
| Any item | Window's tab bar / outside the window | Opens in a new window |

## 9. Design tokens

- **Type**: SF Pro through system text styles at their macOS sizes (Body 13,
  Callout 12, Subheadline 11, Footnote 10, Caption 10, Headline 13 semibold,
  Title 3 15, Title 2 17, Title 22, Large Title 26). Figures use
  `.monospacedDigit()`. Big figures (Stocks) use Title / Large Title weight
  semibold. Chinese falls back to PingFang SC automatically. Text size: the
  system's (the Mac has no Dynamic Type; Settings ▸ General ▸ Text size scales
  the app's content through the environment's font sizes, not a window zoom).
- **Spacing**: 4 · 8 · 12 · 16 · 20 · 24 · 32. Content margins 20; between
  sections 24; inside rows system defaults.
- **Colour**: system semantic colours only for chrome (label, secondary label,
  separator, control background, window background) and the user's system
  accent for selection and controls. DATA colours, kept from the app: level
  palette (Best #E5484D, Better #F0B429, Average #2FA58C, Below #3D9BE9,
  Bottom #8E7CE0, none #5B6577), age palette, class colours, team colours
  (with the dark / light display correction), session formats (game gold),
  shot-chart bands, play theme colours. Red only for cancelled / overdue /
  destructive; orange for "low" (≤ 2 sessions left) and attention.
- **Materials**: system sidebar material, the system toolbar, `.regularMaterial`
  only for panels floating over a canvas (Coach Board, editors, film viewer).
  No custom glass, no painted window backgrounds. Reduce Transparency is
  honoured by the system materials themselves.
- **Shapes**: system controls and their radii; content groups use `GroupBox` /
  `Form` grouping or plain sections, not custom cards.
- **Icons**: SF Symbols everywhere in chrome (sidebar, toolbar, menus). The
  drawn Hub glyphs and mascots stay where they are content (team badges,
  player badges), not chrome.
- **Motion**: system defaults; 0.2–0.35 s; every custom animation checks
  Reduce Motion and falls back to a fade or nothing.
- **Light / dark**: follows the system (the in-app theme switch is an
  iPhone / iPad feature); courts in Classic style stay white paper by design.
- **VoiceOver**: every control labelled in both languages; tables expose
  rows and columns; canvases expose players and lines as elements (as the
  iPad editor's accessibility already does).

## 10. Screen order (proposed, [Q 2])

1. Shell: window, sidebar, toolbar, menus, palette, Settings, sync status
2. Session (Plan · Roll Call · Notes) — the daily core
3. Calendar
4. Athletes (list + card)
5. Today
6. Live Game + Games tab + recap + stats sheet
7. Classes (schedule, phases, Guide card, insights)
8. Play library + play page + play editor
9. Coach Board
10. Drills + drill page + drill drawing
11. Revenue & Clients + contract pages
12. Teams + Game Day + team media
13. Film (library, cutting, reels, Player Study)
14. Guide, Glossary, Staff & Venues
15. Exports and print everywhere (cards, reports, sheets) — checked once more
16. Whole-app pass, then Catalyst removal
