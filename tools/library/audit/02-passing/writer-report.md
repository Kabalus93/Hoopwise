# Batch 02 — passing — writer report

24 existing items + 3 new = 27 entries in `proposal.json`.
Verdicts: 19 existing verified, 5 corrected, 0 unverifiable, 0 removed; the 3 new items are verified against their sources.
Drawn: 6 (14 rendered steps). Not drawn: 21. Series: 1 ("Square passing", 2 levels).
Chinese: `stepsZh` / `pointsZh` / `variationsZh` for every list, `zhReviewed: false`. Glossary extended from 49 to 69 terms (no existing entry changed).

## Sources opened
- FIBA Mini-Basketball Coaches Manual, EN and CN (`text/mini-eng`, `text/mini-chn`; PDF page = printed + 2): p.15 (page-017), p.16 (page-018), p.25 (page-027), p.26 (page-028). **p.26 has figures** for items 6, 7, 8 and 9; rendered to `img/mini-eng/page-028.png`. Items 10–12 have none.
- Jr. NBA practice plans: Rookie 1, 2, 3, 5, 7, 8, 9, 10, 11, 12; Starter 4, 5, 6, 7, 8, 9, 10, 11, 12; All-Star 3, 8, 9; MVP 1 (`jrnba/*.txt`), and the diagrams KeepAwayGame 1–4, PressureTimingDrill 1–3, PassItDowntheLineGame 1–6, DribbleJumPStopAndPassDrill 1–2. **PassItDowntheLineGame diagram 5 was missing from the cache** and was downloaded from the URL listed in `jrnba/rookie-9.links` into `jrnba/diagrams/`.
- USA Basketball Youth Development Guidebook, Part 2 (`text/usab-guide-2`): printed p.58 = page-030, p.59 = page-031, p.60 = page-032.
- J+S-Kids Lesson 3 "Passen 1" (`text/js-kids-passen`, PDF rendered to `img/js-kids-passen/`), J+S-Kids Lesson 6 "Passen 2" (`text/js-kids-lektion6`, `img/js-kids-lektion6/`), BASPO "Basketball in der Schule" mobilesport.ch 11/2018 (`text/baspo-school`, page 9 rendered to `img/baspo-school/page-009.png`; the printed page number 9 is the PDF's page 9).

## Per item
| key | verdict | what changed | source |
|---|---|---|---|
| U7 Defender in the middle | verified | steps, progression | Mini p.16, 3.5 item 1 |
| U7 Timed passing | verified | steps, point | Mini p.15, 3.3 item 6 |
| U8 Stationary Wall Passing – Chest | **corrected** | USAB page p.59–60 → p.59 (p.60 is the next skill, Catch Pass from Coach) in `source` and `sourcePage`; steps, key points, loads; the USAB progression as the last variation | Rookie 3 (= Rookie 1); USAB p.59 |
| U8 Make the Connection Game | verified | steps, points, social + technical loads; ZH 体前变向 → 体前换手运球 | Rookie 3 (listed under Ball Handling) |
| U8 Pepper Passing | verified | steps, 2-ball variation; **drawn** from the p.26 item 6 figure | Mini p.26 items 6–7 |
| U8 Square Passing | verified | steps, "on the move" variation; series level 1 | Mini p.26 item 11 |
| U8 Gates Passing Game | verified | steps, points, all four loads (release point and rugby pass were missing from howItRuns — added to variations only); ZH 头上传球 → 双手头顶传球 | Rookie 2 |
| U8 Basketball Tennis | verified | steps, points | Rookie 5 (= Rookie 12) |
| U8 Who Is Ready Drill | verified | steps, points, loads; ZH 传球假动作 → 假传球 | Rookie 9 (= Starter 7, 12) |
| U8 Partner Pass or Shoot Drill | verified | steps, points, load | Rookie 5 |
| U8 The Ball Thief | **corrected** | German title out of the name; the source's Variation 1 (two defenders at once) added to howItRuns and variations | J+S Lesson 3 p.2 |
| U8 2 on 1 Shooting Game | verified | steps, points, loads | Rookie 7 |
| U8 Open & Decide Drill | verified | steps, points, all three loads; ZH 限制区/低位卡位点 → 罚球区/低位 | Rookie 8 (= Rookie 10, Starter 8, 9) |
| U8 Keep Away Game | verified | steps, loads (the one-dribble technical load was missing); **drawn** (4 steps) | Rookie 9 (= Starter 4) |
| U10 Face to Face | **corrected** | German title out of the name; steps, five variations; ZH 头上传球 → 双手头顶传球 | BASPO p.9 |
| U10 Star Passing | verified | steps, Double Star variation; **drawn** from the p.26 item 8 figure | Mini p.26 items 8, 10 |
| U10 2 Ball Square Passing | verified | steps; series level 2 | Mini p.26 item 12 |
| U10 Pass Fake Breakdown Drill | verified | steps, point; ZH name and text 传球假动作 → 假传球 | Starter 5 |
| U10 Pass Under Pressure Game | verified | steps | Starter 6 (Starter 11's "1 on 1+1 Pressure Passing Game" is the same game) |
| U10 The Gates | **corrected** | German title out of the name; steps | J+S Lesson 6 p.2 |
| U10 Pirate Game | **corrected** | German title out of the name; the fourth variation (extra tasks for the way back) was missing — added to howItRuns and variations | BASPO p.9 |
| U14 Pound Pass Drill | verified | steps; ZH 限制区 → 罚球区 | MVP 1 |
| U14 Pound Pass 1 on 1 | verified | steps, tactical load; ZH 限制区 → 罚球区 | All-Star 3 (= All-Star 8) |
| U14 Pressure Timing Bursts | verified | steps; **drawn** (3 steps). Yes, it is the same drill as the PressureTimingDrill diagrams: their file names say PP8, but `jrnba/all-star-9.links` / `.html` place all three on the All-Star Plan 9 page under this drill, and All-Star Plan 8 has no such drill | All-Star 9 |

Keys are unchanged, including the four with German in them (the name changes, not the key).

## New items
- **U8|compete|Pass It Down the Line Game**: Jr. NBA Rookie Plan 9, Passing (https://jr.nba.com/basketball-practice-plans/rookie/page/9/). The baseline group passes and gets the ball back from each sideline player, then a lay-up, rebound and back up the other side; three technical and two physical loads. The heading says "1 minute per group" and the text "3 minutes". I used the text.
- **U8|compete|Dribble, Jump Stop & Pass Drill** (key keeps the plan's "Dribble, Jump Stop, & Pass Drill"): Jr. NBA Rookie Plan 11, Passing (https://jr.nba.com/basketball-practice-plans/rookie/page/11/). Tug for the ball, dribble to the free-throw line, jump stop, bounce pass to the partner running up the side for a lay-up; two technical loads.
- **U8|compete|Passes Against Dribbling**: J+S-Kids Lesson 3 "Passen 1" p.1 (original title *Pässe gegen Dribblings*), with Lesson 6 "Passen 2" p.1 (*Passen gegen Dribbeln*) as a variation. One team passes as often as it can while the other dribbles the course. Placed at U8 beside The Ball Thief from the same lesson.
- Each was checked against every `tools/library/items/*.json` by name and by what it does. **Considered and not added:**
  - Diamond Passing (Starter 1) is nearly the same as footwork "Corner Passing" (Start Coaching version: dribble to the free-throw line, jump stop, pivot, pass to the next line and join it).
  - 1 on 1+1 Pressure Passing Game (Starter 11) is the same as Pass Under Pressure Game.
  - Wing Open & Decide (Starter 10/11) is a ball-screen roll and read into 2 on 1. It is distinct, but it is team play with a screen, and the existing Starter screen items sit at U14 in teamPlay. Left for the teamPlay batch.
  - Pass Tag (Rookie 6) and J+S *Tupfball* are already covered by games "4x3 Pass Tag".
  - Red Light, Cone Knockdown, Make For a Cone, Lay-Up Bowling, 5 Pass Knockout, Partner Running Pass, 3 on 3 Deny, Circle Trap, 1st to 50, Pass & Cut Decision Game, Land Air Sea are already in other types, or are not passing drills.
  - J+S *2 gegen 1* (Lesson 3) is described too thinly (one sentence) and is close to the existing 2-on-1 items.

## Diagrams: renders compared with the source
All 14 renders in `build/library-sources/renders/` were compared side by side with the source figure:
- **Pepper Passing** against Mini p.26 item 6 figure. 1 is in the middle and 2–5 are on the arc; 1 passes to 2 and back, then to 3 and back. It matches. The item 7 (two balls) figure is not drawn because the order of its passes is not readable.
- **Star Passing** against Mini p.26 item 8 figure. 1 and 2 stand 0.4 m behind the baseline. The pattern is 2 → 3 → 4 → 1 → 5 → 2. It matches.
- **Keep Away Game** (4 steps) against JrNBA_Rookie_PP9_KeepAwayGame 1–4. The square of cones sits round the centre circle, so the drawing is on the full court and therefore turned upright (rotated, not mirrored). The plan's player 4 is the defender, drawn as an X that moves (defender cut).
- **Pressure Timing Bursts** (3 steps) against PressureTimingDrill 1–3. The Jr. NBA diagrams are not to scale; positions follow them proportionally. The cut ends near the wing spot where diagram 2 shows the catch (diagram 1's arrow stops a little short of it). Waiting pairs stand 0.3 m behind the baseline and at half court.
- **Pass It Down the Line Game** (4 steps) against PassItDowntheLineGame 1–6. Diagrams 1–2 and 3–4 are each one step (pass, run on, get it back); 5 is the lay-up and 6 the outlet pass to the other side. Turned upright. The rest of the baseline group is not drawn.
- **Dribble, Jump Stop & Pass Drill** against DribbleJumPStopAndPassDrill 1. The waiting players beyond half court (2–5, 7–10) are left out and the step text says so. Diagram 2 (the two running back to the opposite lines, off the court) is described in the text, not drawn.
- **Not drawn**:
  - Every Jr. NBA drill without a diagram.
  - Mini items without a figure (Square Passing, 2 Ball Square Passing, Timed passing, Defender in the middle).
  - The four Swiss sketches. Vis-à-vis is not to scale (pairs drawn ~7 m apart, the text says 3 m). The Ball Thief, The Gates and Pirate Game are schematic, and their text does not fix positions.
  - Passes Against Dribbling (schematic loop course).

## Series
- "Square passing" (方形传球), block skills: level 1 Square Passing (Mini p.26 item 11, U8) → level 2 2 Ball Square Passing (item 12, U10). The manual describes item 12 as item 11 with two balls going opposite ways.
- No other series. Pound Pass Drill (MVP 1) → Pound Pass 1 on 1 (All-Star 3) would be a natural pair, but the plans order them the other way round (All-Star comes before MVP), so I did not impose an order.

## Chinese and glossary
- Added 20 terms: 双手胸前传球, 击地传球, 双手头顶传球 (Mini CN p.14), 接球 and 拦截 (p.25), 假传球 (p.9), 防守队伍 and 投篮 (p.15), 一对一 (p.16), 底角 (p.18), 切入 (p.37), 侧翼 and 低位 (p.39). Marked **unconfirmed**: 肘区, 弧顶, 单手传球, 肩上传球, 低手传球, 2打1/3打2, 碰到球, 切出.
- Wording brought into line with the Mini CN terms in existing howItRunsZh / nameZh:
  - 头上传球 → 双手头顶传球
  - 传球假动作 → 假传球 (Pass Fake Breakdown's nameZh is now 假传球分解练习)
  - 限制区 → 罚球区 (the Mini CN word for the lane)
  - 体前变向 → 体前换手运球 (the glossary's crossover, per the batch-01 checker's note)
- Each change is noted in the item's checkNote.
- As in batch 01, no official Chinese rules text or CBA mini material could be opened.

## Could not do / open questions for Luther
1. The Swiss sketches are not drawn (schematic or not to scale). If you want them anyway, they would have to be drawn as "a layout like this", which the brief does not allow.
2. Pepper Passing's 2-ball figure (item 7) is not drawn: its four passes are numbered, but the numbers cannot be matched to the arrows with confidence.
3. Pass It Down the Line Game: the plan says both 1 minute (heading) and 3 minutes (text). I used 3 minutes.
4. Wing Open & Decide (Starter 10/11) is a good pick-and-roll reading drill and is not in the library. I suggest it for the teamPlay batch.
5. Stationary Wall Passing still mixes two sources (Jr. NBA drill + the USAB catching progression as a variation). Splitting the USAB catching drills into their own item could be cleaner.
