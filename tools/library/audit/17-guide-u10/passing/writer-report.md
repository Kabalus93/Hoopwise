# Batch 17 — passing group (writer)

2 Dec 2026. Slots passing.2, .3, .4, .5 of the U10 rung map. Outputs: `passing/proposal.json` (27 new
technical items), `games/proposal.json` (4 new games), `slots.json`. One existing item reused (already tagged,
not in the proposal). Nothing drawn. No doses. All new items: age U10, status draft, verification verified,
zhReviewed false. `gen.py --check` passes on a scratch copy of tools/library with both proposals merged in
(592 items); tools/library/items/ was never touched.

## Sources opened
- USA Basketball Youth Development Guidebook, Second Edition (`build/library-sources/pdf/usab-ltad/ltad.pdf`,
  text `text/usab-ltad/`): PDF pages 39–43 (printed 74–83, Introductory Passing and Receiving), 71–79
  (printed 139–153, Foundational), 116–118 (printed 229–233, Advanced). Page rule checked against the footers
  (PDF n = printed 2n−4 / 2n−3). Rendered PDF 39–43, 71–78, 116–118 (`build/library-sources/img/usab-ltad/`):
  text and photographs only, no figure on any passing page. Full Court Passing Layups (p.144) says players are
  aligned "as depicted in the diagram" — no diagram is printed.
- DBB Minileitfaden 2022 (`build/library-sources/pdf/dbb-mini2022/`): PDF pages 47, 49–56, 86, 93 (contents
  45, 47–54, 84, 91), text and rendered pages 50, 53, 55, 56, 86, 93 — photographs only.

## Per slot
### passing.2 — "Bounce and chest pass to a teammate, catching on a jump stop with a 'W' hand target" (USAB Introductory; DBB p.45)
- REUSED (already tagged passing.1 + passing.2 in batch 16, not in this proposal): Basic passes: against the
  wall, then in two lines (U8, DBB p.45). First on the ladder.
- NEW series "Passing to a teammate" (传球给队友, warmup), the book's order, p.77–83: 1 Two-hand bounce pass to
  a teammate (Skill 2 D1) · 2 One-hand bounce pass to a teammate (Skill 2 D2) · 3 Two-hand chest pass to a
  teammate (Skill 3 D1) · 4 One-hand chest pass to a teammate (Skill 3 D2) · 5 Catching a teammate's bounce
  and chest passes (Receiving Skill 3 — the "W" target, jump stop; written from bullets, no numbered drill).
  Kept apart from "Passing and catching: first steps" (U8, levels 1–4): continuing it would make a nine-level
  series and needed its existing items re-tagged; the new series starts where that one's summary ends ("then a
  partner").
- Game: NEW Number passing (Zahlenpassen, contents p.54 / PDF 56), smallGames; the page's tag version is the
  first variation.

### passing.3 — "Wrap-around bounce pass, overhead pass, pass fake, stepping to meet the pass, the imperfect-pass drill" (USAB Foundational)
- NEW series "Stationary passing: new passes" (原地传球：新传球方式, warmup) = Foundational Skill 1 Drills 1–4:
  Wrap-around bounce pass: the hand motion (p.139–140) · Wrap-around bounce pass: the footwork (p.140–141) ·
  Overhead pass (p.141–142) · Fake pass with three players (p.142–143).
- NEW Imperfect pass: block, grab, chin (p.152–153), no series.
- NOT written: "stepping to meet the pass" — the book's Concept: Meeting a Pass (p.151–152) is taught inside
  other drills ("a separate drill can be created"), no drill given. Its first stage is a variation of Catching
  a teammate's passes (passing.2).
- Game: NEW Tiger ball (Tigerball (mit Werfen), contents p.53 / PDF 55), smallGames, both exercises (shooting
  version as step 4).

