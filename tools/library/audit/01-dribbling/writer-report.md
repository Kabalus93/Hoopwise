# Batch 01 — dribbling — writer report

44 existing items + 2 new = 46 entries in `proposal.json`.
Verdicts: 42 existing verified, 2 corrected, 0 unverifiable, 0 removed; the 2 new items are verified against their plan.
Drawn: 7 (11 rendered steps). Not drawn: 39. Series: 1 ("Dribble balance", 2 levels).
Chinese: `stepsZh` / `pointsZh` / `variationsZh` written for every item, `zhReviewed: false`. `tools/library/glossary.json` created (49 terms).

## Sources opened
- FIBA Mini-Basketball Coaches Manual, EN and CN (`text/mini-eng`, `text/mini-chn`, PDF page = printed + 2). **The manual does have figures** on some pages (p.18 items 12–13, p.20 item 20, p.29 item 10 — seen in `img/mini-eng`). Only p.29 item 10 belongs to this batch; it is drawn. The Coordination / Speed pages (p.13, 14, 16) and p.5 have no figures.
- FIBA WABC Start Coaching – Practice Plans (`text/startcoaching-plans`; pages 10 and 12 rendered to `img/startcoaching-plans` for the figures).
- Jr. NBA practice plans (`jrnba/*.txt`) and diagrams (`jrnba/diagrams`).
- USA Basketball Youth Development Guidebook, Part 2 (`text/usab-guide-2`; printed p.44 = page-016, so p.45 = page-017 … p.47 = page-019).
- BASPO / mobilesport.ch: the old PDF link (assets01.sdd1.ch …/1691761148/…pdf) returns 403 "Access Denied" to curl and WebFetch. The same training form was found through the site's WordPress search API and opened as a web page: https://www.mobilesport.ch/aktuell/basketball-den-angriff-situationsangepasst-und-zielstrebig-aufbauen-das-dribbling-im-gegenangriff/ — text saved to `img/baspo/dribbling_im_gegenangriff.html`, figure to `img/baspo/dribbling_im_gegenangriff.png`.

