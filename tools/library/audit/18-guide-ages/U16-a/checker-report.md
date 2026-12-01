# Batch 18, U16 group a — checker report

2 Dec 2026. 14 entries, all new, status draft, no dose, nothing drawn.

| | accept | fix | reject |
|---|---|---|---|
| dribbling (6) | 5 | 1 | 0 |
| shooting (5) | 3 | 1 | 1 |
| rebounding (2) | 1 | 1 | 0 |
| games (1) | 0 | 1 | 0 |
| **all (14)** | **9** | **4** | **1** |

No English step, point, count or side is wrong. Three fixes are Chinese and one is a wrong source section.
The one reject is an item that is not a library activity.

## Sources opened
- USA Basketball Youth Development Guidebook, 2nd ed. (`text/usab-ltad/`). The page rule matches the footers:
  PDF 159–161 (printed 314–319), PDF 173–175 (342–347), PDF 181–185 (358–367), PDF 31 (p.58, Training to
  Compete 14–17 / Training to Win 17+). Every printed page cited is right. I rendered PDF 160 and 175 (175 looked
  at): text, a photo and the badge, no drill figures. So notDrawn is right everywhere.
- Jr. NBA All-Star 3 and 12, Starter 7, 9 and 12 (`jrnba/*.txt`). The Dribble Battle text is identical in all five.
- CBA 篮球规则 2020, Art. 27 (`text/rules-cba-rules-2020/page-040–041`): 被严密防守的队员 = a player holding a live
  ball, 5 seconds. This confirms the new glossary entry and the writer's FIBA reading.
- Nothing failed to open.

## Points looked at hard
- **Two-ball series extended (levels 5–6 of the U12 "Two-ball dribbling on the move"):**
  - Level 5 is supported in so many words. Performance Skill 4 opens "Progressing from designated dribbling
    moves in the full court with two basketballs", and those moves are U12 levels 1–3.
  - Level 6 (pass to a moving target) is not tied to the stationary-target pass in words. The two are the
    book's Skill 4 strand at the Advanced and then the Performance level, so the order is obvious.
  - The existing U12 levels already suit U12–U16, so extending the series is coherent. The Guide filler builds
    its ladders from a slot's own keys, so U12's ballHandling.6 slot does not climb into the U16 levels.
  - **Problem, not on these items:** `ActivityLibrary.series` shows the summary of the first level, so the new
    summary written on levels 5–6 is never displayed. The series card keeps describing the Advanced levels only.
  - The applier should copy the new summary / summaryZh onto the four U12 items. The new text is accurate.
- **"Marker" → "maker":** right. The skill's first sentence is "make shots consistently, rather than just
  attempt shots". The "Developing Quicker Release" subtitle is a layout carry-over and stays only in sourcePage.
- **Activity or coaching guidance (judged against WRITER.md / BRIEF rule 4: an item only where the source gives
  something writable with steps; items are seeded as plannable drills):**
  - **The mindset of a shooter: REJECTED.** It is coaching psychology. The steps are what the coach believes
    and does: understand the mentality, hold conversations, give praise, steer a slumping shooter. Nothing in it
    is practised in a block of a session, and the writer's checkNote says "not a drill".
    U16_PROGRAMS.md's list of new Shooting 8 items does not name it either. Its content fits the slot's teaching
    text; Luther's call.
  - **Understanding good shots: accepted, borderline.** It is a player's decision skill with a practice action
    (stop play and ask the time and score; drill situations often), on the precedent of the read-the-defence
    skill items.
  - **Becoming a maker: accepted.** It gives concrete ways to run shooting practice (count makes, set a target,
    add game-winning-shot pressure).
- **Red-White reading:** one line at each of the four spots is the natural reading of "two lines each at the
  elbows and the baseline corner".
  - The book does not state the pairing. The item rightly keeps it out of the steps.
  - The Chinese howItRuns had settled it ("那两名卡位的队员"); fixed to match the English "the same two players".
- **Five-second count:** handled well. The steps carry no count, and howItRuns keeps the book's frame in brackets
  together with its own "regardless of the count". FIBA Art. 27 is confirmed.
  - "A US rule" is the writer's gloss; strictly it is a US high-school rule. Harmless; left as is.
