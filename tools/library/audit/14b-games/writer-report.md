# Batch 14b — games, U12–U16 — writer report

43 entries: the 43 existing U12, U14 and U16 game items. The U6–U10 games (Batch 14a) are left out. No new items.
**Existing: verified 39 · corrected 4 · unverifiable 0 · removed 0.** Diagrams drawn: 3 items (10 steps). Series: 1
(3 levels). `gen.py --check` passed with the proposal laid into items/games.json ("ok: 506 items");
items/games.json and ActivityLibraryData.swift restored to HEAD afterwards (`git checkout HEAD -- …`).

## Sources opened
- **Jr. NBA plans** (cached text; every name searched in all 48 plans, every plan a cell names read):
  Starter 3, 4, 5, 7, 8, 9, 10, 11, 12; All-Star 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12; MVP 1, 2, 3, 4, 5, 6, 7, 8,
  9, 10, 11, 12. Diagrams looked at: All-Star 7 "11-Person Transition Drill" 1–4, MVP 9 "Additive Transition"
  1–5 (and the file list of 6–12). On the Block's diagram slot (Starter 7/10, All-Star 4) holds only
  `diagram_placeholder.png` in the page HTML — there is no figure.
- **FIBA Mini-Basketball Coaches Manual**, EN and the official Chinese edition: printed p.44 and p.47 (PDF 46, 49);
  p.47's three figures rendered and compared.
- **BASPO "Basketball für Schulen"** (mobilesport.ch 11/2018, read in German): printed p.12 and p.13 (cached text);
  the asset URL answers HTTP 200 with the PDF, so it was kept.
- **Clemente et al. 2020**, J Hum Kinet 71:179–189 — full text from Europe PMC (PMC7052724, saved as
  build/library-sources/pdf/papers/clemente2020.xml, text in text/clemente2020.txt): methods, Table 2, Table 3,
  Figure 2 text, discussion.
- **Conte et al. 2017**, Sports 5(1):3 — PDF from MDPI (pdf/papers/conte2017.pdf, text in text/conte2017/):
  abstract, 2.1–2.2 procedures, results.
- Could not open: nothing.

## Existing items