## Per item
| key | verdict | what changed | source |
|---|---|---|---|
| U7 Signal dribble | verified | steps added | Mini p.17 item 1 |
| U7 Dribble lines | verified | steps | Mini p.17 item 7 |
| U7 Statue Game | verified | steps (one count / two count) | Mini p.17 item 6 |
| U7 Stop and face | verified | steps; Chinese 中枢脚 → 轴心脚 (Mini CN term) | Mini p.18 item 11 |
| U7 Ball swap | verified | steps; variations (two balls, relay) from the source | Mini p.20 item 22 |
| U7 Marker course | verified | steps; the source's marker skills as a variation (adds "retreat dribble, change hand and dribble forward"); Chinese 后撤运球 → 后退运球 | Mini p.20 item 24 |
| U7 Dribble Chicken | verified | steps, points (Plan #1); **drawn** from the p.12 figure | Start Coaching Plan #1 p.12 (also #3–#6) |
| U7 Copy Cat | verified | steps, points; **drawn** from the p.10 figure | Start Coaching Plan #1 p.10 (also #2, #5, #6) |
| U7 Weak hand, two balls | verified | steps | Mini p.5; p.13 Coord. 5; p.17 item 5 |
| U8 Low, Middle, High Dribble | verified | steps, key points, technical/competitive loads | Rookie 5 (= Rookie 7) |
| U8 Stationary Crossover L/M/H | verified | steps, points, loads | Rookie 3 (= Starter 1) |
| U8 Dribble Balance | verified | steps, points, both technical loads (the partner-pass one was missing); series level 1 | Rookie 8 |
| U8 Cone Dribbling | verified | steps, points, loads; **drawn** from Rookie PP7 diagram 1of2 | Rookie 7 (= Rookie 10, Starter 1, MVP 1) |
| U8 Two balls | verified | steps; 4-ball detail in variation | Mini p.13 Coord. 7, 8 |
| U8 Forward and back in pairs | verified | steps, variation | Mini p.14 Coord. 14 |
| U8 Smacks | verified | steps, point | Rookie 3 |
| U8 One Hand Moving Rolls | verified | steps | Rookie 5 |
| U8 Dribbling in a Linear Path | verified | steps, points of emphasis, walk→jog→sprint | USAB p.46–47 |
| U8 Two balls backwards, figure 8 | verified | steps | Mini p.13 Coord. 6, 9, 10 |
| U8 Dribble starts | verified | step | Mini p.16 Speed 2 |
| U8 First dribble record | **corrected** | page range p.45–46 (was 45–47); the non-dominant hand belongs to "this level", not "later in the level" — howItRuns rewritten to say so; steps, points | USAB p.45–46 |
| U8 Dribble Balance Push | verified | steps, points; series level 2; **drawn** from Rookie PP9 diagram | Rookie 9 (= Starter 7) |
| U8 5-5-5 Creative Dribble | verified | steps, point, competitive + social loads (penalty added) | Rookie 12 (= Starter 5) |
| U8 Relay past standing opponents | verified | steps; **drawn** (2 steps) from the Mini p.29 figure | Mini p.29 item 10 |
| U10 Retreat Dribble Drill | verified | steps, variation; Chinese 后撤运球 → 后退运球 (nameZh too); **drawn** (3 steps) from Starter PP2 diagrams 1–3 | Starter 2 |
| U10 Spin Dribble Drill | verified | steps, points | Starter 6 |
| U10 Change of Speed Game | verified | steps | Starter 8 |
| U12 Gauntlet Dribbling | verified | steps, points, loads | All-Star 1 (= All-Star 9) |
| U12 Partner Decision Dribbling Game | verified | steps, loads (shot types confirmed in the plan) | All-Star 1 |
| U12 Dribbling in the Counter-attack | **corrected** | German title out of the name; source title/link to the mobilesport.ch page; howItRuns adds the figure's opposite corners / opposite directions; points + progression from the page; **drawn** from the page's figure | mobilesport.ch web page (PDF p.14 unconfirmable) |
| U12 Between Cross Behind | verified | steps, points | MVP 6 |
| U12 Open Step Back Breakdown Drill | verified | steps (adds the plan's "to the right") | MVP 9 |
| U14 Contact Dribble | verified | steps, points | MVP 1 |
| U14 Catch a Second Ball Series | verified | steps, point, variations | MVP 2 (= MVP 10) |
| U14 Rhythm Dribbling | verified | steps, point | MVP 2 |
| U14 2-Ball Jab Drill | verified | steps | MVP 3 (= MVP 11) |
| U14 2 Ball Alternate & React | verified | steps | MVP 3 (= MVP 11) |
| U16 Early-Cross Jab Series | verified | steps | MVP 5 (= MVP 12) |
| U16 Hard Step, Hard Pound Breakdown | verified | steps | MVP 5 |
| U16 2 Ball Resistance Dribbling | verified | steps | MVP 6 |
| U16 Over the Line Dribble Drill | verified | steps | MVP 10 |
| U16 In & Out Overs Drill | verified | steps | MVP 10 |
| U16 Figure 8 Dribble 4 | verified | steps (the plan's "fifth dribble" is a slip for the fourth) | MVP 12 |
| U16 1-Ball Pound, 1-Ball Control | verified | steps | MVP 12 |

## New items
- **U10|routine|Side to Side Dribble Low, Middle, High** — Jr. NBA Starter Plan 8 (https://jr.nba.com/basketball-practice-plans/starter/page/8/). One hand moves the ball side to side at three heights; distinct from the crossover drill.
- **U12|routine|Distracted Dribbling** — Jr. NBA All-Star Plan 7 (https://jr.nba.com/basketball-practice-plans/all-star/page/7/). Guided light-pressure defender, coach constraints and cues; three technical loads.
- Considered and **not added**: 1 on 1 Dribble Battle (Starter 7/9/12 — too close to the existing games item "Touch game", Mini p.16); Stationary Dribble Low/Middle (Rookie 2/4 — same as Low, Middle, High); Shadow Dribbling Game (mirroring is already a variation of two items); Stunt Drivers (Starter 10 — same idea as Dribble Chicken); Cone Dribbling – Combination Moves (MVP 10 — the plan never says which moves); Zig Zag Drill with Defenders (MVP 7 — duplicate of the defence item Zig Zag Defensive Slides); Dribble Relays, Dribble Knockout, Pac-Man (relay/tag games — games type, and Pac Man already exists). USA Basketball Part 2 has no further dribbling drills; the Start Coaching dribbling activities are all in the library already.

## Diagrams — renders compared with the source
All renders in `build/library-sources/renders/` were compared side by side with the source figure:
- Dribble Chicken ↔ Start Coaching p.12 figure (two groups crossing; 3 and 6 waiting).
- Copy Cat ↔ p.10 figure. The partners' moves are not drawn (our format cannot move a defender on a dribbling drill); said in the step text. Coach shown as a note "C".
- Cone Dribbling ↔ JrNBA_Rookie_PP7_ConeDribbling_Diagram1of2 (start from the sideline at the figure's bottom = right side of our upright court). Diagram 2of2 is not cached, so the way back is not drawn.
- Dribble Balance Push ↔ JrNBA_Rookie_PP9_DribbleBalancePush. Arrows stop at x 24.8 (not the baseline): ending the middle lane under the far rim made the court draw it red as a drive. Said in the step text.
- Relay past standing opponents ↔ Mini p.29 figure (step 1 zig-zag + lay-up, step 2 return along the sideline). The standing opponents are not in the figure and are not drawn.
- Retreat Dribble Drill ↔ Starter PP2 diagrams 1–3 (lines numbered 1–3 / 4–6 / 7–9 for the source's 1s, 2s, 3s).
- Dribbling in the Counter-attack ↔ mobilesport figure (mirror orientation checked: 4 starts at the corner that becomes bottom-left when the attacked basket is at the top).
Not drawn: every free / open-space / stationary drill, and drills whose source shows no figure and does not fix positions (reason given per item). Marker course: the text fixes the markers but not the lines' positions.

## Series
- "Dribble balance" (平衡运球), block skills: 1 Dribble Balance (Rookie Plan 8) → 2 Dribble Balance Push (Rookie Plan 9). Plan order and the Push drill builds directly on the standing drill. No other series proposed (a two-ball progression across Mini and MVP would mix sources and ages without a source ordering them).

## Chinese and glossary
- Terms are taken from the Chinese Mini manual wherever it has them (运球, 换手, 变速, 变向, 后退运球, 跳步急停, 跨步急停, 轴心脚, 底线, 边线, 罚球线, 半场, 中圈, 罚球区, 胯下运球, 8字形运球, 上篮, 接力赛, 标志物 …).
- I could not open an official Chinese rules text or CBA mini-basketball material (no PDF found; wabc-chn.fiba.com does not resolve from here). Terms the Mini CN does not contain — crossover, behind the back, spin, in-and-out, jab step, step back, triple threat, jump shot, floater, Eurostep, finger pads, shooting hand, cone (标志桶), head up (抬头) — are in the glossary marked **unconfirmed**, mostly kept from the existing library Chinese.
- The Mini CN translates forward/reverse pivot as 左转身/右转身 (wrong); 前转身/后转身 is used, supported by Mini CN p.29 (前转或后转).

## Could not do / open questions for Luther
1. BASPO PDF (p.14) could not be opened (403); the item now points at the mobilesport.ch web page of the same training form, which has the full text and figure.
2. Official Chinese terminology source (篮球规则 / 小篮球规则 CN): not found; ~14 terms unconfirmed (see glossary).
3. Rookie Cone Dribbling diagram 2of2 is not in the cache.
4. Copy Cat partners' movement and the relay's standing opponents are described in text, not drawn.
5. Should "Touch game" (games, U6) and Jr. NBA's "1 on 1 Dribble Battle" be merged or the latter added as a variation of it? Not done here (games file is another batch).
