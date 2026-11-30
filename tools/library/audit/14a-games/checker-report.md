# Batch 14a — games, U6–U10 — checker report

69 entries checked (67 existing, 2 new). **accept 56 · fix 13 · reject 0.** No entry rejected as a whole; two
diagrams rejected (fix with `rejectFields: ["diagram"]` and a `notDrawn` reason), one diagram redrawn, one series
field dropped.

I formed a verdict on every entry before reading the writer's report.

## Sources opened (all of them, myself)
- FIBA Mini manual EN: PDF pages 10–11, 14–15, 17–22, 24–25, 27, 33–34, 43, 46. The figures on PDF 20 (Four
  Corners), 22 (Relay Race with Pins) and 33 (Hoop Ball, Munnsy Hoops) were compared with the renders. Mini CN:
  every name kept in fibaNameZh and the glossary terms cited were found (pages 18–22, 24, 33–34, 43, 46).
- Start Coaching: p.10, 13 (figure compared with Pass and Win), 14, 18, 20, 23, 40, 50.
- Jr. NBA cached text: Rookie 2, 4, 5, 6, 7, 8, 9, 10, 11, 12; Starter 1, 2, 3, 4, 5, 6, 7, 11, 12 (every Numbers
  Game heading and text).
- J+S-Kids Lessons 1, 4, 6, 9 (German, both pages each). The Lesson 9 URL answers HTTP 200 with a PDF.
- BASPO "Basketball in der Schule" p.5, 8, 9 (German).
- Could not open: nothing.

## Problems found, by kind

**Series (1 series, 3 entries).** Four Corners: the proposed levels 1 (U6) and 2 (U7) are the same game. They have
word-for-word the same steps (both sprint-dribble) and the same diagram, and only U6's variation adds running. That
is not easiest-first. U6 drops the series field (`rejectFields`). U7 becomes level 1 (item 13, sprint dribbling) and
U8 level 2 (item 15, tag version), with a summary to match. The other two series hold up: 20 Passes → Keeping Off
(SC Plan #1 → #3, "rules for offence are the same"), and Hoop Ball → Munnsy Hoops (Mini p.31, "similar to Hoop
Ball").

**Diagrams (3 of 11).**
- Hoop Ball, **redrawn**: in the Mini figure black 2 cuts toward the lane and back out to the lower left (a V), and red
  2 follows. The proposal drew one straight line and left red 2 standing still. I bent the path, added red 2's move
  (defender actor −2), re-rendered it and compared it with the figure.
- Scramble Game, **rejected**: Rookie 8 says the coach throws to "one of the three" attackers. The drawing picks the
  top player, and a different receiver gives a different picture, not a mirror image. The coach is not drawn either.
- Coach Assisted 2 on 2, **rejected**: the plan does not say whether the wing or the corner player passes to the
  coach and cuts (the drawing picks the wing). Nor does it say that the coach passes back to the cutter; the plan
  reads "to the cutter or their teammate".
- Accepted from text: The Chase Game (the four spots along the court are fixed; putting the group to one side does
  not change the meaning), Criss Cross (consistent: the far-right defender passes to the nearer wing, the ball is
  reversed right to left, defenders guard diagonally; the mirror image is the only freedom), and 2 on 2 Surprise
  (the plan's "right or left wing" makes it a mirror choice).
- Accepted from figures: Four Corners U6 and U7 (match the first panel), Relay Race with Pins (6 cones a side, paths
  and team lines match), Munnsy Hoops (players, cuts and the dotted pass match; the hoops are labels), Pass and Win
  (matches SC p.13).

**Source detail (1).** 2 on 2 / 3 on 3 Numbers Game: the correction to games to 5 is right. Rookie 11's heading says
3, while its text and Starter 1, 2, 6, 7, 11 and 12 say 5. But Starter 5 and 12 also head their **2 on 2** game
"games to 3" with "5" in the text. The sourcePage now says so.

**Chinese (6 entries, all consistency with the entry's own steps or the glossary):**
- Into the Key: nameZh 攻入限制区 → 攻入罚球区.
- Hit Relay: 宝物 → 宝藏.
- 5 v 5 closing game: 侧面篮筐 → 边筐.
- Team Tag: 号码背心 → 训练背心.
- Lions and Tigers: the call "Go" was 跑 in howItRunsZh and 开始 in the steps; both now say 开始.
- Coach, What Time Is It?: 比赛时间到！/上篮时间到！ → 比赛时间！/上篮时间！, matching the steps and the variation.

All line counts match (steps, points and variations). No 他/她 is used for a child or coach. 他们 appears only as a
plural, which earlier batches allow.

## The two corrections and the three "As on the U6 tab" rewrites
- Over/Under Relay: confirmed. Rookie 9 says "hand the ball … over their head or under their legs". Mini p.25 item 5
  is rendered correctly as the roll-between-the-legs version plus the sideways hand-off variation.
- Numbers Game: confirmed (see above).
- Four Corners, dribbling: agrees with Mini p.18 item 13. Four Corners, tag version: agrees with p.19 item 15 (item
  13's set-up is restated, and nothing is taken from items 14 or 16). 3 on 3 or 4 on 4: agrees with p.41 (the
  half-court rule) and p.44 (post and perimeter, ball reversal from 4-out, double teams).

## New items
Tower Ball (Turmball, Lesson 9 p.1) and Score and Defend (Treffen und Verteidigen, Lesson 9 p.2) both say what the
German says. They are from J+S-Kids, the URL is readable, and the age (the lessons recommend 8–10) fits. Neither
duplicates anything by name or content in any items/*.json file. The nearest are Hoop Ball and Munnsy Hoops (floor
hoops, no basket) and The Gates (passing.json). Both accepted.

## Accepted without change, notes only
- Dribble Tag's stand-still alternative and Wolf and Sheep's 1-minute alternative are present as variations.
- Crocodile follows Mini in its steps and carries Start Coaching's rules as a variation. That is consistent.
- 3 on 3 across the court (U6) leaves out two of p.41's listed principles (trapping as the ball enters the front
  court, 2x1 lanes). It is a summary, not a change.
- Pivot Tag: "only one catcher at a time can be shaken off" adds "at a time" to "Es kann lediglich ein Fänger so
  abgewimmelt werden". The reading is reasonable and was not changed.

## Glossary
I spot-checked the cited terms against Mini CN: 丝带 (p.17), 标杆 (p.20), 边筐 (p.41), 小场篮球比赛 (p.35),
双人夹击 and 4出 (p.44), 持停规则 (p.16, rightly called a mistranslation), and the five game names (p.18, 19, 22).
All were found as cited. The rest are honestly marked unconfirmed.

## Renders
13 renders compared (11 items) plus a re-render of the corrected Hoop Ball. tools/library/items/games.json and
ActivityLibraryData.swift were restored to HEAD after each render run.
