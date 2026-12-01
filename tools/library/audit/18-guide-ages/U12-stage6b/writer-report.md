# Batch 18 — U12, stage 6, group b (writer): shooting 6, rebounding 6, team defence 5

2 Dec 2026. Outputs: `shooting/proposal.json` (3 new), `rebounding/proposal.json` (4 new),
`defence/proposal.json` (1 new), `slots.json`, 21 glossary entries. Nothing tagged (the three games these
slots use already exist and carry their rungs). Nothing drawn. No doses. All new items: age U12, block
routine, kind activity, status draft, verification verified, zhReviewed false, suits U12 + U14 (the book's
Advanced Level = Training to Train, "Approximate Age: 12-15 years old", printed p.57 — the reason the
stage 6a checker accepted).

## Sources opened
USA Basketball Youth Development Guidebook, Second Edition (`text/usab-ltad/`), page rule checked on the
footers (PDF n = printed 2n−4 and 2n−3):
- PDF 123–124 (printed 242–245): Advanced, Passing and Receiving — Defensive Principles, end of Skill 3
  (bumping), Skill 4 Post Denial, start of Skill 5.
- PDF 125–127 (printed 246–251): Advanced Rebounding — offensive Skills 1–2 (already U10 items), the
  defensive overview (p.249), defensive Skills 1–4 (p.249–251).
- PDF 136–140 (printed 268–277): Advanced Shooting — end of Skill 5, Skill 6 three-point shooting (p.268–269,
  points p.270), Skill 7 shooting off screens (p.270–271, read, not used), Skill 8 post shooting off a pass
  (p.272–273, points p.274), Skill 9 post move progression (p.274–276), Skill 10 Golf (not used).
Rendered PDF 123, 124, 126, 127, 136–140 (`img/usab-ltad/`); looked at 123, 127 and 139: text and the USA
Basketball badge only, no figures. The text files of the others show no figure captions either.

## Per slot

