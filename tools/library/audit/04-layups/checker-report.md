# Batch 04 — layups — checker report

26 entries (23 existing + 3 new). **accept 20 · fix 5 · reject 1 · partial 0.**
I opened the cited source for every entry before reading writer-report.md.

## Verdicts that are not "accept"

| item | verdict | problem |
|---|---|---|
| 1-2 Step Lay-Ups (U7) | fix | The plan says "at least 3 partner groups per basket". howItRuns, steps[0] and the Chinese (最多) made it "up to three", a cap the plan does not set. Fixed to "at least" / 至少. |
| Rock, Paper, Scissors Game (U8) | fix | howItRuns says "In the key, players may jump stop and shoot" and leaves out the plan's condition, "If there are players in the key". The Chinese and the point keep the condition. The condition is restored in the English. |
| Frequent Flyers (U8) | fix | The English and Chinese howItRuns do not match. The English has "one shot per drive" and the Chinese does not. The Chinese has 换人再玩 ("change players and play again") and the English does not. Both are in the plan, so each is added where it is missing. |
| Backdoor Pass Lay-Up Drill (U14) | fix | nameZh 反跑传球上篮 (from the old library) does not use the glossary term 背切 (Mini CN p.47), which the item's own stepsZh use. Fixed to 背切传球上篮. |
| Chase Layup Drill-Full Court (U12, new) | fix | Block. All-Star Plan 6 puts it under "Competing", and the half-court version (Chase lay-ups) is in compete. Fixed to compete, and the key changes with it: `U12\|compete\|Chase Layup Drill-Full Court`. |
| Lay-up points race (U8, new) | reject | Start Coaching p.8 §1.3 guideline 6 is a coaching guideline. It is illustrated by a scoring rule: race to 20, 1 point for correct footwork and hand, a second point if it goes in, −1 for a wrong one. There is no drill: no set-up, no lines or baskets, no approach, no rotation. A coach cannot run it as the source describes it. At most it is a scoring variation on an existing lay-up drill. |

## Problems by kind
- Meaning changed: 1 ("at least" → "up to"), on 1-2 Step Lay-Ups.
- Condition dropped: 1, on Rock, Paper, Scissors.
- English and Chinese disagree: 2 (Rock, Paper, Scissors and Frequent Flyers, in howItRuns).
- Glossary term not used: 1 (背切).
- New item placed in the wrong block: 1 (the full-court chase drill).
- New item that is not a drill: 1 (Lay-up points race).
- Nothing invented: in the other 20 entries, every step, point and variation matched its source.
- Corrected items checked: Lay-up footwork moving (start outside the 3-point line), Parallel Relay Race (three shot types, small groups, early start), Press Lay-up (German name moved to sourcePage, text matches BASPO p.7), Star Lay-up and Chaos Layups (third constraint and the arc point). All five corrections are right.

## New items
- **Chase Layup Drill-Full Court**: real, readable (All-Star Plan 6), and the text matches. It is close to `U8|compete|Chase lay-ups`: same mechanic, a dribble lay-up with a chaser contesting from behind. I still count it as its own drill. It runs the full court from the elbow, the chaser starts on the baseline, pairs go from both ends, and it is a different level. It is not a copy of The Chase Game (a tag game) or any dribbling item. A two-level series with Chase lay-ups would make sense.
- **Animal Layups**: real (All-Star Plans 3 and 10, same text), and the text matches. Not a duplicate. Chaos Layups gives everyone a ball. No other item has defenders without a ball who become attackers when they win one.
- **Lay-up points race**: rejected, see above.

## Renders compared (13 images, 7 diagrams)
I put the proposal into items/layups.json, ran render.sh, and then restored the file from HEAD and checked out ActivityLibraryData.swift. `git status` on items/ and that Swift file is clean.
- Lay-Up High Five (2 steps) vs Rookie PP4 diagrams 1–2: the line outside the right lane line, the coach beside the basket, the R and L steps, the high five, and the line stepping up all match.
- Lay-Up Skips (1) vs the PP4 diagram: three lanes, from the baseline to the far end, all match.
- Lay-Up Bowling (2) vs the PP8 diagram: I mapped the full court by rotation. Teams, cone sides (each toward its own sideline, about 0.9 m apart on the half-court line), spare-ball sides, the return lane and the move to the sideline all match. The bowl itself is a note only.
- Star Lay-up (1) vs the Start Coaching p.26 figure, rendered at 6× and measured on the FIBA scale: every spot is within about 0.2 m, and the dribble, pass and cut order matches.
- Filling the Corner (3) vs the three AllStar PP3 diagrams (they appear on MVP Plans 3 and 9): the wings, the baseline drive, the corner fill, the pass and shot, the step-up and the line switch all match.
- In & Out Around the Lane (2) vs MVP PP7 diagrams 1–2: the start where the lane line meets the baseline, three in-and-outs to the elbow and the turn to the basket match. The in-and-out zigzag drawn inside a dribble zigzag looks busy, but it is correct.
- Chase Layup Full Court (2) vs AllStar PP6 diagrams 1–2: all eight spots, measured, are within about 0.2 m, and the balls with 1, 3, 5 and 7 match. Diagram 1 only shows arrows to half court; the render carries them through to the finish shown in diagram 2.

## Chinese
- Line counts match on every item. There is no 他 or 她 for a player; the one hit was 其他.
- I spot-checked these glossary entries in Mini CN: 跳停 p.25, 篮板 p.22, 篮下 p.37, 背切 p.47, 双脚 p.12, 犯规 p.30, 左手/右手 p.29, 三分线 p.33, 防守球员 p.16, 持球球员 p.9, 运动单手上篮 and 击掌 p.24. All are present on the cited pages.
- 星星上篮 matches Mini CN item 9. I confirmed the 调停 misprint on Mini CN p.24.
- Many of the new glossary terms are marked "unconfirmed" (起跳, 盖帽, 急停跳投, 无撞人半圆区, 中线, 低手上篮, 篮板上的小方框 …). The marking is honest, but the CBA rules have still not been opened.

## Notes, not verdict-changing
- Series "Lay-up footwork (Rookie Plan 4)": High Five → Skips → 1-2 Step is the plan's own order, and the skill does get harder. Level 3 is filed at U7 and levels 1–2 at U8; the ages are Luther's to sort.
- Star Lay-up's howItRuns still contains meta text ("Both sources show the start positions only in their figures"). It is accurate, but it is not about how the drill runs.
- Snatching the Basketball is a skill description with no set-up (USAB p.63). It is accurate, but it is thin as a "compete" drill.

## Could not open
Nothing. All sources were cached: Start Coaching, Mini EN/CN, USAB Part 2, BASPO school p.7, and the Jr. NBA plans and diagrams.
