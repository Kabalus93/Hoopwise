# Batch 07 — oneOnOne — writer report

14 entries: 12 existing + 2 new. **Verified 10 · corrected 2 · unverifiable 0 · removed 0** (existing),
plus 2 new (both verified from their plan). Diagrams drawn: 4 (7 steps). Series proposed: 1.

## Sources opened
- FIBA Start Coaching – Practice Plans: Plan #4 p.25–29 (text + rendered p.27), Plan #7 p.42 (text + rendered
  page, both figures), Plans #8–#10 p.47, 52, 56, 57 (text).
- FIBA Mini manual p.16 (EN page-018, CN page-018).
- Jr. NBA plans (cached text): Starter 1, 2, 3, 8, 9; All-Star 2, 3, 4; Rookie 1. Diagram folder and
  diagram-urls.txt searched: none of the cited drills has a diagram.
- BASPO "Basketball in der Schule" (mobilesport.ch 11/2018), p.10 and p.11, text and figures (rendered at 6×),
  p.2 referenced for the basic stance, p.12–13 read while looking for new drills.
- For new drills: drill titles of all 48 Jr. NBA plans compared against every items/*.json name; every
  cached text source grepped for 1 on 1 / one on one / 1 gegen 1 / 1v1 (Mini EN+CN, Start Coaching,
  USA Basketball Guide Part 2, BASPO school, J+S-Kids lessons, FFBB).

## Existing items

| item | verdict | what changed | source checked |
|---|---|---|---|
| Defend the Circles (U7) | verified | steps + both teaching points; Chinese rewritten (old text said 他); diagram | Start Coaching #4 p.27 (= #7 p.42, #10 p.56) |
| "GO" (U7) | verified | steps + the two printed teaching points; Chinese rewritten (他); diagram (2 steps) | Start Coaching #7 p.42 (= #8–#10) |
| 1 on 1 from every spot (U7) | verified | sourceTitle/Page only; the manual has one line, nothing to add | Mini p.16, 3.5 item 2 |
| Defense, I Love It Drill (U10) | verified | steps, key point, social load as variation | Starter 1 |
| Read the Hand Drill (U10) | verified | steps (turn-and-come-back put before "switch partners", the order it happens), key point; 体前变向 → 体前换手运球 (glossary) | Starter 9 |
| Shield Steal Game (U10) | verified | steps (no points/loads in the plan) | Starter 2 |
| Middle Corridor (U10) | **corrected** | German title out of the name; "run back on the less crowded side" was a misreading — each pair *starts* on the side corridor with fewer players, the run back is through the middle; "half way" = the half-court line; left-hand/right-hand point and the passing variation added; diagram (2 steps) | BASPO p.10 |
| Rooted 1 on 1 (U10) | verified | steps; tactical load (1 on 2, eight dribbles) as variation | Starter 3 = Starter 8 |
| Pull Back 1 on 1 Game (U12) | verified | steps; the plan's "creative moves" line as the point; 中枢脚 → 轴心脚 (glossary) | All-Star 4 |
| Pivot 1 on 1 (U12) | verified | steps; tactical/competitive/technical loads as variations; 跨步穿越 → 跨步转身 | All-Star 2 |
| Three-quarter 1 on 1 (U12) | **corrected** | German title out of the name; the 50% level was inverted (defence *starts* at the three-point line, then check and 1 on 1 — it does not stop there); "hands over" (übergibt), not "hands or passes"; "Umlaufsinn wechseln" = change the direction of the circuit; key point and variations listed; diagram (2 steps) | BASPO p.11 |
| 1 on 1 Half-court (U12) | verified | steps; series level 1 | All-Star 2 |

No other howItRuns text needed changing. All new and rewritten Chinese is neutral (进攻人, 防守人, 运球人, 搭档…).

## New drills (2)
- **1 on 1+1 Half-court** (U12, compete) — Jr. NBA All-Star Plan 3, Ball Handling (5–7 min). The same
  dribble-up-the-court drill as All-Star 2's 1 on 1 Half-court with a second defender from the sideline and
  10 seconds. No 1-against-2 dribble drill exists in any type.
- **Knee Tag** (U8, compete, group "1 on 1") — Jr. NBA Rookie Plan 1, Ball Handling. One ball; the partner
  tags the dribbler's knees, the dribbler may move only 3 steps. Closest existing item: games "Touch game"
  (Mini p.13/p.16: both dribble and touch ball/knee/back) — that is Knee Tag's second technical load, not the
  drill itself. kind "activity" like the other partner games in this type (it does keep a score; say if it
  should be "game").

Considered and **not added**: 1 on 1 Dribble Battle (Starter 7/9/12, All-Star 3/12 — = "Touch game", as
batch 01 decided); Get Open 1 on 1 (All-Star 3 — same concept as teamPlay "Get Open 1 on 1 from Wing");
Get Open 1 on 1 + 1 (All-Star 5 — a pass-and-read drill, not 1 on 1 with the ball); 1 on 1+1 Pressure
Passing Game (Starter 11 — = passing "Pass Under Pressure Game", per batch 02); Shield Tag (Starter 11 —
Dribble Battle's tactical load); The Zig Zag Drill – With Defenders (MVP 7 — = defence "Zig Zag Defensive
Slides – with Dribbler"); J+S "Das Duell" (= Grab and Shoot); USAB one-on-one tag (= defence "One-on-One
Tag Game"); BASPO p.12–13 game forms (3 v 3, 2 v 2 — not 1 on 1).

## Diagrams
Drawn (renders compared with the source figure each time, `render.sh oneOnOne`, 7 PNGs):
- Defend the Circles — Start Coaching p.27/p.42 figure: corner start, dribble toward the centre circle,
  defender alongside. Matches.
- "GO" — p.42 figure, 2 steps: move across side by side, then the drive into the key. The four
  passes between attacker and defender cannot be drawn (a pass needs an attacker as receiver), so step 1
  carries a note "Passing to each other" and the step text says so.
- Middle Corridor — BASPO p.10 figure, 2 steps: one pair in each side corridor zigzagging the length
  (defender just ahead, same zigzag), then back through the middle. The figure's six round marks along the
  middle are not mentioned in the text and were left out; waiting pairs behind the baseline not drawn.
  The defender's line crosses the zigzag at the turns (as in the figure).
- Three-quarter 1 on 1 — BASPO p.11 figure, 2 steps: both halves (pairs going opposite ways), dribble along
  the sideline, hand-off at free-throw-line height, giver steps ahead to defend; then 1 on 1 to the far
  basket with a shot. Paths simplified to the figure's main turns; lines cross at the turns as in the figure.
  Top pair starts 0.3 m behind the baseline (within the 0.4 m allowed).
Multi-point paths use "straight" so the drawn corners are kept.

Not drawn: the Mini one-liner, and all Jr. NBA drills (no diagram in any of the plans; starting spots only
roughly given — "at or near half court", "around the arc", pairs spread out).

## Series (1)
**Beat the defender up the court** (运球推进突破防守), block skills: level 1 1 on 1 Half-court (All-Star 2,
8 s, one defender) → level 2 1 on 1+1 Half-court (All-Star 3, 10 s, second defender from the sideline).
Order from the plan order and the second drill repeating the first with a defender added.

## Glossary
13 terms added (防守滑步, 罚球圈, 出界, 触碰, 膝盖, 一臂距离, 基本姿势, 交球确认, 通道, 跨步转身, 后拉运球,
波比跳, the Jr. NBA load names). Confirmed in Mini CN: 出界 (p.12, p.32), 触碰 and 膝盖 (p.16); the rest
marked unconfirmed — no Chinese defensive terminology in the opened sources.

## Open questions for Luther
1. "GO"'s two teaching points (head up; "nose behind toes" on the jump stop) are printed beside it in every
   plan but are Dribble Chicken's points and don't fit the activity. Kept as printed — drop them?
2. Knee Tag as kind "activity" or "game"?
3. Should "Touch game" (games) and Jr. NBA's 1 on 1 Dribble Battle be merged (raised in batch 01 too)?

## Files
Only proposal.json, writer-report.md (this folder) and tools/library/glossary.json were written.
tools/library/items/ was restored from git HEAD after each render; ActivityLibraryData.swift, which
render.sh regenerates, was restored with `git checkout` each time.
