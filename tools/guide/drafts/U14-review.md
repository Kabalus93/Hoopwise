# U14 draft: independent review

2 Dec 2026. Reviewer: Claude, a separate session from the drafter. I read BRIEF.md, TERMS.md, FRAMEWORK.md,
U10_PROGRAMS.md and U12-review.md, then U14_PROGRAMS.md, pathways U14-C/B/A.json, slots/U14.json and
drafts/U14-reuse.json. I opened every source that is new or changed at U14:
- **USA Basketball guidebook** (2nd ed.). The page rule (PDF n → printed 2n−4 / 2n−3) holds on every page I opened:
  - Foundational: screening 164–169 (PDF 84–86), team defence 190–191 (97), team offence 198–203 (101–103).
  - Advanced: screening 252–259 (128–131), shooting off screens 270–271 (137), team offence 296–307 (150–155).
  - Performance: ball handling 310–315 (157–159), footwork 322–326 (163–165), passing 327–332 (165–168),
    rebounding 342–346 (173–175), shooting 354–361 (179–182).
- **Jr. NBA plans:** every game the slot map names, read in its cited plan: All-Star 1, 2, 3, 4, 5, 7, 8, 9, 10, 12;
  MVP 1, 2, 3, 6, 8, 9, 11; Starter 5. I also searched the MVP and All-Star plans for step-back, screen and
  ball-handling games.
