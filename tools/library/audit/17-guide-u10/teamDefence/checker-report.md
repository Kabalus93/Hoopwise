# Batch 17, teamDefence group — checker report

2 Dec 2026. 15 entries: 14 new, 1 existing item re-checked (already tagged in batch 16).

| | accept | fix | reject |
|---|---|---|---|
| defence (12) | 10 | 2 | 0 |
| games (3) | 3 | 0 | 0 |
| **all (15)** | **13** | **2** | **0** |

## Sources opened
- USA Basketball Youth Development Guidebook, 2nd ed. — text of PDF pages 50–51 (printed 96–99), 94–98
  (184–193), 111–112 (218–221), 121–123 (238–243), 141–147 (278–291, Advanced Team Defensive Concepts),
  65–66 (126–129, Foundational closeouts), 115–116 (Advanced 360-degree movement, for "top foot"); PDF 94
  rendered to confirm the page split (p.184 is a photograph, Skill 1 on p.185). Every cited printed page is
  right. No drill figure on any page used — notDrawn is right everywhere.
- DBB Minileitfaden 2022 — PDF pages 97, 105, 108 (contents 95, 103, 106). Right pages, right titles.
Nothing could not be opened.

## Problems by kind
- **Chinese that changes the meaning (1):** Closeouts — howItRunsZh, stepsZh[1], pointsZh[1] said 正对进攻人
  ("square to the attacker") or level with the top foot; the book straddles the attacker's TOP FOOT
  ("straddling or even with the top foot", points: "body splitting or even top foot of offensive player").
  Fixed to 身体正对进攻人的上方脚 (the glossary's straddle entry). checkNote shortened so the apply script's
  900-character cap keeps the checker line.
- **Loose wording a coach can misread (1):** Three on two with a trailer — "two defenders from the other team"
  kept as printed. The book makes it certain: the three defenders go on offence and need defending, and the
  three attackers leave for the back of their line, so the two who touch half court and form the new tandem
  come from the ATTACKERS' team. Fixed in howItRuns, steps[4] and their Chinese.
- **Tagged item:** One-on-One Tag Game — only the checkNote differs from HEAD (a sentence on the second
  edition p.97–98). Same text there; tags (teamDefence.1/.2, technical, U8+U10) right. Pre-existing nit: its
  `source` field still says p.75–77 (sourcePage says p.75–76).
- **Text vs source:** every other step, point and variation is in the source with the same meaning. Checked
  specially: the on-ball stance and its points printed once for all four Skill 1 drills and carried on each
  (leaving "finish with hand up, shot, box out" off the zigzag item is fine); the cone drill's "his cone" →
  "the other cone"; deny's "top foot of the defender is higher"; help side's two ball-position rules; the
  rotation's over and down at 2 v 2 / 3 v 3 / 4 v 4; backdoor's garbled "preference is for the defensive
  player changing positioning too much" read sensibly; bumping's progression in the book's order.
- **Skills, not drills:** Closeouts and Defending the backdoor cut are skill descriptions (the book says to
  build breakdown drills or live play). Accepted on the batch's precedent (footwork checker), but teamDefence.5
  holds no real closeout DRILL — see slots.
- **Duplicates:** none. Checked all items/*.json and the other batch-17 folders by name and by what they do:
  Jr. NBA Zig Zag Defensive Slides – with Dribbler (U14), the Jr. NBA closeout drills (U12–U16), 3 on 3 Deny,
  3-Second Deny 1 on 1, Deny Layup Drill, 3 on 2 Trailer Game (U14, one basket, two defenders kept per team),
  BASPO Game on One Basket (U12), the rebounding group's Continuous game, three teams (Kontinuum 2-2-2, p.105 —
  a different page and game). Series "On-ball defence" is new and does not clash.
- **Series:** On-ball defence = the four drills of Foundational Skill 1, in the book's order. One skill; the
  order (full-court zigzag, alley, one on one with 1–2 dribbles, cone drill) also climbs from constrained to
  game-like. Right.
- **Guide fields:** rungs, role, status draft, no dose on every item; suits U10 for Foundational / DBB work,
  U10+U12 only for the three Advanced items. Right.

## The flagged readings
- **"denn Ball"** (end zone game): a typo for "den Ball" — the accusative object of "bringen"; "denn" makes no
  sense there. Right.
- **"the second team"** (Transition-Kontinuum): the defending team's partner on its own side, waiting behind
  that end line. The cycle is attack — defend — out, and the notes say the teams on one side play together.
  Right; the base game is the overload, equal numbers the harder version, as written.
- **3 on 2 with trailer:** see the fix above. The trailer is the third defender who touches the centre circle.
- **"Top foot":** the book uses it for BOTH players and never defines it. The defender's top foot (Introductory
  p.98 "same hand down as the top foot"; Foundational p.187 "the top foot of the defender is higher or above
  the offensive player's foot"; Advanced p.282 "drop his top foot") is the forward / higher foot — the one
  toward half court. The attacker's top foot (Advanced closeouts p.219, bumping p.241, post denial p.242
  "straddle the offensive player's top foot") is likewise the attacker's higher foot. The glossary's existing
  entry "the defender's foot closest to the rim, set ahead" is not what the book says: "closest to the RIM
  LINE" is the book's definition of the INSIDE foot (p.186), and the Advanced 360-degree page's "foot closest
  to the rim ahead" is a stance instruction, not a definition of top foot. Suggest: "top foot — the higher
  foot, nearer half court (the defender's, or the attacker's in closeouts and post denial); the book does not
  define it". The closeout item's English (attacker's top foot) is right.

## Glossary (this writer's 25 entries)
- **straddle → 正对（进攻人的上方脚）**: acceptable only with the foot named (the item's Chinese dropped it — fixed).
- **cone catcher**: this writer added 标志桶接球器; the rebounding writer's entry for the same DBB material list
  says 锥形接球筐 (and 竖起的大软垫 vs this item's 竖起来的软垫). Two renderings for one thing — pick one.
- **trailer → 回防人**: fine for this drill, but "trailer" usually means an OFFENSIVE late player; the entry's
  scope note says so — keep it.
- **bottom foot → 下方脚 (defender's foot nearer the baseline)**: consistent with the book's use.
- The rest (篮筐线, 传球连线 — rightly kept apart from the library's 球线 —, “球-我-人”三角, 前后站位, 阻绝 family,
  开身, 甩头换侧, 得分区, 中立传球人, 以多打少) are honest about being unconfirmed; none contradicts an official
  source. JSON valid.

## Renders
None: no entry has a diagram, and no cited page has a drill figure.

## slots.json
- Every key exists (in a proposal or items/*.json; Team gate dribble is in items/games.json, already tagged
  teamDefence.1/.2 as game).
- **teamDefence.1** (guarding one player, the tag game and full-court V-cut drill, Introductory): the tag game,
  with the V-cut drill as its variation (the book prints it as the same skill's "extend the drills to full
  court"). Game Team gate dribble = Team-Tordribbeln. **Right.**
- **teamDefence.3** (on-ball defence to the sideline or baseline, denying the pass, Foundational): Skill 1's
  four drills in the book's order, then Skill 2 deny. Covers both halves and climbs sensibly. Game Ball into the
  end zone = Bring den Ball in die Endzone. **Right.** Five items is a lot for one slot — Luther's call whether a
  session takes them one level at a time.
- **teamDefence.4** (help side, rotation, getting back in transition, Foundational): Skills 3, 4, 6 — the
  natural order (help position before rotating, half court before transition). Skill 5 (off-ball screens)
  rightly left out (not in the rung map). Game Transition game, four teams = Transition-Kontinuum. **Right.**
- **teamDefence.5** (closeouts, taking away the middle, backdoor cut, bumping cutters, Advanced): the writer's
  reading is right — the Advanced Team Defensive Concepts (p.278–291: ball screens, post, perimeter, run and
  jump, traps, zones, time and score, presses, inbounds, transition) contain none of these; all four are in
  the Advanced Defensive Principles (on-ball p.218–221, off-ball p.238–243), and "Advanced" in the rung map
  covers both. Order closeouts → backdoor → bumping is right (bumping uses flip-the-head). Game One-basket
  game, 3 v 3 = Spiele auf einen Korb without the neutral passer. **Right**, with two notes for Luther:
  - "Taking away the middle" could also be read as Skill 2's own heading "TAKING AWAY MIDDLE PENETRATION"
    (p.220): taking a charge from the top-foot closeout. The writer took the top-foot closeout itself, whose
    stated purpose is "not allowing middle penetration" and which already includes the step back toward half
    court and taking the attacker on the chest. Defensible; taking charges at U10 is Luther's call.
  - The slot holds no real closeout drill: the Advanced skill points back to "closeout technique from the
    previous level" (Foundational p.126–127, Four-Across and Three-Point-Line Closeouts). Adding those needs the
    rung map to cite Foundational for teamDefence.5 — same ruling as footwork.5.
  - The ladder's stage 5 also lists post denial and post/perimeter defence; the slot's text does not, so
    nothing is missing from the slot as written.
