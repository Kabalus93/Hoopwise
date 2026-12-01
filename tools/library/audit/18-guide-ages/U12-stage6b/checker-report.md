# Batch 18, U12 stage 6 group b — checker report

2 Dec 2026. 8 entries, all new, all filed U12, block routine, status draft, no dose, nothing drawn.

| | accept | fix | reject |
|---|---|---|---|
| shooting (3) | 1 | 2 | 0 |
| rebounding (4) | 4 | 0 | 0 |
| defence (1) | 0 | 1 | 0 |
| **all (8)** | **5** | **3** | **0** |

All three fixes are Chinese wording. No English step, point, count, side or source is wrong.

## Sources opened
USA Basketball Youth Development Guidebook, 2nd ed. (`text/usab-ltad/`), page rule checked against the
footers: PDF 122–124 (printed 240–245: bumping, Skill 4 Post Denial), PDF 125–127 (246–251: rebounding,
defensive overview p.249, Skills 1–4 p.249–251), PDF 136–140 (268–277: Shooting Skills 6–10). Rendered
images of PDF 123 and 139 looked at: text and the USA Basketball badge only, no drill figures — notDrawn is
right everywhere. Every cited printed page is right (Skill 6 p.268–269 with points on p.270; Skill 8
p.272–273, points p.274; Skill 9 starts p.274, its lists on p.274–275, details and points on p.276; post
denial p.242–244; rebounding p.249–251). Nothing could not be opened.

## Text against source
- **Extending range to the three-point line (Skill 6):** steps follow the book's progression (stationary from
  all areas → off a pass while moving, one-two step before hop → off the dribble, one-two then hop); the
  three variations are the book's (beyond the painted line, the broom, more makes / vary distance, pass,
  cuts, angles). "Types of cuts" is the book's and names no screen. Points verbatim. **Fixed:** "receive the
  basketball low" was 低位接球 (twice) — 低位 is the glossary's low post, so it read "catch in the low post".
  Now 压低身体接球. The age's three-point distance stays Luther's question, as the checkNote says.
- **Post shooting off a pass (Skill 8):** faithful. The zone mention ("especially against zone defenses")
  is the only thing removed; the high post and short corner — the rest of that sentence — are kept, so the
  removal changes nothing else. Step 7 (square up even when not shooting) is printed under the one-two step
  in the book and is stated for all three footworks here; harmless generalisation. Accept.
- **Post move progression (Skill 9):** the 16 steps are exactly what the book prints — positioning, the three
  C's, front pivots a)–e), ONE line "Repeat a-e (using drop step middle, pivots baseline)", reverse pivots
  a)–e), ONE line "Repeat a-e (using reverse pivot baseline, baseline foot pivot foot)", then the detail
  bullets (the last bullet — contact and contest, then a live defender — kept as the two variations). Each
  lettered move's shorthand is expanded without adding anything (d: "if D high or behind fake base, if low
  pivot middle"; reverse b: "D opens giving middle"; reverse d: "D jumps drive then jumps spin"). "Whip base
  leg" = the baseline-side leg is the right reading: "base" is baseline in d) of the same list, and on a spin
  back from a middle drive the leg that whips round is the baseline one. Points verbatim. **Fixed (Chinese):**
  "spin back" 转身回拉 → 回转身 (回拉 is the pull-back dribble in Chinese coaching); "seal D on rear"
  用后背 ("with the back") → 用臀部. Filing under shooting rather than the library's post type: defensible
  — it is the book's Shooting chapter and the Guide slot is shooting.6 — but a coach browsing Post will not
  find it; Luther's call, as the writer asked.
- **Rebounding Skills 1–4:** all four faithful. Face-to-face: the overview's three habits open howItRuns,
  then Skill 1's reversal of aim (keep that rebounder off the ball rather than get it yourself) — stated
  correctly; the named NBA player left out. Help-side: the "attack your opponent outside the lane" and the
  long rebound opposite a three both there. Rotation and disadvantage: "to double team" / "double teams"
  removed from the lists of causes and nothing else changed — the baseline-drive example has no double team
  and is kept as printed. Step 4 of the rotation item is from the points, as its checkNote says.
  Nits, not fixed: the library's USA Basketball defence items say 弱侧 for help side (协防侧 appears once,
  as a gloss "弱侧（协防侧）"); 协防侧卡位 is clear, but 弱侧 would match. 抢球，而不是只顾对手 adds "只"
  to "play the ball rather than the opponent".