- **Dribble Battle:** the text is word for word the plan's. The sourcePage named the wrong section of All-Star
  Plan 3: "Cultivating Values & Developing Wellness" is the PCA Leadership talk, and the game sits under Building
  Skills — Ball Handling. Fixed in sourcePage and checkNote.

## Fixes
- Relieving pressure: nameZh 化解紧逼压力 → 化解防守压力. 紧逼 = press, per this batch's ruling; the book means
  on-ball pressure.
- Shot selection, stepsZh:
  - 打区域防守时 (could read "playing zone") → 进攻区域联防时.
  - 发界外球 → 掷界外球 (the glossary's term).
- Red-White: howItRunsZh, as above.
- Dribble Battle: sourcePage / checkNote section.

## Duplicates
None. No library item cites the guidebook's Performance level, and no item is Dribble Battle. Knee Tag (U8, one
ball, a 3-step limit) and the Mini Touch game are different games.

Partial overlaps with the parallel U14-a proposals, none of them duplicates:
- U14 "Time and score situations" (Advanced Team Offence Skill 10) — overlaps one step of shot selection.
- U14 "Passing to attack the defence's tendencies" (Performance Passing).
- U14 War is a different drill from Red-White.

## Guide fields
- rungs and role are right on all 14.
- suits U16 for the guidebook items rests on p.58 (Performance = Training to Compete / Win). This is the same
  basis as the other groups.
- Dribble Battle suits U14 + U16. U14 comes from All-Star = U12–U14 in the library; U16 comes from the rung map's
  choice, since Jr. NBA does not run it at MVP. Acceptable.

## slots.json
- **Every key exists:** 13 in the proposals, plus Beating 2 Defenders, Contested Shooting Game and the twelve
  U10 ballHandling.3 items, all tagged in items/*.json.
- **ballHandling.8 — right.**
  - Skill 3 in the book's order, then the two two-ball items. This is what tools/guide/slots/U16.json and
    U16_PROGRAMS.md ask for.
  - Game: the rung map's libraryKey (MVP 6).
- **shooting.8 — remove "The mindset of a shooter" (rejected).**
  - The rest matches U16_PROGRAMS.md's four items: part 1 (release, maker), then part 2 (shot selection, free
    throws).
  - Game: the rung map's libraryKey (Contested Shooting Game). Free Throw Golf is rightly left as text, since
    a slot carries one game.
  - The note should drop "the mindset" and say its content is teaching text, not an item.
- **rebounding.8 — right.**
  - Designated areas, then Red-White as the game, as the rung map names (p.346, "to write").
  - The note is honest that part 2 has no separate technical item at the Performance level.
- **ballHandling.3 — right.**
  - Technical work is the rung map's twelve libraryKeys, unchanged and in order.
  - Game: the new 1 on 1 Dribble Battle, which the rung map names (All-Star 3).
  - The note's remark that the rung map's "low, controlled dribble…" is not in the item is correct; the plans
    give no key points.

## Renders
None. No entry has a diagram, and the cited pages have no drill figures. tools/library/items/ was untouched.

## Glossary (24 U16-a entries; valid JSON; additions only)
- **"closely guarded player" = 被严密防守的队员:** confirmed against CBA 篮球规则 Art. 27.
- **"catch the ball low" (压低身体接球) and "rear end" (臀部):** reuse the U12 rulings. Good.
- **Consistent with the existing glossary:** 第二波快攻, 封在身后 (seal = 封位), 卡位 (box out), 夹击 / 包夹,
  强力延误, 试探步.
- **The rest:** built and honestly marked unconfirmed (slice the floor, against the grain, shoulder fake, head
  under the rim, free-throw line plane, change of pace, quicker release, maker, game slippage, game-winner,
  short memory, slump, shot selection, extra pass, hot, time and score, designated areas, forward, Red-White,
  Dribble Battle, shield).
- **No glossary entry for "heavy defensive pressure" (relieve pressure):** the item now says 防守压力. 紧逼 should
  stay reserved for a press.
- "short memory" / "slump" are only used by the rejected mindset item; harmless to keep.
