# HoopWise Guide: Handoff to CC

Nov 30, 2026 · @Luther Mutombo

> The words used here (age group, rung, slot, pathway, phase, session, program, dose) are defined in TERMS.md. In the app a "program" is a class; the Guide's program template is called a pathway.

## What is being handed over

The HoopWise Guide is a training curriculum that lives in two places in the app: the drill library holds every activity, and each age category holds the structure that says which activity goes where. The link between the two is the rung.

| Piece | Where it lives | What it is |
| --- | --- | --- |
| Skill ladder | App-wide reference | Eight skill areas, eight stages each. One area at one stage is a rung, for example "Passing 4". |
| Drill library | The existing library | Every drill and game, each tagged with the rung it serves |
| Age category | Hub, Organization, Age categories | The age rules, and three levels: C, B and A |
| Program | Under each level | One season: four phases |
| Phase | Under each program | 20 sessions. It names rungs, never drills. |
| Session | Generated from the phase | The three blocks, filled by looking up each rung's drills in the library |

A program never points at a drill. It points at rungs, and the app finds the drills. That is what lets the library grow or change without touching any program.

Three documents hold the content this handoff refers to:

- [Framework v1](https://claude.ai/artifact/XDUoHMdDVoG9PD1k4pbK16): the ladder, the age rules, the level table, the phase template and the selection rules.
- [U10 Programs C, B and A](https://claude.ai/artifact/A3qYJwJcHDo7bdk1r9xbcc): the first three programs and the U10 rung map. This is the pilot.
- [U8 and U10 Activity List](https://claude.ai/artifact/3pFC3gLuyR3N3PSad1TTv9): 72 sourced games and exercises with pages.

CC cannot open these links. Export each one to Markdown and put the files in the repo before starting.

## What each thing must carry

These are the facts the app needs to hold. How they are stored is CC's call.

| Thing | Must carry |
| --- | --- |
| Rung | Skill area, stage 1 to 8, what the player learns, the source level it comes from |
| Drill | Everything a drill has today, plus: the rung or rungs it serves; its role, technical drill or game; the age categories it suits; its source with a page or link, or the mark "HoopWise original"; a status of draft, piloted or confirmed; Chinese text with a reviewed flag; a diagram where the source allows one |
| Age category | Ages; ball, basket and game format; session length and block lengths; the tactics closed at this age; its three levels |
| Level | C, B or A; entry stage; target stage; one program |
| Program | Four phases, in order |
| Phase | 20 sessions; the new targets, as rungs; the routine rungs; the game form with its team rung; the phase check items; a dose for every drill, as sets with a time or a number of repetitions |
| Class | Its age category and level; how many times a week it trains; where it stands, as phase and session number |

One naming clash to resolve. HoopWise already calls a class a "program" and gives it phases. In the Guide a program is a template that many classes follow. The two need different names in the app.

## How a session is filled

A session is built by looking up the class's place in its phase, then looking up each rung in the library.

1. **Find the place.** The class has an age category, a level, a phase and a session number from 1 to 20.
2. **Block 1, routine.** Take the phase's routine rungs. Show each one's drill series at the level this class has reached. The coach adds a small game of their choice.
3. **Block 2, new target.** Take the next new target in the phase's order, one per session, rotating. Show its technical drill first, then its paired game.
4. **Block 3, game.** Show the phase's game form, with the team rung as the one teaching point.
5. **Block lengths** come from the age category.

Rules around it:

- **A phase is 20 sessions, not a number of weeks.** A class that trains twice a week finishes a phase in 10 weeks, a once-a-week class in 20. Only sessions that were held count.
- **Tests follow the calendar.** Every class is tested every 10 weeks, wherever it is in its phase.
- **A series climbs only when the coach says so.** The class stays on a level until the coach marks the group ready.
- **A coach's change stays in that session.** The phase is never altered by editing a session.
- **An empty slot is shown as empty.** If the library has no drill for a rung at this age, the app says so. It never substitutes or generates one.
- **Private sessions** are outside the Guide for now.

## Tests

The Guide uses three kinds of check, and none has a pass mark yet. The Kuxun test items could not be found, so this set replaces them.

**1. Phase checks, one measure per individual skill area.** Each is a tracked drill in the library, so HoopWise logs a result per athlete and compares it with their history and their peers. The measures are my design and carry the "HoopWise original" mark.

| Skill area | What is measured | Tracking kind |
| --- | --- | --- |
| Ball handling | Time to finish a cone course using the rung's dribbles, once with each hand. Each error adds 2 seconds. | Time to finish |
| Footwork | Correct stops or pivots out of 10 called by the coach | Made of 10 |
| Passing | Passes completed in 20 seconds with the rung's pass: against a wall at stages 1 to 3, with a moving partner at stages 4 and 5 | Count in time |
| Shooting | Makes out of 10 with the rung's shot from the rung's spot. For lay-ups, makes out of 10 with each hand. | Made of 10 |
| Rebounding | Coach rating | Rating |

Two parts are borrowed, not invented. The 2-second penalty per error is how the CBA skill-level tests are scored, according to the [China Youth Daily report](http://sports.youth.cn/basketball/202407/t20240715_15382088.htm). Counting passes in 20 seconds against your own score is a progression in the German mini guide (p. 45).

**2. Coach rating for the team rungs.** In the Block 3 game the coach rates each player on the phase's team rung: not yet, sometimes, most of the time.

**3. Outside benchmark.** The CBA skill level: level 3 at U8, level 4 at U10, level 5 at U12 for the national mini-basketball finals. The test items are in the China Basketball app (中国篮球 App). The same report describes level 1 as including a low backward defensive slide and a bounce pass into a net, and level 5 as including a one-hand pass into the net, behind-the-back and retreat dribbles, and lay-ups with the right hand, the left hand, underhand and overhand. When Luther supplies the items, they go into the library as tracked drills.

Pass marks are set after the pilot's first test week, from the results and the coach's judgement of who "has it". Until then the app records results without labelling them pass or fail.

## Building the library

The library is built by filling slots, not by collecting drills. A slot is one rung in one age category, and it needs exactly two things: one technical drill series and one game.

Order of the library work:

1. **Tag what exists.** Go through the 451 drills already in the library and tag each one that serves a rung. Report how many slots that fills.
2. **Enter the U10 rung map.** It names the technical work and the game for 32 rungs. Write each one up from its source page.
3. **Fill the empty slots** from the source list below, and only from it.
4. **Other age groups** follow when their programs are written.

Source list:

| Source | Use it for |
| --- | --- |
| [USA Basketball Youth Development Guidebook, Second Edition](https://cloud.rampinteractive.com/visionbasketballacademy/files/LTAD%20USA%20Basketball.pdf) | Technical drills for every rung. This copy sits on a club's website; the book itself is published by USA Basketball. |
| [German mini-basketball guide, 2022](https://basketball-bund.de/wp-content/uploads/sites/2/2022/07/DBB_Jugend_Minileitfaden.pdf) | Games and exercises for U8 to U12 |
| [German federation framework training plan, 2016](https://basketball-bund.de/wp-content/uploads/sites/2/2021/10/1.10-Leitfaden-fuer-das-Training-mit-Kindern-und-Jugendlichen.pdf) | When each skill is introduced, U10 to U20 |
| [FIBA mini-basketball coaching manual, Chinese edition](https://assets.fiba.basketball/image/upload/documents-corporate-wabc-coaching-manual-mini-basketball-chn.pdf) | Games for the youngest groups, and the official Chinese terms |
| [Jr. NBA practice plans](https://jr.nba.com/jr-nba-practice-plans) | Extra games where a slot is still empty |
| [NBA and USA Basketball Youth Guidelines](https://youthguidelines.nba.com) | Load and rest limits |

Rules for every drill that goes in:

- **Nothing invented.** A drill comes from a source on the list, with its page or link, or it is Luther's own and marked "HoopWise original".
- **Own words.** Each drill is rewritten for HoopWise and credits its source. No copied text.
- **A diagram only when the source is clear.** Draw a drill when its source shows a diagram or describes the set-up without ambiguity. Compare the drawing with the source before keeping it. Otherwise mark it "not drawn".
- **Chinese is unreviewed until Luther checks it.** Use the terms from official Chinese basketball material.
- **One best per slot.** A new drill replaces the old one in that slot.
- **Status.** Every drill starts as a draft. It becomes piloted, then confirmed after one phase of use.

Two slots are known to be empty: a game for Rebounding 5, and the detail of Footwork 5.

## Printed sheets

The Guide prints two sheets, both bilingual Chinese and English on A4. Each is modelled on a sheet Luther supplied. Borrow the layout only, never the text or the branding.

| Sheet | Who it is for | What is on it | Modelled on |
| --- | --- | --- | --- |
| Phase sheet | A coach or a parent, kept for the whole phase | One page in three columns. Goal: the skill area and what the player should reach. Items: the drills and games. Details: the coaching points. | Amigo Basketball's "3 Month Training Goal" sheets |
| Session sheet | The coach running the session | Page 1 is the session at a glance: each block with its activities, a one-line detail, the dose and the block's time. The following pages give one write-up per activity: steps, key points and the diagram. | The Jr. NBA practice plans |

The session sheet needs a dose for every activity, for example "1 x 45 seconds", "3 x 10 passes" or "2 games to 8 makes". A drill carries a default dose and a phase can change it.

These two sheets are what a coach without HoopWise receives.

## Decisions already taken

These are settled. CC should build on them and raise a concern only where the app makes one impossible.

| Decision | What was decided |
| --- | --- |
| Age groups | U6, U8, U10, U12, U14, U16. U18 and Adult later. |
| Levels | C beginner, B intermediate, A elite, in every age group. Set by test results. |
| Level table | The entry and target stage per age group and level, as in the framework |
| Phase length | 20 sessions |
| Session length | 90 min.&#32; |
| Equipment | The rules of the competition the team plays in come first. FIBA guidance otherwise. Ball and basket stay editable per age category. |
| Shooting | One-hand form is the standard from the start, with ball and basket scaled so the child can reach. Two-hand shots are accepted in games at U6 and U8. |
| Second year in an age group | A player who reaches the target moves up a level. A second-year A player runs the next age group's A program for the individual areas, under their own age rules. |
| Promotion | Only at a test, when the target is reached in ball handling, passing and shooting |
| Closed tactics | No screens before U14. No zone defence before U16. No double teams before U14. |
| U6 A | Kept for structure, marked "HoopWise original", built last |
| Sharing | Coaches without HoopWise receive the phase sheet and the session sheet as bilingual Chinese and English A4 PDFs |
| Pilot | U10 at C, B and A |

## Order of work

The first working result should be one U10 class running its phase 1 sessions from the Guide.

1. Read the exported framework, U10 programs and activity list in the repo.
2. Survey what the app already has that this builds on: age categories, programs and phases, drills and series, tracked drills, session plans, PDF export, MCP tools. Say where this handoff does not fit the app, propose a design and a phased plan, and wait for Luther's go.
3. Give the age categories their rules, levels, programs and phases. Load the three U10 programs.
4. Tag the existing library to rungs, then enter the U10 rung map.
5. Fill sessions for one pilot class from its phase.
6. Add the phase checks as tracked drills, with no pass marks.
7. Print the phase sheet and the session sheet as bilingual A4 PDFs.
8. Expose all of it through the MCP tools, so Claude in chat can review the content independently.

Report after each step: what was built, a table of slots filled and empty, anything not verified against its source, and anything in this handoff that turned out not to fit.

Still open, and not CC's to decide:

- **Pass marks.** Set after the pilot's first test week.
- **Programs for the other age groups.** Only U10 is written.
- **Team areas at U14 and U16.** They rest on one source and need a second.
- **Licensing.** Each federation's terms need checking before the Guide is sold.

A short prompt to start CC with:

```
I want you to act as the architect for the HoopWise Guide. Do not write code yet.

What the Guide is
A training curriculum built into HoopWise. Its skill ladder comes from the USA Basketball player development curriculum: eight skill areas, eight stages. Its timing was cross-checked against the German federation's framework training plan. Its games come mostly from the German mini-basketball guide. Every age category gets three levels (C beginner, B intermediate, A elite). Each level is a program of four phases, and each phase is 20 sessions. The drill library holds every activity, the age category holds the structure, and the link between them is the rung: one skill area at one stage. A program names rungs, never drills.

What to read
docs/guide/ in this repo: the handoff (start there), the framework, the U10 programs and the activity list. The handoff lists the decisions that are settled.

What I want from you
You know this codebase and everything we have built far better than those documents do. Think about how all of it should be implemented given what already exists: age categories, programs and phases, drills and series, tracked drills, session plans, PDF export, the MCP tools, sync, the iOS and Mac apps, and the work in progress.

1. Tell me what in the app already does part of this, what can be reused as it is, what has to change, and what gets in the way.
2. Give me two or three ways to build it, with the upsides and downsides of each: effort, risk to existing data and sync, what it does to the iOS app, how well it copes when the Guide grows to every age group, and how easy it is for me to edit the content.
3. Recommend one, and say what would make you change your mind.
4. Tell me where the Guide's own design is weak or awkward from the app's side, and what you would change in it. The settled decisions stay unless the app makes one impossible.
5. Propose a phased plan. Its first result is one U10 class running its phase 1 sessions from the Guide, with the phase sheet and the session sheet printable.
6. List what you need me to decide.

One rule never bends: nothing in the Guide is invented. Every drill comes from the handoff's source list or is marked as my own.

Wait for my go before building anything.
```
