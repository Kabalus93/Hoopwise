# Batch 03 — footwork ("Stops & pivots") — checker report

13 entries (9 existing, 4 new). **Accept 9 · fix 3 · reject 1 · partial 0.**

| item | verdict |
|---|---|
| Pairs Passing (Mini p.25 item 2) | accept |
| Dribble, stop, pivot, pass (Mini p.28 item 5) | accept |
| Dribble, Pivot, Pass (Start Coaching Plan 1 p.12 / Plan 2 p.17) | accept, drawing included |
| 1.2.3. Triple Threat (Rookie 2, Starter 2) | fix: Chinese wording only |
| Forward and Reverse Pivot Drill (Rookie 4, 7) | fix: one point, Chinese term, series summary |
| The Locomotive (J+S-Kids lesson 4) | accept |
| Under the arms, pivot, pass (Mini p.28 item 2) | accept |
| Corner Passing (Mini p.28–29; Start Coaching Plan 2) | accept, drawing included |
| Red Light (Rookie 2, 8) | accept |
| NEW Running Stop Drill (Rookie 3) | accept |
| NEW Coach Says Pivot Game (Rookie 4) | fix: series summary only |
| NEW Diamond Passing (Starter 1) | **reject: duplicate** |
| NEW Running, Pivoting, and Body Control (USAB Part 2 p.49–50) | accept |

## Problems by kind
- **Duplicate (1).** Diamond Passing does what Start Coaching's "Dribble and Pass" does: four lines, dribble to the middle, jump stop, a pivot the coach names, pass to the next line, join that line. That activity is already in Corner Passing as variation 3, and it is Corner Passing's drawing. Mini p.29 item 7 (Corner Passing's own progression) also passes to the next line. What Diamond adds (a centre cone, one ball, an overhead pass, a new pivot every minute, two loads) could go in a note on Corner Passing. The batch-02 writer reached the same verdict. The reading of "forward pivot left" as the left foot being the pivot foot is also not fixed by the source.
- **Changed meaning (1).** In the Pivot Drill, the pivot-foot rule left out "in the same sequence". The plan says the pivot foot can never change in the same sequence, or it is a travel. The drill itself changes the pivot foot between sets, so the shorter version is wrong.
- **Chinese terms (2).** The Pivot Drill's howItRunsZh says 中枢脚, but the glossary and stepsZh use 轴心脚. The Triple Threat's howItRunsZh says 体前变向 for crossover, but the glossary and variationsZh use 体前换手运球.
- **Series (2 fixes follow from the reject).** The Pivoting series is now two levels: the pivot drill, then Coach Says, which comes right after it in Rookie Plan 4. Both summaries no longer name Diamond Passing.
- I checked every other step, point and variation against its source text and found nothing else. Counts, distances, times and the order of calls all agree.

## Duplicates checked
- **Running Stop Drill** is different from these three:
  - Statue Game (dribbling; Mini p.17 item 6): players dribble and stop on a signal, with a named jump stop or stride stop.
  - Red Light: a dribbling race, stopping into triple threat.
  - 1-2-3 Stop (games): a caller turns round, and anyone seen moving goes back.
  - Jump Stop Game (ballMovement): a race on a hand signal.

  Running Stop is run without a ball, with two-foot, left-foot and right-foot stops held for balance. It is distinct.
- **Coach Says Pivot Game**: no library item is a "Simon says" game.
- **Running, Pivoting, and Body Control**: no item has the 180-degree pivot followed by a run to a spot. It is a USAB skill description rather than a named drill, like the library's other USAB Introductory items.
- **Corner Passing** carries two drills: the Mini corners version, and Start Coaching's four lines into the free-throw line. Its drawing shows only the Start Coaching version, captioned as such. That is acceptable, but splitting the Start Coaching activity into its own item would be cleaner. The writer raised the same point.

## Renders compared
I rendered both drawings myself, with the proposal temporarily in items/footwork.json, then restored it. I compared them with page images of startcoaching-plans.pdf p.12 and p.17, cropped and enlarged.
- **Dribble, Pivot, Pass:** the render matches the p.12/p.17 figure:
  - 1 dribbles in from the left sideline to just below the left elbow.
  - x1 cuts from the sideline (solid line, the defender actor) to the elbow.
  - The pass curves back to 2 at the sideline, with x2 beside 2.
- **Corner Passing (Start Coaching "Dribble and Pass"):** the render matches the p.17 figure:
  - The lines are under the basket, at the left and right sidelines, and at half court.
  - Four dribbles go into the free-throw-line area.
  - The passes go top→left, left→half court, half court→right, right→top, as in the figure's dashed arrows.
  - The next players in line are numbered 5–8, which the step text explains.

## Chinese and glossary
- Line counts match on every list.
- I spot-checked every Mini CN citation against text/mini-chn, and all are present:
  - jump stop: 跳步急停 on p.17 item 6; 跳停 on p.25 item 2 and p.28 items 3 and 5.
  - Forward/reverse pivot: 左转身或右转身 on p.18 item 11 and p.28 item 2; 前转或后转 on p.29 item 7.
  - 转身 on p.28 item 5, 走步 on p.34, 平衡与协调 on p.12, 单脚站立 on p.13 item 8, 单脚跳运球 on p.13 item 1, 击掌 on p.24.
  - p.28 item 6 really says 中圈.
- 前转身 / 后转身 are correctly marked as built, not quoted. The new plain-wording terms are honestly marked unconfirmed.
- Style note, not marked as a problem: several stepsZh use 他 for "them" (Dribble, Pivot, Pass; Under the arms). Neutral wording would be better.

## Sources
All opened and cached: Mini EN and CN, Start Coaching, Jr. NBA Rookie 2/3/4/7/8 and Starter 1/2, J+S-Kids lesson 4, USAB Part 2 p.49–50. Nothing was left unopened.

`git status --short tools/library/items Hoopwise/Models/ActivityLibraryData.swift` is clean.
