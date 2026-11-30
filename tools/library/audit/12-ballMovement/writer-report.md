# Batch 12 — ballMovement — writer report

26 entries: 23 existing + 3 new. **Verified 23 · corrected 0 · unverifiable 0 · removed 0** (existing), plus 3 new
(all from FIBA Mini, verified). Diagrams drawn: none (all 26 notDrawn, with reasons). Series proposed: none.
`gen.py --check` passed with the proposal in place (504 items); items/ and ActivityLibraryData.swift restored.

## Sources opened
- FIBA Mini-Basketball Coaches Manual, EN and the official Chinese edition: printed p.10–14 (pages 012–016), p.17
  (page 019), p.21 (page 023). Every item number named in the cells was read against its list.
- Jr. NBA plans (cached text), found by grepping all 48 plans: Rookie 1 (Hot Ball, Around The World Wraps, Jump
  Stop Game — the only plan that prints Hot Ball and the Wraps), Rookie 6 and Rookie 11 (Follow the Leader, identical
  text), Starter 1 (Jump Stop Game, identical to Rookie 1). The "Follow the Leader Warm-Up/Slides" in MVP 1, 3, 4 and
  Rookie 11 are different drills. No Jr. NBA diagram exists for any of these drills.
- FIBA Start Coaching Practice Plans, Plan #1 printed p.11 (Lay-up Footwork; no figure).

## Existing items

| item | verdict | what changed | source |
|---|---|---|---|
| Walks and runs with the ball | verified | steps; walking on the inside/outside of the feet (item 1) added to howItRuns | Mini p.10 items 1–2 |
| Heel flicks and high knees | verified | steps; the bent-elbows note as a point | Mini p.10 items 3–4 |
| Ball around the body | verified | steps; "roll it along the floor" added; 2 points (look up; bend knees not waist) | Mini p.10 item 5 |
| Music stop | verified | steps (item 6), dribbling version (item 7) as variation, 1 point | Mini p.10 items 6–7 |
| Which part of the hand? | verified | steps, point | Mini p.11 item 26 |
| High and low | verified | steps | Mini p.12 Body Orientation 10–11 |
| Toss, clap, catch | verified | steps | Mini p.12 Spatial-Temporal 4 |
| Line explorers | verified | steps; Pac Man progression as variation (also its own games item) | Mini p.12 Body Orientation 1, 4 |
| Obstacle roll | verified | steps; Chinese 沙包 → 包 ("bags") | Mini p.12 Spatial-Temporal 1 |
| Clap the rhythm | verified | steps; pairs as variation | Mini p.13 Spatial-Temporal 12 |
| Jack-Hammer Game | verified | steps | Mini p.17 item 8 |
| Car Game | verified | steps with all nine calls; howItRuns now says red light keeps the dribble and a turn changes hands | Mini p.17 item 9 |
| Hot Ball (Taps) and Around The World Wraps | verified | steps, 2 key points, 3 loads; sourceUrl → …/rookie/ (as cached) | Rookie 1 |
| Follow the Leader | verified | steps; howItRuns: coach leads first, hand-over by high five | Rookie 6 (= Rookie 11) |
| Target throw | verified | steps; distances, floor/held circles, moving objects added; 2 points from "Vary the Target" | Mini p.21 activities 1, 3, 4 |
| Throw up to a target | verified | steps, point | Mini p.21 "Vary the Target" |
| Every touch scores | verified | steps | Mini p.21 activities 2, 6 |
| Stop on the signal | verified | steps | Mini p.13 Balance 5, 8 |
| Jump Stop Game | verified | steps, key point, 3 loads; howItRuns adds the return trip and picking up the ball | Rookie 1 (= Starter 1) |
| Partner swaps | verified | steps | Mini p.14 Coordination 21 |
| Clap before the catch | verified | steps | Mini p.14 Coordination 25 |
| Knock the coin | verified | steps | Mini p.14 Coordination 18 |
| Lay-up footwork | verified | steps, 3 teaching points | Start Coaching Plan #1 p.11 |

Every page and item number in the cells was right; nothing needed correcting. The combined items (e.g. items 1–2,
6–7, Balance 5 and 8, activities 1/3/4) contain only what their list items say; nothing from neighbouring items
had crept in. Where howItRuns was extended, it is with words from the same cited items.

## New items (3, all routine, U6)
- **Ball between the ankles** — Mini p.11 items 9–10 (walk, then jump, with the ball between the ankles).
- **Catch it before it goes out** — Mini p.12 Body Orientation item 2 (throw toward a sideline/end line, catch
  before it goes out).
- **Throw, chase and catch** — Mini p.12 Spatial-Temporal items 2, 3 and 8. The Chinese edition misprints item 3 as
  向前抛球 (forward); the English "backwards" is followed.
Each was checked against every items/*.json by name and content (shooting.json's "ankle-lift shots" is a shooting
drill, not this).

## Diagrams
None drawn. All are free activities, pair work or single-player throws with no positions fixed and no source figure
(the Mini lists and these Jr. NBA drills have none; Start Coaching's Lay-up Footwork has no figure). Each item has a
specific notDrawn reason.

## Series
None proposed. No item is a clear level of one skill progression by the sources' own order.

## Chinese
Same line counts throughout; neutral wording (队员, 领头人, 搭档…). Mini CN wording used where it exists (脚踝夹球,
气锤游戏, 汽车游戏, 长凳, 网球 / 3号球). 13 entries added to glossary.json, unconfirmed ones marked.

## Could not open / open questions
- Nothing failed to open.
- Jump Stop Game: the plan's line "Once the group in front of the player moves towards the next jump stop location,
  the next player begins the same process" is unclear (it reads like a staggered start) and was left out of the steps;
  noted in checkNote.
- Car Game Chinese: the Mini CN prints 启动 / 全速 / 倒挡 / 进站加油; the library's 发动引擎 / 最高挡 / 倒车 / 进站 were
  kept as easier calls for 5-year-olds. Luther may prefer the manual's words.
