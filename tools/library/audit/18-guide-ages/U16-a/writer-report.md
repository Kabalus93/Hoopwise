# Batch 18 — U16, group a (writer): ball handling 8, shooting 8, rebounding 8, ball handling 3's game

2 Dec 2026. Outputs: `dribbling/proposal.json` (6 new), `shooting/proposal.json` (5 new),
`rebounding/proposal.json` (2 new: one technical, one game), `games/proposal.json` (1 new game),
`slots.json`, 24 glossary entries. Nothing tagged (the games of ball handling 8 and shooting 8 already exist and
carry their rungs and suits U16). Nothing drawn. No doses. All new items: age U16, status draft, zhReviewed
false, verification verified. The USA Basketball items suit U16 only: the book files its Performance Level under
Training to Compete (approximate age 14–17) and Training to Win (17+), printed p.58 (PDF 31). The Jr. NBA game
suits U14 and U16 (as asked; the plan's text is identical at Starter and All-Star level).
Validation: the 14 proposals merged in memory with gen.load() pass gen.validate (680 items, no errors); every
key in slots.json exists. `git status tools/library/items/` clean throughout — never touched.

## Sources opened
USA Basketball Youth Development Guidebook, Second Edition (`text/usab-ltad/`), page rule checked on the
footers (PDF n = printed 2n−4 and 2n−3):
- PDF 159–161 (printed 314–319): Performance Ball Handling & Dribbling, Skill 3 (one ball, four parts), Skill 4
  (two balls, two parts), the start of the defensive principles (p.318–319, footwork 8's — not used).
- PDF 180–185 (printed 356–367): Performance Shooting, end of Skill 2, Skill 3 mindset (p.359–360), Skill 4
  step-back (p.360, not used — not in the rung map), Skill 5 good shots (p.361–363), Skill 4 (second) quicker
  release (p.364), Skill 7 maker (p.364–365), Skill 8 free throws (p.365–366).
- PDF 173–175 (printed 342–347): Performance Rebounding — offensive overview and Skills 1–3, defensive overview,
  Skill 1 War (read only — the U14 group writes it), Skill 2 Red-White (p.346).
- PDF 30–31 (printed 56–59): the LTAD stages and ages (Training to Compete at the top of printed p.58).
- 中国篮球协会 审定 篮球规则 2020, Art. 27 (text/rules-cba-rules-2020 page-040–041) for the closely guarded count.
Jr. NBA: `jrnba/all-star-3.txt`, `all-star-12.txt`, `starter-7.txt`, `starter-9.txt`, `starter-12.txt`
(1 on 1 Dribble Battle — word for word the same in all five; no key points; no diagram in `jrnba/diagrams/`).
Images not rendered: the text files show no figure captions for these pages, and no drill here has a diagram
in its source.

## Per slot

### ballHandling.8 — purposeful one-ball dribbling, then two balls (p.314–318)
Rung map: scoring moves from the team's catches; relieving pressure (the five-second count is a US rule);
splitting the double team; slicing the floor; two-ball full-court combinations; two balls into a pass to a moving
target. All six are the book's own sub-skills with their own points of emphasis — one item each (rule 4: not
merged):
1. NEW **Dribble moves to score from the team's offence** — Skill 3, p.314.
2. NEW **Relieving pressure with the dribble** — Skill 3, p.314–315 (pull back; dribble to open the wing entry
   and the backdoor pass). The book's "avoid five-second calls / reset the count": FIBA Art. 27 — only a player
   holding the ball is closely guarded. The item says the book frames it that way and keeps the book's own
   "regardless of the count, this can be an effective way to keep the defensive player off guard"; the FIBA
   point is in checkNote (and in the rung map).
3. NEW **Splitting the double team on the dribble** — Skill 3, p.316. The two named uses (backcourt v press,
   hard hedge on an on-ball screen) as variations.
4. NEW **Slicing the floor with the dribble in transition** — Skill 3, p.316–317 (right-lane 2 on 1; secondary:
   seal for the post, backside 2 on 1 and penetrate-and-kick).
5. NEW **Two-ball full-court combination moves** — Skill 4, p.317.
6. NEW **Dribbling two balls into a pass to a moving target** — Skill 4, p.317–318: the only item here with a
   set-up (passer just behind half court, partner on the block, V/L cut, outside hand to outside hand, then a
   move to score each); the book's challenges as variations.
SERIES: 5 and 6 join the existing U12 series **Two-ball dribbling on the move** as levels 5 and 6 — the book
says the full-court combinations progress "from designated dribbling moves in the full court with two
basketballs" (the U12 items, p.216–217) and the moving target follows the stationary target (p.217–218). The
app takes a series' summary from its first level, whose summary still ends at the stationary target; my two
items carry an extended summary — the applier may want to copy it onto levels 1–4.
Game: existing **Beating 2 Defenders** (MVP Plan 6, already tagged ballHandling.8, suits U16).
Reuse check: no item cites printed p.314–318. The Jr. NBA MVP dribbling items (2 Ball Resistance Dribbling,
Over the Line, 1-Ball Pound 1-Ball Control, 2-Ball Jab, Alternate & React, Catch a Second Ball Series) are other
sources with their own drills, none of them these sub-skills or the pass to a moving target; Breakout Dribble is
a game. Nothing duplicated.
What the source lacks: set-ups for items 1–5 (skill descriptions; the book says to break down the team's own
offence or use breakdowns / live play).

### shooting.8 — quicker release and becoming a maker; shot selection, mindset, free throws (p.359–366)
1. NEW **Quicker release off the pass** — Skill 4 (the second "4"), p.364.
2. NEW **Becoming a maker rather than a shooter** — Skill 7, p.364–365 (the book prints "Marker"; read as
   "Maker", said in checkNote).
3. NEW **Understanding good shots: shot selection** — Skill 5, p.361–363: the book's five headings (flow,
   personnel, who is hot, defensive tendencies, time and score) as steps with its own examples.
