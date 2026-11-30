# Batch 08 (defence): checker report

37 entries: 35 existing and 2 new (U8 "Defense Wins Championships!", U14 "1 v 1 against a player without the ball").

**Verdicts: 30 accept, 7 fix, 0 reject.** The fixed values are in check.json.

I formed every verdict from the sources before reading any checkNote. I did not read writer-report.md.

## Sources opened

- **Jr. NBA plans** (cached text, build/library-sources/jrnba): Rookie 4, 6 and 8; Starter 3, 4 and 10; All-Star 2, 3, 5, 6 and 8; MVP 1, 2, 4, 5, 6, 7, 8, 9, 10, 11 and 12. I checked every step, point and load word for word. Where a drill is cited in a second plan, I checked that the second plan prints the same text.
- **USA Basketball Youth Development Guidebook, Part 2**: PDF pages 47–48 (printed p.75–76). The writer's change of the page range to p.75–76 is correct, because p.77 is offence.
- **mobilesport.ch (BASPO)**: I fetched all four articles myself, each dated 15 Dec 2025 and taken from Frey (2023), *Manual Basketball*:
  - 1:1 Durchbruchslinie schliessen
  - 1:1 während fünf Sekunden
  - 2:2 und 3:3 ohne Dribbling
  - 1:1-Verteidigung gegen Spieler/in ohne Ball

  I read the German text and the four figures (basket_4_1 to 4_4). They carry the training forms the old items described. The old PDF link really does return 403 AccessDenied.
- **Hupu / Tencent News report on the CBA U12 plan** (news.qq.com): opened.
- **Not checked**: Swiss Basketball "Aufbau der individuellen Verteidigung". It is cited only in checkNotes and in the glossary source for 赢者控球.

## Problems found, by kind

**Content wrong (1)**
- *Tracing the Ball 2 on 2 Game*: howItRuns and howItRunsZh reversed the rotation. They said the attackers become defenders and "the plan does not say who attacks next". The plan says "Switch defense to offense": the defenders attack next. The steps were right; the checkNote repeats the false remark.

**Gap filled with a guess (1)**
- *4 on 4 Rebounding*: howItRuns said "the coach passes **or shoots** so the defenders adjust". The plan's garbled line only supports passing. This was fixed in English and Chinese.

**English and Chinese disagree (2)**
- *Tracing the Ball Breakdown*: variation 3's English dropped the plan's "for added pressure … keeping a good body position", which the Chinese keeps. I completed the English.
- *2 v 2 and 3 v 3 without dribbling*: "transition" should be "offensive transition" (offensive Transition). In Chinese, 攻防转换 is now 进攻转换.

**Diagram errors (3, all redrawn from the figures and re-rendered)**
- *2 v 2 and 3 v 3 without dribbling*:
  - The figure's three-corridor panel goes 1→2, 2→1, 1→3, and all three attackers V-cut.
  - The drawing had a direct 2→3 cross-court pass the figure does not show, and no V-cut for 1.
- *1 v 1 against a player without the ball* (new):
  - The defender's jump to the ball was drawn about 2.3 m short. The figure has it at about (11.7, 6.9), in the passing lane.
  - The backdoor cut was too shallow. The figure has it reaching the block line (y ≈ 2.6) in front of the rim.
- *1 v 1 for five seconds*: the figure's cut has two V's; the drawing had one.

**Wording in a diagram's step text (1)**
- *Tracing the Ball Breakdown*, step 3 said "2 is back on the spot". In fact the closer takes the passer's old spot.

**Source link dead (3)**
- The three corrected BASPO items still linked the dead PDF in `source`, while `sourceUrl`, `sourceTitle` and `checkNote` named the article. I changed `source` to link the article.

**Glossary term (1)**
- *1 v 1 for five seconds*: howItRunsZh used 反跑 for the backdoor cut. Its own variations and points, and the glossary (Mini CN p.47), use 背切.

## Renders compared (all 14 diagrams, 29 steps, against every source figure)

**Agree with their figures (positions, ball holders, line kinds and directions, step count):**
- Tracing the Ball Breakdown (6 figures in 3 steps)
- 2-Person Closeout (diagrams 1–3)
- 2 on 2 Closeout (2)
- Zig Zag with Dribbler: the vertices measured at the FT line, 9.4, 14, 18.7 and 23.4 m
- Tag & Pursue (All-Star PP4 files, the same drill)
- 3 on 3 from Help the Helper (4)
- 1 v 1: close the driving line (both panels)
- 1 on 1 From Post Cross Screen (no switch is shown correctly)
- Load to the Paint (diagrams 1–4)
- 1 on 1 – Stunt & Recover (3)

**Fixed:** the three diagram errors listed above. I re-rendered them with the fixed values. All three now match their figures.

**Drawn from text only:** Closeout, Slide & Backpedal (MVP 7 has no figure). The text fixes every spot (lane line at the baseline, both elbows), so the drawing is acceptable. The side is unstated and "each way" covers it.

The renders were made by copying the items temporarily into tools/library/items/defence.json and running render.sh. Afterwards I restored defence.json and Hoopwise/Models/ActivityLibraryData.swift from HEAD; git status shows neither modified.

## Other checks

- **Unverifiable item**: "Defensive stance and slides" (U12). Its text is identical to HEAD; only the metadata fields were added. The report names only the footwork, so unverifiable is the honest mark.
- **New items, not duplicates:**
  - *Defense Wins Championships!* is close to games "3 on 3 – Defense Wins" (U12) in idea only. It is 2 on 2 with the coach as an outlet, for Rookies.
  - *1 v 1 against a player without the ball*: the closest items are teamPlay "3-Second Deny 1 on 1" (a deny to the block and back), "1 v 1 for five seconds" and "Jump to the Ball". None has the pass, the jump to the ball, the backdoor and the deny on the far side.
  - Both are readable at their URLs. Their ages are plausible.
- **Series:**
  - "Tracing the ball": U8 breakdown (Rookie), then U12 2 on 2 (Starter).
  - "Close out and play": U12 2 on 2, then U16 3 on 3.

  Each is one skill, and the easier level comes first by the Jr. NBA levels.
- **Chinese:** the line counts match everywhere. Crossover is 体前变向 in both items that use it, and no leftover 交叉运球. No singular 他 or 她.
  - 他们 appears in "2 on 2 Closeout" and "3 on 3 from Closeout" (在他们对面). It is a plural "them" for the spots, as earlier batches allowed (他们 is in five other type files). I flagged it here but did not change it.
- **Type flag, not changed:** Jr. NBA files "Hand on Top Drill" under Ball Handling; it trains the attacker's arm. It stays in defence as filed, but the coach may want it moved.

## Glossary spot-checks

- **CBA U12 report entries** (轮转, 补位, 贝壳防守, 强侧, 阻绝, 横滑步, 之字后滑步): all found in the article as quoted, with one exception. The "strong side / weak side" entry quotes 弱侧防守人, but the article says 弱侧队员 (and 强弱侧). The term is right; the quote is not verbatim.
- **Mini CN entries:**
  - 掩护: Mini CN p.43 = PDF page 45.
  - 盯人防守: p.35 = PDF page 37.
  - 进攻篮板球: p.34 = PDF page 36.

  All confirmed.
- **Unconfirmed**: many of the new entries (dig, stunt, backpedal, switch, pull the chair and others) are marked unconfirmed in the glossary itself; that is honest.