### shooting.6 — range, then post shooting off a pass, then the post move progression (p.268–275)
Rung map: part 1 range (stationary → off a pass, one-two step then hop → off the dribble → contest); part 2
the post (shooting off a pass with one-two step, reverse pivot ball high, hop; then the low-block move
progression after catch-chin-check). Skill 7 (screens) closed at U12.
1. NEW **Extending range to the three-point line** — Skill 6, p.268–269, points p.270. Steps = the book's
   progression; variations = beyond the painted line, the broom contest, the "make more each time" challenge
   (its "types of cuts" is the book's wording; no screen).
2. NEW **Post shooting off a pass: one-two step, reverse pivot, hop** — Skill 8, p.272–273, points p.274.
   The introduction's "especially against zone defenses" left out (zone closed at U12).
3. NEW **Post move progression on the low block** — Skill 9, p.274–276: the book's lettered lists a)–e) for
   front pivots and for reverse pivots, each "repeat the other way", written out as 16 steps (the book's
   shorthand "D high side… finish glass" spelled out); contact / contest / live defender as variations.
   Kept as ONE item (one skill, one list in the book), not split by pivot.
Game: existing Jr. NBA **On the Block 1 on 1 Game** (U12, games, already tagged shooting.6) — post half only.
Reuse check: no item cites printed p.268–276. Jr. NBA has single post moves (U10 Drop Step Lay-Up Breakdown
Drill; U16 4-5-4 Drop Step Drill, Pass & Up & Under Drill, Spin 5 Series) — other sources, one move each, not
this progression. Range: Jr. NBA Progression Shooting Competition (U12) is a scored shooting competition, not
the book's range progression. Nothing duplicated.
Type: items 2 and 3 are filed under shooting (the book's chapter), not the library's `post` type — say if
you want them in post.
What the source lacks: no drill set-up for any of the three (skill descriptions, "work from the areas you
receive the ball"); no distance for U12 (the book means the painted three-point line).

### rebounding.6 — the four advanced block-outs (p.249–251)
Rung map: overview habits, face-to-face, help-side, in rotation, outnumbered; no double teams.
1. NEW **Face-to-face block out** — Skill 1, p.249, points p.250. The level's defensive overview (every
   shot a miss, hands at shoulder height fingers up palms to the basket, play the ball) opens howItRuns;
   the book's named NBA example left out.
2. NEW **Help-side block out** — Skill 2, p.250.
3. NEW **Blocking out in rotation** — Skill 3, p.250–251. "To double team" removed from the causes; the
   book's baseline-drive example kept (it involves no double team).
4. NEW **Blocking out when outnumbered** — Skill 4 "Disadvantage Blocking Out", p.251. "Double teams"
   removed from the causes (scramble defence, rotations, missed assignments kept).
No series: four situations of one skill, but not levels of difficulty; slots.json gives the book's order.
Game: existing Jr. NBA **Square Rebounding** (U12, already tagged rebounding.6).
Reuse check: no item cites p.249–251; the U10 items cite the Foundational block-out (p.161) and the Advanced
OFFENSIVE skills (p.247–248). Jr. NBA box-out games (3-Second, 1-on-1, 2 on 2 / 3 on 3, Chaos, Square,
4 on 4 Rebounding) are games, none face-to-face or help-side teaching. Nothing duplicated.
What the source lacks: drill set-ups (skill descriptions only).

### teamDefence.5 — add post denial (p.242–244)
1. NEW **Post denial: up the line, X-step or bear hug** — Skill 4, p.242–244 (the book's right-block
   example: top → wing straddle the top foot; wing → baseline by X-step or by bear hug, both kept as the
   book's two alternatives; baseline → top low-side X-step through; play behind if pushed out; drill in
   breakdowns, 2 on 2 to 4 on 4, live). Variation: speed and physicality once learned.
Ladder in slots.json: the slot's three U10 items unchanged and in place, post denial last — the book's own
order (closeouts p.219–220, backdoor p.238–239, bumping p.240–242, post denial p.242–244).
Game: the slot's existing **One-basket game, 3 v 3** (U10, DBB).
Reuse check: the library's post-defence items (U16 Digging in the Post, 1 on 1 From Post Cross Screen,
3 on 3 Post Entry & Play; post.json fronting / three-quarter items, 2 on 1 Post Passing Game) are other
sources and other skills (digging, screens, fronting). Nothing duplicated. No double team or screen in it.
Still missing in the slot: "taking away the middle" has no item of its own (the U10 closeouts item covers
the top-foot closeout).

## Diagrams
None drawn. No cited page has a figure; the rotation and post-denial examples name places (baseline drive,
right block, wing, top) but fix no positions. tools/library/items/ was never touched (`git status` clean
there). Validation: the eight proposals merged in memory with gen.load() pass gen.validate (666 items, no
errors).

## Glossary (21 added, re-read just before writing, 1-space indent, nothing existing changed)
range / extend range, broom contest, dual threat, three C's (catch, chin, check), moves and countermoves,
turn-around jump shot, half hook, middle drive, spin back, whip the leg to seal, face-to-face block out /
face-guard, help-side block out, blocking out in rotation, disadvantage block out, scramble defence, missed
defensive assignment, post denial, X-step, bear hug, straddle the top foot (post denial — kept apart from the
closeout straddle = 正对), breakdown (drill). All built, unconfirmed. Existing terms reused: 卡位 (box out),
封位 (seal — never 卡位 for a seal), 阻绝 (deny), 撤步, 上下步, 一二步, 跳步, 后转身, 内侧脚, 高位, 短底角,
上方/下方一侧, 上方脚, 朝球方向上提, 甩头换侧, 开身, 站在身后防守, 跨场传球, 活球运球, 投篮假动作,
“球在空中，脚在空中”. No 紧逼, no 他/她.

## Readings to check
- "whip base leg for seal" (Skill 9 e) read as the baseline-side leg (the book's "base" = baseline, as in
  "fake base").
- "spin back" rendered 转身回拉 — built.
- Post denial "straddle the offensive player's top foot" rendered 一只脚跨到进攻人上方脚的前面.
- The X-step and the bear hug are written as two alternative steps (5 and 6), as the book offers them.

## Questions for Luther
- Range: the book means the painted three-point line; at U12 what distance? (the rung map's open question)
- Post items under shooting (the book's chapter) or under the library's post type?
- All eight items are skill descriptions without a drill set-up — the book gives none (as for stage 6a).
