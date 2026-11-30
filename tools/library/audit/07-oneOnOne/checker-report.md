# Checker report: batch 07, oneOnOne

14 entries: 12 existing items and 2 new ones (Knee Tag, 1 on 1+1 Half-court). There are 4 diagrams and 1 series.

**Verdicts: 10 accept, 4 fix, 0 reject.**

| entry | verdict |
|---|---|
| Defend the Circles | accept (diagram accepted) |
| "GO" | fix (stepsZh[1], diagram step 2 text) |
| 1 on 1 from every spot | accept |
| Defense, I Love It Drill | accept |
| Read the Hand Drill | accept (crossover flag) |
| Shield Steal Game | accept |
| Middle Corridor | fix (diagram step 1 text) |
| Rooted 1 on 1 | accept |
| Pull Back 1 on 1 Game | accept |
| Pivot 1 on 1 | accept |
| Three-quarter 1 on 1 | fix (steps[3]) |
| 1 on 1 Half-court | accept (series level 1) |
| 1 on 1+1 Half-court (new) | fix (metres in the Chinese) |
| Knee Tag (new) | accept (crossover flag) |

## Sources opened
- **FIBA Start Coaching Practice Plans:** p.27 (Plan 4), p.42 (Plan 7), p.47, p.52, p.56 and p.57, as text, plus the p.27 and p.42 page images. The text is identical across the plans the items cite.
- **FIBA Mini manual:** EN and CN, PDF page 18 (printed p.16), §3.5 item 2.
- **Jr. NBA:** Starter Plans 1, 2, 3, 8 and 9; All-Star Plans 2, 3 and 4; Rookie Plan 1 (cached text). All-Star Plan 3 has no diagram for 1 on 1+1, so the "no figure" claim holds.
- **BASPO "Basketball in der Schule":** p.10 and p.11 (German text and page images), and p.2 for the Grundposition.

Every source opened, and every source is the one named.

## Problems found, by kind
- **Added meaning (1):**
  - "GO" stepsZh says the attacker 喊 (shouts) "冲", and the diagram step 2 text says "calls GO".
  - The plan only says the offence "can 'GO'". Both were fixed.
- **Diagram text against the source (1):**
  - The Middle Corridor diagram text says the defender "slides backwards".
  - BASPO says sideways in the basic stance (seitwärts in der Grundposition). Fixed.
- **English and Chinese disagree (1):**
  - Three-quarter 1 on 1, step 4 (50% intensity), was literal and ambiguous in English, while the Chinese step and howItRuns say there is no defence before the three-point line.
  - That reading is correct: the 50% level is contrasted with "Von Anfang an" (defend from the start) at 75% and 100%. The English step now says it too.
- **Number (1):**
  - In 1 on 1+1, 10–12 feet was given as 约3至3.5米, but 12 ft = 3.66 m. Changed to 约3至3.7米.

## The two BASPO items whose meaning the writer changed
- **Middle Corridor, "on the less crowded side":**
  - The German is "Die SuS sollen jeweils auf diejenige Seite gehen, wo weniger Leute sind": each pair goes to the side where fewer people are, and the run back is "in der Mitte".
  - The writer's correction is right. "Mittellinie" is the half-court line.
  - The left-hand/right-hand point and the chest-pass/bounce-pass variation are on the page.
- **Three-quarter 1 on 1:**
  - "Bis zur Dreipunktelinie, Check und Spiel 1 gegen 1" read as "no defence until the three-point line, then check, then 1 on 1" is right (see above).
  - "übergibt" is "hands over".
  - "Umlaufsinn wechseln" is "change the direction of the circuit".
  - "Quer auf Seitenkörbe" means across the court to side baskets.
  - The figure shows the start at the baseline.

## Renders compared (7 images: tools/library/scripts/render.sh oneOnOne)
- **Defend the Circles (1 step):** 1 with the ball and the defender start in the corner. The dribble goes to the centre circle and the defender runs inside 1's line. This matches the p.27 figure.
- **"GO" (2 steps):**
  - Step 1: side-by-side movement across the court, with the passes written as a note. That is acceptable, because a pass to a defender cannot be drawn.
  - Step 2: 1 dribbles up to the right side of the key and the defender cuts into the key.
  - This matches p.42.
- **Middle Corridor (2 steps):**
  - Step 1: one pair in each side corridor, both going the same way, with a zigzag dribble and the defender's parallel zigzag.
  - Step 2: back through the middle.
  - This matches p.10. Minor: 1 keeps the ball on the run back, which the source neither shows nor forbids.
- **Three-quarter 1 on 1 (2 steps):**
  - Step 1: a pair in each lengthwise half, going opposite ways. The leader dribbles along the sideline, the partner runs beside, there is a hand-off at about free-throw-line height, and the giver steps ahead to defend.
  - Step 2: the zigzag attack to the far basket with a shot, the defender just ahead.
  - This matches p.11, which shows the double-arrow finishes.

After rendering, tools/library/items/oneOnOne.json and Hoopwise/Models/ActivityLibraryData.swift were restored from HEAD. `git status` shows neither modified. gen.py --check passed on the merged file ("ok: 493 items").

## New items
- **Knee Tag:**
  - Its text matches Jr. NBA Rookie Plan 1 word for word, loads included.
  - It is not a duplicate. The nearest items are games "Touch game" (Mini; both players dribble and touch the ball, knee or back), which is this drill's second technical load, not the drill itself, and the Jr. NBA Starter Plan 9 "1 on 1 Dribble Battle", which is not in the library.
  - U8 fits the library's placement of Rookie plans.
- **1 on 1+1 Half-court:**
  - It matches All-Star Plan 3. No item drills 1 against 2 up the court, so it is not a duplicate.
  - **The series ("Beat the defender up the court"):** All-Star Plan 2's 1 on 1 (8 s) comes before Plan 3's 1 on 1+1 (a second defender, 10 s). It is one skill and the easier level comes first, so the series is accepted.

## Chinese
- Line counts match on every entry.
- No 他/她 is used for a player. The only 他 is in 其他物品.
- The terms follow the glossary: 罚球区, 轴心脚, 跨步转身, 防守滑步, 双手胸前传球, 击地传球, 无撞人半圆区, 交球确认（check）, 一臂距离.
- **Crossover (open question, not decided here):**
  - The batch changed 体前变向 to 体前换手运球 in Read the Hand's howItRunsZh and stepsZh, but its nameZh still says 看手变向练习.
  - Knee Tag uses 体前换手运球.
  - Both are flagged in check.json under "notes".
- **Minor, left:** Defend the Circles renders "loses their dribble" as 运球失误. That is acceptable, but the source more likely means the dribble ends.

## Glossary
- I spot-checked the writer's new entries against Mini CN: 触碰 / 膝盖 (p.16 item 3, PDF page 18) and 出界 (p.12, p.32). They are in the cited places.
- The other new entries are marked unconfirmed, and they say so.