- **Post denial (Skill 4):** faithful, the X-step and bear hug rightly kept as the book's two alternatives in
  one item. Top → wing, play behind when pushed out, both reversals, baseline → top round the low side so no
  seal is possible, the drill list and the variation are all the book's. No screen or double team in the
  skill. **"Straddle":** the English keeps the book's word; the Chinese 一只脚跨到进攻人上方脚的前面 gave
  only "one foot across in front". **Fixed** to 双脚骑跨在进攻人上方脚的两侧 (howItRunsZh, stepsZh[2]).

## Guide fields
rungs / role right for all eight (technical). suits U12 + U14 from the book's p.57 Advanced = Training to
Train, 12–15 — the same accepted basis as stage 6a. No dose, status draft, zhReviewed false, verification
verified (honest).

## Duplicates
None. No library item cites USA Basketball printed p.242–244, 249–251 or 268–276 (the nearest are the U10
items from Skills 4–5 of shooting p.265–268, offensive rebounding p.247–248 and bumping p.240–242). Post: the
Jr. NBA single-move items (Drop Step Lay-Up Breakdown, 4-5-4 Drop Step, Pass & Up & Under, Spin 5 Series)
are other sources and single moves. Rebounding: the Jr. NBA box-out games (Square Rebounding etc.) are games,
not these teaching skills. Post defence: the existing U16 / post.json items are fronting, digging and screens.

## slots.json
- Every key exists: the eight in the proposals; On the Block 1 on 1 Game (games.json, tagged shooting.6),
  Square Rebounding (rebounding.json, tagged rebounding.6), the three U10 defence items and One-basket game
  3 v 3 (all tagged teamDefence.5, suits U10 + U12).
- **shooting.6** — range, then post shooting off a pass, then the move progression: what tools/guide/slots/
  U12.json and U12_PROGRAMS.md ask for (Skills 6, 8, 9), in the book's and the rung map's order (range in
  phase 2, the post in phase 3). Skill 7 rightly out (screens). Game = the rung map's libraryKey (post half
  only — said in the note). **Right.**
- **rebounding.6** — the four block-outs in the book's order, the overview inside the first. Game = the rung
  map's libraryKey. **Right.**
- **teamDefence.5** — the rung map's three libraryKeys unchanged and in place, post denial added last (the
  book's order; the rung map's text ends with post denial). "Taking away the middle" still has no item — the
  note says so honestly. Game = the rung map's libraryKey. **Right.**

## Renders
None: no entry has a diagram and no cited page has a drill figure. tools/library/items/ untouched.

## Glossary (21 new entries; valid JSON; additions only)
- **"spin back" = 转身回拉** should change to 回转身 (回拉 = pull-back) — fixed in the item, not in the
  glossary (outside this checker's files).
- **"straddle the top foot (post denial)" = 一只脚跨到进攻人上方脚的前面** should change to
  双脚骑跨在进攻人上方脚的两侧, as fixed in the item.
- "receive the ball low" is not an entry, but the item's 低位接球 clashed with low post = 低位 (fixed).
- "help-side block out" = 协防侧卡位: acceptable; the library otherwise says 弱侧 for help side — consider
  弱侧卡位 or noting the equivalence.
- The rest (range / extend range, broom contest, dual threat, three C's, moves and countermoves, turn-around
  jump shot, half hook, middle drive 突中路, whip the leg to seal 甩腿封位, face-to-face block out, rotation and
  disadvantage block outs, scramble defence 混乱防守, missed assignment 漏人, post denial 内线阻绝, X字步,
  熊抱步, breakdown 分解练习) are built, honestly marked unconfirmed, and consistent with the existing seal =
  封位, box out = 卡位, deny = 阻绝, skip pass = 跨场传球, up the line = 朝球方向上提. No 紧逼 misuse.
