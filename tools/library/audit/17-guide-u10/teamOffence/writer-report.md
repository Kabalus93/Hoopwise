# Batch 17 — team-offence group (writer)

2 Dec 2026. Slots teamOffence.2, .3, .4 and .5 of the U10 rung map (teamOffence.1 was filled in batch 16).
Outputs:
- `teamPlay/proposal.json`: 9 new items.
- `games/proposal.json`: 3 new games.
- `slots.json`.

Nothing was drawn and there are no doses. All new items are verification verified, zhReviewed false, status
draft, age U10. The three Advanced items suit U10 and U12; every other item suits U10 only (no U12 on a DBB
game). No existing item was changed, so none is in a proposal. Two existing items are reused unchanged
(teamOffence.2), and one existing game (teamOffence.3).

## Sources opened
- **USA Basketball Youth Development Guidebook, Second Edition** (`text/usab-ltad/`).
  - PDF pages rendered into `img/usab-ltad/`: 52, 53, 99–103, 148–150. I looked at 100, 101, 102, 149 and 150.
  - The page rule (PDF n = printed 2n−4 / 2n−3) holds on every footer.
  - Introductory Team Offensive Concepts: p.99–103.
  - Foundational Team Offensive Concepts: p.195–203.
  - Advanced Team Offensive Concepts: p.292–297 (Skills 1–3), with Skills 4–11 read to p.305.
  - Also read for the overlaps: Foundational Team Defensive Concepts Skill 6, p.192–194.
  - None of these pages has a drill figure; they hold text, boxes and photographs.
- **USA Basketball Youth Coaching Guide Part 2** (`text/usab-guide-2/`): p.79 has the same inbounding text.
- **DBB Minileitfaden 2022** (`text/dbb-mini2022/`; PDF 100 and 106 rendered, 100 looked at).
  - Contents p.98 = PDF 100 (8.3 Das Minispiel).
  - Contents p.103 = PDF 105 (Spiele auf einen Korb).
  - Contents p.104 = PDF 106 (2-2(+2) oder 3-3(+2)).
  - The contents pages (PDF 6–7) confirm all three.
- **DBB Miniregeln 2024**: opened for the meaning of "Zone". It says only "außerhalb der Zone" for the
  three-point shot, so the meaning is not settled there (see the open questions).
- **中国篮球协会 篮球规则 2020**: Art. 12, for 跳球.
- Checked for duplicates: all `items/*.json`, and the passing, team-defence and rebounding proposals.

## Per slot

### teamOffence.2: "Inbounding, spacing to markers, running lanes." (USAB Introductory)
- **Technical**, in the book's order (Skills 3, 4, 5). This is also the rung map's order.
  1. NEW **Inbounding the basketball**: Skill 3, p.101 (Part 2 p.79).
     - A skill description without a set-up.
     - Its steps are the book's four bullets: pass only to a player coming to the ball; two players to the ball
       and two away; exchange places; a cue to start ("slap the ball or shout go").
  2. Reused, unchanged and NOT in the proposal: **Spacing** (U8, p.102 in the 2nd ed.; the item cites Part 2
     p.80). Already tagged teamOffence.2 in batch 16. Re-read against the second edition: same text.
  3. Reused, unchanged: **Transition from Defense to Offense** (U8, p.102–103 in the 2nd ed.; Part 2
     p.80–81). Already tagged. Re-read: same text, with all six progressions and five points.
- **Game.** NEW **One-basket game with a neutral passer, 3 v 3 + 1** (DBB p.103).
  - Written in the 3-3+1 form only. The page's 2-2+1 is not written.
  - Left out: the harder version "2-2 oder 3-3 auf einen Korb", without the passer. It is the team-defence
    group's "One-basket game, 3 v 3", and that item says the passer form is left to this group.
  - Written: the three other harder versions as variations, and the three methodical hints and the material.
    These rules overlap with the defence item's, since both come from the same page.
- **Not written:** nothing else at this level is named.

