# Batch 01 — dribbling — checker report

46 entries (44 existing, 2 new). Each was checked against the cited source opened by the checker
(Mini EN/CN text and page images, Start Coaching p.10/p.12 images, Jr. NBA plan texts and diagrams,
USAB Part 2 pages 17–19 (= printed p.45–47), the mobilesport.ch page and figure). Verdicts were formed
before the writer's report was read.

## Counts
- accept: 42 (incl. both new items)
- fix: 4 (one of them a partial reject of the diagram)
- reject: 0
- partial reject: 1 (Copy Cat — diagram dropped, rest accepted; written as `fix` + `rejectFields` so the
  `notDrawn` reason can be set)

## Problems by kind
**Wrong meaning (fixed)**
- U7 Statue Game — howItRuns (EN and ZH) said a *late* stop loses a point; Mini p.17 item 6: a player who
  *does not stop* loses a point. The steps were already right.

**Count / volume (fixed)**
- U8 Low, Middle, High Dribble — the plan heads it "2 x 20 seconds each level & each hand"; the entry gave one
  20 s round, halving the work. Sentence added to howItRuns / howItRunsZh.

**Source reference (fixed)**
- U8 First dribble record — the short `source` still said USAB p.45–47; the drill is p.45–46 (p.47 is the next
  drill). The writer's report says this was changed, but only `sourcePage` was.

**Diagram (partial reject)**
- U7 Copy Cat — the source figure draws each partner sliding with the dribbler and ending in front (toward the
  coach). The render leaves the partners standing and runs the dribble round the partner to finish *past* it —
  it shows the dribbler beating the partner, the opposite of the drill's rule. The writer notes the format could
  not move the partners; then the drill should not be drawn. Diagram dropped, `notDrawn` set.

**Minor, accepted (noted in check.json)**
- Plan volumes are given for some items and not others (Cone Dribbling 3 x down and back, Dribble Balance Push
  2 x down and back, Over the Line 2 x 30 s, 1-Ball Pound 3 x 20 s, Hard Step 2 min, Resistance 2 x 30 s) — omitted,
  not misstated.
- Renders leave out waiting players in Cone Dribbling, Dribble Balance Push and the Counter-attack.
- Open Step Back: howItRuns paraphrases the timing loosely; steps carry the source wording.
- The Counter-attack item KEY still holds the German title (name fixed; key is an identifier).
- Source slips handled correctly by the writer: MVP 12 "fifth dribble" → fourth; MVP 3 "pound both" vs
  "alternate" → alternate; Rookie 9 "sideline" vs "baseline" → baseline (as the figure).

## Renders compared (10 renders, 7 items; rendered by the checker from proposal.json, items file restored)
| item | source figure | result |
|---|---|---|
| Dribble Chicken | Start Coaching p.12 | matches |
| Copy Cat | Start Coaching p.10 | **wrong** — partners' slides missing, dribbler ends past partner |
| Cone Dribbling | JrNBA_Rookie_PP7_ConeDribbling_Diagram1of2 | matches (waiting players not drawn) |
| Dribble Balance Push | JrNBA_Rookie_PP9_DribbleBalancePush | matches (waiting players not drawn) |
| Relay past standing opponents (2 steps) | Mini p.29 (PDF p.31) | matches |
| Retreat Dribble Drill (3 steps) | JrNBA_Starter_PP2_RetreatDribbleDrill 1–3 | matches |
| Dribbling in the Counter-attack | mobilesport.ch figure | matches turned upright (start ~2.5 m from each baseline, opposite corners; waiting players not drawn) |

"Plan shows no diagram" claims were checked against the cached diagram list and plan texts: none of those drills
has a Jr. NBA diagram. Mini pp.13–20 carry no figure for any of this batch's items.

## New items
Both readable in the cache, from Jr. NBA (established publication), text agrees line by line, no duplicate in
tools/library/items/*.json (Side to Side is one-handed, unlike Stationary Crossover; Distracted Dribbling differs
from Contact Dribble), ages consistent with the other Starter (U10) / All-Star (U12) items.

## Series
"Dribble balance": Dribble Balance (Rookie 8, standing) → Dribble Balance Push (Rookie 9, moving). One skill,
easiest first, plan order. Accepted.

## Chinese
Line counts match in every entry. Meaning spot-checked for all 46; the only meaning error was Statue Game's
howItRunsZh (fixed with the English). Wording notes, not verdict-changing:
- Crossover is 体前变向 in some places (Stationary Crossover name/howItRuns, Between Cross Behind howItRuns)
  and 换手 / 体前换手运球 in others (glossary: 体前换手运球 / 换手). Worth one consistent choice.
- In & Out Overs howItRunsZh adds the gloss （假变向）.
- Writer's term changes 中枢脚 → 轴心脚 and 后撤运球 → 后退运球 are supported by Mini CN p.18 item 11 / p.20 item 24.

## Glossary spot-checks (Mini CN text)
Confirmed at the cited pages: 轴心脚 (p.18), 后退运球 (p.20), 倒走 / 倒退运球 / 跳步急停 / 跨步急停 / 运球线
(p.17), 胯下运球 (p.12), 8字形运球 and 下巴 (p.13), 向上看 for head up (p.14), 防守球员 (p.16), 圆锥体 (p.15),
上篮 and 前转或后转 (p.29), 抢断 (p.31), 快攻 (p.34), 突破上篮 (p.36). The "unconfirmed" labels on the
non-Mini terms are honest.

## Could not open
Nothing needed for a verdict. The old BASPO PDF link (403) was not retried; the mobilesport.ch page holds the
same form. Rookie Cone Dribbling diagram 2of2 is not cached (the way back is not drawn, which is fine).