- **DBB mini guide:** PDF 42 (p.40), 44 (p.42), 55 (p.53), 63 (p.61) and 64 (p.62).
- **DBB 2016 framework:** text of p.8 ("Spieler positionsspezifisch aber nicht einseitig ausbilden"). Confirmed.
- **Library keys:** every key in the slot map and in reuse.json, checked against tools/library/items/*.json by
  script. All 171 exist. Slot keys and reuse keys match both ways, and every slot and role agrees.

`python3 tools/guide/gen.py --check` → `ok: 4 age(s) of slots, 12 pathways`. It passes. As at U12, gen.py does
not catch two things, so I checked them by hand:
- it counts one TARGET per area, not one RUNG, so a merged slot (footwork.1 + footwork.2) passes the
  one-new-rung rule;
- it does not check that a target's slot has a game that fits the part being taught.

## Main changes wanted

1. **Screening 6's game.** Replace 3 on 3 Dictated – Pick & Roll with **Shell Drill – 4 on 4** under its own
   tactical load "the offence can only score off a screening action". The source is All-Star Plan 5 and MVP
   Plan 5; MVP 5 plays it "to 5 stops".
   - Why: in that game a stop can only come from defending the screen with the other defenders in help. That
     is the slot's technical text almost word for word ("the other three in help position").
   - The game is already in the library (`U12|compete|Shell Drill – 4 on 4`, team defence 4's game, there under
     its other load). Drop `U14|game|3 on 3 Dictated` unless it is moved to screening 5 (see that slot).
2. **Shooting 6 order in U14 B.** Swap the halves: the post in phase 2, the perimeter (range, then shooting off
   screens) in phase 3.
   - Why: phase 2's Block 2 game is then the slot's own game (On the Block, a post game).
   - Why: shooting off screens comes after screening 4 (the cuts), which the book makes a precondition: Skill 7
     says "use the screen as discussed in the Screening section … understand the proper cut", p.270. Phase 3
     also has screening 5 (reading the defence) beside it.
3. **U14 A phase 1: take shooting off screens out of "Shooting 6, in full".** Range and the post stay. Shooting
   off screens moves to phase 2, where screening 4's game (Using a Screen Shooting Game) is itself a
   shooting-off-screens game. In phase 1 the cuts off a screen have not been taught yet.
4. **Name the U12 stage-6 items, which are now in the library** (commit 7d95e63; each `suits` already includes
   U14):
   - shooting 6: `U12|routine|Extending range to the three-point line`, `U12|routine|Post shooting off a pass:
     one-two step, reverse pivot, hop`, `U12|routine|Post move progression on the low block`;
   - rebounding 6: `U12|routine|Face-to-face block out`, `U12|routine|Help-side block out`,
     `U12|routine|Blocking out in rotation`, `U12|routine|Blocking out when outnumbered`;
   - team defence 5: `U12|routine|Post denial: up the line, X-step or bear hug`.

   Add them to the slots' technical `libraryKeys` and to reuse.json. Then fix the doc's library table: shooting
   6, rebounding 6 and team defence 5 are no longer "still to write".
5. **Drop `U10|routine|Shooting ideas for beginners`** from shooting 1 to 2. It is the mini guide's box, bench,
   mat and korbball-stand set-up with lighter balls (p.58). It contradicts the draft's own rule that items made
   for young children are left out at U14.
6. **Question 1 (merging footwork, passing and shooting 1 to 2).** Keep the merge, but correct the reasoning in
   the doc and the notes. It is NOT "no other way". It is the better of two ways, and it is an exception to the
   framework's rule, carried by Luther's own precedent. See "Structural choice" below.
7. **Small fixes:**
   - rebounding 7's justification misreads "only done at the level 4" (see the stage-7 readings);
   - the shooting 1 to 2 game note gives the half-court shot to the wrong version;
   - team offence 6 needs a zone-press caveat;
   - the A phase 2 tennis-ball check is mis-described;
   - two Chinese terms are wrong;
   - the U10-filed screen item needs a flag for the library.

## Structural choice: merging footwork, passing and shooting 1 to 2 (question 1)

**Is it needed?** Not strictly. Without merging, U14 C would run one stage per phase:
- phase 1 = stage 1 (Luther's ball handling 1 to 2 slot, plus footwork 1, passing 1, shooting 1, rebounding 1 to 2);
- phases 2 and 3 = stages 2 and 3;
- phase 4 = all of stage 4, plus screening 3, the move to 5 v 5 and the exit test.

That is allowed. But stage 4 is the stage Luther found too big for one phase: U10 B splits ball handling,
passing and shooting 4 across two phases, and so does U14 C. So the draft's alternative ("C introduces stage 4
only in its last phase") is real but worse.

**Is it faithful?**
- **In spirit, yes:**
  - The framework says older beginners "cover more stages in a season".
  - The two Introductory stages are one USA Basketball level that the framework itself split ("Splitting each
    of its levels into two stages is my choice").
  - Luther merged ball handling 1 and 2 in U10, although the ladder keeps them apart (rebounding and team
    defence 1 to 2 are one entry in the ladder itself, so they are not precedents).
- **In the letter, no:** phase 1 introduces two new rungs in each of footwork, passing and shooting. gen.py
  passes only because it counts one target per area.

**What to change:** say this plainly, in the doc (Choices, item 1 and question 1) and in the U14 C `note` and
slots `note`. Replace "Four stages in four phases leave no other way under the one-new-rung-a-phase rule" with:

> The one-new-rung rule is relaxed for the Introductory level at U14 C, as Luther relaxed it for ball handling 1 to 2 at U10, so that stage 4 keeps its two phases.

Also mention that U12 C (span 1 to 3) did not merge. The difference is the extra stage.

## Pathways

### U14 C: ok, with the reasoning fix above

- Entry 1, target 4 = level table. Targets per phase: 5 / 5 / 5 / 4. One target per area per phase.
- Routines carry the previous phase. Dropping rebounding from the routine when its next stage is a target
  follows U10 C phase 3.
- Phase 4 ends in Additive transition building to 5 v 5, with team rungs.
- Stage 4 is split exactly as in U10 B. Screening 3 comes in phase 4, after the stage 4 footwork, which is
  reasonable.
- Nothing closed. Checks observable.

Points:
- **Phase 1 Block 3: two team rungs.** It carries team offence 1 and team defence 1 to 2 as two forms.
  Acceptable: U10 B phase 4 also has two. Phase 1 packs ten rungs' worth of content into 20 sessions; that is
  the price of the merge, and the doc should say so.
- **Team offence 2 left out.** The reason given (lanes in team offence 3, spacing to markers in team offence 1
  and passing 4) is fair. Inbounding, the other part of team offence 2, only comes back in team offence 6, which
  C never reaches. A C class plays 5 v 5 in phase 4 without inbounding having been taught. Worth one line in
  the doc, or Luther's call.

### U14 B: change (shooting 6 order)

- Entry 5, target 6 = level table.
- The individual areas follow U12 A, the right model (same span).
- Screening climbs 3 → 4 → 5, one rung a phase. Nothing closed.

Changes:
- **Phase 2 / phase 3:** swap the shooting 6 parts, so phase 2 is the post and phase 3 the perimeter. Also swap:
  - the two checks: the post check moves to phase 2, the three-point check to phase 3;
  - the routine: phase 3 carries "Shooting 6, the post", and phase 4's "all stage 6 rungs" is unchanged;
  - the target texts: delete phase 2's "Block 2 game: none of its own yet"; phase 3's perimeter target now
    carries it ("range has no game; shooting off screens is played in screening 4 and 5's games").
  - Proof: On the Block (All-Star 4) is a post game (one dribble, no moving backwards); Skill 7 (p.270) needs
    the screening cuts first.
- **If Luther keeps the draft order:** at least list `screening.4` before `shooting.6` in phase 2's targets.
  Block 2 rotates through the targets in list order, so the cuts are then taught before the shot off them.
- **Note:** "screening 5 in phase 3 is at the front edge of that pace". The framework's table says on-ball
  screens are set in U14's second year and used in U16's first, so for the on-ball half this is ahead of the
  German pace, not at its edge. Say "ahead of".
- Checks observable. The phase 2 range check depends on the U14 three-point distance (FIBA has a line at U14;
  the class's competition decides), which the draft already flags.

### U14 A: change (phase 1 shooting 6)

- Entry 6, target 7 = level table. Purposes follow the template.
- Screening climbs 3 to 6, one rung a phase. Nothing closed.
- Double teams appear only where the age opens them: passing 7, the trap in screening 6, rebounding 6.

Changes and points:
- **Phase 1:** change the shooting 6 target text to "Shooting 6, in full: range and the post; shooting off
  screens comes with screening 4 in phase 2." Add one phase 2 check line: "Comes off a screen into the shot
  with the footwork the cut needs, including a flare." (p.270–271)
- **Phase 2: ball handling 7 introduced in Block 1 ("from first").** The framework's Block 1 is the review list
  of earlier rungs, so this is a second exception to name. It is the honest alternative to inventing a game,
  and the book itself says the Performance level "moves further away from mastering a specific drill"
  (p.311). Acceptable as a Luther decision (doc question 4). The phase 2 routine is now seven items. That is a
  lot for one 30-minute block, so suggest the coach cycles them.
- **Phase 2 check (ball handling 7):** "Keeps a dribble move going with a tennis ball tossed and caught in the
  other hand" misdescribes Drill 1. In the book, the SAME hand tosses and catches the tennis ball overhand,
  while the basketball makes a double move (p.312). Reword: "Tosses and catches a tennis ball overhand with the
  same hand while making a double crossover, between the legs or behind the back with the basketball." Mirror
  the change in `checksZh`.
- **Phase 3, the step-back with no game:** see the shooting 7 slot. Slide to Open Step Back is a real candidate.
- **Phase 4:** fine. It follows the U10 C phase 4 pattern: one new target plus "the games again".
- **For Luther (team areas):** A's team rungs are team defence 5, team offence 4, team offence 5 and team
  offence 6. U12 A already played team defence 4, team offence 4, team defence 5 and team offence 5, and U10 A
  played them before that. Only team offence 6, and screens inside team offence 4 and 5, are new. The same
  point the U12 review raised, one age later.

## Slots

### Copied from U10 or U12 with only the game changed or kept

Unless the table below says otherwise, these are **ok**: the same text, sources and items as the reviewed maps.

| Slot | Verdict | Note and proof |
|---|---|---|
| ballHandling.1 (1 to 2) | ok | The Chase Game (All-Star 5): everyone dribbles, the chaser too. Reaching the baseline before the tag is the sprint dribble. A good replacement for Box ball. |
| ballHandling.3 | ok | Dribbelkönig (p.40, PDF 42): age-neutral. Keep. |
| ballHandling.4 | ok | 1 on 1 Half-court (All-Star 2): half court to the baseline in 8 s, defender in front, beside, then behind. The stage 4 moves win it. |
| ballHandling.5 | ok (weak) | Breakout Dribble (All-Star 8): escaping four lateral-only defenders in 5–8 s. Stage 4 moves can also win it, but combinations help most. Acceptable. |
| ballHandling.6 | ok | U12's slot. Two-ball relay (p.40, "Mit zwei Bällen arbeiten … beide Bälle dribbeln"). |
| footwork.1 (1 to 2) | ok, flag | Freeze / Eismann (p.42, PDF 44): a red-light game. Of the six mini-guide games kept, this one looks youngest for 12–13-year-olds, and the Jr. NBA stop games (Starter 1 "Jump Stop Game", Starter 7) are the same kind. If Luther drops it, set `game: null` with a gap; do not swap in a Starter stop game. |
| footwork.3 | ok | Pivot 1 on 1 (All-Star 2): no dribble, "must pivot to create space for a shot"; the technical load names the pivots. Better here than at U12's footwork 6. The library tag `footwork.6` on `U12\|compete\|Pivot 1 on 1` now disagrees: flag for the library (the doc already does). |
| footwork.4 | ok | Team Tag (All-Star 5): no ball, escaping by change of direction and speed. |
| footwork.5 | ok | Full Court Man to Man (All-Star 8): the defender turns the dribbler "as much as possible". Coached from the defender's side, as Luther did with Team-Tordribbeln at U10. |
| footwork.6 | ok | Get Open 1 on 1 from Wing (All-Star 4): get open within 5 s against denial. The cutting half. |
| passing.1 (1 to 2) | ok | Ball Tag Game (All-Star 12): the ball makes the holder safe, so a quick catchable pass wins. |
| passing.3 | ok | Tigerball (p.53, PDF 55): a rondo, age-neutral. Keep. |
| passing.4 | ok | Partner Running Pass Drill (All-Star 9): two passers and a live defender, a set number of passes on the run before the lay-up. |
| passing.5 | ok | Pressure Timing Bursts (All-Star 9): dribble under pressure, then a timed pass away from the defenders to the wing cutter. |
| passing.6 | ok | U12's slot. |
| shooting.1 (1 to 2) | change (small) | Around the World – Makes! (MVP 8) is fine. But the half-court shot belongs to the OTHER version on that plan, "Around the World Plus (makes plus half court!)". "Makes!" has none. Reword the note: "the plan's Plus version ends with a half-court shot; use the Makes! version." Drop `U10\|routine\|Shooting ideas for beginners` (main change 5). |
| shooting.3 | ok | Bump without elimination (p.61, PDF 63): knockout is played at every age. Keep. |
| shooting.4 | ok | Partner Closeout Shooting (All-Star 8): shoot, or attack the closeout with 1–2 dribbles. Shooting off a pass and off the dribble wins it. |
| shooting.5 | ok | 1 on 1 Finishing Game (All-Star 10): a race with one dribble, then the opposite side, then no backboard. The finishing half. |
| shooting.6 | change | Technical text ok: p.268–269 range, p.270–271 off screens and flare, p.272–275 post. Add the three U12 items (main change 4). Note fine; keep "serves part 2 only". The pathway fixes are main changes 2 and 3. |
| rebounding.1 (1 to 2) | ok | Nachsetzen (p.62, PDF 64): points to 10, follow your own miss. Age-neutral. |
| rebounding.3 | ok | Rebound & Score (MVP 2): three in the paint; whoever rebounds must score against the other two. |
| rebounding.4 | ok | 4 on 4 Rebounding (MVP 1): five block-out rebounds in a row to rotate off. |
| rebounding.5 | ok | `null` with U10/U12's gap. Correct. |
| rebounding.6 | change | Add the four U12 block-out items (main change 4). Technical text and Square Rebounding ok. "Double teams back in": the book (p.250–251) has "to double team" in Skill 3; open at U14, so right. |
| teamDefence.1 (1 to 2) | ok | 1 on 1 – 3 Stops (MVP 1): three stops in turn. |
| teamDefence.3 | ok | 3 on 3 Deny (All-Star 4): deny every pass; backdoor only. The note honestly says it does not train steering the dribbler. |
| teamDefence.4 | ok | Shell Drill – 4 on 4 (All-Star 5) with the "drive and kick out" load. The load is in both All-Star 5 and MVP 5. |
| teamDefence.5 | change | 3 on 3 from Closeout (MVP 6) ok. Add `U12\|routine\|Post denial: up the line, X-step or bear hug` (main change 4). Pages 242–244 correct. |
| teamOffence.1 | ok (loose) | 1st to 50 (MVP 6): 5 v 5 keep-away, no dribbles, no screens, count to 50. Passing under pressure decides it as much as spacing; the note admits it. Precedent: Luther's U10 game for this rung, Königsball/Turmball, is also a keep-away. MVP 5's "Shell Drill 5 on 5 to Live" (pass and fill the open spot on five markers, then live) is closer to "knowing the spots", but it keeps no score. Keep 1st to 50. |
| teamOffence.3 | ok | 11-Person Transition Drill (All-Star 7): continuous 3 on 2. |
| teamOffence.4 | ok | Cutthroat (p.199–201). The "screen away after every pass" rule is on p.201, under Foundational Team Offence Skill 5; the five-player wings-screen version is on p.199. Sources correct. |
| teamOffence.5 | ok | Additive Transition (MVP 9): 2 on 1 adding up to 5 on 5. The motion-with-screens text is p.296–297 Skill 3, faithful. `U10\|routine\|Half-court spacing and motion with screens` is filed U10 although screens are closed at U10. Flag for the library: its `suits` and file age should not say U10. Naming it at U14 is right. |

### New at U14

| Slot | Verdict | Change and proof |
|---|---|---|
| ballHandling.7 technical | ok | p.312–313: Drill 1 (one basketball, one tennis ball, double moves, same hand tosses and catches, slow movement forward and back), Drill 2 (hand speed, tapping the partner's hand), Skill 2 (two-ball figure 8 through the same door, front door / back door). Faithful. `U14\|routine\|Catch a Second Ball Series` (MVP 2, 10: catching a tossed second ball or a tennis ball while dribbling) fits. |
| ballHandling.7 game | ok (`null`) | I found no MVP or All-Star game won by stationary handling. The gap is honest. |
| footwork.7 technical | ok | p.322–324, Offensive Principles Skills 1–2: pivots in 2 on 2 to 4 on 4 at the post, wing and guard; angles not arcs; short choppy steps; a change of pace with a hesitation or head fake. Faithful. `U14\|routine\|Reverse Pivot Series` (MVP 7: reverse pivot rip, jab and shot, attack from the wing catch) is individual work and closer to footwork 6. Keep it as the series' first level; the team-offence pivoting still needs its own item. |
| footwork.7 game | ok | 3 on 3 No Dribble Game (All-Star 1): live 3 on 3 with no dribbling, so the ball moves by pivots and cuts. Passing shares the win, but it is the closest on the list. The plan's "no switching off-ball screens" rule is harmless. |
| passing.7 technical | ok | p.327–332: Skills 1–3 (double team perimeter and post; tendencies: backdoor bounce, high-low, lob; no-look). Skill 4, timing and precision, is rightly left for stage 8 (ladder stage 8). Note the post double team "out of man or zone" (p.329): the text correctly omits zone. |
| passing.7 game | ok | Circle Trap 3 on 3 (All-Star 8): two trappers (no solo traps) and an interceptor; the two off the ball adjust their spacing. Passing out of the double team wins. A good pairing. |
| shooting.7 technical | ok | p.354–358 Skills 1–2 (floater, step-through, spin, double pump), p.360 Skill 4 (step-back). Skill 3 (mindset) and Skill 5 (good shots) rightly go to stage 8 ("shot selection"). |
| shooting.7 game | ok, with a note fix | Animal Layups (All-Star 3): attackers score while defenders try to steal or block; the technical loads specify finishing techniques. It fits part 1. For part 2, Slide to Open Step Back (MVP 9: two lines race "to 4 makes each side" with a slide-dribble step-back) is a game by the draft's own standard: it is the same kind of makes race as Around the World – Makes!, which the draft accepts for shooting 1 to 2. Change the note from "the candidate if a part gets its own game" to "part 2's game once a part can carry its own; it is a lateral (slide-dribble) step-back, not the book's step-back off a drive". |
| rebounding.7 technical | ok | p.342–345: tipping (wrists and fingers, palms to the basket, jump again), out of the area (move as the shot goes up, long and opposite), and Performance defensive rebounding in traffic (p.345 overview). Faithful. |
| rebounding.7 game | ok | War (p.345–346): three in the lane, the coach shoots, a ball that hits the floor or leaves the lane is dead, play to 3. Getting the ball cleanly in traffic, and keeping it off the floor, wins it. Reading "being fouled by the other two" as limited contact is a safe, labelled change. Note: the book files War under DEFENSIVE rebounding (Skill 1). Say so in the note, since the slot's tipping is offensive. |
| screening.3 technical | ok | p.164–166 Skills 1–2; p.201–202, team offence Skill 5 (2 on 2 screen away, at three positions, then 3 on 3; Cutthroat with "screen a teammate off the ball after every pass"). Faithful. |
| screening.3 game | ok | Using a Screen 2 on 1 Game (Starter 5): the screener cannot score; 5 s to use the screen; points for open shot, make, and a screen that leads to a shot. Using a Starter plan is justified (first contact with screens). |
| screening.4 technical | ok | p.166–169 (the four cuts "without a defender", screener reactions, over the top, switching) and p.191 (the window, from Foundational team defence Skill 5). Faithful. |
| screening.4 game | ok | Using a Screen Shooting Game (All-Star 7): the defender goes under, trails, then cheats over the pin-down; the shooter must step back, curl, or fade / cut behind; a point for an open shot and one for a make; no dribbles; then flare and cross screens. Choosing the cut wins it. Strong. |
| screening.5 technical | ok | p.252–256, Skills 1–3: hunt the defender, curl / reject / straight / flare by the defender, on-ball two dribbles and roll, 12–15 ft spacing, one in each corner. Faithful. Items: Curl & Pop Drill (MVP 5, 12) fits the off-ball read; Pocket Pass & Shoot (MVP 3) fits the on-ball roll. ok. |
| screening.5 game | ok, for Luther | Screening Reaction Bursts (All-Star 5): passer, screener, cutter v defence; points for screen-and-score; the defence may switch or trail. It covers off-ball only. The note says the on-ball half "is played in screening 6's game", but **B never reaches screening 6**, so in B the screen and roll is never played in a Block 2 game. Options: (a) keep, and state the gap for B; (b) use 3 on 3 Dictated here, alternating its Down Screen and Pick & Roll versions (MVP 3, 11). That covers both halves, but the possession is live after the first action. I recommend (a). |
| screening.6 technical | ok | p.256–259: off-ball (warn, feel, help side, under through the window, chase, switch, bump) and on-ball (switch, under, over the top, trap, hedge, push up). Faithful. The trap is a double team, open at U14. `U16\|compete\|BIGS: Defending Post Cross Screen` (MVP 4) fits. |
| screening.6 game | **change** | 3 on 3 Dictated – Pick & Roll (MVP 3: the possession starts with a pick and roll, then "the ball is live and the players can move and play as they choose") fails selection rule 2 by the standard used for Chaos Rebounding: after the first action, general 3 v 3 defence wins the stop. Replace it with **Shell Drill – 4 on 4** under the tactical load "the offence can only score off a screening action" (All-Star 5; MVP 5, "to 5 stops"). The defence now wins only by defending screens while the others help. `libraryKey: U12\|compete\|Shell Drill – 4 on 4` (shared with team defence 4, as three of Luther's U10 games serve two rungs). Note: "Perimeter only (the plan's rule), so mostly away screens and the occasional ball screen; the coach sets which coverage (switch, under, over, hedge, trap)." The doc's "weakest pairing in the map" line goes. |
| teamOffence.6 technical | change (small) | p.297–307, Skills 4 and 6–12, faithful; zone concepts (Skill 5) are rightly out. Two zone parts remain inside skills kept: press break against a ZONE press ("very little dribbling against a zone press", p.300–301) and out-of-bounds plays "for both man and zone" (p.303–304). Add: "against man-to-man pressure; the book's zone-press and zone inbounds parts wait for U16." "Handling a trap" is Skill 12 (offence), right. |
| teamOffence.6 game | ok, note fix | 5 on 5 Situational Play (All-Star 3) gives time-and-score situations only ("winning by 1 … 45 seconds", "losing by 2 … 2:30"). The note's "Inbounds, free-throw and press-break situations are set the same way" is the coach's extension, not the plan. Say so ("the coach's extension of the plan"). |

## Reuse

All 171 keys exist, and each is listed for the slot whose work it is.

**Drop:**
- `U10|routine|Shooting ideas for beginners` (shooting 1 to 2): the mini guide's set-up for young beginners
  (boxes, bench, mats, korbball stands, lighter balls).
- `U14|game|3 on 3 Dictated` (screening 6), if main change 1 is taken and screening 5 keeps Reaction Bursts.

**Add** (in the library since 7d95e63, `suits` already U12 + U14):
- shooting.6, technical: `U12|routine|Extending range to the three-point line`, `U12|routine|Post shooting off a
  pass: one-two step, reverse pivot, hop`, `U12|routine|Post move progression on the low block`.
- rebounding.6, technical: `U12|routine|Face-to-face block out`, `U12|routine|Help-side block out`,
  `U12|routine|Blocking out in rotation`, `U12|routine|Blocking out when outnumbered`.
- teamDefence.5, technical: `U12|routine|Post denial: up the line, X-step or bear hug`.

**Keep, but flag:**
- `U8|routine|Basic passes: against the wall, then in two lines` (mini guide p.45). Plain wall and two-line
  passing; age-neutral, fine.
- The U8-filed USA Basketball Introductory items: the guidebook's own Introductory work, fine at any age, as
  the draft says.
- `U14|routine|Reverse Pivot Series` under footwork 7: closer to footwork 6 (see the slot). Acceptable as a
  first level.

**For the library (not the draft's to fix):**
- `U10|routine|Half-court spacing and motion with screens` is filed U10 with screens in it; screens are closed
  there.
- `U12|compete|Pivot 1 on 1` is tagged `footwork.6`, but U14 uses it for footwork.3.

## Stage-7 readings

- **Footwork 7 = the Performance offensive half (p.322–324); its defensive half (p.325–326) goes to 8.** This is
  a fair reading, with one caveat to state:
  - Luther's split at the Advanced level is 5 = defensive, 6 = offensive. Mirroring it would make 7 =
    defensive, 8 = offensive.
  - The draft's choice is still the better one. The Performance defensive pages repeat the Advanced ones
    (stance, 360, the same points, plus turning the dribbler and "pistols"), while the offensive pages add the
    real new content (pivots inside 2 on 2 to 4 on 4, by position, at game speed).
  - Say this in the doc as the reason, instead of only "the offensive half".
- **Rebounding 7 = tipping and getting the ball out of the area (+ defensive rebounding in traffic); designated
  areas go to 8.** The split is fair: it follows the book's own order (Skills 1–2, then Skill 3), and the ladder
  lists them in that order. But the doc's evidence is a misreading. "This skill is only done at the level 4"
  (p.344) means the book's LEVEL 4, which is the Performance level as a whole. The same overview speaks of
  "level 2 and level 3" for Foundational and Advanced. It does not point to stage 8. Replace the quotation
  with: "the book's order (designated areas are its last offensive skill, described as needing 'mature
  basketball players')".
- **Passing 7 = Skills 1–3; Skill 4 (timing and precision) is stage 8.** Matches ladder stage 7 / 8 exactly. ok.
- **Shooting 7 halves = finishes (Skills 1–2) | step-back (Skill 4), with Skills 3 and 5 to stage 8.** Matches
  ladder stage 7 (floater, crafty finishes, step-back) and stage 8 (shot selection). ok.

## Chinese (unreviewed, but two terms are wrong)

- **B phase 2 `checksZh`:** "作为掩护人，队友绕切时外弹，外弹切或直切时顺下" uses 外弹 for both the screener's
  pop and the flare cut. Use 外弹 for the pop and 外拉切 / 反向切出 for the flare. Same in the other phases'
  checks if repeated.
- **A phase 2 `checksZh`:** "空中换手" means changing hands in the air. The double pump / clutch is 空中拉杆
  (二次调整).
- **A phase 2 `checksZh`:** reword the tennis-ball line to match the English fix (同一只手抛接网球).
- 撤步 for drop step: same remark as the U12 review.

## For Luther

1. **Merge the Introductory stages at U14 C** (the draft), as an exception like your U10 ball handling 1 to 2?
   I recommend yes.
2. **Screening 6's game:** Shell Drill with "score only off a screen", in place of 3 on 3 Dictated?
3. **U14 B shooting 6 order:** post first, then range and off screens?
4. **Ball handling 7 introduced in Block 1 with no game** (a second exception to the framework)? Or keep A's
   ball-handling target at 6?
5. **Screening for A up to 6 (defending screens).** Ahead of the German pace (U16 for using the on-ball
   screen). The draft is defensible; it is your call.
6. **B's on-ball screen and roll has no Block 2 game** (Screening Reaction Bursts is off-ball). Accept the gap?
7. **The mini-guide games kept** (Dribble king, Freeze, Tiger ball, Bump, Follow your shot, the two-ball relay).
   Freeze looks the youngest of the six. The rest are fine for 12–13-year-olds in my reading.
8. **Team areas for A:** three ages of mostly the same team rungs (team defence 5, team offence 4 and 5); and
   team defence 6 closed entirely although its non-zone parts (run and jump, trapping, press defence,
   defending inbounds) are open at U14. The draft's question 5 stands.
9. **U14 C has no inbounding** (team offence 2 skipped; team offence 6 not reached) before its 5 v 5 exit.
10. **The U14 three-point distance and shot clock** for the class's competition.
11. **Shooting 6 and 7:** one game per slot for now, or a game per part (a Swift and gen.py change)? With a game
    per part, shooting 7 part 2 gets Slide to Open Step Back.
