# U12 draft — independent review

2 Dec 2026. Reviewer: Claude, a separate session from the drafter. I read BRIEF.md, TERMS.md, FRAMEWORK.md,
U10_PROGRAMS.md, then U12_PROGRAMS.md, pathways U12-C/B/A.json, slots/U12.json and drafts/U12-reuse.json, and I
opened every new or changed source:
- USA Basketball guidebook (2nd ed.), PDF pages 110–111 (printed 216–218), 114–116 (224–228), 119–121
  (234–238), 123–124 (242–245), 125–127 (246–251), 136–139 (268–275). Page rule n → 2n−4 / 2n−3 holds on all.
- Jr. NBA All-Star plans 2 (Pivot 1 on 1), 3 and 8 (Pound Pass 1 on 1), 4 (On the Block 1 on 1), 6 (2 on 1
  Post Passing Game), 7 and 11 (Chaos Rebounding), 8 (Square Rebounding).
- DBB mini guide PDF 12 (contents p.10, the "experience not age" passage), 42 (p.40, Staffeldribbel /
  Dribbelkönig), 72 (p.70, Kastenball).
- tools/library/audit/17-guide-u10/rebounding/checker-report.md (the Chaos Rebounding rejection).
- tools/guide/ladder.json stage 5–6 entries; every key in the slot map and reuse.json against
  tools/library/items/*.json (script: all 156 distinct slot keys exist; slot keys = reuse keys, both ways).

`python3 tools/guide/gen.py --check` → `ok: 3 age(s) of slots, 9 pathways`. Passes. (Note: gen.py does NOT
stop a phase naming as a TARGET a rung whose slot has no game; that check is mine below, from selection rule 2.)

## Main changes wanted

1. **Rebounding 5: drop Chaos Rebounding; game back to `null` with the U10 gap.** (Details under the slot.)
2. **Because of 1, rebounding 5 stops being a Block 2 target** in U12 B phase 3 and U12 A phase 1, and becomes
   a Block 3 teaching point, as U10 A treats it (selection rule 2: a rung enters a phase only paired with a
   game).
3. **Ball handling 6: Pound Pass 1 on 1 fails selection rule 2** (the live 1 on 1 wins it, not two-ball
   dribbling, and the two-ball part is stationary). Replace with the mini guide's Staffeldribbel, two-ball
   version (p.40), or leave the game `null` with a gap.
4. **Shooting 6: the slot's one game serves only the post half,** but phase 2 introduces the range half — so
   every phase-2 shooting 6 session would play a post 1 on 1. Needs a decision (see the slot).
5. Small fixes: post denial pages 242–244 and no double-team caveat there; the doc's "experience, not age"
   quote should cite the mini guide p.10, not the activity list; doc figures and sentences that depend on 1–3.

## Pathways

### U12 C — ok

Entry 1, target 3 = level table. Copies U10 C phase for phase (same span 1→3, same slots), with the bend
explained in `note` exactly as U10 C does. Targets 4/4/4/2(+games again), one new rung per area, routine
carries the previous phase, phase 4 ends in Minispiel 4 v 4 with a team rung. Checks are U10 C's, observable.
Nothing closed. Justified by the mini guide itself (PDF 12, contents p.10: a ten-year-old holding a ball for
the first time is not compared with a child of three years' experience; "Das Alter ist nicht der
entscheidende Faktor"; mini basketball covers up to U12) — cite that, not the activity list (doc line 28 and
`note` say "activity list").

### U12 B — change (phase 3; note; doc)

Entry 4, target 5 = level table. Follows U10 A, which is the right model (same span 4→5). Nothing closed.
- **Phase 3:** remove the `rebounding.5` target; add `"teachingPoints": ["rebounding.5"]` to the Block 3 game
  (3 v 3 on one basket). Targets become shooting 5 part 2 and footwork 5 — two, below the template's 3–5, but
  exactly U10 A phase 3 (Luther's own), so acceptable; say so in `note`. Keep the check "Reads where a shot
  will come off the rim and moves for the offensive rebound" — it is observable in the game.
- **Phase 4:** routine "All stage 5 rungs" includes `rebounding.5` — fine as routine (its technical items
  exist), keep.
- **`note`:** delete "and rebounding 5 is a target in phase 3, because at U12 it has a game (Chaos Rebounding,
  Jr. NBA All-Star)".
- **Team offence 3 skipped (for Luther, not a defect):** the reason given — "a B player arrives from U10 B" —
  ignores a child promoted from U12 C (which ends at team offence 2 / team defence 3); that child never plays
  team offence 3 (Kontinuum, numbers advantage in transition). Passing 4's 2 on 1 / 3 on 2 covers much of it.
  U10 A, also entry 4, did play team offence 3 in phase 1. Either keep the draft or put Kontinuum back in phase
  1 (with rebounding 4 inside it, as U10 A) and start team offence 4 in phase 2 — Luther's call.
- Checks observable. Phase 4's Block 3 is the 4 v 4 format; phases 1–3 use the mini guide's smaller forms, as
  U10 does.

### U12 A — change (phase 1; three-point distance; team areas for Luther)

Entry 5, target 6 = level table. Purposes follow the template. One new rung per area per phase holds. Team rungs
stop at 5; nothing closed reaches a rung, technical text or game (checked: zone passing, shooting off screens,
double teams and team defence 6 all left out, with gaps saying why).
- **Phase 1:** remove the `rebounding.5` target; add `"teachingPoints": ["rebounding.5"]` to the Block 3 game
  (Transition-Kontinuum). Four targets remain (all stage 5 individual rungs "in full", like U10 A phase 1). Keep
  the check.
- **Phase 2:** shooting 6 part 1 (range) is a target whose Block 2 game would be On the Block 1 on 1 (post) —
  see the shooting 6 slot. The check "Shoots from the age's three-point distance" is not observable until the
  distance exists: Luther must fix it (the draft's gap is honest about it). Until then reword to "Shoots from
  the longest distance the class uses for three points, with the same form, the legs doing the extra work."
- **Phase 3:** fine. Footwork 6 and rebounding 6 enter at phase 3 for the first time (like U10 A's footwork 5) —
  acceptable.
- **Phase 4:** "Outnumbered under the basket, blocks out the player nearest where the ball will come off" —
  observable only when a rotation happens in 4 v 4; suggest "After a help rotation, blocks out the nearest
  attacker; when outnumbered, the one nearest where the ball comes off." Optional.
- **For Luther:** U12 A's team rungs (team defence 4, team offence 4, team defence 5, team offence 5) are the same
  ones U10 A already played in its phases 3–4. An A player who did U10 A gets two seasons with no team-area
  progress. The draft's reason team offence 6 is unusable is partly a judgement: gen.py does not close it, and
  some of its content is open at U12 (team rebounding, inbounds plays without screens, free-throw and jump-ball
  situations). Worth a decision, not a fix.
- Chinese: "撤步" for drop step (phase 3 checksZh) is the usual post term but sits close to 后撤步 (step-back,
  glossary); unreviewed like the rest.

## Slots

The 26 slots copied unchanged from U10 (36 in all: 5 new, and footwork 5, rebounding 5, team defence 5, team offence 4/5
changed, mostly in text): **ok** — same text, sources, games, keys as Luther's U10 map, on the
mini guide's own rule that age is not the deciding factor. Team offence 3 is correctly absent (no U12 program
uses it).

| Slot | Verdict | Change and proof |
|---|---|---|
| ballHandling.6 technical | ok | p.216–218 (PDF 110–111) is exactly Skill 4: two-ball speed dribble together then alternating, crossover and behind-the-back/between-the-legs in a zigzag, then dribbling into a one-hand pass to a stationary target at the far free-throw line. Matches ladder stage 6. |
| ballHandling.6 game | **change** | Pound Pass 1 on 1 (All-Star 3, 8): partners stand still; the attacker pounds and passes three times, then plays a live 1 on 1. The tactical load adds a second ball, dribbled before each pass — stationary, and over before the part that is won. What wins is the 1 on 1 (stage 4–5 moves and finishing), so it fails selection rule 2 by the same standard the U10 checker applied to Chaos Rebounding. Replace with **Staffeldribbel, two-ball version** (DBB mini guide p.40, PDF 42: relay teams race; "Tempodribbeln", hand changes and ball-handling tasks; harder version 1 "Mit zwei Bällen arbeiten … beide Bälle dribbeln") — a race won by dribbling two balls on the move, from a source on the list. It is not in the library (new item). It covers the dribbling, not the pass to a target; say so in the note. If Luther finds a relay too young for this level, set `game: null` with a gap ("no game on the list is won by two-ball dribbling"). Either way drop `libraryKey: U14\|compete\|Pound Pass 1 on 1`. |
| footwork.5 | ok | p.227–228 (PDF 115–116): Defensive Principles Skill 1 Proper Stance, Skill 2 360-Degree Movement. Pages now cited — better than U10. |
| footwork.6 technical | ok (a reading) | p.224–226 (PDF 114–115): Skill 1 pivoting (knees bent, hands above the waist, crossover off a pivot with the ball, V-cut without, running and stationary, protect / pass / move to the basket) and Skill 2 cuts (shortened stride, push off the opposite foot, shoulders and foot turned, change speed). Text faithful. See "stage-6 readings". |
| footwork.6 game | ok | Pivot 1 on 1 (All-Star 2): no dribble, the attacker "must pivot to create space for a shot"; technical load names front / reverse / step-through. The pivot is what wins. Serves the pivoting half, not the cut — acceptable. |
| passing.6 technical | ok | p.235–238 (PDF 119–120): Skill 5 (post vs guard, wait for the moment, shooter's pass in the pocket, crisp, in the air), Receiving Skill 1 (give up position when the pass goes behind the seal), Skill 2 (open outside hand on a V-cut, closed fist before the backdoor, both hands for the shot, post open hand). Faithful. Optional: Skill 4's last part, "understanding team offense" (anticipating seals and cuts, p.234), is not zone-specific and could stay. Doc table cites "236–237"; slot says 236–238 — use 236–238 in both. |
| passing.6 game | ok | 2 on 1 Post Passing Game (All-Star 6): the post defender plays behind, fronts or denies from the side; the passer must make the entry three times and the post scores against that defence. Delivering to suit the receiver is what succeeds. Filed U14 in the library; source level All-Star (≈U12), suits 10–11. |
| shooting.6 technical | ok | p.268–269 Skill 6 (legs, catch low, stationary → off a pass one-two then hop → off the dribble, contest with a broom), p.272–273 Skill 8 (one-two step, reverse pivot ball high, hop), p.274–275 Skill 9 (catch, chin, check; drop step, turn-around / half hook, up and under, middle drive, spin back; front and reverse pivots). Skill 7 screens (p.270–271) rightly left out. |
| shooting.6 game | **change (decision)** | On the Block 1 on 1 (All-Star 4: catch on the block, one dribble at most, no moving backwards, live against the other player) suits part 2 (post). But phase 2 of U12 A makes part 1 (range) the target, and the filler takes the slot's one game for both parts, so every range session would play a post game — rule 2 broken for part 1. Options: (a) Luther accepts it for now, as U10's split slots also share one game, and the slot note says "part 1 has no game" (it does); (b) the data gains a game per part (a Swift/gen.py change, Luther's call); (c) A's phase 2 swaps the halves (post in phase 2 with its game, range in phase 3) — this still leaves range without a game. Recommend (b) later, (a) now, and make the gap explicit in U12-A phase 2's target text ("Block 2 game: none for range yet"). Hot Shot Shooting correctly not used (a contested shot after separation is not range). |
| rebounding.5 game | **change** | See below. Set `game: null`, restore U10's `gap` ("No game on the source list isolates reading the angle of the rebound; it stays a teaching point"), drop `U12\|compete\|Chaos Rebounding`. Keep the page-cited sources (p.247–248, PDF 125–126 — correct). |
| rebounding.6 technical | ok | p.249–251 (PDF 126–127): overview (assume a miss, hands at shoulder height, play the ball), Skill 1 face-to-face (no pivot, do not watch the ball), Skill 2 help-side (step out of the lane, long rebound opposite on a three), Skill 3 rotation (may box out a bigger player), Skill 4 disadvantage (nearest to where it comes off; at least one for sure). The book's "to double team" (Skill 3) and "double teams" (Skill 4) are left out with a gap — right for U12. |
| rebounding.6 game | ok | Square Rebounding (All-Star 8): 4 v 4, the coach calls the rotation before the shot, defenders rotate and box out a new man; interior body-to-body, perimeter "T-up" face to face. Rotation block-outs are what win the possession. U12's own format. |
| teamDefence.5 | change (small) | Post denial is Advanced Passing & Receiving Defensive Principles Skill 4, which runs **p.242–244** (PDF 123–124), not 242–243. Those pages mention no double team, so drop the doc's claim (doc "Uncertain", first bullet, and line 168) that the team defence 5 source names double teams — it is true only of rebounding 6. Adding post denial is a fair use of ladder stage 5 ("post denial" is in it). |
| teamOffence.4, teamOffence.5 | ok | U10's screen notes carried over with "U12". Also: the reused technical item `U10\|routine\|Motion concepts` says spacing "gives better chances for screens and cuts" — the coach teaches the cuts only (Luther already accepted this at U10; no change). |

### Rebounding 5 and Chaos Rebounding — the decision

The U12 draft's defence is that it uses "the plan's own loads that put the rung in charge": the shot from
outside the lane, the coach varying the shot spot (Randomized Shots), and a bonus for an offensive rebound that
scores. I read both plans (All-Star 7 lines 141–158, All-Star 11 lines 98–115; the same text). The game is live
2 v 2 / 3 v 3 rebounding after one uncontested shot; both sides rebound and then play to score. Even with those
three loads on, what wins a possession is general rebounding — position, box-out, effort, then finishing — with
reading the angle one ingredient among them. Nothing in the game isolates the angle; the U10 checker's verdict
("does not isolate reading the angle … rebounding.5's game should stay null") applies unchanged, and age makes no
difference to it (the plan is All-Star, i.e. U12 level, either way). **The slot should keep no game — an honest
gap.** Chaos Rebounding remains a good Block 1 small game of the coach's choice; it just is not this rung's game.

Consequences: U12 B phase 3 and U12 A phase 1 targets (above); the doc's B section, the "Choices" table row for
Rebounding 5, the gap bullet "Rebounding 5 now has a game at U12 … could serve [U10]" (delete), "Six Jr. NBA
games … already exist" (now five, four if Pound Pass goes), and the slots `note` ("a game for rebounding 5").

## Stage-6 readings

- **Footwork 6 = the Advanced chapter's offensive half (pivots, cuts, p.224–226); footwork 5 = its defensive
  half (p.227–228).** Fair, with one caveat to state: the book prints the offensive half first, so the book's
  own order would make 5 offensive and 6 defensive. Luther's U10 map already fixed footwork 5 as the defensive
  half, so the draft's split is the only one consistent with it. The ladder gives 5–8 headings only; this is a
  reading and is labelled one. ok.
- **Passing 6 without the zone part.** Ladder stage 6 = zone passing + passing to suit the receiver + targets +
  giving up position. Skill 4 is written explicitly "against a zone"; zone is closed until U16. Dropping it is
  fair; the pass fake already lives in passing 3. Optionally keep Skill 4's non-zone "understanding team
  offense" paragraph. ok.
- **Shooting 6 halves: range (Skill 6) | post (Skills 8–9), Skill 7 screens out.** Matches the ladder's stage 6
  ("three-point shooting, shooting off screens, post shooting off a pass and post moves") minus what is closed;
  the halves follow the book's own division (perimeter | post players). Teaching post work to all players is a
  defensible reading (no positions before U16 in the German framework). ok — the problem is the shared game, not
  the split.

## Reuse

All 156 reuse keys exist in tools/library/items/*.json and each names the slot whose work it is (checked
programmatically; the slot ids for paired rungs use the first rung, e.g. `ballHandling.1` for 1–2 — fine).

**Drop:**
- `U12|compete|Chaos Rebounding` (rebounding.5 game rejected).
- `U14|compete|Pound Pass 1 on 1` (ballHandling.6 game replaced or null).

**Keep, but flag for Luther (look made for 5–7-year-olds):**
- `U8|smallGames|Box ball` (Kastenball, p.70) — the mini guide itself says "Sehr gutes Spiel für sehr junge
  Kinder und absolute Anfänger" (PDF 72). The "absolute beginners" half fits U12 C; the box-emptying format may
  look childish to an 11-year-old. Strongest candidate to replace.
- `U8|routine|Drumming` ("hit the ceiling!"), `U8|routine|Seated and standing dribble`, `U8|routine|Change
  trees`, `U8|routine|Near miss`, `U8|routine|Feeding`, `U8|smallGames|Stop tag` — playground-style mini-guide
  exercises for stage 1–2; supported by the guide's experience-not-age rule, but worth Luther's eye.
- `U7|routine|Around the World` — filed U7 (FIBA mini manual / Start Coaching); the game itself is age-neutral.
- The new Jr. NBA keys filed U14 (`2 on 1 Post Passing Game`) are All-Star-level and suit 10–11. Fine.

No reused item brings a closed tactic in, beyond the screen mentions already noted at U10 (`Half-court spacing
with basket cuts`, `Motion concepts`, `Continuous three on two`, `Mini game 4 v 4`'s own bans). The "double"
hits are double dribble (Kontinuum, 3-3(+2), Freeze).

## For Luther

1. Rebounding 5 stays without a game at U12 too (and U10 stays as it is).
2. Ball handling 6's game: a two-ball relay from the mini guide, or no game?
3. Shooting 6: accept one shared game for both halves for now, or have the app carry a game per part?
4. The U12 three-point distance (HoopWise ball/basket vs German mini rules vs CBA U12) — needed before
   U12 A phase 2's range check means anything.
5. U12 B: Kontinuum (team offence 3) back in phase 1 for children promoted from C?
6. U12 A: same team rungs as U10 A — open the parts of team offence 6 that are not closed (team rebounding,
   inbounds without screens)?
7. Box ball and the other U8-filed stage 1–2 items for 10–11-year-old beginners.
8. Ladder stage 6 has no `learnsZh` (the draft rightly did not edit ladder.json).
