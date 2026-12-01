# Batch 17, rebounding group — checker report

2 Dec 2026. 9 entries: 8 new (5 rebounding, 3 games), 1 existing item tagged (Chaos Rebounding).

| | accept | fix | reject |
|---|---|---|---|
| rebounding (6) | 5 | 0 | 1 |
| games (3) | 2 | 1 | 0 |
| **all (9)** | **7** | **1** | **1** |

## Sources opened
- USA Basketball Youth Development Guidebook, 2nd ed. — PDF pages 44 (printed 84–85), 81–83 (158–163),
  125–126 (246–249), as text, and PDF 82 and 125 as rendered pages to confirm the page split. Every cited printed
  page is right: Foundational offensive Skill 1 p.159–160, defensive Skill 1 p.161, Skill 2 p.162; Advanced
  offensive Skill 1 p.247 (p.246 is a photograph), points of emphasis and Skill 2 p.248. Introductory Snatching
  the Basketball p.84. No drill figures on any of these pages (photographs only), so notDrawn is right.
- DBB Minileitfaden 2022 — PDF pages 64, 65, 105, 106, 107 (contents 62, 63, 103, 104, 105). Contents + 2 holds;
  printed footers match.
- Jr. NBA All-Star Plan 7 (cached) for Chaos Rebounding's "Randomized Shots" load.
Nothing could not be opened.

## Problems by kind
- **Wrong game for the rung (1, reject):** Chaos Rebounding tagged as rebounding.5's game. See slots.json below.
- **Chinese wording that changes the meaning (1, fix):** Continuous game, three teams, pointsZh[2]
  "例如允许一次两次运球" reads as "one or two dribbles allowed"; the source allows one DOUBLE DRIBBLE. Fixed to
  "例如允许出现一次两次运球违例" (两次运球 = the rules' violation, glossary / CBA rules 2020).
- **Text vs source:** every step, point and variation of the 8 new items is in its source, same meaning and order.
  Acceptable liberties: blocking out folds the book's three pivot bullets into one step and takes "rear in contact"
  from the opening paragraph; the outlet item moves the opening "land wide" into the landing step; the angles item
  adds the Advanced overview's charging / hands-at-shoulder warning as a labelled sixth point; "screen out" written
  as box out. Kontinuum: the page's base-form sentence really does break off ("Der zweite oder dritte Verteidiger
  steht an"), and the item says so honestly; its foul and travelling points are the two pages the page refers to,
  correctly quoted (the passers' double-dribble rule left out, rightly — Kontinuum has no passers). Follow your
  shot: the third teaching hint (winning teams) really belongs to this game, not Roulette. Touchball: "they touch
  the balls" kept as the page says; the 6-scores rule is from the hints and labelled as such in howItRuns.
- **Skills, not drills:** all five USA Basketball items are skill descriptions with no set-up (each says so), the
  same pattern the footwork checker accepted. Luther should know rebounding.3, .4 and .5 hold no drill with a set-up;
  the library's Jr. NBA box-out games (U12) do, but the rung map does not name them.
- **Guide fields:** rungs, role, status right; U12 in `suits` only on the two Advanced items — right; no dose.
  Kontinuum also carries teamOffence.3, whose slot names the same game (DBB p.105) — correct, and the team-offence
  writer must tag this item rather than write a second one.
- **Duplicates:** none. Checked every items/*.json by name and by what it does: 21 (FIBA, U10 — a team follow-up
  game, different scoring), 3 on 3 Continuous (Jr. NBA, U12 — winner keeps the ball, waiting teams replace a
  scored-on defence; Kontinuum's attackers stay to defend), Pass out after an offensive rebound (a rule), the
  Jr. NBA box-out games, Cone shooting game (the other game on p.63). No other group's folder writes these games.
- **Series:** "Offensive rebounding" (Foundational Skill 1 → Advanced Skills 1, 2) and "Defensive rebounding"
  (Foundational Skills 1, 2): each one skill, in the book's order. Right. If the Chaos tag is dropped nothing in
  the series changes (it was not in one).
- **Chinese:** line counts match on every list; meaning matches; terms follow the glossary (篮板球, 卡位, 出球传球,
  V字切, 前转身 / 后转身, 罚球区, 由守转攻, 跟进补篮). Nit, not fixed: Movement stepsZh[2] "用转身做转身绕过" repeats
  转身. Touchball's nameZh keeps the English word, as the glossary entry chose (like Bump).

## slots.json
- Every key exists (proposals, or items/layups.json for Snatching the Basketball).
- **rebounding.1** (jump, two-hand snatch to the chin — Introductory): Snatching the Basketball (already tagged in
  batch 16; p.84 of the 2nd ed. re-read, it agrees). Game Follow your shot = Nachsetzen, p.62. **Right.**
- **rebounding.3** (after an offensive rebound, score or pass — Foundational): the one skill. Game Touchball, p.63.
  **Right**, thin (no drill set-up).
- **rebounding.4** (block out with a pivot, then pivot and outlet pass — Foundational): blocking out, then the
  outlet — the book's order and the rung map's. Game Continuous game, three teams = Kontinuum, p.105, as a teaching
  point. **Right.**
- **rebounding.5** (reading the angle of the rebound and moving for it — Advanced): angles, then movement — the
  book's order. **Right.** THE GAME — plain decision: **Chaos Rebounding does not isolate reading the angle.** It
  is live 2 on 2 / 3 on 3 rebounding after one uncontested shot; angles appear only in one of eight optional loads
  (the coach shooting from different spots), which the item does not make the game. The rung map asks for a game
  that isolates the skill or none. **The tag is rejected and rebounding.5's game should stay `null`**, the note
  saying it stays a teaching point (in the two Advanced items and in any live game) until a source on the list has
  a game that isolates the angle. Chaos Rebounding keeps its HEAD text and no Guide fields.

## Renders
None: no entry has a diagram, and no cited page has a drill figure.

## Glossary (the rebounding writer's 13 entries)
- JSON valid. Spot-checked: "抢篮板球并将球传出" and "前转或后转" are on Mini CN p.29 (PDF page 31) as cited;
  两次运球 / 罚球区 / 进攻时限 agree with the existing entries.
- The rest (内侧位置, 篮板球的反弹角度, 游泳式绕过, 转身绕过, 跨步绕过, 360度转身, 从防守人身上压过去, 2打1+1,
  替代篮筐, the three game names) are honestly marked built / unconfirmed; none contradicts an official source.
  "charge over the top" rightly avoids 带球撞人 (the rebounder has no ball).
