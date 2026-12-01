# Batch 17, passing group — checker report

2 Dec 2026. 31 entries, all new (no existing item tagged in this group).

| | accept | fix | reject |
|---|---|---|---|
| passing (27) | 24 | 3 | 0 |
| games (4) | 3 | 1 | 0 |
| **all (31)** | **27** | **4** | **0** |

## Sources opened
- USA Basketball Youth Development Guidebook, 2nd ed. — text of PDF pages 39–43 (printed 74–83), 71–79
  (138–155) and 115–118 (226–233); rendered pages 74 and 75 to confirm the page split (PDF 75 = printed
  146–147) and that no drill diagram is printed. Every cited printed page and drill number is right:
  Introductory Skill 2 Drills 1–2 p.77–78, Skill 3 Drills 1–2 p.79–80, Receiving Skill 3 p.83;
  Foundational Skill 1 Drills 1–4 p.139–143, Skill 2 Drills 1–2 p.143–144, Skill 3 Drills 1–2 p.145–146,
  Skill 4 Drills 1–7 p.147–150, Imperfect Pass p.152–153; Advanced Skill 1 p.229–230, Skill 2 p.230–233,
  Skill 3 p.233.
- DBB Minileitfaden 2022 — text of PDF pages 50, 53, 55, 56, 86, 93 (contents 48, 51, 53, 54, 84, 91).
  Titles and contents+2 page numbers right.
- Mini CN text (glossary spot-checks). Nothing could not be opened.

## Problems by kind
- **Added placement (1):** Full-court passing lay-ups, step 1 "Line players up along the floor". The book
  says only "aligned as depicted in the diagram" and prints no diagram. Fixed to say so. Luther should know
  this item cannot be set up exactly as the book means: the coach has to choose where the passers stand.
