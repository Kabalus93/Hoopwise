# Batch 17 — group `teamDefence` (writer)

2 Dec 2026. Slots teamDefence.1/2, .3, .4, .5 of the U10 rung map. Outputs: `defence/proposal.json` (11 new
items + 1 existing item re-checked, already tagged), `games/proposal.json` (3 new games), `slots.json`.
Nothing drawn. No doses. All new items: age U10, status draft, verification verified, zhReviewed false.
`gen.py --check` passes on a scratch copy of tools/library with both proposals merged in (628 items, every
slots.json key resolves); tools/library/items/ was never touched.

## Sources opened
- USA Basketball Youth Development Guidebook, Second Edition (`build/library-sources/pdf/usab-ltad/ltad.pdf`):
  text and rendered pages for PDF 50–51 (printed 96–99, Introductory Team Defensive Concepts), 94–98 (printed
  184–193, Foundational Team Defensive Concepts), 111–112 (printed 218–221, Advanced on-ball Defensive
  Principles), 121–123 (printed 238–243, Advanced off-ball Defensive Principles); text of 141–147 (printed
  278–291, Advanced Team Defensive Concepts) and 65 (printed 126–127, Foundational closeouts). Page split
  checked on the images: the text extract gives the LEFT page, its folio, then the right page (PDF 94: p.184 is a
  photograph, Skill 1 is on p.185). No figure on any of these pages — text and photographs only.
- DBB Minileitfaden 2022: PDF pages 97, 105, 108 (contents 95, 103, 106; the pages' own folios read 97, 105,
  108), text and rendered pages — photographs only. Page 107 (contents 105) read for the notes 108 points to.

## Per slot
### teamDefence.1 / .2 — "Guarding one player, with its one-on-one tag game and full-court V-cut drill" (USAB Introductory)
- RE-CHECKED, already tagged (batch 16): One-on-One Tag Game (U8 defence). It cites the Part 2 extract
  p.75–76; the second edition p.97–98 has the same text, points and the full-court V-cut extension. Text
  unchanged; only a sentence added to checkNote. The V-cut drill is the book's "extend the drills to full court"
  for the same skill, so it stays the item's variation (one source drill, not split).
- Game: Team gate dribble (written by the footwork group) — referenced, not rewritten.

### teamDefence.3 — "On-ball defence to the sideline or baseline, denying the pass" (USAB Foundational)
- NEW series "On-ball defence" (持球防守, skills), Foundational Team Defensive Concepts Skill 1, p.185–186, its
  four drills in the book's order: 1 Full-court defence against a zigzag dribbler (routine) · 2 Alley drill ·
  3 One on one with one or two dribbles · 4 Cone drill: sprint around and defend the dribbler (compete). The
  skill's stance description and its points of emphasis are printed once for all four; each item carries
  them (the zigzag item leaves out "finish with hand up, shot, box out" — no shot in it).
- NEW Deny the ball on the wing (Skill 2, p.186–187): the drill as steps, its 2 v 2 / 3 v 3 as variations, the
  deny position and the points of emphasis as points.
- Game: NEW Ball into the end zone (contents p.95 / PDF 97, "Bring den Ball in die Endzone"), smallGames.

