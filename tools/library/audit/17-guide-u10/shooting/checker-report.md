# Batch 17, shooting group — checker report

2 Dec 2026. 23 entries: 22 new, 1 existing item tagged (Around the World).

| | accept | fix | reject |
|---|---|---|---|
| shooting (15) | 12 | 3 | 0 |
| layups (5) | 4 | 1 | 0 |
| games (3) | 3 | 0 | 0 |
| **all (23)** | **19** | **4** | **0** |

## Sources opened
- USA Basketball Youth Development Guidebook, 2nd ed.: PDF pages 87–93 (printed 170–183, Foundational
  shooting) and 132–136 (printed 260–269, Advanced shooting), as text; PDF 90 and 91 also as rendered pages.
  Every cited printed page is right.
- DBB Minileitfaden 2022: PDF pages 60, 62, 63, 65, 103 (contents 58, 60, 61, 63, 101). The contents + 2 rule
  holds.
- Start Coaching / Mini item for Around the World: compared with `git show HEAD:tools/library/items/shooting.json`.
Nothing failed to open.

## The readings I was asked to look at
- **Skill 7's "six to 10 inches"** (p.177): the book really does print it (seen on the rendered page). It is a
  misprint: at 6–10 inches the shooter stands under the rim, where the passer is supposed to be. The writer
  kept it in step 1 "as the book prints it". That puts a distance known to be wrong in front of a coach.
  **Fixed**: step 1 is now "Stand square to the basket.", with no number. The checkNote explains why. "Feet"
  is likely but the source does not prove it, so I did not put it in.
- **Skill 5's "one two two steps"** (p.176): read as "one to two steps". Accepted. The next line says "one to
  two steps" for the same distance, and Skill 1 starts one step out.
- **Split columns** (p.176/177/179): the rendered pages show that Skill 6 Drill 1 starts at the foot of
  p.176. Its points of emphasis sit at the top of p.177, above Skill 7. The rest of the drill (string picture,
  backboard square, add a dribble, 45°) and then "From the Weak Side" sit in the right column of p.179, after
  Skill 8. The writer read it as one drill spread over the three pages. That is the only reading that makes
  sense, and it is right. Skill 10's points of emphasis at the top of p.182 also belong to Skill 10; the box
  under them is Skill 11's. Right.
- **Skill 5 Advanced, "belly of the offensive player"**: read as the defender's. That is clearly what it
  means, and the item keeps the book's "never shoulder a defender". Accepted.

## Problems by kind
- **A wrong number left in a step (1):** Skill 7's distance (above).
- **Added or hardened wording (1):** Reverse lay-up. howItRuns added "finished on the other side", which the
  book does not say, and left out that the lay-up "cuts the defender off". Step 3 turned the book's "most
  likely … underhand" into a plain "Shoot underhand". Both fixed.
- **Chinese that changes the meaning (1):** One-hand form shooting, stepsZh[3]. "肘部略高于耳朵前方" says the
  elbow is HIGHER than the ear; the book says "ahead of the ear". Fixed to 肘部略在耳朵前方.
- **Tagged item (1):** Around the World. Its text is unchanged from HEAD and its tag is right (see below).
  Only the checkNote is fixed.
- Everything else: every step, point and variation of the other 19 entries is in the source, with the same
  counts, sides and order.
  - Skill 2's points of emphasis are printed once, after Drill 2. Sharing them between the two drill items
    is fair.
  - Skill 5's open-court and half-court point lists are merged with the shared lines kept once; nothing
    is lost.
  - The DBB texts (Wurfideen, Bump, Korblegerball, Hütchen-Wurfspiel) are faithful.
  - Bump's no-elimination rule ("both go to the back and swap places") matches the German. Lay-up ball
    scores on the BACKBOARD (it does not need a basket), as the page says. "Zone" read as the key is
    fine.
- **Skill descriptions without a drill set-up:** Finger roll and Reverse lay-up, as the footwork checker
  found in that group. The book gives them no set-up. They are accepted on the same grounds: the library
  already holds USA Basketball skills written this way, and the reverse lay-up's drill (Three-way Mikan) is
  its own item. Luther should know that two of shooting.5's six technical items are descriptions, not drills.
- **Blocks:** the Three-way Mikan can be scored against a clock or a target (the book offers that as one way
  to end it), so it could be filed compete. Routine is defensible. Not changed.