### teamOffence.3: "Using a numbers advantage in transition, lane responsibilities." (USAB Foundational)
- **Technical**:
  1. NEW **Lane responsibilities in transition**: Skill 2, p.197–198.
     - The book's unopposed lane drill: two lines (rebound off the backboard, call "outlet", overhead pass,
       lay-up), then three, four and five lines, the fifth running the rim line.
  2. NEW **Advantage opportunities in transition**: Skill 1, p.195–196.
     - The lane-filling and decision rules: outlet or dribble; centre the ball; the middle player passes ahead
       and fills the elbow; as many passes as there are defenders.
     - The book's two half-court drills: 2 on 1 against one defender in the lane, then three lines against a
       tandem.

  **Order.** I put Skill 2 first, because it is unopposed and drills the lane filling that Skill 1's 2 on 1 /
  3 on 2 relies on. The book prints Skill 1 first. If Luther wants the book's order, swap them.
- **Overlap, flagged.** The passing group's series "Two on one" and "Three on two" (passing.4, Passing Skill 4,
  p.147–150) are close relatives of Skill 1's two half-court drills. Skill 1 is the team-offence chapter's own
  write-up: the elbow fill, the tandem's rotation, the pass rule and the post runners. So I wrote it as an item
  and did not tag the passing items. If the checker counts it a duplicate, the alternative is to tag "Half-court
  two-on-one" and "Half-court three-on-two" with teamOffence.3 and drop this item. Skill 1's lane rules would
  then be lost.
- **Game.** The existing **Continuous game, three teams** (DBB p.105, Kontinuum), whose rungs already hold
  teamOffence.3. Referenced, not written. The rebounding checker asked for exactly this.

### teamOffence.4: "Half-court spacing with basket cuts, moving without the ball (the cutthroat drill), motion taught from 3 on 3." (USAB Foundational)
- **Technical**, in the book's order:
  1. NEW **Half-court spacing with basket cuts**: Skill 3, p.198–199.
     - Top and both wings; pass, basket cut, direct cut to the free-throw line, replace.
     - Then five players.
     - One five-player bullet is loosely printed and is read as the wing filling the top. checkNote says so.
  2. NEW **Cutthroat**: Skill 4, p.199–201, block compete.
     - Teams of four; the coach is the only referee.
     - The three offensive rules: square up on every catch, move after a pass, point to the passer and say thank
       you.
     - A team that scores stays on; the new team defends.
     - The boxed added rules are the variation. The squaring-up violation is a point.
     - Left out: the book's two screening versions of Cutthroat (screen after every pass; start with down
       screens). They belong to Skill 5, off-ball screening, which the rung map does not name.
  3. NEW **Motion concepts**: Skill 6, p.202–203. A skill description with no drill set-up.
     - The sets, balance at 12–15 ft, the open middle, and filling the open spot after a cut.
     - "Motion concepts are easier taught from a three on three situation" is one of its points. That is all the
       book says about 3 on 3 here; it gives no 3 on 3 drill.
- **Game.** NEW **Two baskets with sideline passers, 3 v 3 (+2)** (DBB p.104).
  - Written in the 3-3(+2) form only; 2-2(+2) is not written.
  - The page says "a further team" are the passers. The title's (+2) is kept as printed.
  - Foul hints are taken from the page it refers to (p.103).
- **Not written:** Skill 5 (p.201–202, printed under the heading "On-ball screening" but about off-ball
  screens). It is not named.

### teamOffence.5: "Primary and secondary transition, reading advantage and disadvantage, half-court spacing and motion." (USAB Advanced; suits U10 + U12)
- **Technical**, in the book's order:
  1. NEW **Primary and secondary transition**: Skill 1, p.292–294 (p.293 is a photograph).
     - A skill description: five on zero to five on five, the lanes, the trailer, the post on the rim line, and
       the list of finishes.
     - The trailer sentence is loose in print and was written with "or".
  2. NEW **Continuous three on two: advantage or disadvantage**: Skill 2, p.294–296, the "Continuous
     Three-on-Two Drill".
  3. NEW **Half-court spacing and motion with screens**: Skill 3, p.296–297.
     - No set pattern: screen the passer's defender, screen the nearest teammate, run to screen and walk to set it.
     - The passer's, screener's and receiver's options.
     - Breakdown drills: 2 on 0, then 2 on 2, then 3 on 3.