### passing.4 — "Four-corner passing, full-court passing lay-ups, side-centre-side, three-player weave, 2 on 1, 3 on 2" (USAB Foundational; DBB p.48, p.51)
- NEW Passing and catching on the move (DBB p.48 / PDF 50; the page's five exercises as steps).
- NEW Pass into the run behind an obstacle (DBB p.51 / PDF 53).
- NEW Four-corner passing (Skill 2 D1, p.143–144), Full-court passing lay-ups (Skill 2 D2, p.144),
  Side-centre-side passing (Skill 3 D1, p.145–146), Three-player weave (Skill 3 D2, p.146).
- NEW series "Two on one" (2打1, skills, compete): Half-court two-on-one (D2 with D1's rules, p.147–148) ·
  Full-court two-on-one (D3, p.148) · Full-court two-on-one blitz (D4, p.148–149).
- NEW series "Three on two" (3打2, skills, compete): Half-court three-on-two (D6 with D5's rules,
  p.149–150) · Full-court three-on-two blitz (D7, p.150).
- Not written: Five Player Weave (D3, not named by the rung map).
- Game: NEW Give-and-go game (Doppelpass, contents p.84 / PDF 86), block game (two teams of 3–5).

### passing.5 — "Above-shoulder passing, entry passes off the dribble and away from the defence, pivoting to open a passing lane" (USAB Advanced) — all suit U10 + U12
- NEW series "Two-ball partner passing" (双球对传, warmup): Two-ball partner passing: one-hand chest and bounce
  (Skill 1 D1 + "Alternate", p.229) · Above-shoulder passing with two balls (p.230).
- NEW Passing off the dribble (Skill 2, p.230–231), Perimeter entry pass (p.231–232), Post entry pass
  (p.232–233), Front pivot to open a passing lane (Skill 3, p.233).
- Game: NEW Through the middle (Durch die Mitte, contents p.91 / PDF 93), smallGames.

## Readings to check
- Perimeter entry, post entry and the front pivot are described in the book as skills, not drills with a
  set-up (footwork's writer did the same with "Changing direction and speed"). The two entry items borrow the
  placement sentences of "Passing Away from the Defense" (p.231), which names both entries; that paragraph has
  no item of its own. The perimeter item's variation is that paragraph's own suggestion (entry passing against
  live defence, 5 on 0). If the checker wants drills only, these three are the ones to drop.
- Two-on-one / three-on-two: Drills 2 and 6 say only "execute a two-on-one (three-on-two) situation"; the
  rules of Drills 1 and 5 are written into their steps. In both blitzes the book says "two players" fill the
  lanes after the outlet (2 on 1) and "the two defensive players will outlet and progress" (3 on 2) without
  saying who the extra attacker is — kept as printed.
- Points of emphasis printed once for several drills: Skill 1 Foundational wrap-around (after D2 — kept on D2
  only), Skill 4 two-on-one (after D4 — on all three), three-on-two (after D7 — on both), Skill 3 weave (after
  D3, same as D1's list — on the three-player weave), Advanced Skill 1 (after above-shoulder — on both).
- Advanced Skill 1 Drill 1 is printed "Hand Chest and Bounce Pass"; its text is a right-hand pass (one hand).
- "Encourage players to use both hands to pass" (one-hand bounce / chest) is read as practising with each hand.
- Number passing: the last harder version ("on a called number the other team's player tries to steal the ball
  or must score") is translated as printed.
- Give-and-go game: the page does not say how the other team gets the ball after it is put down.
- Through the middle: "Bälle, die die mittlere Mannschaft abfängt, kommen in die andere Bank" rendered
  literally — intercepted balls go into the other (upturned) bench.
- Pass into the run: its methodical notes (leads to "Sprinter abwerfen", 6–8 children, splitting two groups)
  are kept as points.
- Tiger ball, perimeter / post entry: none scored, so routine / smallGames; the two-on-one and three-on-two
  drills are filed compete (live play against defenders), as the library's Jr. NBA advantage drills are.

## Reuse (searched all items/*.json by name and by what the drill does)
Only Basic passes (above) is the same drill. Close relatives NOT tagged because they are other sources'
drills: Weaves (Mini p.27) and Pairs passing up the court (Mini p.27); Jr. NBA Pass Fake Breakdown Drill,
2-on-1 Fast Break Game, 3 On 2 Advantage, Full Court Transition Outnumbered Game (U10); 2 Ball Square Passing
and Star Passing (Mini p.26); games Defender in the middle (U7, Mini p.16) and Keep Away Game (U8) beside Tiger
ball; Give & Go Drill (U8, Jr. NBA) beside the Give-and-go game.

## Not done
- No diagrams: no figure on any page used, and no set-up whose every position the text fixes (the four
  corners and the three lines are left to the coach; the full-court lay-up alignment is in an unprinted
  diagram; the DBB obstacle's side and the runner's path are not fixed). Nothing rendered, so
  tools/library/items/ was not touched.
- No doses.
- Chinese unreviewed (zhReviewed false); 27 glossary entries added, all marked built / unconfirmed except
  where an existing glossary term or Mini CN page is named.

## Questions for Luther
- passing.4 is long (11 items) and passing.2 has six. Use the series' levels one at a time instead?
- Keep the three skill-only items in passing.5 (perimeter entry, post entry, front pivot), or leave the slot
  with the three drills?
- The five-player weave and "Catch as a Threat" (p.151) are in the book but not in the rung map — add them?
