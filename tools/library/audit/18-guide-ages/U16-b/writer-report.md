# Batch 18 — U16, group b (writer): team defence 6, 7, 8; team offence 6 (zone parts), 7–8

2 Dec 2026. Outputs: `defence/proposal.json` (12 new), `teamPlay/proposal.json` (9 new), `games/proposal.json`
(2 new games: the half-court scrimmage, the Laker Drill), `slots.json`, 30 glossary entries. Nothing tagged
(the slots' existing games and Line Up Transition Defense Drill already carry their rungs and suit U16). Nothing
drawn. No doses. All new items: age U16, suits U16 only, status draft, zhReviewed false, verification verified.
Validation: the 23 proposals plus U14-a's teamPlay proposal (whose keys teamOffence.6 lists) merged in memory with
`gen.load()` pass `gen.validate` (725 items, no errors); every key in slots.json exists there.
`git status tools/library/items/` clean throughout — never touched, no render run.

Suits: the Performance items rest on printed p.58 (Training to Compete 14–17 / Training to Win 17+). The Advanced
items (team defence 6, the zone parts of team offence 6) would by the book also suit U14 (Advanced = 12–17,
p.57–58), but the Guide closes team defence 6 (zone) and the zone parts of team offence 6 until U16, so they suit
U16 only.

## Sources opened
USA Basketball Youth Development Guidebook, Second Edition (`text/usab-ltad/`); page rule checked on the footers
(PDF n = printed 2n−4 and 2n−3):
- PDF 143–148 (printed 282–293): Advanced Team Defensive Concepts, end of Skill 3, Skills 4–9; start of Advanced
  Team Offence.
- PDF 151–154 (printed 298–305): Advanced Team Offence Skills 4 (end) to 11 (start) — Skill 5 zone concepts, Skill 7
  press break, Skill 8 inbounds, and the man-to-man parts U14-a wrote (read to avoid duplicating).
- PDF 170–172 (printed 336–341): Performance Passing — Defensive Skills 1–3 and 5.
- PDF 185–191 (printed 366–379): Performance Team Defensive Skills 1–2; Performance Team Offensive Skills 1–6.
- U14-a `teamPlay/proposal.json` (the man-to-man press-break and inbounds items and their checkNotes naming the zone
  bullets they left for U16) and `slots.json`.
- 中国篮球协会 审定 篮球规则 2020 (`text/rules-cba-rules-2020`): 全队犯规处罚状态 (page-054), 带球撞人 (page-082),
  进攻犯规 (page-052).
Images not rendered: the text shows no figure captions for these pages and no item has a set-up the text fixes.

## Per slot

### teamDefence.6 — Advanced team defence, p.283–291 (rung map: run and jump, traps, zones, time and score, presses, inbounds, transition scramble)
Seven new items, one per skill in the book's order (Skill 3, perimeter defence, is not in the rung map):
1. **Run and jump defence** — Skill 4, p.283–284, with the book's teaching set-up (two defenders at the free-throw
   line, two attackers advancing).
2. **Trapping defence: the L trap** — Skill 5, p.284–285, with the book's four-traps-the-length-of-the-floor drill.
3. **Zone defences: 2-3, 1-3-1, 1-2-2 and 3-2** — Skill 6, p.285–286. One skill in the book, one item (not split by
   zone).
4. **Time and score situations on defence** — Skill 7, p.286–287. "The bonus" written as the team-foul penalty; the
   one-second tip rule kept as the book's (US) wording, with a check-your-rules line.
5. **Press defences: man-to-man and zone presses** — Skill 8, p.287–289.
6. **Defending inbounds plays** — the second Skill 8, p.289–290. "Triangle zone with two defenders guarding a man"
   read as the triangle-and-two (a reading).
7. **Transition defence and scramble situations** — Skill 9, p.290–291. Its Laker Drill bullets are NOT copied: the
   drill is one item (games), named here as a variation.
