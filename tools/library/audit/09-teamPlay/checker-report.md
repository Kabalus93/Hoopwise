# Batch 09 (teamPlay): checker report

There are 52 entries: 49 existing items and 3 new ones (U8 "Reverse the Ball Drill", U10 "Pass & Cut Decision Game", U10 "Wing Open & Decide").

**Verdicts: 47 accept, 5 fix, 0 reject.** The fixed values are in check.json.

I opened every cited source myself and formed each verdict before reading the writer's report. I read the checkNotes only afterwards.

## Sources opened

- **Jr. NBA plans** (cached text in build/library-sources/jrnba). I compared every step, point and load word for word:
  - Rookie 4, 5, 7, 9 and 10
  - Starter 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 and 12
  - All-Star 1, 2, 3, 4, 5, 6, 7, 10, 11 and 12
  - MVP 1, 2, 3, 4, 5, 6, 7, 9, 10, 11 and 12

  Where an item cites a second plan, I checked that the second plan prints the same text.

  For the four items with no drawing, I checked each plan's image links:
  - 2-on-1 Fast Break: Starter 7 has no image of its own.
  - 3-Person Pass, Cut and Replace and Skip Pass 2 on 1: All-Star 1 links only a placeholder.
  - Drive & Kick Competition: the Rookie PP10 figures show a different set-up.

  So "not drawn" is correct for all four.
- **USA Basketball Youth Development Guidebook, Part 2**: PDF pages 49–53 (printed p.77–81).
- **FIBA Mini-Basketball Coaches Manual**, English and Chinese:
  - PDF page 29 (p.27): items 13–15, with the weave figure rendered at 4×.
  - PDF page 45 (p.43): the skip-pass note.
  - PDF pages 48–49 (p.46–47): the five 4 v 4 figures, rendered.
- **FIBA Start Coaching Practice Plans**: p.43 rendered (figure read), and Plans #8–#10 on p.48, 53 and 58.
- **mobilesport.ch**:
  - "Den Ball aus der Bewegung heraus verlangen und annehmen": I fetched it myself (HTTP 200, dated 8 Dec 2025, from Frey 2023). I read the German text and the figure.
  - The old BASPO Training Forms PDF link returns 403.
  - "Basketball für Schulen" 11/2018: p.15, rendered.

## Problems found, by kind

**The `source` field disagrees with sourcePage / checkNote (4 entries, all fixed)**

The writer corrected `sourcePage`, `sourceUrl` and the checkNote but left the visible `source` cell unchanged:
- **Spacing**: the source said p.80–81. Skill 4 is entirely on printed p.80. → p.80.
- **Transition from Defense to Offense**: the source still said p.81, the very error the checkNote reports. → p.80–81.
- **Call for and Receive the Ball on the Move**: the source still linked the dead BASPO PDF ("p.15–16"). → the mobilesport.ch article. The article agrees with the item: the six coaching points, the four-stage progression, and a figure that matches the drawing.
- **3-Cone Game**: the source still said p.16. The drill is on p.15. → p.15.

**Chinese (1 entry, fixed)**
- **Line Up Transition Defense Drill**: howItRunsZh rendered the one sprinting player's "in front of them" as 冲刺到他们前面的底线. That uses 他们 for one player, and it reads as if the baseline belonged to the other team. The steps already say 其面前; howItRunsZh now says the same.

**Content**

No step, point, count, distance or rotation contradicts its source. The corrected items check out:
- Skip Pass: the plan does have two lines on each wing.
- Balance the Floor: the plan says "identifying", not "calling out".
- 3-Cone Game: the 3 on 1 teammates come on as the next attacking group, not as defenders.
- Transition: the two progressions were missing and are now added.

Small omissions I accepted because they change nothing a coach does:
- 3 on 1 Drive and Kick: the item leaves out the sentence "the driving player must pass to an open teammate, who must make a decision…".
- Transition: "progress until all have played every lane".

**Inaccurate remarks in checkNotes (left as they are, harmless)**
- Give & Go: the note mentions "the fourth figure (technical load) is not in the cache". Rookie Plan 5 marks and links only three figures.
- Pass, Cut & Replace: the note mentions a missing "fifth" figure. The page links four.

## Renders compared

I rendered 14 items, 44 steps in all. The brief said 15, but only 14 items carry a drawing. I compared each step with its source figure for positions, ball holders, the kind and direction of each line, and the number of steps. All 14 agree:

