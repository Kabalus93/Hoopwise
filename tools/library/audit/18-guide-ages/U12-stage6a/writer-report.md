# Batch 18 — U12, stage 6, group a (writer): ball handling 6, footwork 6, passing 6

2 Dec 2026. Outputs: `dribbling/proposal.json` (4 new), `footwork/proposal.json` (2 new),
`passing/proposal.json` (3 new), `games/proposal.json` (1 new), `slots.json`, 17 glossary entries.
Nothing tagged (the two existing games these slots use already carry footwork.6 and passing.6).
Nothing drawn. No doses. All new items: age U12, status draft, verification verified, zhReviewed false.
USA Basketball items suit U12 + U14; the DBB relay suits U12 only.

## Sources opened
- USA Basketball Youth Development Guidebook, Second Edition (`text/usab-ltad/`): PDF 109–111 (printed
  214–219, Advanced Ball Handling Skill 3 end, Skill 4, start of Defensive Principles), PDF 113–115
  (printed 222–227, Advanced Footwork and Body Control, Skills 1–2, then Defensive Principles), PDF 119–121
  (printed 234–239, Advanced Passing Skill 4 end, Skill 5, Receiving Skills 1–2). Page rule checked on the
  footers. Rendered PDF 110, 111, 114, 115, 119, 120, 121 (`img/usab-ltad/`): text and photographs only,
  no figures. PDF 30 (printed 56–57) for the level's ages: the Advanced Level is the Training to Train
  stage, "Approximate Age: 12-15 years old" (printed p.57) — the reason the USA Basketball items suit U14 too.
- DBB Minileitfaden 2022 (`text/dbb-mini2022/page-042.txt`, contents p.40): "Dribbling in der Gruppe -
  gegeneinander" — exercises Staffeldribbel, Dribbelkönig, Dribbelfußball; harder versions; method hints.

## Per slot
### ballHandling.6 — two-ball dribbling on the move, then into a pass to a stationary target (p.216–218)
New, series **Two-ball dribbling on the move** (行进间双球运球, skills), the book's order:
1. Two-ball speed dribble, baseline to baseline — Skill 4, Speed Dribble, p.216 (together, then alternating;
   the book's "forward, backward, jump stops, pivots… be creative" as a variation).
2. Two-ball crossover, zigzag — Crossover, p.216–217.
3. Two-ball behind the back and between the legs, zigzag — p.217. One paragraph and one list of points in the
   book for both skills, so one item (not split).
4. Two-ball dribbling into a pass to a stationary target — p.217–218 (variation: various moves before the pass,
   both hands).
Game: NEW **Dribble relay with two balls** (games, smallGames, kind game) — DBB p.40 exercise 1
(Staffeldribbel) with the page's harder version "Mit zwei Bällen arbeiten" as step 4, and the page's relay
hints (handicap for winners, cheer each other on, mix the groups) as points.
Reuse check: no relay item in the library is this game. The U10 **Dribble king** (same DBB page, exercise 2)
already carries the two-ball harder version as a variation and left the relay out; it is not touched. The
library's other relays (Mini Dribble races, Relay Race with Pins, Over/Under Relay, Relay past standing
opponents, Parallel Relay Race, Dribble Slalom Relay Races) are other sources with one ball. The Jr. NBA
two-ball items (2-Ball Jab, 2 Ball Alternate & React, Catch a Second Ball, 2 Ball Resistance, U14/U16) are
stationary or other drills; Starter "Dribble & Pass to Target Drill" is one ball. None duplicated.
What the source lacks: the relay page gives no distance, course or hand-over rule; the "stationary target" of
item 4 is not described (coach, partner or mark?) — neither added. The game trains no pass to a target.

### footwork.6 — pivoting at game speed; cuts to change direction and speed (p.224–226)
1. NEW **Pivoting at game speed** — Advanced Footwork Skill 1, p.225–226 (the skill starts on p.225; p.224 is
   a photograph). Name from the level's overview: "more game speed action with quick change of directions".
2. NEW **Cutting to change direction and speed** — Skill 2, p.226.
Both are skill descriptions without a drill set-up (the book gives none). No series: they build on the U10
Foundational items "Front and reverse pivots" (p.135–136) and "Changing direction and speed" (p.136), which
are not part of this batch's items and were not changed.
Game: existing Jr. NBA **Pivot 1 on 1** (U12, already tagged footwork.6) — not re-tagged.

### passing.6 — passing to suit the receiver and the shooter's pass; giving up position; hand targets (p.235–238)
1. NEW **Passing to suit the receiver and the shooter's pass** — Skill 5, p.235–236 (Post vs. Guard;
   Shooters Pass). The book's one practice idea (a guard waving off a post in an outlet line and running
   the lane) is the last step, as printed. The book's 5'5" / 6'5" example is kept in feet and inches in
   English; the Chinese gives 1.65 m / 1.96 m.
2. NEW **Giving up position to gain possession** — Receiving Skill 1, p.236 (post seal, high-low; no screen).
3. NEW **Hand targets on the perimeter and in the post** — Receiving Skill 2, p.237–238.
All three are skill descriptions without a drill set-up. Skill 4 (passing against a zone, p.234–235) is not
written: zone defence is closed at U12.
Game: existing Jr. NBA **2 on 1 Post Passing Game** (U14, already tagged passing.6, suits U14 + U12).

## Readings to check
- Skill 2 (targets), point 4 is printed "Direct entry vs. reverse for seal (open hand vs. pointing)"; read as
  reversing the ball to the top for the seal, as the post paragraph describes ("Direct entry vs. reversal for
  the seal").
- "Laces up" (shooter's pass) translated 球缝朝上 — built, unconfirmed.
- The relay: the DBB harder versions are printed for the page, not per exercise; the rung map assigns the
  two-ball one to the relay. Written as step 4 ("Harder version"), so the base relay stays visible.
- Two-ball crossover: "the basketball in the left hand performs a lighter version of a crossover, almost
  leaving the basketball in the middle of the body, on the outside of the other basketball" — kept close to
  the words.

## Diagrams
None drawn. The book shows no figure for any of these items (photographs only); the drill set-ups fix no
lanes or target position. The relay page shows photographs. Nothing rendered; tools/library/items/ was never
touched (`git status` clean there). Validation: the proposals were merged in memory with gen.load() and passed
gen.validate (658 items, no errors).

## Glossary
17 entries added (re-read just before writing; existing entries kept, 1-space indent): two-ball dribbling on
the move, zigzag, pound, stationary target, keep the ball alive, game speed, shortened stride, pop out (kept
apart from the screener's pop = 外弹), laces up, give up position to gain possession, closed fist, open hand,
overplay, run the lane, handicap, ball-handling tasks, the relay's name. All marked built / unconfirmed; none
found in Mini CN.

## Questions for Luther
- The USA Basketball items are marked suits U12 + U14 on the book's age band (12–15). Keep U14?
- Five of the nine technical items (both footwork items, all three passing items) are skill descriptions with
  no drill set-up — the book has none. Acceptable, or should these slots borrow drills from another source?
- The two Advanced footwork skills build on U10's Foundational pivot and change-of-direction items: join each
  pair in a series?
- The relay is a mini-guide game for a stage 6 rung (the rung map already asks whether it looks too young).
