# Batch 08 — defence — writer report

37 entries: 35 existing + 2 new. **Verified 29 · corrected 5 · unverifiable 1 · removed 0** (existing),
plus 2 new (both verified from their source). Diagrams drawn: 14 (29 steps). Series proposed: 2.

## Sources opened
- Jr. NBA plans (cached text), every plan each item cites: Rookie 4, 6, 8; Starter 3, 4, 5, 10; All-Star 2, 3, 5, 6,
  8, 9, 11; MVP 1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, including the plans' "Fundamentals of …" notes (digging, stunt
  and recover). Section headings checked for each drill (sourcePage gives the plan's own section).
- Jr. NBA diagrams: Tracing the Ball Breakdown 1–6, 2-Person Closeout 1–4, 2 on 2 Closeout 1–2, Tag and Pursue
  1–4 (filed as All-Star PP4 on the server; the drill is in All-Star 5 and MVP 4 today), Zig Zag Defensive Slides
  with Dribbler, 3 on 3 from Help the Helper 1–4, 1 on 1 From Post Cross Screen 1–3 (diagram 1 was missing from
  the cache; downloaded from diagram-urls.txt into jrnba/diagrams/), 1 on 1 Stunt and Recover 1–3, Load to the
  Paint 1–4.
- USA Basketball Youth Development Guidebook (Coaching Guide Part 2), printed p.75–76 = PDF pages 47–48.
- BASPO "Training Forms" PDF (assets01.sdd1.ch …1691764795…): **the URL now answers "Access Denied" (403)**, with
  the Swiss user agent too. The same four training forms are on mobilesport.ch as articles (15 Dec 2025, "Quelle:
  Frey, D. (2023): Manual Basketball. Kinder und Jugendliche, BASPO"); read in German with each article's own
  figure (saved in build/library-sources/pdf/baspo-defence/). sourceUrl now points at those articles.
- Swiss Basketball, "Aufbau der individuellen Verteidigung" (FTEM Foundation 2–3, 20 pages, linked from the
  articles), text extracted to text/swiss-edu1/, pages 4 and 8 rendered.
- Hupu / Tencent News report on the CBA U12 camp plan (news.qq.com/rain/a/20260829A059G300), opened.
- For new drills: every Jr. NBA plan's drill titles grepped for defence words and compared with all
  items/*.json; FIBA Mini EN/CN and Start Coaching texts grepped for defence material; the Swiss Basketball manual
  read for drills.

## Existing items

| item | verdict | what changed | source checked |
|---|---|---|---|
| Windows Defensive Slide Drill (U8) | verified | steps, key point, technical load | Rookie 4 (= Rookie 6) |
| One-on-One Tag Game (U8) | verified | page range p.75–76 (cell said 75–77; p.77 is offence); steps, the five points of emphasis, the full-court V-cut extension as a variation | USAB Guide p.75–76 |
| Tracing the Ball Breakdown Drill (U8) | verified | steps, point, 3 technical loads; diagram (3 steps); series level 1 | Rookie 8 (= Starter 5) |
| Defensive stance and slides (U12) | **unverifiable** | text left as it was. The report only names 横滑步, 之字后滑步, 滑步衔接快跑变向 — no set-up, order, times or numbers, nothing a coach can run as written; the CBA plan itself is not linked | Tencent News report |
| Jump to the Ball Drill (U12) | verified | steps (plan has no points, loads or diagram) | All-Star 2 |
| 2-Person Closeout Drill (U12) | verified | steps, key point; diagram (3 steps; the diagrams start with the coach at the top, the text puts the coach on a wing) | Starter 3 |
| Closeout 1 on 1 Drill (U12) | verified | steps incl. scoring, key point | Starter 4 |
| Tracing the Ball 2 on 2 Game (U12) | verified | steps; series level 2 | Starter 10 |
| 2 on 2 Closeout (U12) | verified | steps, key point; diagram (2 steps); series level 1 | Starter 10 |
| Shell Drill – 4 on 4 (U12) | **corrected** | the plan's second tactical load (score only off a screening action) was missing; added to howItRuns and variations; "(Shell)" out of the Chinese name | All-Star 5 (= MVP 5) |
| Closeout, Slide & Backpedal Drill (U14) | verified | steps; diagram drawn from the text (every spot fixed: lane line at the baseline, both elbows) | MVP 7 |
| Zig Zag Defensive Slides – with Dribbler (U14) | verified | steps, key point (two lines); diagram | MVP 9 |
| Ball Up Ball Down Drill (U14) | verified | steps, point ("top foot" = front foot, as the item says) | MVP 4 |
| Closeout to Prevent Middle (U14) | verified | steps, point | MVP 8 |
| Partner Closeout Shooting (U14) | verified | steps, "next" step as variation; Chinese drops 交叉运球 (crossover = 体前变向) | All-Star 8 (Shooting section) |
| Timing the Dribble (U14) | verified | steps | MVP 8 |
| Hand on Top Drill (U14) | verified | steps; note that the plan files it under Ball Handling (it is the attacker's arm work) — kept here as filed | MVP 4 |
| 1 v 1: close the driving line (U14) | **corrected** | German title out of the name (into sourcePage); sourceUrl → mobilesport.ch article; coaching points and 2 v 2 → 3 v 3 progression; diagram (2 steps, from the figure's two panels) | mobilesport.ch article + figure |
| 1 v 1 for five seconds (U14) | **corrected** | German title out of the name; sourceUrl → article; coaching points, six-step progression; diagram (1 step) | mobilesport.ch article + figure |
| Deny Layup Drill (U14) | verified | steps, point | MVP 10 |
| 1 on 1 – 3 Stops (U14) | verified | steps | MVP 1 (= MVP 10) |
| Full Court Man to Man (U14) | verified | steps, point | All-Star 8 |
| 2 v 2 and 3 v 3 without dribbling (U14) | **corrected** | German title out of the name; the progression lacked "half court in three corridors, one attacker in each" — that is where 3 v 3 comes in (the figure shows it 3 v 3), so the remark "the description covers 2 v 2 only" is removed; the "wall" principle against cuts added; diagram (1 step, the three-corridor panel). The three reflection questions are not copied | mobilesport.ch article + figure |
| Tag & Pursue Drill (U14) | **corrected** | removed "In MVP Plan 4 the defender finds the shooter instead" — both plans print the same text ("locate their offensive player"); Chinese no longer says 他; diagram (3 steps) | All-Star 5, MVP 4 |
| 4 on 4 Rebounding (U14) | verified | steps; the plan's 4 perimeter lines + post line for 4 on 4 and its garbled "will or pass" left as they are (noted) | MVP 1 (= MVP 6 "– 5 in a Row") |
| Rebound & Score (U14) | verified | steps, the plan's last sentence as point | MVP 2 |
| 4 on 4 Shell to Rebound (U14) | verified | steps | MVP 2 (= MVP 10) |
| Shell Drill 5 On 5 – with Post (U14) | verified | steps, emphasis as point | All-Star 6 (= All-Star 11, MVP 11) |
| 3 on 3 from Help the Helper (U14) | verified | steps; diagram (3 steps) | All-Star 3 (= All-Star 9, MVP 1) |
| Digging in the Post (U16) | verified | steps; the "Fundamentals of Digging in the Post" definition as point | MVP 8 |
| 1 on 1 From Post Cross Screen (U16) | verified | steps; diagram (2 steps) | MVP 5 (= MVP 8, 12) |
| 3 on 3 Post Entry & Play (U16) | verified | steps | MVP 8 |
| Load to the Paint (U16) | verified | steps; diagram (3 steps, full court) | MVP 11 |
| 1 on 1 – Stunt & Recover (U16) | verified | steps; the "Fundamentals of Stunt & Recover" definition as point; diagram (2 steps) | MVP 2 |
| 3 on 3 from Closeout (U16) | verified | steps, point; series level 2 | MVP 6 (= MVP 12) |

All lists have the same number of lines in English and Chinese. Kept Chinese where it was right; 限制区 replaced by
罚球区 throughout (the glossary's term for the keyway, Mini CN p.17), including the name 回收罚球区.

## New drills (2)
- **Defense Wins Championships!** (U8, compete, kind game) — Jr. NBA Rookie Plan 6, Competing. 2 on 2 in a half
  court where only the defence scores (steal or defensive rebound), the coach as a third attacker/outlet, games to
  5. Closest existing: games "3 on 3 – Defense Wins" (All-Star 4, U12) — the same idea for older players, 3 on 3
  with no coach outlet. Say if that counts as a duplicate.
- **1 v 1 against a player without the ball** (U14, compete) — mobilesport.ch / BASPO, the fourth form of the same
  series as the two BASPO items above (same exercise in the Swiss Basketball manual 4.3). Pass to an assistant,
  jump to the ball, backdoor cut, deny on the other side; coaching points and progression as printed. Not a
  duplicate of "1 v 1 for five seconds", "Jump to the Ball" or teamPlay "3-Second Deny 1 on 1".

Considered and **not added**: Starter 10 "Stunt Drivers" (a dribbling drill despite the name); MVP 5 "Shell Drill 5
on 5 to Live" (offence only, no defence described); All-Star 2's deny drill (= teamPlay "3-Second Deny 1 on 1");
All-Star 9 "Pressure Timing Bursts" (= passing item); MVP 7 "The Zig Zag Drill – with Defender" (= Zig Zag
Defensive Slides, per batch 07); Swiss Basketball manual "Nervensäge" and "Penetrationslinie" (bullet lists of
progressions only, or the same as "close the driving line"); its "Box out" belongs to rebounding.

## Diagrams
Drawn and each render compared with its source figure (`render.sh defence`, 29 PNGs): Tracing the Ball
Breakdown (3), 2-Person Closeout (3), 2 on 2 Closeout (2), Closeout Slide & Backpedal (1, from the text), Zig Zag
(1, full court), close the driving line (2), five seconds (1), 2 v 2 / 3 v 3 without dribbling (1), Tag & Pursue
(3), Help the Helper (3), Post Cross Screen (2), Load to the Paint (3, full court), Stunt & Recover (2), and the new
1 v 1 against a player without the ball (2).
Mapping notes: the coach is drawn as player 9 with a "Coach" note (the assistant likewise); the Jr. NBA dashed
move of a player with the ball is drawn as a dribble; waiting lines behind the baseline are drawn at −0.3 m or
left out and said so; the source's defender numbers are not kept (our defenders are unnumbered) — the step text
maps them. Tracing the Ball uses the lane width the plan states; the Jr. NBA court there is an older wide lane.
Zig Zag: the source draws only the defenders' zigzags, so the dribblers stand with the ball and the text says they
lead the same zigzag. Five seconds: the figure does not show the defender's moves, so the defender is static.
2 v 2 / 3 v 3: corridors cannot be drawn as lines; the step text says where they run.
Not drawn: every other item — no figure in the source and no text that fixes positions (each says why).

## Series (2)
- **Tracing the ball** (跟球手), skills: 1 Tracing the Ball Breakdown Drill (Rookie 8 / Starter 5) → 2 Tracing the
  Ball 2 on 2 Game (Starter 10). Order: plan order within the Starter level, set passes before live play.
- **Close out and play** (扑防后实战), skills: 1 2 on 2 Closeout (Starter 10) → 2 3 on 3 from Closeout (MVP 6/12).
  Same format, one more player and the older level.

## Glossary
24 entries added (help/协防, help the helper/补位, shell drill/贝壳防守, strong/weak side/强侧/弱侧, deny/阻绝 · 阻断,
lateral slide/横滑步, zig-zag backward slide/之字后滑步, trace the ball/跟球, jump to the ball/向球跳步, dig/下沉干扰,
stunt and recover/假协防与回位, backpedal/后退跑, post entry pass/内线入球, screen/掩护 (Mini CN p.43), cross
screen/横掩护, switch/换防, man-to-man/盯人防守 (Mini CN p.35), load to the paint/回收罚球区, crash the offensive
boards/冲抢进攻篮板, drop step/撤步, Winners' ball/赢者控球, wall principle/“墙”的原则, pull the chair/抽椅子, passing
lane/传球路线). The CBA U12 report confirms 贝壳防守, 强侧/弱侧, 阻绝, 补位, 轮转, 横滑步 and 之字后滑步 (the
"rotation" entry's source updated); the rest are marked unconfirmed.

## Open questions for Luther
1. "Defensive stance and slides" (U12) rests on a news report that names footwork only. Keep it as an unverifiable
   item, or remove it?
2. "Defense Wins Championships!" (U8, 2 on 2) beside games "3 on 3 – Defense Wins" (U12): keep both?
3. The BASPO PDF link is dead; the articles on mobilesport.ch are now the source links. Fine?
4. "Hand on Top Drill" is filed under Ball Handling in its plan (an attacker's skill). Leave it in defence?
