# HoopWise Guide: Terms

2 Dec 2026. What each word means in the Guide, and where the app uses a different word. Read with
HANDOFF.md.

## The terms

**Age group** (also "age category"). The band a child trains in: U6, U8, U10, U12, U14, U16. It fixes
the rules for that age: the game format, the ball and basket, the session length, and the tactics that are
closed (no screens before U14, no zone defence before U16, no double teams before U14). Every age group
has three tracks: C beginner, B intermediate, A elite. Each track covers a range of ladder stages (U10 C
runs from stage 1 to stage 3). In the data: `tools/guide/ages.json`.

**Track** (also "level"). C, B or A inside an age group, set by test results. The app shows it as
"U10 · C · Beginner" (C级 · 初级).

**Rung.** One skill area at one stage, written like `passing.3` (passing, stage 3). The ladder has eight
skill areas (ball handling, footwork, passing, shooting, rebounding, screening, team defence, team
offence), each with eight stages, from the USA Basketball curriculum. A rung says what a player learns. It
never names a drill. In the data: `tools/guide/ladder.json`.

**Slot.** One rung at one age group, in that age group's rung map. A slot names the technical work (one or
more library drills, in the order a class climbs them) and one game. A slot with nothing in the library is
shown empty; the app never substitutes or generates one. In the data: `tools/guide/slots/<AGE>.json`.

**Pathway.** One season for one age group at one track, for example "U10 C": four phases in order, from
the track's entry stage to its target stage. The handoff calls this a "program" (see Program below). In
the data: `tools/guide/pathways/<AGE>-<TRACK>.json`.

**Phase.** One part of a pathway: 20 held sessions with one purpose (U10 C phase 1, "The ball, the stop,
the first pass"). A phase names rungs, never drills:
- the routine rungs, for Block 1;
- the new target rungs, one per session in rotation, for Block 2;
- the game form and the team rung the coach watches, for Block 3;
- the phase checks.

A phase counts sessions, not weeks: a class that trains twice a week finishes it in 10 weeks, a
once-a-week class in 20. Only sessions that were held count.

**Session.** One 90-minute class in three 30-minute blocks:
1. Block 1, routine: the routine rungs' drills at the level the class has reached, then a small game of
   the coach's choice.
2. Block 2, new skill: this session's target, its technical drill first, then its game.
3. Block 3, game: the phase's game form, with the team rung as the one teaching point.

The app fills a session from the class's place in its phase ("phase 2, session 7 of 20") by looking up
each rung's slot in the library.

**Program.** Two meanings, so watch this one.
- **In the app**, a program is your actual class: the group of children with its schedule and roster
  ("U10 Saturday"). The app's programs also have their own "phases" (a training cycle with dates), which
  are not the Guide's phases.
- **In the handoff**, a "program" is the template many classes follow. The app calls that a **pathway**.

So in the app a program (a class) follows a pathway: "U10 Saturday follows U10 C, phase 2".

**Class.** A group program in the app that follows a pathway. It holds its pathway, its phase, and the
level it has reached on each drill series (the coach raises a level when the group is ready).

**Series / ladder.** The drills a slot names, in order. A class climbs it one level at a time, only when
the coach says the group is ready.

**Dose.** How much of each activity to do, written as sets with a time, a number of repetitions, or a
score: "1 × 45 seconds", "3 × 10 passes", "2 games to 8 makes". In the handoff a drill carries a default
dose and a phase can change it. None are filled in yet: the sources give none, and the prescription is
Luther's. Until then the session sheet says "the coach sets it".

**Phase checks.** The measured tests at a phase's end (ball handling, footwork, passing, shooting), each a
tracked drill in the library with no pass mark yet. Every class is also tested every 10 weeks, wherever it
is in its phase. Rebounding's check and the team rung are a coach rating instead: not yet, sometimes, most
of the time.

**Draft.** A pathway, rung map or drill that has not been reviewed by Luther. U10's programs are Luther's;
the other age groups' programs and rung maps were drafted on 2 Dec 2026 and are marked draft until he
reviews them. Every drill also starts as a draft and becomes piloted, then confirmed after one phase of
use.

## Putting them together

A child in the **U10 age group** is in a class (an app **program**) that follows the **pathway** U10 C.
The class is in **phase** 2, so today's **session** is session 7 of 20. Its Block 2 target is the
**rung** `footwork.2`; that rung's **slot** gives the drill and the game. Each activity on the sheet would
carry a **dose**, once doses are set.
