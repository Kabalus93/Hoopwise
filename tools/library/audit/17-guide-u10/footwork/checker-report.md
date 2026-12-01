# Batch 17, footwork group — checker report

2 Dec 2026. 13 entries: 11 new, 2 existing items tagged.

| | accept | fix | reject |
|---|---|---|---|
| defence (6) | 5 | 1 | 0 |
| footwork (3) | 2 | 1 | 0 |
| games (4) | 3 | 1 | 0 |
| **all (13)** | **10** | **3** | **0** |

## Sources opened
- USA Basketball Youth Development Guidebook, 2nd ed. — PDF pages 38–39 (printed 72–74), 69–71 (134–139),
  115–116 (226–229), as text AND as rendered pages (the text extract puts a left page's folio after the right
  page's text, so the page split was checked on the images). Every cited printed page is right: stance p.72–73
  (overview p.72, Skill 1 p.73), slide p.73–74, pivoting p.135–136 (p.134 is a photo), change of direction
  p.136 (overview p.135), Foundational 360-degree movements p.137–138, Advanced stance p.227, Advanced
  360-degree movement p.228. No drill figures on any of these pages (photos only), so notDrawn is right.
- DBB Minileitfaden 2022 — PDF pages 44, 80, 96 (contents 42, 78, 94), text and images (photos only).
- Jr. NBA Rookie Plan 4 (Windows Defensive Slide Drill, Forward Pivot Basic, Fundamentals of Pivoting) and
  Rookie Plan 7 (Reverse Pivot Drill) — cached text.
Nothing could not be opened.

## Problems by kind
- **Wrong rung (1):** "360-degree movement: following an attacker" — sound text from the FOUNDATIONAL level,
  tagged footwork.5, whose technical work the rung map cites at the ADVANCED level only. See below.
- **Wording that changes the meaning (1):** "Changing direction and speed" step 4 "push off the right foot
  quickly" — the source says "the appropriate foot"; "right" reads as the right-hand foot. Fixed to "the
  correct foot" (the Chinese already said 正确的那只脚).
- **Guide field (1):** "Team gate dribble" suits U10 + U12; U12 is for Advanced-level USA Basketball work only.
  Fixed to U10.
- Tagged items (Windows Defensive Slide Drill, Forward and Reverse Pivot Drill): text unchanged from HEAD and
  still agrees with the plans; only rungs / role / suits / status and a checkNote line were added. Tags right.
- Text vs source: every step, point and variation of the 11 new items is in the source. Small liberties, all
  acceptable: the Introductory stance says "no ball" (the source says no offensive players); Hello-away says
  "another child" (source: "a child"); Freeze's harder versions are numbered 1 / 2 a) / 3 b) on the page
  without naming the exercise — the writer's reading (1 and 2 a) for Freeze, 3 b) for the hoop game) is the
  only one that makes sense of the contents.
- Skills, not drills: the five USA Basketball items (stance, slide, both 360-degree items, pivots, change of
  direction) are skill descriptions with no set-up. BRIEF rule 4 asks for drills "where the source describes
  it as a drill you can write up"; the library already holds USA Basketball skills written this way (e.g.
  "Running, Pivoting, and Body Control"), so they are accepted — but Luther should know that footwork.4 and
  footwork.5 hold no actual drill.
- Duplicates: none. Checked all items/*.json by name and by what they do: "Freeze Tag" (Jr. NBA, tag and
  unfreeze), "Pivot Tag (Sternschritt-Fangis)" (BASPO, dribble tag), "Defensive stance and slides" (U12, CBA
  camp report, no set-up), "Zig Zag Defensive Slides – with Dribbler" (U14), "The Gates" / "Gates Passing Game"
  (passing), "Stop tag" (p.77, hoops) are all different. No other group's folder writes these games.
- Series "Defensive stance and slides" (5 levels): one skill, easiest first in the book's own order
  (Introductory → Foundational → Advanced). Right — level 3 stays in the series even with its rung dropped.
- Chinese: line counts match on every list; meaning matches; terms follow the glossary (轴心脚, 前转身 / 后转身,
  防守姿势, 跳步急停 / 跨步急停, 体前变向运球, 一臂距离, 撤步, 捉人者, 标志桶, 训练背心, 圈). Nit, not fixed:
  Freeze variation 2 "被抓到的人帮冰人一起抓" adds 一起抓 to "helps the iceman".

## slots.json
- Every key exists (in a proposal or items/*.json).
- **footwork.2** (rung map: running to a jump stop at a spot, defensive stance, sliding sideways): Running,
  Pivoting, and Body Control (already tagged footwork.2 — it is the run to a jump stop at a spot) → Defensive
  stance → Sliding sideways → Windows Defensive Slide Drill (partner, against a rolled ball). Covers all three
  parts and climbs sensibly. Game Freeze = the rung map's Einfrieren mit Ball. **Right.**
- **footwork.3** (front and reverse pivots, Foundational): Jr. NBA quarter-step pivot drill → USA Basketball
  front and reverse pivots through 180°. Sensible order (quarter steps before the half turn). Game Hoop pivot
  tag = Sternschritthasche (renamed because "Pivot Tag" is taken — fine). **Right.**
- **footwork.4** (changing direction and speed, Foundational): one item, the skill description; no library
  drill practises it without a ball — the note is honest. Game Hello-away tag = Hallo-Weg-Fangen. **Right**,
  thin.
- **footwork.5** (defensive stance, 360-degree movement — **Advanced**): the plain answer: **the Foundational
  "360-degree movement: following an attacker" does not belong in this slot.** The rung map cites only the
  Advanced level for footwork.5, and Foundational work is what footwork.3 / .4 draw on; putting it first adds
  a source the rung map does not name ("nothing in the Guide is invented"). It is a good lead-in, so if Luther
  wants it, the rung map's sources for footwork.5 should add USA Basketball Foundational first; until then the
  slot should be: Defensive stance against the ball handler → 360-degree movement: guiding the dribbler. Those
  two are the Advanced section's two defensive skills, in the book's order. Game Team gate dribble = Team-
  Tordribbeln, coached from the defender's side. **Fix: drop the first key.**

## Renders
None: no entry has a diagram, and no cited page has a drill figure (photos only).

## Glossary (the footwork writer's 12 entries)
- **gate:** the footwork writer added "gate (two cones to dribble through)" → 门, while the ball-handling
  writer added "gate (two cones a player must get through)" → 球门（标志桶门） the same day. Two entries, two
  renderings for one thing; pick one (门 reads better for kids' cone gates; Team gate dribble uses 门).
- **top foot:** the entry defines it as "the defender's foot closest to the rim, set ahead". The book never
  defines "top foot"; it says "the foot closest to the rim … ahead" in the bullets and "top foot … on the
  inside … to force baseline" in the points. The definition is an inference (and in common coaching "top foot"
  is the foot nearer half court) — mark it as the book's undefined term, not a definition.
- The rest (蹬地, 前脚掌, 基本姿势, 360度移动, 逼向底线, 活动脚, 冰人, 软球, 街头篮球) are honest about being
  unconfirmed; none contradicts an official source. JSON is valid.
