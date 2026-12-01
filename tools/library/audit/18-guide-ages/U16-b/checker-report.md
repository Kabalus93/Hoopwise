# Batch 18, U16 group b — checker report

2 Dec 2026. 23 entries, all new, filed U16, status draft, no dose, zhReviewed false, nothing drawn.

| | accept | fix | reject |
|---|---|---|---|
| defence (12) | 9 | 3 | 0 |
| teamPlay (9) | 6 | 2 | 1 |
| games (2) | 1 | 1 | 0 |
| **all (23)** | **16** | **6** | **1** |

No English count, side, page, order or omission is wrong against the book. One English line overstated
("play it full court"), and one turned a consequence into an instruction (the size mismatch). The other
fixes are Chinese: 换位夹击 for run and jump, 前锋 for a zone's front, 失误 for a lost possession, and
沿边线 added to a pass. The one reject is the two-line zone inbounds item, which belongs in the slot text.

## Sources opened
USA Basketball Youth Development Guidebook, 2nd ed. (`text/usab-ltad/`). The page rule (PDF n = printed
2n−4, 2n−3) matches every footer:

- PDF 143–147 (p.283–291)
- PDF 151–153 (p.298–303)
- PDF 170–172 (p.336–341)
- PDF 185–191 (p.366–379)

Every cited printed page is right, including:
- the book's two "Skill 8"s (p.287 and p.289);
- denial Skills 1–3 at p.337–340, with Skill 5 following and no Skill 4.

I rendered PDF 188 and 190 (the Laker Drill page and the warm-up page): text only, no drill figures.
PDF 144 and 147 have no figure captions either, so notDrawn is right everywhere. Nothing was rendered from
items/, and tools/library/items/ was untouched.

I also opened FIBA / CBA 篮球规则 2020 (`text/rules-cba-rules-2020/`):
- page-054 全队犯规处罚状态;
- page-083 带球撞人 (the glossary cites page-082, which has only 不带球撞人);
- Art. 16.2.5 (0.3 s);
- Art. 37.1.1.

Nothing failed to open.

## The points asked about
- **Zone press break, three lines: ACCEPTED, borderline.** It holds exactly the three zone-press bullets
  and the corners point that U14-a's "Breaking man-to-man pressure" left out. That item's howItRuns names
  them, so nothing is lost or duplicated.
  - Together they are a usable way to beat a zone press: dribble little, look first and pass forward,
    stretch a passive 2-2-1 with a shooter, keep the ball out of the corners.
  - The slot lists it after the man-to-man press break, so a session shows both.
- **Zone inbounds, two lines: REJECTED as an item.**
  - Line one ("have plays for man, zone and either") is planning advice.
  - Line two (overload the ball side, three attackers in two defenders' area) is a single teaching point,
    with no play and no set-up.
  - It belongs in teamOffence.6's teaching text. Luther can override, and the text is accurate.
- **The four competitive warm-ups:** faithful items. The book puts them under Performance Team Offensive
  Concepts, Skill 5, and the rung map's text names them under team offence 7–8. Rungs, compete block and
  suits are fine.
  - **But they do not teach that rung.** They are timed lay-up, jump-shot and passing warm-ups. Team
    offence 7–8 is the secondary break, the weak side and two passes ahead.
  - They are listed after the two concept items. Keep them there or treat them as Block 1 warm-ups.
  - Luther's call whether the rung should carry them at all (a finishing or shooting rung, or warm-up,
    would fit them better).
  - Not duplicates of anything in the library: no item is a timed full-court lay-up, jump-shot, five-ball
    or "perfect lay-up" drill.
- **Triangle-and-two:** the book's "triangle zone with two defenders guarding a man" (p.289) is three in a
  triangle zone plus two on man.
  - The step's "guarding a player each" is the only reading that makes five, and the checkNote says it is a
    reading. Accepted.
  - Chinese 三人区域防守加两名防守人各盯一人 is right.