Then the existing **Line Up Transition Defense Drill** (the rung map's libraryKey).
GAME — NEW **Half-court scrimmage to five lost possessions** (games / game, p.374–375): the book's game exactly as
written. Playing it with the defence in a named zone is the rung map's choice; it is in the slot note, not in the item.
Reuse check: no item cites p.283–291; the U14 rules items ("Press, but not when far ahead", "No zone") are rules,
the Jr. NBA transition drills other drills. Nothing duplicated.
What the source lacks: set-ups for zones, time and score, presses, inbounds and transition (skill descriptions).

### teamDefence.7 — help the helper (p.367–368) and Performance denial (p.337–340)
1. **Help the helper: 3 on 3** — Performance Team Defence Skill 1, with the book's 3 on 3 set-up.
2. **Denial to disrupt the offence's flow** — Defensive Passing Skill 1, p.337–338 (prose; a decision skill, on the
   precedent of U16-a's "Understanding good shots").
3. **Denial by the opponent's personnel** — Skill 2, p.338–339 (one garbled post phrase left out, said in checkNote).
4. **Denying the perimeter L-cut** — Skill 3, p.340.
Skill 5 (in-game adjustments, p.340–341) is not in the rung map — not written.
Game: existing **Shell Drill 5 On 5 – with Post**. The Jr. NBA **3 on 3 from Help the Helper** (U14, defence) could be
tagged technical here; not done (another source's drill; the rung map rejected it as the game) — Luther's call.

### teamDefence.8 — the 1-2-1-1 press and its variations (p.368–369)
1. **The 1-2-1-1 press and its variations** — Performance Team Defence Skill 2: the normal press as steps, the book's
   five adjustments (rotate to 2-2-1, stay with the inbounder, opposite defender on the inbounder, one and done, drop
   back twice) as variations, in order.
Game: existing **5 on 5 Full Court Man to Man**.

### teamOffence.6 — the zone parts (U14-a wrote the man-to-man parts)
1. **Attacking a zone: zone concepts** — Advanced Team Offence Skill 5, p.299–300 (all bullets and points).
2. **Breaking a zone press** — Skill 7, p.301–302: exactly the three zone-press bullets and one point U14-a left out.
   Thin, because that is all the book says.
3. **Inbounds plays against a zone** — Skill 8, p.302–303: the one bullet and one point U14-a left out. VERY thin (two
   lines). Written because the rung map names the zone inbounds part; Luther may prefer it as slot text.
slots.json lists U14-a's eight keys first (as in U14-a's slots.json), then these three. Game: existing **5 on 5
Situational Play**.

### teamOffence.7 / teamOffence.8 — Performance team offence (p.370–378)
1. **Secondary transition and the extra pass** — Skill 1, p.370–371.
2. **Weak-side play on offence** — Skill 3, p.373–374.
3–6. **Full-court lay-ups: 50 in a minute**, **Full-court jump shots: 22 in a minute**, **Five-ball shooting: 25 in a
   minute**, **Perfect lay-up drill: 25 points in a minute** — Skill 5's four drills, one item each (teamPlay /
   compete), each with the skill's general points plus its own.
GAME — NEW **Laker Drill** (games / smallGames, p.372–373; the p.290–291 version as its variation). Skill 2
(advantage/disadvantage) consists of the Laker Drill, so it has no separate technical item.
NOT written: Skill 4 scrimmaging (practice-planning guidance apart from its half-court game, written as team defence
6's game) and Skill 6 strategy (p.377–378: the coach's choices — tempo, press or not, set plays after a time-out — not
practised in a session; after the U16-a checker's rejection of "The mindset of a shooter" I did not write it).
Reuse check: the U10 "Primary and secondary transition" (Advanced, p.292–294) is the Advanced skill; mine is the
Performance one — not a duplicate; a two-level series is possible but not proposed. No library item is a full-court
lay-up race, five-ball shooting, the perfect lay-up drill or the Laker Drill.

## Diagrams
None drawn. Positions the text gives are partial everywhere (run and jump: defenders only; help the helper: attackers
only; warm-ups: "a line in each corner", "under the basket"; zones and presses: areas, not ends). No render was run.

## Glossary (30 added, re-read just before writing, 1-space indent, nothing existing changed)
Confirmed in the CBA rules: 全队犯规处罚状态 (team-foul penalty / "the bonus"), 带球撞人 (in "take a charge" =
制造带球撞人), 进攻犯规. Built, unconfirmed: 跑动换防 (run and switch), L形包夹, the zone and press alignments, 单/双前锋
站位, 区域紧逼 / 人盯人紧逼, 四分之三场紧逼, 保守型紧逼, 包夹点, 一次包夹后退守, 按离球远近放松站位, 从后面捅球, 还有犯规
可用, 防守犯规, 球在空中的时间, 三人区域防守加两人盯人, 空当, 方框区域, 在有球一侧形成人数优势, 面对面盯住 (denial),
松一些的阻绝, 转换防守, 快速回防, 竞赛式热身, 棒球式传球, 湖人练习, 半场对抗赛, 失去球权. Existing terms reused: 换位夹击
(run-and-jump — kept for consistency, with 跑动换防 / 换 in the text because the book's move is a switch, not a double
team), 包夹, 紧逼, 区域防守, 阻绝, 朝球方向上提, 上方脚, L字切, 掷界外球, 叠站, 短底角, 跨场传球, 篮筐线, 第二波快攻, 多传
一次, 轮转, 补位（协防协防人）, 错位, 接应人, 双手头顶传球, 快速运球. No 他/她.

## Readings to check
- Defending inbounds: "triangle zone with two defenders guarding a man" = triangle-and-two.
- Full-court jump shots: "the first two players in opposite corners" — which two corners start with a ball (kept in
  the book's words).
- Five-ball shooting: the book does not say where the middle player starts; steps follow its sentences without
  filling the gap.
- Run and jump's Chinese: the glossary's 换位夹击 (U14-a) suggests a double team; the book describes a switch. The text
  says 跑动换防 / 换; the checker may prefer a different nameZh.

## Questions for Luther
- Team offence 6: keep "Inbounds plays against a zone" (two lines) and "Breaking a zone press" (three lines) as items,
  or fold them into the slot's text?
- Team offence 7–8: the four competitive warm-ups are filed under team play; would they sit better under shooting /
  lay-ups in the library?
- Team defence 7: tag the Jr. NBA "3 on 3 from Help the Helper" as technical work too?
- Team defence 6's game: the book's scrimmage carries no zone rule — the zone is the rung map's (and the coach's) choice.