- **Chinese wrong (2):** Four-corner passing, pointsZh[1] "传到跑动中的队员脚下" (to the runner's feet) for
  "hit player in stride, pass ahead of where they are". Fixed. Wrap-around hand motion: "地线" for the painted
  line reads as "ground wire". Fixed to 地上画的线.
- **Guide field (1):** Through the middle has suits U10 + U12. In this batch U12 goes only with USA
  Basketball Advanced-level work, as in the footwork group's fix. Fixed to U10.
- **Text vs source:** every step, point and variation of the other 27 entries is in the source with the same
  meaning. The liberties are acceptable and the checkNotes state them: points of emphasis printed once for
  several drills are repeated on each drill; Drill 1 rules (Two-on-One, Three-on-Two) are folded into the
  half-court Drills 2 and 6; "knees slightly bent" in Catching comes from that skill's points.
- **Skills, not drills (as in the footwork group):** Perimeter entry pass, Post entry pass, Front pivot,
  Above-shoulder passing and Passing off the dribble are the book's skill descriptions with no set-up. The
  writer's notes say so. Accepted on the same grounds as the footwork checker. This means passing.5 has few
  real drills.
- **Close relatives in the library (not duplicates; noted for Luther):** Three-player weave (USAB) and
  "Weaves" (FIBA Mini p.27, U10 teamPlay, 波浪传球) are the same three-lane pattern from different sources.
  The slot rightly uses the USA Basketball item because the rung map cites USA Basketball. U10 will still show
  both. The same applies to the half-court two-on-one and Jr. NBA "2-on-1 Fast Break Game", and to Tiger
  ball and Mini "Defender in the middle" (U7). Each has different rules and rotation. "Fake pass with three
  players" differs from the Jr. NBA Pass Fake Breakdown Drill. "Through the middle" is not the BASPO shooting
  drill "Through the Middle to the Marker", but the two names are close. "Four-corner passing" differs from
  Mini "Corner Passing" and the "Four Corners" games. No other group in batch 17 writes these games.
- **Series:** "Passing to a teammate" (5) follows the book's order on p.77–83. "Stationary passing: new
  passes" (4) is in Drill 1–4 order. "Two on one" (3) follows Drills 2–4, "Three on two" (2) Drills 6–7, and
  "Two-ball partner passing" (2) the order on p.229–230. Each is one skill, easiest first. The new passing
  series stands beside batch 16's "Passing and catching: first steps", and that is fine.
- **Chinese:** line counts match on every list. Meaning matches apart from the two fixes. Terms follow the
  glossary (三威胁姿势, 跳步急停, 击地传球, 双手胸前传球, 双手头顶传球, 假传球, 轴心脚, 试探步, 2打1/3打2, 内线入球,
  八字传球 = the glossary's second form for weave). Nits I did not fix:
  - 有活球运球时 for "with a live dribble" is awkward. 活球 means a live ball, not an unused dribble.
  - The DBB title "Sprinter abwerfen" is left in German, with a gloss, inside a point.

## slots.json
- Every key exists: 31 in the proposals, plus "Basic passes: against the wall, then in two lines" in
  items/passing.json. None of the proposal keys is already in items.
- **passing.2** asks for bounce and chest passes to a teammate and catching on a jump stop with a "W"
  target, at USA Basketball Introductory level plus DBB Gassenaufstellung p.45. The slot opens with Basic
  passes, which is DBB p.45 itself, already tagged passing.2 in batch 16. Then come two-hand bounce →
  one-hand bounce → two-hand chest → one-hand chest → catching a teammate's passes, in the book's order. That
  covers everything the slot asks for. Game: Number passing = Zahlenpassen p.54. **Right.** Basic passes also
  brings in the overhead and long one-hand passes, which go beyond this rung. It is the source the rung map
  cites, so I left it.
- **passing.3** asks for wrap-around, overhead, pass fake, meeting the pass and imperfect pass, at
  Foundational level. The slot has wrap-around (hand) → wrap-around (footwork) → overhead → fake → imperfect.
  The book does not give "meeting a pass" as a drill (p.151–152: reinforce it in all passing drills, or create
  a drill yourself), so it has no item, and the note says so honestly. Game: Tiger ball = Tigerball p.53.
  **Right.**
- **passing.4** asks for four-corner, full-court passing lay-ups, side-centre-side, three-player weave,
  2 on 1 and 3 on 2 at Foundational level, plus DBB p.48 and p.51. The slot runs DBB on the move → DBB pass
  into the run → four-corner → full-court lay-ups → side-centre-side → three-player weave → 2v1 half court /
  full court / blitz → 3v2 half court / blitz. That covers every named part, and the climbing order makes
  sense: one moving player, then two, then advantage play. It is long (11 steps). The five-player weave is
  left out, and that is right because the rung map does not name it. Full-court passing lay-ups is the weak
  rung (see above). Game: Give-and-go game = Doppelpass p.84. **Right.**
- **passing.5** asks for above-shoulder passing, entry passes off the dribble and away from the defence,
  and pivoting to open a passing lane, at Advanced level. The slot runs two-ball one-hand chest/bounce →
  above-shoulder two-ball → passing off the dribble → perimeter entry → post entry → front pivot. The first
  item, Drill 1 of the same Advanced Skill 1, is an honest lead-in to above-shoulder passing. It brings in no
  new source or level, unlike footwork.5's Foundational item. "Passing away from the defence" has no drill of
  its own, and its words are used in the two entry items. Game: Through the middle = Durch die Mitte p.91.
  **Right.**

## Renders
None. No entry has a diagram. The USA Basketball pages show photos only (checked as images on PDF 74–75),
the DBB pages show photos, and every notDrawn is honest.

## Glossary (the passing writer's 28 entries)
- JSON is valid. Nothing already there was dropped.
- **give-and-go:** the new entry "give-and-go pass (DBB Doppelpass)" = 二过一 sits beside the existing "pass
  and cut / give and go" = 传切. That puts one English word on two Chinese terms. Key the new entry as
  "one-two / return pass (DBB Doppelpass)". The English name "Give-and-go game" comes from the rung map and
  can stay.
- **Wrong source note:** "full-court passing lay-ups" says 全场 / 上篮 per "Mini CN p.29". Mini CN printed
  p.29 (page-031) has 上篮 but not 全场; 全场 is on printed p.27–28 (page-029/030) and later pages.
- **外线入球** is built on the existing 内线入球 (itself unconfirmed library wording). 入球 usually means a goal
  scored (football). Worth Luther's review. 活球运球 is awkward, as noted above.
- **lane line:** the shooting group's "lane line" = 罚球区边线 overlaps the passing group's "break the plane (of
  the lane line)". They are consistent, so this is not a conflict.
- The other entries are honest about being unconfirmed. I spot-checked the ones citing Mini CN p.14 (击地传球)
  and p.17 (罚球区): both correct.