4. NEW **The mindset of a shooter** — Skill 3, p.359–360.
5. NEW **Free throws under pressure** — Skill 8, p.365–366.
Order in slots.json: part 1 (release, maker), then part 2 (shot selection, mindset, free throws) — the rung
map's order. The Skill 4 step-back (p.360) is not in the rung map and was not written.
Game: existing **Contested Shooting Game** (All-Star 10, tagged shooting.8, suits U12 + U16); Free Throw Golf
(U10, tagged shooting.8, suits U16) is named for part 2 in the note.
Reuse check: no item cites p.359–366. Jr. NBA Progression Shooting Competition (U12), 25 Point Free Throw Game
(U14), Free Throw Golf are games/competitions from other sources; nothing is this. Nothing duplicated.
What the source lacks: any drill set-up — items 3 and 4 are COACHING GUIDANCE (conversation, review,
situations in practice), not drills. Written because the rung map names them; Luther may prefer them as notes
rather than library items.

### rebounding.8 — designated areas; block-outs at the highest level (p.344–346)
1. NEW **Designated offensive rebounding areas** — Offensive Skill 3, p.344–345 (+ the overview p.342). The
   book names no spots ("designated spots for the post, forward and wing can be assigned").
2. NEW game **Red-White Rebounding** — Defensive Skill 2, p.346 (+ the overview p.345). Filed U16 compete,
   type rebounding, kind activity, role game — as the library's Square Rebounding. Reading: "two lines each at
   the elbows and the baseline corner of the lane" = one line at each of the four spots, two against two; the
   book does not say in words who blocks out whom — its last line points to the baseline pair; the item keeps
   the book's wording.
Part 2's technical work: the Performance level has no separate block-out skill — the block-out teaching is the
overview and Red-White's points, so the slot's technical list holds only the designated areas (said in the
note). The Advanced block-outs are the U12 items of rebounding 6, not listed here (the rung map does not name
them).
Reuse check: no item cites p.344–346; the U10 "Movement for offensive rebounds" (Advanced p.247–248) and the Jr.
NBA box-out games are other skills/sources. War not written (U14 group).

### ballHandling.3 — the game: 1 on 1 Dribble Battle
NEW game **1 on 1 Dribble Battle** (games, U16 smallGames, suits U14 + U16) — All-Star Plan 3 (same text in
All-Star 12, Starter 7, 9, 12): steps as printed, the technical and tactical loads as variations, no key points
(the plans print none — so the rung map's note "low, controlled dribble, head up, body between partner and
ball" is NOT in the item). Reuse check: Knee Tag (U8, oneOnOne, Rookie 1) has one ball, one tagger and a 3-step
limit — Dribble Battle is its "both players dribbling" load turned into the game, with pair changes and the
shield; Touch game (Mini, U6) touches ball, knee or back; Dribble king (DBB) knocks balls out. Not a duplicate.
Technical list in slots.json = the rung map's twelve U10 items unchanged.

## Diagrams
None drawn. Only the moving-target item and Red-White name spots: the first leaves the side of the floor and
the passer's spot open; the second names the four line spots but not who blocks out whom, and the book shows
no figure. No render was run (none needed; it would also have touched items/ while other writers work).

## Glossary (24 added, re-read just before writing, 1-space indent, nothing existing changed)
closely guarded player 被严密防守的队员 (CBA rules Art. 27 — confirmed); built, unconfirmed: slice the floor
运球横切场地, against the grain 逆向回传, shoulder fake 肩部假动作, head under the rim 把头探到篮筐下, break the
free-throw line plane 越过罚球线所在的平面, change of pace 改变节奏, quicker release 更快出手, catch the ball low
压低身体接球 (U12 checker's ruling), maker rather than a shooter, game slippage 比赛中的水平下滑, game-winning
shot 绝杀球, short memory 短记性, slump 低谷, shot selection / good / forced shot, extra pass 多传一次, hot 手感正热,
time and score / work the shot clock 消耗进攻时间, designated offensive rebounding areas 指定进攻篮板区域,
forward 前锋, rear end 臀部 (U12 checker's ruling), Red-White Rebounding 红白篮板练习, 1 on 1 Dribble Battle
1对1运球对决, shield 护盾. Existing terms reused: 夹击 / 双人夹击, 包夹, 紧逼 (a real press here), 强力延误, 有球掩护,
后场, 第二波快攻, 突破分球, 封位 (seal), 卡位 (box out), 后拉运球, V字切, L字切, 外侧手, 内线入球, 弧顶, 侧翼,
低位, 急停跳投, 补篮, 肘区, 基本姿势, 区域防守, 轮转. No 他/她 (对方 / 这名队员 for the player).

## Readings to check
- Red-White: four lines, two against two, the baseline pair blocking out (from the book's last sentence).
- "Break the free-throw line plain [sic] on the same side as the cut": read as dribbling level with / past the
  free-throw line on the cut's side.
- "Become a Marker" = "Maker".
- Shot selection's "seventh pass" against a zone written as "after the defence has rotated" (the book's
  reason: "shooting with the defense rotating").

## Questions for Luther
- Shooting 8: keep "The mindset of a shooter" and "Understanding good shots" as library items (coaching
  guidance, no drill) or only in the slot's text?
- Rebounding 8 part 2: no technical item at the Performance level (the book's block-out teaching is Red-White
  itself) — list the U12 Advanced block-outs there too?
- Ball handling 8: five of six items have no set-up (the book's), the moving-target item is the only drill.
