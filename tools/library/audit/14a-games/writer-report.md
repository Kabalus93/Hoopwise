# Batch 14a — games, U6–U10 — writer report

69 entries: the 67 existing U6–U10 game items + 2 new. The U12–U16 games (43 items) are left out of the proposal, as
instructed (a later batch). **Existing: verified 65 · corrected 2 · unverifiable 0 · removed 0.** New: 2 (both
J+S-Kids, verified). Diagrams drawn: 11 items (13 steps). Series: 3. `gen.py --check` passed with the proposal laid
into items/games.json ("ok: 506 items"); items/games.json and ActivityLibraryData.swift restored to HEAD afterwards.

## Sources opened
- **FIBA Mini-Basketball Coaches Manual**, EN and the official Chinese edition: printed p.8–9, 12–13, 15–20, 22–23,
  25, 31–33, 35–37, 41, 44 (PDF pages +2), every cited item number read against its list; figures on p.18, 20, 31,
  32, 41, 44 rendered and looked at. Every page and item number in the cells was right.
- **FIBA Start Coaching – Practice Plans** (printed page = PDF page): Plan #1 p.10, 13, 14; Plan #2 p.18, 19; Plan #3
  p.20, 23, 24; Plan #7 p.40; Plan #8 p.45; Plan #9 p.50, 54; Plan #10 p.59. Figures on p.13 and p.14 looked at.
- **Jr. NBA plans** (cached text; every name searched in all 48 plans): Rookie 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12;
  Starter 1, 2, 3, 4, 5, 6, 7, 9, 11, 12; All-Star 5, 7, 8. None of these games has a Jr. NBA diagram.
- **J+S-Kids "Einführung Basketball"** (read in German): Lessons 1 (Dribbeln 1) and 9 (Passen 3) — **downloaded this
  batch** from the cited mobilesport.ch links, which work (HTTP 200, saved as pdf/js-kids-lektion1.pdf and
  js-kids-lektion9.pdf, text in text/js-kids-lektion1 and -9); Lessons 2, 3, 4, 5, 6 (cached).
- **BASPO "Basketball in der Schule"** (mobilesport.ch 11/2018), p.5, 8, 9 (cached).

## Existing items

