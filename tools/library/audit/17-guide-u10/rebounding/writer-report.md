# Batch 17 — rebounding group (writer)

2 Dec 2026. Slots rebounding.1/.2, .3, .4 and .5 of the U10 rung map. Outputs:
- `rebounding/proposal.json`: 5 new items and 1 tagged item (Chaos Rebounding).
- `games/proposal.json`: 3 new games.
- `slots.json`.

Nothing was drawn and there are no doses. All new items: verification verified, zhReviewed false, status
draft. Technical items: age U10, block routine. Advanced-level items suit U10 + U12; all the others suit
U10.

## Sources opened
- **USA Basketball Youth Development Guidebook, Second Edition** (`text/usab-ltad/`; rendered PDF 44, 81,
  82, 83, 125, 126 into `img/usab-ltad/`). The page rule (PDF n = printed 2n−4 / 2n−3) was checked on the
  footers.
  - Introductory Rebounding: p.84.
  - Foundational Rebounding: p.159–163.
  - Advanced Rebounding: p.246–249, offensive skills only.
  - The pages hold text and photographs only, with no figures.
- **DBB Minileitfaden 2022** (`text/dbb-mini2022/`; rendered PDF 64, 65, 107), photographs only.
  - Contents p.62 / 63 / 105 = PDF 64 / 65 / 107. Each page's printed footer shows the PDF number, as the
    shooting group noted.
  - Also read for Kontinuum's cross-references: PDF 105 ("Spiele auf einen Korb", contents 103) and PDF 106
    ("2-2(+2) oder 3-3(+2)", contents 104).
- **Jr. NBA All-Star Plans 7 and 11** (`jrnba/all-star-7.txt`, `-11.txt`), for rebounding.5's game.
  Every Jr. NBA plan was grepped for "rebound" and "angle".
- `docs/guide/HANDOFF.md`, source list.

## Per slot
### rebounding.1 / .2: "Jumping, snatching the ball with two hands, pulling it to the chin" (USAB Introductory)
- **Technical.** Reused, unchanged and NOT in the proposal: **Snatching the Basketball** (U8, layups.json).
  It was already tagged rebounding.1/.2 in batch 16. I re-read it against the second edition p.84, which has
  the same text as the Part 2 p.63 it cites. It is the book's only Introductory rebounding skill. The book
  says rebounding proper is not taught at this level.
- **Game.** NEW **Follow your shot** (DBB p.62, Nachsetzen).
  - Steps, scoring (2 points for a direct make, 1 for a follow-up, first to 10) and two harder versions:
    groups play against each other, or in pairs where one shoots and the other follows up.
  - The page's three hints are unlabelled. The first two concern Roulette. The third ("winning teams shoot
    from further away …") is kept as a point, because only this game's group version has teams. **Please
    check.**
  - Roulette, on the same page, was not written.
  - Close to the library's FIBA "21" (U10), but not the same game. In "21", a team plays to 21, and only a
    rebound caught before the ball bounces earns the 1-point second shot.

### rebounding.3: "After an offensive rebound, score or pass" (USAB Foundational)
- **Technical.** NEW **After an offensive rebound, score or pass**: Offensive Rebounding Skill 1,
  p.159–160. The book calls it a drill but gives no set-up. It is a skill description: ready position,
  snatch at the peak, head up, then shoot or pass out to the perimeter.
- **Game.** NEW **Touchball** (DBB p.63), with the page's hints and three harder versions. "Sie berühren die
  Bälle" is kept literally as "they touch the balls". The page does not say how, and nothing was added.
- **Not written:** Skill 2, offensive free-throw rebounding (p.160). The rung map does not name it.
  FRAMEWORK.md's stage 3 does list free-throw rebounding.

### rebounding.4: "Blocking out with a pivot, then pivot and outlet pass" (USAB Foundational)
- **Technical**, in the book's order:
  1. NEW **Body positioning and blocking out**: Defensive Skill 1, p.161.
  2. NEW **After the rebound, pivot and outlet pass**: Defensive Skill 2, p.162.
  Both are skill descriptions without a set-up.
- **Game.** NEW **Continuous game, three teams** (DBB p.105, Kontinuum 2-2-2 oder 3-3-3), block game.
  - rungs: ["rebounding.4", "teamOffence.3"].
  - **The page's own text breaks off** mid-sentence ("Der zweite oder dritte Verteidiger steht an"), so in
    the base form (2 on 1, 3 on 1) it is not known where the waiting defenders stand. howItRuns says so. The
    harder 2-1+1 / 3-2+1 version places that defender at the half-court line.
  - The fouls and travelling hints, which the page sends to two other pages, are written as points from
    those pages.
  - Rebounding is one of the page's goals, but the page sets no rebounding rule. Blocking out is the coach's
    teaching point, as the rung map says.
- **Not written:** Skill 3, defensive free-throw rebounding (p.162–163). It is not named. Note that its
  printed points of emphasis repeat Skill 2's.