- **Run and jump's Chinese: FIXED.** 换位夹击 reads as a double team. The book is explicit that it is a
  switch ("also called run and switch"; the dribbler's defender leaves the dribbler; only one defender is
  on the ball).
  - The run-and-jump item and the press item now say 跑动换防, the batch's own new glossary term.
  - **The U14-a glossary entry "run-and-jump = 换位夹击" should change to 跑动换防.** The applied U14
    items that use it should be checked too.
- **Jump-shot corners and the five-ball middle player:** both keep the book's words. Nothing is invented:
  - "the first two players in opposite corners with a basketball" is quoted, and the reading is flagged;
  - the five-ball steps follow the book sentence by sentence, without saying where the middle player starts.
- **One fix to the jump-shot item:** its howItRunsZh had added 沿边线方向; it now says 沿场地纵向.
- **US-rule statements.**
  - Time and score on defence renders "the bonus" as the team-foul penalty (confirmed, page-054). Its
    howItRuns carries a visible "the book's rules are US; check the class's rules".
  - Art. 16.2.5 (catch and shoot needs 0.3 s or more on the clock) agrees with the book's "know whether
    it must be a tip".
  - **For Luther, not changed:** the item teaches deliberate fouling (whom to foul late; foul when three
    up). Under FIBA Art. 37.1.1, contact that is not a legitimate attempt to play the ball is an
    unsportsmanlike foul. This is the same as U14-a's offensive time-and-score item, which was flagged
    rather than changed. The generic caveat is visible; the checkNote's specific remark is not.
  - No other entry states a US-only rule.

## Other findings
- Help the helper: step 8, howItRuns and howItRunsZh said the rotation is made "accepting" / "despite" /
  即使…也要去 the size mismatch. The book says it "many times causes" one. Fixed.
- 1-2-1-1 press: the variations are the book's **six** adjustments, in order. The item's checkNote and the
  slots.json note say "five". The text is right, only the notes miscount.
- Transition defence: "guards the first pass to the wing out of the lane area" keeps the book's ambiguity
  ("leaving the lane area"); the Chinese settles it as the defender leaving the lane, the natural reading.
  Accepted.
- Denial to disrupt flow: accepted, borderline. It names concrete practisable denials (deny the high-post
  reversal, push the wing catch two steps off the arc, deny up the line against drivers). Precedent:
  U16-a's "Understanding good shots".
- Denial by personnel and the L-cut: accepted.
- The applied U14 teamOffence.6 items still say in howItRuns that the zone parts were "left out: zone defence
  waits for U16". At U16 that reads oddly beside the new zone items. A wording touch for the applier, not
  an error.
- Laker Drill: the p.372–373 steps and points are word for word in meaning. The p.290–291 transition-defence
  version is the variation (box out, rebounder transitions, makes played as misses). The transition defence
  item points to it rather than copying it. Right.
- Half-court scrimmage: the steps are the game's four sentences. The points are the half-court bullet and
  the points of emphasis about emphasis days. The rung map's zone extension is rightly kept out of the
  item. nameZh fixed (失误 → 失去球权).

## Duplicates
None, against all `tools/library/items/*.json` (U14-a and U16-a now applied). Nearest overlaps of idea:
- U10 "Rotation defence: over and down" (Foundational p.190–191, already "help the helper") is the earlier
  level of Help the helper 3 on 3. The book says level 4 adds few new concepts. Different level and set-up
  (top + wings, post rotation).
- Jr. NBA "3 on 3 from Help the Helper" forces the rotation, then is live — a different drill.
- U10 "Primary and secondary transition" (Advanced p.292–294) vs Performance "Secondary transition and the
  extra pass" (p.370–371): different skills. A two-level series is possible (Luther's call).
- U14 "Time and score situations" (offence) vs "Time and score situations on defence": the book's two
  sides.
- U14 "Handling a trap" (offence) vs "Trapping defence: the L trap".
- Jr. NBA "Line Up Transition Defense Drill" vs "Transition defence and scramble situations" / Laker Drill.
- Scrimmage Activity / 5 on 5 games vs the half-court scrimmage: different rules.