- **Pass & Cut** (3 steps), **Give & Go** (3), **Pass, Cut & Replace** (4): match the Jr. NBA figures. Jr. NBA uses dashed lines for cuts and solid lines with a ball for passes; the app draws the reverse, and the meanings are kept.
- **Weaves** (2, full court): the manual's figure is turned to attack up, and left and right swap correctly (2 on the right, 3 on the left). The pass order 1→2→3→1→2 and the runs behind the receiver are as in the figure.
- **Pass and Cut, 2 on 2** (2): I measured the start spots against the Start Coaching figure (1 about 10.8 m out and 2 m left; coach about 6.6 m left; 2 about 3.4 m right) and they agree. 1's cut, the clear to the left corner, and 2 cutting to the key are as in the figure.
- **Purposeful movement, 4 on 4** (5): matches the five sketches.
  - Step 4 restarts from the same positions as step 3, exactly as the manual's fourth figure redraws the whole sequence.
  - Spots are approximate, as the checkNote says.
- **Call for and Receive the Ball** (1): every player, ball and line matches the mobilesport figure.
- **Using a Screen Shooting Drill** (3): matches figures 1–3 of the Starter PP5 file, which MVP Plan 4 shows. The pretend defender is drawn as an X.
- **5 on 0 Fast Break** (4): matches MVP PP3 figures 1–4, turned upright with the right/left sides correct. 2's run drawn as a dribble is reasonable; the figure has 2 arriving with the ball.
- **3 on 0, 2 on 1** (5): matches MVP PP1 figures 1–6.
- **3 on 2, 2 on 1** (4): matches All-Star PP6 figures 1–5.
- **Line Up Transition Defense** (2): matches MVP PP10 figures 1–2. The coach is outside the sideline at free-throw-line height.
- **Pick & Pop Shooting** (3): matches MVP PP2 figures 1–4. The figures put the guards on the post players' side, against the text's "opposite wing"; the drawing follows the figures, as the checkNote says.
- **Reverse the Ball Drill** (3): matches Rookie PP7 figures 1–3.
  - One cosmetic point: the rebounders are drawn close under the rim, so 7's circle hides the end of the shot line in step 1.

No diagram was redrawn.

I made the renders by copying the proposal into tools/library/items/teamPlay.json and running render.sh. Afterwards I restored teamPlay.json and Hoopwise/Models/ActivityLibraryData.swift from HEAD; git status shows neither modified. A dry run of apply_batch.py wrote applied.md, which I deleted. Nothing else was written apart from check.json and this report.

## Series

- **Pass, cut and replace**: Pass & Cut Drill (Rookie 4, level 1) → Pass, Cut & Replace (Starter 4, level 2) → 3-Person Pass, Cut and Replace (All-Star 1, level 3).
  - It is one skill: pass and cut, with the replace added at level 2.
  - The Jr. NBA levels confirm the order, easiest first.
- **Fast break with an advantage**: 2-on-1 Fast Break Game (Starter 7) → 3 on 2, 2 on 1 (All-Star 11 / MVP 7).
  - It is one skill: attacking with the numbers.
  - The order is easiest first.

## New items

- **Reverse the Ball Drill** (Rookie 7 = Rookie 9):
  - Steps and key point as printed.
  - The plan's garbled rotation sentence is resolved by its figures, as the checkNote says.
  - Not a duplicate. Games "Criss Cross Game" and passing "Who Is Ready" are different drills, and no other item reads a closing coach after a reversal.
- **Pass & Cut Decision Game** (Starter 9 = Starter 11):
  - Steps and tactical load as printed.
  - Not a duplicate. Give & Go has no read; Pass & Cut reads only whether the cutter is defended; no other item reads deny against drop with a dribble handoff.
- **Wing Open & Decide** (Starter 10 = Starter 11):
  - Steps and both loads as printed.
  - Not a duplicate. passing.json "Open & Decide Drill" (U8) is a different Starter 9 drill: a dribble to the free-throw line with two players on the blocks.
- All three plans are readable at their URLs, and the ages are plausible for their levels.

## Chinese

- Line counts match in all 52 entries.
- 他 appears only inside 其他. 他们 is used for groups, which the writer's brief allows, except for the one singular use fixed above.
- Meaning matches the English throughout.
- One inconsistency, not wrong: Weaves' howItRunsZh says 八字交叉 while its steps say 波浪形路线. Both are in the glossary entry for "weave".

## Glossary

I spot-checked the new terms against their cited pages. Printed page = PDF page − 2:

| term | cited | found |
|---|---|---|
| 传切 | p.29, p.39 | PDF 31, 41 |
| 置换 | p.46 | PDF 48 |
| 换边传球 | p.43 | PDF 45 |
| 跨场传球 | p.43 | PDF 45 |
| 空间间隔 | p.43 | PDF 45 |
| 外围 | p.46 | PDF 48 |
| 高位 | p.47 | PDF 49 |
| 闪切 | p.47 | PDF 49 |
| 背切 | p.47 | PDF 49 |
| 波浪传球 | p.27 item 14 | PDF 29 |

All are correct. The screen, pick-and-roll and transition terms are marked "unconfirmed", which is honest.

## Could not open

Nothing. The old BASPO Training Forms PDF answers 403, as reported, but the mobilesport.ch article that replaces it opened.