### teamDefence.4 — "Help side, rotation, getting back in transition" (USAB Foundational)
- NEW Help side defence (Skill 3, p.188–189), routine; three progressions as variations.
- NEW Rotation defence: over and down (Skill 4, p.190–191), routine; 3 v 3 and 4 v 4 as variations.
- NEW Three on two with a trailer (Skill 6's drill, p.192–193), compete; the skill's bullets as points.
- Not written: Skill 5, defending off-ball screens (p.191–192) — not named by the rung map.
- Game: NEW Transition game, four teams (contents p.106 / PDF 108, "Transition-Kontinuum 2-2-2-2 oder
  3-3-3-3"), game.

### teamDefence.5 — "Closeouts, taking away the middle, defending the backdoor cut, bumping cutters" (USAB Advanced) — suits U10 + U12
- The Advanced TEAM Defensive Concepts (p.278–291: ball screens, post, perimeter, run and jump, traps, zones,
  time and score, presses, inbounds, transition) name none of these. They are in the Advanced Defensive
  Principles sections:
- NEW Closeouts: top foot, short and long (Ball Handling & Dribbling — Defensive Principles Skill 1,
  p.219–220): "taking away the middle" is the top-foot closeout (force baseline, no middle penetration).
- NEW Defending the backdoor cut: open up or flip the head (Passing and Receiving — Defensive Principles
  Skill 1, p.238–239).
- NEW Bumping cutters from denial (Skill 3, p.240–242): first stage as steps, the later stages as variations.
- Not written: the Foundational closeout drills the Advanced skill builds on ("closeout technique from previous
  level" — Four-Across and Three-Point-Line Closeouts, p.126–127; the rung map cites Advanced only); Advanced
  Skill 2 (taking a charge on middle penetration, p.220–221); Perimeter Steal and Post Denial (p.240, 242–244).
- Game: NEW One-basket game, 3 v 3 (contents p.103 / PDF 105, "Spiele auf einen Korb") — ONLY the page's
  harder version "3-3 auf einen Korb", without the neutral passer; its checkNote says so. The base game
  2-2+1 / 3-3+1 (neutral passer) is left for the team-offence group.

## Readings to check
- Skill descriptions, not drills: the closeout and backdoor items have no drill set-up in the book (it says
  to build breakdown drills or live play from a wing or baseline position); their steps are the book's
  description in order. Bumping cutters does give a progression. Like the footwork and passing groups' skill
  items, they are acceptable only if skills-as-items are; if the checker wants drills only, these two go.
- "Top foot": in the closeout skill it is the ATTACKER's top foot, and "bottom foot" the defender's foot that
  would open a drive along the baseline. The book defines neither. The glossary's existing "top foot" entry
  (defined there as the defender's foot closest to the rim) was flagged by the footwork checker; I used its
  上方脚 literally and did not edit the entry.
- Foundational on-ball: "inside foot up … closest to the rim line … forces sideline/baseline" kept as printed.
- Three on two with a trailer: printed loosely ("The offensive tries…", who the other team's two defenders
  join); kept as printed. Not the Jr. NBA "3 on 2 Trailer Game" (U14): different structure.
- Cone drill: the book stops when the defender is in position; "finish every one-on-one drill with hand up,
  shot, box out" is its point of emphasis. Distances in feet are kept, metres added in the Chinese.
- Help side: the book's "ball line" (path of a pass across the floor) differs from the library's "line of the
  ball" (球线), so the Chinese says 传球连线.
- Ball into the end zone: "denn Ball" read as "den Ball" (typo).
- Transition game: "the second team behind the end line" read as the other team of the same side (its notes:
  the teams on one side play together). The base game is the overload version; equal numbers are a harder
  version. It points to two other pages for fouls and travelling — cited, not copied.
- One-basket 3 v 3: the dispute rule "coach or neutral passer decides" becomes "the coach steps in" (no
  passer in this form); the note on who the passer can be is left out.

## Reuse (searched all items/*.json by name and by what the drill does)
Only One-on-One Tag Game is the same drill. Close relatives NOT tagged (other sources' drills): Jr. NBA Zig
Zag Defensive Slides – with Dribbler (U14), Closeout to Prevent Middle / 2-Person Closeout / Closeout 1 on 1
(U12–U14), 3 on 3 Deny (U12), 3 on 3 from Help the Helper (U14), Shell Drill 4 on 4 (U12), 3 on 2 Trailer
Game (U14); BASPO Game on One Basket (U12). The footwork group's "Defensive stance and slides" items are
footwork rungs and were not reused here.

## Not done
- No diagrams: no figure on any page used, and no set-up whose every position the text fixes ("the wing",
  "several steps in front of the half-court line", cones of unstated places). Nothing rendered.
- No doses. Chinese unreviewed; 25 glossary terms added (all built / unconfirmed, sources stated), none
  duplicating an existing key; 底线 used for the DBB Endlinie as elsewhere in the library.

## Questions for Luther
- teamDefence.3 has five items (four on-ball drills + deny). Use the series' levels one at a time?
- teamDefence.5: keep the two skill-only items (closeouts, backdoor cut), or wait for drills? Should the
  Foundational closeout drills (p.126–127) be added before the Advanced skill (the rung map would need to cite
  Foundational too)?
- Defending off-ball screens (Foundational Skill 5) is in the book but not in the rung map — add it?