- **Duplicates:** none. I checked every items/*.json by name and by what it does:
  - Knockout (Jr. NBA, U10) is the elimination game. Bump-no-one-out is the DBB variant, with its own
    scoring.
  - Cone Game (Hütchen-Spiel, BASPO) is fetching cones after press lay-ups, a different game.
  - The lay-up drills already in the library are not this drill: 1-2 Step Lay-Ups and Lay-up footwork
    (Jr. NBA / FIBA, no 45°, no dribble progression), Finishing Through Contact (Jr. NBA U16), Press
    Lay-up and Star Lay-up.
  - There is no Mikan item in the library.
  - Backboard Form Shooting (U14) is a different drill.
  - No other group's folder writes these games.
- **Series:** all four are one skill each, easiest first in the book's order:
  - Form shooting near the rim: Skills 1, 2/1, 2/2, 3, 4.
  - Shooting off a pass: Skills 7, 8, 9.
  - Shooting off the dribble: Foundational Skill 10, then Advanced Skills 4 and 5.
  - Lay-up finishes: Foundational Skill 6, then Advanced Skills 1, 2, Mikan, 3.
  - Members of each series share block and summary.
- **Guide fields:** rungs match the slots, and roles are right. suits is U10 for Foundational and DBB work,
  U10 + U12 for the Advanced items. Around the World (filed U7) suits U10 only, as the brief says. No dose.
  status is draft. Line counts EN/ZH match on every list. `gen.py --check` reports "ok: 561 items".

## Around the World (U7, FIBA Mini / Start Coaching) vs the DBB p.60 game
The tag is right: it is the same game. The DBB page has marked spots round the basket. A make shoots again
at once from the next spot, a miss passes the turn, and the first to score from every spot wins.

The one difference that changes play: the library item moves a player on after three misses at a spot
(step 4). The DBB page has no such rule, and its HARDER version does the opposite: back to the previous spot
after 2–3 misses in a row. So the library's version is a little gentler than the DBB base game. This does not
disqualify it for shooting.2 (beginners). But the writer's checkNote called it "the same game" without
saying so, and the slot note repeats that. The checkNote is rewritten to name the difference. The text stays
as it is: the FIBA source supports it.

## slots.json
Every key exists, in a proposal or in items/*.json (U8 Form shooting progression, U7 Around the World).
- **shooting.2** (rung map: "Shooting at a hoop, one hand then two", USA Basketball Introductory + DBB
  Wurfideen p.58). The list is Form shooting progression, then Shooting ideas for beginners. Both are the
  rung map's sources.
  - **Order: I would swap them.** The DBB page is explicitly for BEGINNERS: throw high at many targets with
    light balls, for a feel for the shot and successes. That is the lower step. The USA Basketball
    progression to one hand then two at the hoop is the rung's own text, and it is the step it climbs to.
    As listed, a class would go from technique back down to free target play.
  - Not a source error. Recommendation: `["U10|routine|Shooting ideas for beginners", "U8|routine|Form
    shooting progression"]`.
  - Game: Around the World, right (see above). The note should not say "the same game" outright; it
    should say "the same game, with a three-miss move-on rule the DBB page lacks".
- **shooting.3** (one-hand form from one step out, two-hand without then with a jump, self-pass, hop, the
  five-minute routine; Foundational). The six keys are exactly that list, in the book's and the rung map's
  order. The routine comes last because it strings the others together. Game: Bump, the no-elimination
  version the rung map's note asks for. **Right.**
- **shooting.4** (strong-side lay-ups; shooting from a pass standing, on a one-two step, on a hop; off one
  dribble; a free-throw routine; Foundational).
  - The reading of the middle part as Skills 7, 8 and 9 is right. Those are the book's own titles ("While
    Stationary", "Receiving in the One-Two Step Pattern", "Receiving on a Hop").
  - The weak-side lay-up is rightly left out (the rung map says strong side). The order follows the book,
    Skills 6–11.
  - Game: Lay-up ball = Korblegerball p.101. The rung map's question "what do the players shoot at" is
    answered correctly: the backboard. **Right.**
- **shooting.5** (finger roll, reverse lay-up, three-way Mikan, finishing through contact; off the dribble on
  a hop and on a one-two step; Advanced). These are Advanced Skills 1, 2, 2/Drill 1, 3, 4 and 5, in the
  book's order. Skill 6 (three-point shooting) is rightly not written. Game: Cone shooting game =
  Hütchen-Wurfspiel p.63 (Touchball rightly not written). **Right.** (Thin on actual drills, see above.)

## Renders
None. No entry has a diagram. The USA Basketball shooting pages show photographs only. The DBB pages show
photographs, and their positions are not fixed by the text, so notDrawn is right on every entry.

## Glossary (the shooting writer's 22 entries, from "form shooting" to the DBB game names)
- Spot-checked: 跳步急停 is in Mini CN page-019 (as cited). 内侧脚, 低手上篮, 辅助手, 跟随动作, 后旋, 肘区,
  弧顶, 低位 and 篮板上的小方框 were already in the glossary, and the items use them consistently. 罚球区边线
  (lane line) matches the passing writer's entry the same day.
- Every new entry is honest about being unconfirmed. None contradicts an official source.
- The "korbball stand" entry (立柱小篮筐) openly differs from the earlier Shooting course item's 篮球架 for the
  same German word. One of the two should be picked; 立柱小篮筐 is the more accurate.
- "hop (catch on two feet at once)" = 跳步 is kept apart from "hop (on one foot)" = 单脚跳. Good.
- The JSON is valid.

## Files
Written: shooting/check.json, layups/check.json, games/check.json and this report. tools/library/items/ was
not touched (no render was needed). It is clean in git.