- **Overlap, flagged (please decide).** The continuous three on two has the same organisation as the team-defence
  group's "Three on two with a trailer" (Foundational Defensive Transition, p.192–193, teamDefence.4): sideline
  lines, a third defender touching the circle, two players from the other side going back to defend. I kept it as
  its own item because the book prints it as a separate drill at another level, with an offensive purpose:
  - an attack that has not scored plays the 3 on 3 out with screens and cuts;
  - the drill is scored;
  - there is no inbound after a make;
  - all its points of emphasis are about offence.

  If one item is preferred, drop mine and add teamOffence.5 (and U12) to the defence item.
- **Game.** NEW **Mini game 4 v 4** (DBB p.98, section 8.3 "Das Minispiel").
  - The section is prose, not a game card. Its instructions are the steps, its reasons the points, and its six
    training versions the variations.
  - **A conflict to note:** the DBB page bans screens and hand-offs in mini games, while technical item 3 teaches
    screening at this (Advanced) level.
- **Not written:** Advanced Skills 4–11 (sets by personnel, zone concepts, free throws, press break, inbounds from
  under the basket and the sideline, jump balls, time and score, team rebounding). They are not named.

## Reuse and duplicates (searched all items/*.json by name and by what each drill does, and the other groups' proposals)
- **Reused as is:** Spacing; Transition from Defense to Offense; Continuous game, three teams.
- **Close relatives NOT tagged:**
  - The passing 2-on-1 / 3-on-2 series. See teamOffence.3.
  - The defence group's "Three on two with a trailer". See teamOffence.5.
  - The Jr. NBA items "2-on-1 Fast Break Game", "3 On 2 Advantage", "Full Court Transition Outnumbered Game",
    "3-Line Layups Add Variations", "5 on 0 Fast Break" (U14), "3 on 3 Kings Court" (U14), "3 on 2 Trailer Game"
    (U14) and "Balance the Floor Drill" (U14).
  - The FIBA / BASPO 4 on 4 and one-basket games.

  Each comes from another source with another set-up.
- **Nothing in the library or any proposal covers:** inbounding, Cutthroat, motion concepts, 3-3+1 with the
  neutral passer, 3-3(+2) or the DBB Minispiel.

## Diagrams
- None drawn. No cited USA Basketball page has a figure.
- The texts do not fix every position. Half-court spacing places players at "the top of the key" and "the wing at
  the free-throw line extended", which are not fixed points. The DBB pages show photographs, and their games are
  free play.
- Nothing was rendered, and tools/library/items/ was never touched (`git diff --stat tools/library/items/` is
  clean).
- **Validation.**
  - Both proposals were merged in memory into gen.py's load(), and `gen.validate` returned no errors (648 items).
  - Every key in slots.json exists in items/ or in my proposals.
  - EN/ZH line counts match on every list.
  - The Chinese uses no 他 / 她 for a player.

## Series
- None proposed. The items of each slot are different skills, not levels of one skill.
- The Introductory items keep the existing "Floor and spots" series, which is unchanged.

## Glossary
- 20 entries added. I re-read the file just before writing, kept everything in it, and kept the 1-space indent and
  the original ending.
- The entries: basket cut, direct cut, inbounder, outlet player (接应人, kept apart from outlet = 出球点),
  Cutthroat, primary / secondary break, motion offence, advantage / disadvantage, five on zero, fill the lanes,
  trailer (offensive, not the defensive 回防人), bank shot, re-screen, flare, the point, the sideline / end-line
  passers, Mini game, experience before result, and the two DBB game names.
- 跳球 is confirmed in the CBA rules 2020, Art. 12. The rest are built and marked unconfirmed.

## Questions for Luther
1. teamOffence.3: should the order be Lane responsibilities then Advantage opportunities (my order, unopposed
   first), or the book's order?
2. teamOffence.3: keep "Advantage opportunities in transition" as its own item, or tag the passing group's half-court
   2-on-1 / 3-on-2 instead?
3. teamOffence.5: keep "Continuous three on two" as its own item, or use the defence group's "Three on two with a
   trailer" for both rungs?
4. teamOffence.5: the slot's game (DBB 4 v 4) bans screens and hand-offs, while its third technical item teaches
   screening. Is that fine for U10?
5. "Zone" in the DBB 4 v 4 scoring (three points from outside the zone) is read as the restricted area (限制区), as
   German basketball uses the word. Please confirm.
6. Cutthroat's Chinese keeps the English name ("Cutthroat得分留场赛") rather than a literal 割喉. Is that OK?
