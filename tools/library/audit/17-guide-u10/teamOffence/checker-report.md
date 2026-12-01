# Batch 17, team offence — checker report

12 new items (9 teamPlay, 3 games), all opened against the source myself: the USA Basketball Youth
Development Guidebook, second edition (text/usab-ltad, PDF pages 52, 99–103, 148–150; PDF 102 and 103
rendered to settle a page) and the DBB Minileitfaden 2022 (text/dbb-mini2022, PDF pages 100, 105, 106 =
contents 98, 103, 104), plus the DBB Miniregeln 2024 for the "Zone" reading.

**Counts: 6 accept · 6 fix · 0 reject.**

| item | verdict |
|---|---|
| Inbounding the basketball | accept |
| Lane responsibilities in transition | accept |
| Advantage opportunities in transition | accept |
| Half-court spacing with basket cuts | accept |
| Cutthroat | accept |
| Motion concepts | fix (PDF page) |
| Primary and secondary transition | fix (trailer "or" → "and") |
| Continuous three on two: advantage or disadvantage | fix (checkNote: overlap decided) |
| Half-court spacing and motion with screens | fix (Chinese drops "low") |
| One-basket game with a neutral passer, 3 v 3 + 1 | accept |
| Two baskets with sideline passers, 3 v 3 (+2) | fix (Chinese double-dribble ambiguity) |
| Mini game 4 v 4 | fix ("the zone" → "the zone (the key)") |

## Problems by kind
- **Changed meaning (1):** Primary and secondary transition — the book's trailer is "usually the bigger
  player AND the player who takes the basketball out of bounds"; the writer wrote "or", which makes two
  candidates of one player. Kept "and" as printed in steps[4], stepsZh[4] and the checkNote.
- **Wrong page (1):** Motion concepts — printed p.202–203 are both on PDF page 103 (PDF 102 = p.200–201,
  rendered). The text extract puts the "202 MOTION CONCEPTS" folio on page-102.txt; the PDF does not.
- **Chinese (2):** screens item pointsZh[4] lost "low" (身体要低 added); two-baskets game pointsZh[3]
  "允许出现一次两次运球违例" reads as "one or two double-dribble violations" — the page allows ONE double
  dribble; quoted the term (一次“两次运球”违例).
- **Wording a coach can misread (1):** Mini game 4 v 4 — "a shot from outside the zone counts three" can be
  read as zone defence in English; "(the key)" added. See the Zone reading below.
- **Open question left in a library note (1):** the continuous three on two's checkNote asked a reviewer to
  decide its overlap; rewritten with the decision.
- **Everything else** agrees with the source: every step, point and variation checked line by line (pass
  counts 1 / 2 in 2 on 1 / 3 on 2, the tandem's rotation, Cutthroat's three rules and the boxed p.201 note,
  12–15 feet, the screener's back on down / back screens, the DBB foul rule, the 4 v 4 variations list).
- **Guide fields:** rungs, role (technical / game), status draft, no dose on every item; suits U10 for
  Introductory / Foundational / DBB work, U10 + U12 only on the three Advanced items. Right. Ages U10,
  blocks plausible (routine for unopposed / principle items, compete for Advantage, Cutthroat and the
  continuous 3 on 2, game for the DBB games).
- **Skills without a set-up:** Inbounding, Motion concepts and Primary and secondary transition are skill
  descriptions; accepted on the footwork checker's precedent (steps = the book's bullets, nothing invented,
  howItRuns says there is no set-up).
- **Diagrams:** none drawn; every item has a notDrawn the source supports (no figures — text and photos
  only; DBB pages are photographs). Nothing to render.
- **Series:** none proposed.