### rebounding.5: "Reading the angle of the rebound and moving for it" (USAB Advanced; suits U10 + U12)
- **Technical**, in the book's order:
  1. NEW **Understanding the angles of the rebound**: Offensive Skill 1, p.247–248. One extra point comes
     from the level's overview on p.247: do not charge over the top, keep the hands at shoulder height. It
     is marked as such.
  2. NEW **Movement for offensive rebounds**: Offensive Skill 2, p.248. V-cut toward the baseline;
     spin / swim move; step-through; 360-degree pivot.

  I read "and moving for it" as Skill 2. Skill 1 alone also ends with "move to the correct angle". If
  Luther wants only Skill 1, drop Skill 2 from the slot.
- **Game.** The DBB mini guide has none, as the rung map says. I looked through the handoff's source list.
  - DBB mini guide: the only other rebound game is Reboundball, p.99 in the contents (page 101 of the PDF,
    opened). It is a passing game in which the ball is thrown against an upright springboard under the
    basket, not about angles. Not written.
  - Jr. NBA plans: no game isolates reading the angle. The closest is the library's existing **Chaos
    Rebounding** (U12, Jr. NBA All-Star Plans 7, 11). Its competitive load "Randomized Shots" has the coach
    shoot from the wing, corner and top of the key "to teach players to track rebounds from different
    angles". Its first-shot "outside the lane / beyond the three-point line" load makes long rebounds.
  - I **tagged Chaos Rebounding** as the slot's game: text unchanged, a line added to checkNote, suits
    U10 + U12, its seq kept.
  - It is live 2 on 2 / 3 on 3 rebounding, filed U12, and it does not isolate the angle. **Luther's call:**
    keep it, or leave the game empty and teach the angle as a teaching point.
  - I did not open the DBB 2016 framework plan or the FIBA Chinese manual for this. The framework plan
    covers when a skill is introduced, not games. The Mini manual's rebound items (p.22 item 18 = the
    library's Toss & Get It; p.29 item 8 = pair shooting) are not about angles.
- **Not written:** Advanced Skill 2 of DEFENSIVE rebounding (help-side block outs) and face-to-face
  rebounding (p.249). Not named by the rung map.

## Series proposed (names checked against every items/*.json and the other groups' proposals)
- **Offensive rebounding** (进攻篮板球进阶), skills, 3 levels, the book's order. It spans rebounding.3
  and .5, as the shooting group's "Shooting off the dribble" spans two rungs.
  1. Foundational Skill 1.
  2. Advanced Skill 1.
  3. Advanced Skill 2.

  Snatching the Basketball (Introductory) was not made level 1, because it is an existing item outside
  this proposal.
- **Defensive rebounding** (防守篮板球进阶), skills, 2 levels: Foundational Skills 1, 2.

## Reuse and duplicates (searched all items/*.json by name and by what each drill does)
- **Reused as is:** Snatching the Basketball.
- **Tagged:** Chaos Rebounding.
- **Close relatives NOT tagged** (other sources, other drills):
  - Toss & Get It (Jr. NBA / FIBA, rebound off the backboard, chin; its load adds a shot).
  - Self-Toss Rebound.
  - The Jr. NBA box-out games: 3-Second, 1-on-1, 2 on 2 / 3 on 3, Square Rebounding.
  - Rebound & Score (U14).
  - BIGS: Rebound, Sprint & Seal (outlet to the coach).
  - "21" and Shoot And Follow (follow-up shooting).
  - The rule "Pass out after an offensive rebound".

  None of them is the same drill as a new item. No library item is Nachsetzen, Touchball or Kontinuum, and
  no other group's folder writes them.

## Diagrams
- None drawn. Every USA Basketball rebounding skill here is a description without a set-up, and the
  pages show photographs only. The DBB pages show photographs, and their text fixes no positions.
- Nothing was rendered, and tools/library/items/ was never touched.
- Validation: the proposals were merged in memory into gen.py's load(). `gen.validate` returned no
  errors (622 items). Every key in slots.json exists. EN/ZH line counts match.

## Glossary
13 entries added. I re-read the file just before writing and kept everything in it; indentation and
ending match HEAD. The entries:
- pass out (传出, Mini CN p.29)
- front / rear pivot
- inside position
- offensive transition (由守转攻)
- angle of the rebound
- swim move
- spin move
- step-through move
- 360-degree pivot
- charge over the top (not 带球撞人: the rebounder has no ball)
- 2-1+1 / 3-2+1
- basket substitutes
- the three DBB game names

Most are built and marked unconfirmed.

## Questions for Luther
1. rebounding.5's game: keep Chaos Rebounding (live 2 on 2 / 3 on 3 with shots from varied spots), or
   leave the slot empty with the angle as a teaching point?
2. rebounding.5's technical list: both Advanced skills (angle, then movement), or the angle skill only?
3. Free-throw rebounding (offensive p.160, defensive p.162–163) is in FRAMEWORK.md's stages 3–4 but not in
   the rung map. Should it be added?
4. Kontinuum's base form: the DBB page does not say where the second or third defender waits. Is it fine to
   leave that to the coach?
5. Follow your shot: should the "winning teams" hint (unlabelled on the page) stay with this game?