| item | verdict | what changed | source |
|---|---|---|---|
| 1 on 1 Dribble Duel | verified | steps, 5 loads | All-Star 9 (= 10) |
| Line Battles | verified | steps, key point, 4 loads (time-limit load was missing); nameZh 禁区推进战 → 罚球区推进战 | All-Star 6 (= 7, 10, 12) |
| 1 on 1 – Cones | verified | steps; MVP 7's "games to 4" noted | All-Star 6; MVP 7 |
| 1 on 1 – Dribble Out | verified | steps, 2 closing notes | All-Star 6 (= MVP 10) |
| On the Block 1 on 1 Game | verified | steps, key point; 低位卡位点 → 低位 | Starter 7 (= 10, All-Star 4) |
| Elbows 1 on 1 Game | verified | steps; 限制区 → 罚球区 | Starter 7 (= 10) |
| Full Court 2 on 2 | verified | steps, tactical load; 他 out of the Chinese | All-Star 9 |
| 2 on 2 Around the Cone | verified | steps, tactical load; 他 out of the Chinese | All-Star 9 |
| 2 on 2 Slide Up | **corrected** | page p.13 → **p.12**; German name out; "games on one basket" variation added; steps | BASPO p.12 |
| 3 on 3 Continuous | verified | steps; MVP 1, 4, 9 (to 5 makes) added to sourcePage | Starter 9; All-Star 1, 10; MVP 1, 4, 9 |
| 3 on 3 – Defense Wins | verified | steps, key point | All-Star 4 |
| 3 on 3 No Dribble Game | **corrected** | missing rule added: defenders may not switch off-ball screens, or the offence gets 1 point; steps; 进攻计时 → 进攻时限 | All-Star 1 |
| Post 3 on 3 Game | verified | steps; 低位卡位点 → 低位 | Starter 8 |
| Game on One Basket | **corrected** | page p.14 → **p.13**; the check starts with a **bounce** pass; German name out; out-of-bounds-after-a-basket rule and the cutting tip in steps/points; 2 on 2 / 3 on 3 on four small courts as a variation | BASPO p.13 |
| 4 on 4 alignments | verified | the three alignments as steps, what each emphasises + p.47's coaching note as points, **diagram** | Mini p.47 (+ p.44) |
| 4 on 4 Continuous with Constraints | verified | steps (three named constraints), 2 key points | Starter 3 |
| 4 on 4 No Dribbles | verified | steps | All-Star 10 |
| 5 on 5 | verified | steps; "5 on 5 Controlled" as variation | Starter 3, 5, 8, 12; All-Star 1 (and many more) |
| 5 on 5 With Constraints | verified | steps, key points; the two no-dribble games as variations | Starter 4; Starter 11; All-Star 3 (= MVP 9) |
| 5 on 5 Dictated – Minimum 4 Passes | verified | steps | All-Star 2 |
| 5 on 5 Half Court | verified | steps | All-Star 5 |
| Ball Tag Game | verified | steps, key point, adjustment | All-Star 12 (= MVP 6) |
| Breakout Dribble | verified | steps, 4 loads | All-Star 8 (= 12) |
| Partner Running Pass Drill | verified | steps, key points, load | All-Star 9 (= MVP 8) |
| Around the World – Makes! | verified | steps | MVP 8 |
| 25 Point Free Throw Game | verified | steps (scoring), key points | MVP 5 |
| 3 on 3 Dictated | verified | steps, key point; MVP 3/11's **Pick & Roll** start added to the summary; the set starts as variations; series 1 | All-Star 2, 9, 11; MVP 3, 11 |
| 3 on 3 Kings Court | verified | steps | All-Star 12 |
| 3 on 2 Trailer Game | verified | steps, key point | All-Star 6 |
| 11-Person Transition Drill | verified | steps, 3 loads, **diagram (4 steps)** | All-Star 7 (= 11, MVP 5) |
| 5 on 1 Build Up | verified | steps, 4 loads (the trap on the last pass was not in the summary); 触及限制区 → 球进入罚球区 | All-Star 8 |
| 3 Trips & Flip | verified | steps; the coach's dictated play is the plan's key point | MVP 2 (= 10) |
| Half Court 5 on 5 – 3 seconds | verified | steps, key point | MVP 4 |
| 5 on 5 Situational Play | verified | steps | All-Star 3 (= 6, MVP 8) |
| Small-sided ladder | **corrected** | "2 on 2 gave the most shots" is wrong — 1 on 1 had the most shots (and steals, lost balls, rebounds) per minute, 2 on 2 and 3 on 3 more than the larger formats, 5 on 5 the highest RPE; foul rule completed (no time-outs, no free throws, sideline throw-in); steps; full citation | Clemente 2020 |
| 2 on 2 full-court bouts | verified | RPE and "regional-level U15 team" added; steps (spare balls, throw-in after a foul); full citation | Conte 2017 |
| 1st to 50 | verified | steps, closing note | MVP 6 (= 12) |
| Circle Trap 3 on 3 | verified | steps (with the coach's "change"), 3 loads | All-Star 8 |
| Beating 2 Defenders | verified | steps, key point | MVP 6 |
| Additive Transition | verified | steps, **diagram (3 steps)** | MVP 9 |
| 3 on 3 Dictated – Screen the Screener | verified | steps, key point; 两个篮架 → 两个篮筐; series 2 | MVP 3 (= 11) |
| 3 on 3 Dictated – Elbow Pass | verified | steps, key point; series 3 | MVP 3 (= 11) |
| 5 on 5 Full Court Man to Man | verified | steps | MVP 6 (= 12) |

Chinese: every item has stepsZh (and pointsZh / variationsZh where English has them), line counts checked by script.
howItRunsZh rewritten where the English changed (Slide Up, Game on One Basket, No Dribble, 3 on 3 Dictated, the
ladder, the bouts) or it said 他 (Full Court 2 on 2, Around the Cone); elsewhere only terms were aligned with the
glossary (限制区 → 罚球区, 低位卡位点 → 低位, 进攻计时 → 进攻时限, 篮架 → 篮筐). No 他/她 for a player or coach
anywhere (他们 only as a plural; 其他 is "other").

## New items
None. U12–U16 games are well stocked (43 items, many with set versions folded in as variations); I found no gap a
federation drill I had open would fill without duplicating an existing teamPlay, defence or oneOnOne item.

## Diagrams (10 renders compared, all with the app's court)
- **4 on 4 alignments** (3 steps) — from Mini p.47's three figures: 4 Out, Low Post Triangle, High Post Triangle;
  the circled player in each figure has the ball (3, 2, 1). Mini's court is smaller, so spots are scaled to our
  half court; each render matches its figure.
- **11-Person Transition Drill** (4 steps) — from All-Star 7 Diagrams 1–4 (the plan attacks to the right; our
  full court is upright, so it attacks up; the plan's top sideline is our left). Jr. NBA's dashed arrows are a
  dribble for the ball handler and a cut for the others; Diagram 2's solid line with a ball is a pass and the
  dotted line to the rim a shot. The plan's defenders 1, 2, 6, 7 are drawn as defenders (unnumbered); sideline
  players sit 0.3 m outside the line. Diagram 3's arrow ends a little in front of 11; our pass goes to 11's spot.
  Players the plan greys out in Diagram 3 (3, 4, 5, 6) are left out and named in the step text.
- **Additive Transition** (3 steps) — from MVP 9 Diagrams 1, 3, 5 (2 on 1, 2 on 2 back, 3 on 2). The plan numbers
  both teams 1–5 (filled vs. open circles); team B is numbered 6–10 here, and whichever team defends is drawn as
  unnumbered defenders, including its players waiting 0.3 m behind their baseline. Diagrams 6–12 repeat the
  pattern up to 5 on 5 and are not drawn.
- Not drawn, each with a reason: free play and tag games; the coach may pass to either player (On the Block,
  Elbows) or the plan does not fix sides, spots or sizes (Post 3 on 3, Around the Cone, Breakout, Circle Trap, the
  dictated 3 on 3 starts, Around the World's cone spots).

## Series (1)
**3 on 3 Dictated**: 3 on 3 Dictated (U14) → Screen the Screener (U16) → Elbow Pass (U16). MVP Plans 3 and 11 run
the four dictated starts in this order: Down Screen, Pick & Roll, Screen the Screener, Elbow Pass; the U14 item
carries the first two (and All-Star 2's pass and cut / ball screen).

## Duplicates / overlaps for Luther (none removed — no exact duplicate)
- **4 on 4 alignments** (games U12) and teamPlay's **Purposeful movement, 4 on 4** (U12) both use Mini p.46–47:
  this one the three alignments, that one the movement sequence and coaching note.
- **3 on 3 – Defense Wins** (All-Star 4) and defence's **Defense Wins Championships!** (Rookie 6): same scoring
  idea (only a stop scores), different games (3 on 3 to 4 vs. 2 on 2 with the coach as passer, to 5).
- **3 on 3 Kings Court** (All-Star 12) and **3v3 Champions Court** (Rookie 12, games U8): similar names, different
  formats.
- **5 on 5 Full Court Man to Man** (MVP 6) is not defence's **Full Court Man to Man** (All-Star 8, 1 on 1 zig-zag in
  pairs).
- **Around the World – Makes!** (MVP 8) differs from shooting's **Around the World** (Mini / Start Coaching) and
  Rookie 11's version.
- **5 on 5 With Constraints** now carries the two Jr. NBA no-dribble 5 on 5 games as variations; **4 on 4 No
  Dribbles** and **3 on 3 No Dribble Game** are the 4- and 3-player cousins.

## Notes and open questions
- **5 on 5**: the All-Star headings say "games to 5" and the MVP ones "games to 7", but every text says "until a
  team makes 3 shots"; the item follows the text.
- **Partner Running Pass Drill**: the heading says "8 to 1", which suggests the required passes come down each
  round; the text only says "8 passes … on the first round". Kept as printed.
- **5 on 5 Half Court**: "a possession ends with a made shot, rebound, or a turnover" — the plan does not say
  defensive rebound; kept as printed.
- **1 on 1 – Cones**: the plan puts the coach at the top with a ball but never says who gets it.
- **Small-sided ladder**: the item is a research protocol (national-level boys, mean ages 12.0 and 14.3), not a
  coaching plan; the study measured, it did not recommend a format.
- Glossary: 17 terms added (trap 包夹, throw in 掷界外球, screen the screener 掩护掩护人, the two triangles and
  无中锋 from Mini CN p.47, zone defence 区域防守 and violation 违例 from Mini CN p.34/36, and others marked
  unconfirmed).