## The two overlaps (decided)
- **Advantage opportunities in transition vs the passing items "Half-court two-on-one" / "Half-court
  three-on-two" (Passing Skill 4, p.147–150): SEPARATE — accept.** The team-offence item is a different
  skill in a different chapter: the whole break (outlet or dribble start, centre the ball, one cutter a
  side, the middle player's elbow fill, the other two to low and high post, the pass-count rule) with its
  OWN two half-court drills, whose set-ups differ from the passing ones (here the 2 on 1 defender starts in
  the lane and the 3 on 2 pair is a tandem whose bottom defender takes the first pass while the top drops
  under the basket; the passing items start with a coach as defender, then rotate players in, and teach the
  pass choices). A coach running both runs two different things.
- **Continuous three on two (Advanced, p.294–296) vs "Three on two with a trailer" (Foundational defensive
  transition, p.192–193): the SAME ORGANISATION, kept as a SEPARATE entry — fix (checkNote only).** Same
  lines, same third defender touching the circle, same two going back. But the book prints it twice under
  two names, at two levels and in two chapters, and the Advanced version has rules the Foundational one does
  not: it is SCORED (play to points or time, a winner), there is no inbound after a made basket, a turnover
  continues straight to the other end, and an attack that loses its advantage must play the 3 on 3 out with
  screens and cuts. On the criteria given (level, organisation, scoring) two of three differ, and the second
  entry carries exactly what teamOffence.5 wants (reading advantage / disadvantage). Not a true duplicate.
  If Luther prefers one card, the alternative is to drop this item and add teamOffence.5 to the defence item
  — but that item's text has none of the offensive rules above.

## The Zone reading (4 v 4)
Right. "Jeder Korberfolg zählt zwei Punkt, bei einem Wurf außerhalb der Zone drei Punkte": the DBB
Miniregeln 2024 (p.2) list the three-point shot as "außerhalb der Zone", and the guide itself (PDF p.101)
names "außerhalb der Zone oder außerhalb der Dreipunktlinie" as two different lines — so Zone is the
restricted area (the key), not a three-point line and not a zone defence. The Chinese 限制区 matches the
glossary's restricted area (CBA rules 2020, Art. 2.4.3). English clarified with "(the key)".

## slots.json
- **Keys:** all 15 exist — 12 in the proposals, 3 in items/*.json (U8 Spacing, U8 Transition from Defense
  to Offense, U10 Continuous game, three teams — all three already tagged for their rung).
- **teamOffence.2** (rung map: "Inbounding, spacing to markers, running lanes", USA Basketball
  Introductory): Inbounding → Spacing (the markers 12–15 ft apart) → Transition from Defense to Offense (the
  five lanes). Introductory Skills 3, 4, 5 in the book's and the rung map's order. Right. Game = DBB 3-3+1
  with the neutral passer, as named. Right.
- **teamOffence.3** (Foundational: "using a numbers advantage in transition, lane responsibilities"):
  Lane responsibilities → Advantage opportunities. The writer put Skill 2 before Skill 1. **Accepted:** the
  lane drill is unopposed and builds to all five lanes; the advantage work puts defenders in and asks for
  decisions, so unopposed-before-opposed is the sensible climb. The book does not require Skill 1 first
  (Skill 1 says its outside lanes were "drilled in the Introductory Level"). Game = Kontinuum (existing
  item), as named. Right.
- **teamOffence.4** (Foundational: "half-court spacing with basket cuts, moving without the ball (the
  cutthroat drill), motion taught from 3 on 3"): Half-court spacing → Cutthroat → Motion concepts =
  Skills 3, 4, 6, the book's and the rung map's order. Acceptable. Optional: Motion concepts before
  Cutthroat would climb more evenly (motion is taught "from three on three" and Cutthroat is teams of four,
  live; the Advanced level calls Cutthroat "one of the best to teach the motion game") — Luther's call.
  Game = DBB 3-3(+2) on two baskets, as named. Right. Skill 5 (off-ball screening) rightly not written.
- **teamOffence.5** (Advanced: "primary and secondary transition, reading advantage and disadvantage,
  half-court spacing and motion"): Skills 1–3 in order (5 on 0 → 5 on 5; continuous 3 on 2; 2 on 0 → 3 on
  3 with screens). Right. Game = DBB Minispiel 4 v 4, as named. Right.
- **For Luther:** teamOffence.5's third technical item teaches screening (down, back, re-screen, slip),
  while the slot's own game and the library's DBB rule "No screens" (rules.json; "Keine Blöcke / Handoffs"
  for U8, U10, U12) ban screens and hand-offs in mini play. The rung map chose USA Basketball Advanced for
  this rung; the conflict is the map's, not the writer's — worth deciding whether U10 should learn screens.

## Duplicates
None beyond the two decided above. Checked every items/*.json by name and by what each does: Jr. NBA Half
Court Spacing Drill (U14), 5 on 0 Fast Break (U14), 2-on-1 Fast Break Game / 3 On 2 Advantage / Full Court
Transition Outnumbered Game (U10, another source and set-ups), 3 on 2 Trailer Game (U14, one basket),
3 on 3 / 4 on 4 games (FIBA U7, Jr. NBA U12, Purposeful movement 4 on 4 U12), the team-defence group's
One-basket game, 3 v 3 (the page's harder version without the passer — rightly not a variation here),
BASPO Game on One Basket (U12). No item covers the throw-in. No name clashes.

## Glossary (this writer's 19 entries)
- Spot-checked: 掷界外球 in the Shaanxi 竞赛规程 (found, line 36 of rules-sina-shaanxi.txt — the inbounder
  entry's citation holds); 跳球 = CBA rules 2020 Art. 12 (found); 快攻 Mini CN p.34 (PDF 36, found).
- **Cutthroat → Cutthroat得分留场赛:** an English word inside a Chinese name. The reason (a literal 割喉
  is not for children) is sound, but a Chinese-only coach reads "Cutthroat" as noise; consider 得分留场赛
  alone with the English name in brackets. Luther's call; not changed.
- **Basket substitutes:** the one-basket game's material uses 标志桶接球器 / 横着竖起来的大软垫 (the team-
  defence entries), while the glossary's basket-substitutes entry (rebounding, p.105) says 锥形接球筐 /
  竖起的大软垫. Two renderings of one material list remain in the glossary — pick one (already flagged by
  the team-defence checker).
- outlet player 接应人 (kept apart from outlet = 出球点), trailer 拖后跟进的球员 (kept apart from the
  defensive 回防人), flare 外飘 (= the glossary's fade), re-screen 再掩护, primary / secondary break,
  5打0, 人数优势 / 劣势 — all honest about being unconfirmed; none contradicts an official source.
- JSON valid.