## slots.json
Every key exists: 21 in the proposals, plus Line Up Transition Defense Drill, Shell Drill 5 On 5 – with
Post, 5 on 5 Full Court Man to Man, 5 on 5 Situational Play and the eight U14 teamOffence.6 items, all in
items/*.json with the right rungs and roles (suits U14 + U16, or U16).

- **teamDefence.6 — right.**
  - Technical: Skills 4–9 (p.283–291) in the book's order, then the rung map's libraryKey, Line Up
    Transition Defense Drill. This is what `slots/U16.json` and U16_PROGRAMS.md ask for.
  - Book order is sensible. Zones, phase 1's focus, come third. A coach could lead with zones; nothing
    depends on it.
  - Game: the half-court scrimmage (p.374–375), as the rung map names it. The zone extension is in the
    note, not the item.
- **teamDefence.7 — right.**
  - Technical: help the helper (p.367–368), then denial Skills 1–3 (p.337–340), as the rung map places them.
    Skill 5 rightly not written.
  - Game: the libraryKey, Shell Drill 5 On 5 – with Post.
- **teamDefence.8 — right.**
  - Technical: one item, the 1-2-1-1 press and its variations.
  - Game: the libraryKey.
  - **Fix the note:** "five adjustments" should be six.
- **teamOffence.6 — remove "U16|routine|Inbounds plays against a zone"** (rejected). Order otherwise right:
  - the rung map's eight U14 libraryKeys, in order;
  - then zone concepts and the zone press break.
  - The note should say the zone-inbounds overload is teaching text (it could join the rung's technical
    text: "against a zone inbounds defence, overload the ball side: three attackers in the area of two zone
    defenders"). It should drop "pending application" (the U14 items are applied).
  - Game: the libraryKey.
- **teamOffence.7 (= .8) — keys right; order acceptable.**
  - Technical: Skills 1 and 3, then Skill 5's four warm-ups, in book order. See the warm-up point above:
    they are not this rung's work, so they must not lead. Keep them last, or move them to Block 1.
  - The note's handling of Skill 4 (the scrimmage game, written as teamDefence.6's game) and Skill 6
    (strategy, coach's choices) is right: strategy is coaching guidance no session practises.
  - Game: the Laker Drill (p.372–373), as the rung map names it.

## Glossary (30 U16-b entries; valid JSON; additions only, nothing changed or removed)
- **Confirmed:** 全队犯规处罚状态 (page-054); 进攻犯规 (page-052). 带球撞人 is confirmed on **page-083**,
  not page-082 as cited (082 has 不带球撞人).
- **Wrong:** "odd front / even front = 单前锋站位 / 双前锋站位". 前锋 is the forward position. Use 前排一人 /
  前排两人（奇数 / 偶数前排）站位, as fixed in the item.
- **Right, and should replace the older entry:** "run and switch = 跑动换防". The U14-a "run-and-jump =
  换位夹击" entry should become 跑动换防. The new entry's own note ("used beside 换位夹击") is no longer
  needed once the items say 跑动换防.
- **Redundant, harmless:** "zone press / man-to-man press" repeats two existing entries with the same
  Chinese.
- **Built and honestly marked unconfirmed:**
  - L形包夹, the zone alignments, 四分之三场紧逼, the press alignments, 保守型紧逼, 包夹点, 一次包夹后退守;
  - 按离球远近放松站位, 从后面捅球, 还有犯规可用, 防守犯规, 球在空中的时间, 三人区域防守加两人盯人, 空当;
  - 方框区域, 在有球一侧形成人数优势, 面对面盯住, 松一些的阻绝, 转换防守, 快速回防, 竞赛式热身, 棒球式传球;
  - 湖人练习, 半场对抗赛, 失去球权.
- **Consistent with existing entries:** 紧逼, 包夹, 区域防守, 阻绝, 卡位, 补位（协防协防人）, 篮筐线, 叠站,
  跨场传球, 短底角, L字切, 朝球方向上提, 上方脚.