| item | verdict | what changed | source |
|---|---|---|---|
| Pac Man | verified | steps | Mini p.12 Body Orientation 1 |
| Tiger Tail | verified | steps; dribbling as variation; 他 out of the Chinese | SC Plan #9 p.50 |
| Tail Game | verified | steps | Mini p.17 item 10 |
| Dribble Tag | verified | steps; stand-still-until-freed and all-dribble as variations | Mini p.17 item 2 |
| 1-2-3 Stop | verified | steps (caller may count fast) | Mini p.19 item 17 |
| Wolf and Sheep | verified | steps; the 1-minute alternative | Mini p.19 item 16 |
| Fisherman | verified | steps | Mini p.19 item 14 |
| Four Corners | verified | steps, running as variation, diagram, series 1 | Mini p.18 item 13 + figure |
| NBA Tag Game | verified | steps ("NBA!" call, last 2–3 become taggers), key point, load | Rookie 6 (= Rookie 8) |
| Transfer the Treasure | verified | steps, key point, 2 loads | Rookie 6 |
| Touch game | verified | steps; shoelaces (p.16) as variation | Mini p.13 Coord. 4; p.16 Speed 3 |
| Dribble races | verified | steps | Mini p.15 Endurance 1–3 |
| Crocodile | verified | steps (Mini), SC teaching points, SC version and Mini team version as variations | Mini p.22 item 9; SC Plan #1 p.14 (= #2 p.19) |
| All Together to the Basket | verified | steps, 2 variations | Mini p.23 item 1 |
| Hoop Ball | verified | steps, point, diagram, series 1 | Mini p.31 + figure |
| More attackers than defenders | verified | steps (p.16), points (p.25) | Mini p.16 A&C 3; p.25 |
| 3 on 3 across the court | verified | steps, transition point, half-court rule | Mini p.33, 35, 41 |
| Dribble Gang | verified | steps | Mini p.17 item 4 |
| Dog and Hare Game | verified | steps (winner = one player) | Mini p.18 item 12 |
| Four Corners, dribbling | verified | full howItRuns instead of "As on the U6 tab"; steps, diagram, series 2 | Mini p.18 item 13 + figure |
| Relay Race with Pins | verified | steps, diagram; Chinese 标杆 / 标杆接力赛 as in Mini CN | Mini p.20 item 20 + figure |
| Swipers Game | verified | steps, 2 loads; 他 out of the Chinese | Rookie 6 (= Rookie 7) |
| 20 Passes | verified | steps, teaching points, Mini p.8 version; series 1 | SC Plan #1 p.10; Mini p.8 |
| 20 Passes, Keeping Off | verified | steps, teaching points, Mini p.9 version; series 2 | SC Plan #3 p.20; Mini p.9 |
| 4x3 Pass Tag | verified | steps (Mini), SC teaching points, Jr. NBA team version as variation | Mini p.32; SC #7 p.40 (= #8 p.45); Rookie 6 |
| Munnsy Hoops | verified | steps, diagram, series 2 | Mini p.31 + figure |
| 5 Point Passing | verified | steps, 4 variations | Mini p.32 |
| Pass and Win | verified | steps, teaching points, diagram | SC Plan #1 p.13 + figure (= #2 p.18) |
| Tallyball Touchdown | verified | steps (restart in the keyway), points | SC Plan #3 p.23 |
| 5 Possessions | verified | steps (coach's pass), points | SC Plan #1 p.14 (= #2, #3) |
| 3 on 3 or 4 on 4 across the court | verified | full howItRuns instead of "As on the U6 tab"; steps, 2 variations | Mini p.41, p.44 |
| Skip Tag | verified | steps, point, 2 loads | Rookie 4 |
| Freeze Tag | verified | steps, 2 loads | Rookie 5 (= Rookie 11, Starter 3; Starter 6 dribbling) |
| Robbers and Police | verified | German name out; relinked to the working Lesson 1 PDF (same URL); steps; 他 out of the Chinese | J+S Lesson 1 p.2 |
| Lions and Tigers | verified | steps, fairness point, 4 loads | Rookie 7 |
| Snake Dribbling | verified | steps | Rookie 8 |
| Four Corners, tag version | verified | full howItRuns instead of "As on the U6 tab"; steps; series 3 | Mini p.19 item 15 (+ item 13) |
| Mascot Tag | verified | steps | Rookie 11 |
| Coach, What Time Is It? | verified | steps, point, load | Rookie 4 |
| Dribble Chaos | verified | steps, points | SC Plan #3 p.20 |
| Up or Down Game | verified | steps, points, 2 loads | Rookie 2 (= 4, 10) |
| Capture the Cones Game | verified | steps, 3 loads (lay-up after a tag added) | Rookie 8 (= 10) |
| Tic-Tac-Toe Dribbling Game | verified | steps | Rookie 9 |
| The Ball Carts | verified | German name out; steps | J+S Lesson 4 p.1 |
| Over/Under Relay | **corrected** | the ball is *handed* back, not passed; steps; Mini's two versions as variations | Rookie 9; Mini p.25 item 5 |
| Points Game | verified | steps, points | SC Plan #2 p.18 (= #3 p.23) |
| Into the Key | verified | steps, points | SC Plan #1 p.13 |
| Cone Knockdown Game | verified | steps, points, deload | Rookie 7 (= 12, Starter 9) |
| 5 Pass Knockout | verified | steps, 4 loads | Rookie 7 |
| Advantage Numbers Game | verified | steps, points, 2 loads | Rookie 2 (= 3, 4) |
| 2 on 2 / 3 On 3 Numbers Game | **corrected** | the 3 on 3 target is no longer "unclear": Rookie 11's heading says 3, but its text and all Starter plans (1, 2, 6, 7, 11, 12) say 5 | Rookie 7, 11; Starter plans |
| Scramble Game | verified | steps, point, load, diagram | Rookie 8 (= 9, Starter 6) |
| 2 on 2 Surprise | verified | steps, points, 2 loads, diagram; 他 out of the Chinese | Rookie 10 |
| Coach Assisted 2 on 2 | verified | steps, points, 2 loads, diagram | Rookie 5 |
| 3v3 Champions Court | verified | steps, point, 5 loads | Rookie 12 |
| Team Tag | verified | steps, 2 loads | Starter 2 (= 9, All-Star 5) |
| The Chase Game | verified | steps, 3 loads, diagram (2 steps) | Starter 1 (= All-Star 5) |
| Jail Break | verified | steps | Starter 3 (= 6, 12) |
| Pivot Tag | verified | German name out; steps, 3 variations | BASPO p.5 |
| Fir-Tree Tag | verified | German name out; steps, 4 variations; 他 out of the Chinese | BASPO p.5 |
| Rabbit Hunt | verified | German name out; steps | J+S Lesson 6 p.1 |
| Ball Depot | verified | German name out; steps, the thief variant | J+S Lesson 9 p.1 |
| Hit Relay | verified | German name out; steps (treasure fetched dribbling), 2 variations | BASPO p.8 |
| Line Ball | verified | German name out; steps; BASPO school version + its variations | J+S Lesson 6 p.1; BASPO p.9 |
| Criss Cross Game | verified | steps, 2 loads, diagram (2 steps); 他 out of the Chinese | Starter 4 |
| Scrimmage Activity | verified | steps, point | SC Plan #9 p.54 (= #10 p.59) |
| 5 v 5 closing game | verified | German name out; steps | end of J+S Lessons 1–6 and 9 |

Chinese: every item has new stepsZh/pointsZh/variationsZh; howItRunsZh rewritten where the English changed
(Tiger Tail, Tail Game, Relay Race with Pins, the three "As on the U6 tab" items, Over/Under, Numbers Game) and where
it said 他 (five items). 限制区 in old howItRunsZh changed to 罚球区 (the keyway term used in the steps and in Mini CN).
Mini CN game names used where natural (渔夫游戏, 狼与羊游戏, 小狗与野兔游戏, 四角落游戏, 鳄鱼游戏, 标杆接力赛);
where the Chinese edition translates "tag" literally (运球贴标签, 4x3传球贴便签) or calls the floor hoop 篮圈 (= rim),
the coach-friendly nameZh is kept and FIBA's name stays in fibaNameZh.

## New items (2, both U10 game, J+S-Kids Lesson 9 "Passen 3", read in German)
- **Tower Ball** (Turmball, p.1): pass to your player standing on a vaulting box in the key 2 m from the basket.
- **Score and Defend** (Treffen und Verteidigen, p.2): both teams race the ball to the far basket with passes only;
  the first to score hands its ball to the coach and defends; basket 2 points, ball won 3.
Both checked against all items/*.json by name and content. The U6–U10 games are otherwise well stocked; I did not add
more (Mini's "Statue Game" and "21" are already in the library; its "Dribble Tag – Lines", p.17 item 3, is a
near-copy of Pac Man).

## Diagrams (13 renders compared, all with the app's court)
- From source figures: **Four Corners** (U6 and U7, Mini p.18 first panel), **Relay Race with Pins** (Mini p.20),
  **Hoop Ball** and **Munnsy Hoops** (Mini p.31; hoops as "hoop" notes — the drawing has no hoop object; Hoop Ball's
  red team as defenders), **Pass and Win** (SC p.13). Each render matches its figure.
- From text that fixes every spot (the plans have no diagram): **The Chase Game** (2 steps; sideways the group is put
  along one side — the first try down the middle drew the dribbles as red drives into the rim), **Criss Cross Game**
  (2 steps; the defending team drawn as 4–6 while it passes along the baseline, then as defenders), **Scramble Game**
  (coach not drawn), **2 on 2 Surprise**, **Coach Assisted 2 on 2** (one side; the coach drawn as 5 with a note).
- Not drawn, each with a reason: tag games and free play; figures that show one moment of free play (Dog and Hare,
  4x3 Pass Tag, Into the Key, 3x3/4x4 principles); 5 Point Passing (shaded zones); 5 Possessions (SC p.14's small
  figure cannot be read reliably).

## Series (3)
1. **Four Corners**: Four Corners (U6) → Four Corners, dribbling (U7) → Four Corners, tag version (U8) — Mini item 13
   then item 15 ("an alternative to activity 13").
2. **20 Passes**: 20 Passes (U7, SC Plan #1) → 20 Passes, Keeping Off (U7, SC Plan #3, "rules for offence are the same").
3. **Hoop games**: Hoop Ball (U6) → Munnsy Hoops (U7) — Mini p.31, "similar to Hoop Ball".

## Duplicates / overlaps for Luther (none removed — no exact duplicate)
- **Four Corners (U6)** and **Four Corners, dribbling (U7)** are the same Mini item 13; U6 only adds that it may be
  played running. Kept as series levels 1–2; merging them is your call.
- **3 on 3 across the court (U6)** and **3 on 3 or 4 on 4 across the court (U7)** overlap (both use Mini p.41).
- **Pac Man** = the Pac Man progression already listed as a variation of ballMovement's **Line explorers** (Mini p.12 item 1).
- **Tail Game** (one tagger, Mini) and **Tiger Tail** (everyone, Start Coaching) are similar ribbon games, different rules.
- **The Ball Carts** (U8, dribbling) and **Ball Depot** (U10, passing) are the dribbling and passing versions of one
  J+S game.
- **4x3 Pass Tag** carries Jr. NBA's team **Pass Tag** as a variation; Jr. NBA's own drill is not a separate item.
- **Tower Ball** (new) is close in idea to Hoop Ball / Munnsy Hoops but uses a box near the basket.

## Notes and open questions
- **Skip Tag** (Rookie 4): the physical load says the tagger rejoins "as a non-tagger" after tagging someone, which sits
  oddly with the main rule (every tagged player helps tag). Both kept as printed.
- **1-2-3 Stop**: the Chinese Mini edition adds that each number must be said aloud; the English is followed.
- **Mini CN p.16 item 3** mistranslates "uneven number" as 奇数 and "keepings off" as 持停规则 — not used.
- **Crocodile**'s howItRuns mixes the two sources (close to the basket from Start Coaching, the baseline from Mini);
  the steps follow Mini and the Start Coaching rules are a variation.
- **Touch game** includes, as printed, "untie the partner's shoelaces" (Mini p.16) — given as a variation; drop it if
  unwanted.
- Could not open: nothing — every cited source opened.
