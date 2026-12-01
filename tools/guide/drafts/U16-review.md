# U16 draft: independent review

2 Dec 2026. Reviewer: Claude, a separate session from the drafter. I read BRIEF.md, TERMS.md, FRAMEWORK.md,
U10_PROGRAMS.md and U14-review.md, then U16_PROGRAMS.md, pathways U16-C/B/A.json, slots/U16.json and
drafts/U16-reuse.json, and diffed every U16 slot against slots/U14.json. I opened every source that is new or
changed at U16:
- **USA Basketball guidebook** (2nd ed.). The page rule (PDF n → printed 2n−4 / 2n−3) holds on every page I opened:
  - Advanced: zone passing 234–235 (PDF 119), team defence 282–291 (143–147), sets and zone concepts 298–301
    (151–152).
  - Performance: ball handling 314–321 (159–162), footwork 324–326 (164–165), passing 332–337 (168–170),
    rebounding 342–346 (173–175), screening 347–353 (175–178), shooting 358–366 (181–185), team defence 367–369
    (185–186), team offence 370–378 (187–191).
- **Jr. NBA plans:** every game the new or changed slots name, in its cited plan: MVP 5 (High Low Flash, Shell 4 on
  4, 25 Point Free Throw Game), MVP 6 (Beating 2 Defenders, 1st to 50), MVP 7 (1 on 1 – Cones), All-Star 3 (1 on 1
  Dribble Battle), All-Star 5 (Shell 4 on 4 and its two tactical loads), All-Star 6 (Line Battles), All-Star 10
  (Contested Shooting). I also listed every scored game in the twelve MVP plans and read the candidates for the
  gapped and weak slots (3 on 3 from Help the Helper, Line Up Transition Defense Drill, Free Throw Golf, 3 Trips &
  Flip, 1 on 1 – Stunt & Recover, 1 on 1 – Dribble Out).
- **DBB 2016 framework:** p.9, U15/U16 ("Intensivierung des Techniktrainings, positionsspezifisch und auch unter
  wettkampfnahen Bedingungen"). Confirmed.
- **ages.json:** U16 `closed: []`, tracks C 1–4, B 6–7, A 7–8. Matches the pathways.
- **Library keys:** every key in the slot map and reuse.json, checked by script against tools/library/items/*.json.
  All 177 exist; slot keys and reuse keys match both ways, and every slot and role agrees.

`python3 tools/guide/gen.py --check` → `ok: 5 age(s) of slots, 15 pathways`. It passes. As before, gen.py counts
one target per area (so the merged Introductory slots pass) and does not check the 3–5 target count or whether a
game fits the part taught; I checked those by hand.

## Main changes wanted

1. **Team offence 6, technical text: delete the leftover U14 sentence.** It still says "Press break and inbounds
   against man-to-man pressure; the book's zone-press and zone inbounds parts (p.300–301, 303–304) wait for U16."
   and then, two sentences later, "At U16 the press break and the inbounds plays also face zone presses". At U16
   it contradicts itself. Delete the first sentence; keep the last.
2. **The 1-2-1-1 press cannot be a rule inside the shell drill** (B phase 3 and A phase 4 Block 3: "shell drill 5 on
   5 with a post, with the 1-2-1-1 press picked up after a made basket"). The shell drill starts in the half court,
   needs five passes before it is live and switches every possession (All-Star 6), so there is no made basket to
   press after. Play the press in a full-court form with the rule: the full-court scrimmage the book itself
   recommends (p.374, "Full court scrimmaging is necessary for … quick reaction from offense to defense"), or MVP
   6/12's "5 on 5 Full Court Man to Man" with the rule "after a made basket, 1-2-1-1". Keep the shell drill as the
   help-the-helper form. Same change in the slot's game note ("played as the Block 3 rule").
3. **Team defence 6's game note promises full-court defences in a half-court scrimmage.** It says the coach may
   name "a press picked up in the full court, run and jump". Both are full-court defences (p.283: run and jump "is
   usually performed in a full court defensive setting"; p.287–288 presses at full or ¾ court). The half-court
   scrimmage (p.374–375) carries the ZONES (and half-court traps) only. Reword: "the coach names the zone (2-3,
   1-3-1, 1-2-2, 3-2); presses and run and jump need the full court and are played in the full-court scrimmage
   (p.374) or as team defence 7 to 8's Block 3 rule." The B/A phase 1 rule ("2-3, later 1-3-1 or 3-2") is already
   zone-only and is fine.
4. **B phase 2 has two Block 2 targets** (passing 7, shooting 7 part 1). The framework asks for 3 to 5. Ball
   handling 7 and screening 7 go to Block 1 because they have no game, so this is the honest result, but it is an
   exception and must say so. There is no clean fix: the stage 7 work is five target units over phases 2 and 3,
   and moving footwork 7 or rebounding 7 up leaves phase 3 with one game. Write it in the B `note` and in the doc's
   Choices ("phase 2 has two targets because ball handling 7 and screening 7 have no game"), and ask Luther.
5. **Shooting 8 part 2 does have a game for one of its three pieces: Free Throw Golf (MVP Plan 2).** Ten free throws
   each, scored −2 / −1 / +1, lowest wins; its COMPETITIVE LOAD: "Partners can attempt to distract their opponent
   while they are shooting free throws". That is free throws under pressure (p.365–366), as a game. Name it as part
   2's game ("serves the free throw under pressure; shot selection and the shooter's mindset have none"), or at least
   name it in the gap in place of the 25 Point Free Throw Game, which has no pressure element (MVP 5: five free
   throws scored by how cleanly they go in).
6. **Rebounding 8 part 1 (the designated areas) is never taught as technical work.** It is the part the ladder names
   ("Assigned offensive rebounding areas"), yet in A it appears only as a Block 3 teaching point in phase 3, and A
   phase 3's routine does not list it. Add `{"rungs": ["rebounding.8"], "part": 1, "from": "first", "text":
   "Rebounding 8, the designated areas"}` to A phase 3's routine, as screening 7 and 8 are handled.
7. **A phase 1's second teaching point (screening 7) sits in a zone game.** Phase 1 Block 3 is the half-court
   scrimmage with the defence in a zone; screening 7's slips, flares and re-screens are reads of MAN-TO-MAN
   defenders (p.347–349: "if the defender on the screen is anticipating…", "the defender … caught on the ball-side").
   Move it to phase 2 (team offence 6 situational play, a man-to-man defence every other situation), as B does, and
   give phase 1 rebounding 6 as its teaching point, as B does ("a zone blocks out areas, not players", p.299).
8. **A phase 2 check: drop the five-second count.** "Resets a closely guarded count with a hard dribble at the rim
   and a pull back" is the book's US rule (p.315). Under FIBA rules, which U16 plays ("5 v 5, full rules"), the
   closely-guarded count applies to a player HOLDING the ball, not dribbling (FIBA Art. 28). Reword: "Relieves heavy
   pressure with a hard dribble at the rim and a pull back to create space; uses the dribble to open the wing entry
   and the backdoor bounce pass." Leave the technical text as the book's, but add "(the count is the book's US rule;
   under FIBA it is the space that matters)". `checksZh` likewise.
9. **Chinese: two errors the U14 review flagged are back, and one new one.**
   - "空中换手" (B phase 2, A phase 1) means changing hands in the air. The double pump is 空中拉杆 / 二次调整.
   - "防守人被挡在有球侧时做外弹掩护" (B phase 2, A phase 1): 外弹 is the screener's pop. The flare is 外拉掩护
     (反向掩护).
   - B phase 4: "越过中线（篮筐连线）" — 中线 is the half-court line. The rim line runs basket to basket, the long
     way. Use "越过篮筐连线（纵向中轴线）".
10. **Doc counts.** "Seven slots have no game" lists six, and six is right (ball handling 6 and 7, rebounding 1 to 2
    and 5, screening 7 and 8). So 45 slots name a game, not 44: 40 references to 39 library items (Shell Drill – 4
    on 4 twice) plus 5 to write. And "41 rest on the U14 map: 33 unchanged, 2 … 6 … and 2 that lose their game" does
    not add up; the two that lost their game are neither in the 33 nor the 6. Recount and state it plainly.

## Pathways

### U16 C: ok

- Entry 1, target 4 = level table. Targets 4 / 5 / 5 / 4.
- It is U14 C phase for phase, with the U14 review's corrected reasoning for the merged Introductory slots (the
  one-new-rung rule relaxed, as for ball handling 1 to 2 at U10, so stage 4 keeps two phases). It says so in the
  `note` and in the footwork, passing and shooting 1 to 2 gaps.
- Routines carry the previous phase; rebounding drops out of the routine when its next stage is a target (U10 C
  precedent).
- Block 3 forms for phases 1 to 3 are the team rungs' small games, not 5 v 5. That follows U14 C and Luther's U10 C;
  phase 4 builds to 5 v 5 through Additive transition.
- Nothing closed. Team defence stops at 4 although zones are open: right for a beginner class.
- Checks are observable.
- Phase 1 now has rebounding 1 to 2 as a third Block 3 item (two team rungs and a teaching point). That is a heavy
  Block 3, but it is the price of rebounding 1 to 2 having no game. Acceptable.
- Team offence 2 / inbounding is still not taught (doc question 6). Same as U14 C; Luther's call.

### U16 B: change (main changes 2, 4, 9)

- Entry 6, target 7 = level table. Four phases follow the template; U14 A (same span) is the right model.
- Phase 1: footwork 6, passing 6 (+ zone), shooting 6, screening 6. One target per area; screening 6 is new for a
  player from U14 B (which stopped at 5). Ball handling 6 as a Block 1 series is honest: it was introduced at U14 B.
- Phase 2: two targets (main change 4).
- Phase 3: shooting 7 part 2 (no game, as at U14 A), footwork 7, rebounding 7. Fine.
- Phase 4: the stage 7 games again. Fine (U10 C phase 4 pattern).
- Checks are observable. The phase 2 tennis-ball check is the corrected U14 one.

**B's team rungs reaching team defence and offence 7 to 8.** Acceptable, with Luther deciding:
- The letter allows it. The framework says the stages apply to the five individual areas and that screening and the
  team areas "go no further than the age rules allow". At U16 nothing is closed.
- The book supports it. Performance team defence says "There are not many new concepts offered in level four that
  were not already explained in level 3" (p.367): help the helper is the third part of the help-side rotation B
  already plays, and the 1-2-1-1 press variations extend team defence 6's 1-2-1-1 (p.288). Team offence 7 to 8 is
  secondary transition, weak-side play and strategy, which a stage-6/7 group can play.
- The cost. B and A then have identical team rungs, so A differs only in the individual areas and screening 8. Say
  that in the doc. If Luther caps B at 6, B phases 3 and 4 need team rungs; team defence 6's scramble part and
  team offence 6 with zone are the natural repeats.

### U16 A: change (main changes 2, 6, 7, 8, 9)

- Entry 7, target 8 = level table. Targets 4 / 3 / 3 / games again.
- Phase 1 secures stage 7 with all four gamed rungs. Fine.
- Phase 2 introduces ball handling 8, passing 8 and shooting 8 part 1; each has a game. Fine.
- Phase 3: footwork 8, rebounding 8 part 2, shooting 8 part 2. Part 2 of shooting has a game with main change 5.
- Phase 4 introduces screening 8 in Block 1 "from first" and checks it at the exit test. U14 A also put a new
  screening rung into its exit phase, so there is a precedent, but a rung introduced and tested in the same 20
  sessions deserves a line in the doc.
- Checks are observable, after main change 8.

## Slots

### Unchanged from the reviewed U14 map

Ball handling 1 to 2, 4, 5, 7; footwork 3 to 7; passing 1 to 2, 4, 5, 7; shooting 1 to 2, 4 to 7; rebounding 3 to
7; screening 3, 5, 6; team defence 1 to 2, 3, 4; team offence 4, 5. **ok.** The diffs against U14 are only
age-word edits ("U14" → "U16"), the U14 review's corrections, and:
- shooting 6: the range is now the FIBA 6.75 m line, and the DBB citation moved from p.8 (U13/U14) to p.9
  (U15/U16). Both are correct.
- footwork 7: the gap lost the reason the U14 review asked for (why the offensive half comes first: the Performance
  defensive pages repeat the Advanced ones; the offensive pages add pivots inside 2 on 2 to 4 on 4). Restore it.
- footwork 7 game note: "(both open at U16)" is garbled. Say "the plan's 30-second shot clock and its 'no switching
  off-ball screens' rule stay as written".

### Changed at U16

| Slot | Verdict | Change and proof |
|---|---|---|
| ballHandling.3 game | ok | 1 on 1 Dribble Battle (All-Star 3; also All-Star 12): every player dribbles, a point per knee touched, partners change every minute; loads: weaker hand, or a move before each tag, then a shield in threes. Keeping a low, protected dribble going wins it. It also appears in Starter 7, 9 and 12 (≈U10); say so in the note, since it is chosen as "not a young children's game". |
| ballHandling.6 game | ok (`null`) | The gap is honest: the guidebook (p.216–218) has drills only, and no MVP/All-Star ball-handling game uses two balls. |
| footwork.1–2 game | ok (half) | Line Battles (All-Star 6; 7, 10, 12): the attacker dribbles baseline to free-throw line as often as possible, the defender "works to stay in front … cutting off angles". Scored from the defender's side, the stance and slide win it. It serves the stance-and-slide half only (the note says so). It is not a Starter stop game, as the U14 review asked. |
| passing.3 game | ok | 1st to 50 (MVP 6; 12): 5 v 5, no dribbles, no screens, a steal, turnover or deflection gives the ball over, counts kept. "It's important for the offence to … make good passes under pressure": the stage 3 passes past a defender and stepping to meet the ball win it. The library item is tagged `rungs: ["teamOffence.1"]`; flag for the library. |
| passing.6 technical | ok | p.234–235 Skill 4 (pass fakes, penetrate and kick on ball reversal, the garden spot, anticipating seals and cuts), p.235–238 as at U14. Faithful. |
| passing.6 game | ok, add a note | 2 on 1 Post Passing Game (All-Star 6) serves the entry and personnel part. The new zone part has no Block 2 game; say in the note that it is played in B and A phase 1's Block 3, where the attack faces the named zone. |
| passing.7 | ok | Only the gap changed: doubles now from man and zone (p.329's post double "out of man or zone"). Correct. |
| shooting.3 game | ok | Shoot And Follow (All-Star 9, 11; Starter 1): the coach sets distance and shot type, shooters follow their shot, teams count makes over a set time. Makes from the set depth win it. The library item is the Starter version (same text). |
| screening.6 game | ok | Shell Drill – 4 on 4 with "the offence can only score off a screening action" (All-Star 5, read). The U14 review's correction, applied. |
| teamOffence.1 game | ok | 2 on 1 Bunch Spacing Game (All-Star 5; 11, 12): live once an attacker grabs the ball, the offence must spread at once, not "3 in a row"; the competitive version gives points for keeping spacing. Spreading out wins it. Better than 1st to 50 here. |
| teamOffence.6 technical | **change** | Main change 1. Otherwise faithful: p.299–300 Skill 5 (all zones look like a 2-3 on the baseline, dribble into the gaps, screen the zone, advance quickly, ball to the paint, the four vulnerable areas, skip passes, reverse through the post, move to the gaps, crash the boards); p.301 zone press ("very little dribbling against a zone press"). |
| teamOffence.6 game | ok | 5 on 5 Situational Play; the note now calls the zone and press situations the coach's extension. Correct. |

### New at U16

| Slot | Verdict | Change and proof |
|---|---|---|
| ballHandling.8 technical | ok | p.314–318: Skill 3 (position-appropriate scoring out of the team offence; relieving pressure — avoid five-second calls, use of the dribble to create a passing lane; splitting the double team "not quite in sync … or late", jab or shoulder, crossover through the trap, explode out, against presses and hard hedges; slicing the floor, primary and secondary); Skill 4 (full-court two-ball combinations; two balls into an entry to a V or L cut, outside hand to outside hand, the second ball kept alive). Faithful. See main change 8 for the count. |
| ballHandling.8 game | ok | Beating 2 Defenders (MVP 6, "Building Skills – Ball Handling"): from half court, 10 s to get a shot off against two defenders above the arc; keys "attacking a weaker defender, splitting if the defenders allow space, and creating space". Splitting two defenders wins it. All-Star 3's "1 on 1+1 Half-court" (beat a live 2 on 1 to the baseline in 10 s, scored) is a second candidate for the relieving-pressure piece if Luther wants one. |
| footwork.8 technical | ok (a reading) | p.325–326 (stance: feet wider than the shoulders, one hand low against the crossover, one in the passing lane, distance judged from player and ball; 360: push off the top foot, drop steps, the foot nearest the rim line inside the dribbler's, off-ball one hand to the ball and one to the man) and p.319–320 (changing feet into the ball screen, then urgent recovery; personal strengths with angles and teammates; discipline: contest with the outside hand without leaving the floor, no reaching). Faithful. The cited range 318–321 includes Skill 3, in-game adjustments, which the text rightly leaves out; cite 318–320. See "Readings". |
| footwork.8 game | ok (weak) | 1 on 1 – Cones (MVP 7; All-Star 6): both sprint to a baseline cone and back to the wing, 1 on 1, at most 3 dribbles, games to 4. Scored from the defender's side, getting into a stance from a sprint and keeping the attacker in front win it; changing the feet into a screen is not in it. It is the third defender-scored containment game in the map (footwork 1 to 2, 5, 8). Acceptable. |
| passing.8 technical | ok | p.332–337: Skill 4 (the one-hand transition bounce pass splitting two defenders, bounce near the defender's feet, at the waist in stride; the high-low pass, square up in attack mode, touch over the hand, to the target hand away from help); Skill 5 (score first; the read from shoulders meeting the screener: roller on a switch, popper with an overhead off the dribble or after a pivot, the relocating corner shooter); Skill 6 (front or reverse pivot on the wing; catch, chin, check in the post, reverse pivot away from a double, front pivot to a short jumper). Faithful. |
| passing.8 game | ok | 2 on 2 From High Low Flash (MVP 5, games to 4): the coach looks into a fronted post, the opposite block flashes high, catches, and the possession is live for ONE possession. Measured against the U14 standard: the forced part is the set-up, and the first live decision IS the rung (the high-low read against a fronted post), not general 2 v 2 play after it. That is the Using a Screen Shooting Game kind, not the 3 on 3 Dictated kind. Keep. |
| shooting.8 technical | ok | p.364–365 Skill 4 (second of the number: angles and spacing, work done before the catch, game speed) and Skill 7 ("Become a Marker" is the book's typo for maker; the text rightly says maker); p.359–363 Skills 3 and 5; p.365–366 Skill 8. Faithful. |
| shooting.8 game | ok, add part 2 | Contested Shooting Game (All-Star 10): the defender sprints as soon as the pass leaves the passer's hand; makes counted. The quicker release wins it. Part 2: main change 5 (Free Throw Golf, MVP 2, with its distraction load). |
| rebounding.8 technical | ok (a reading) | p.344–345 Skill 3 (designated spots for post, forward, wing; moving as the shot is released, hands above the shoulders, eyes on the angle) and p.345–346 (defensive overview, Skill 2 Red-White: stay low, hands up, knees bent, "use the rear end to block out the legs"). Faithful. See "Readings" and main change 6. |
| rebounding.8 game | ok (half) | Red-White Rebounding (p.346): elbow players shoot, baseline players block out, the two who get the ball go to the bottom; "if the block out is done correctly each time, those two players should always be the ones that go to the bottom lines". A king-of-the-court rotation without a score, like Square Rebounding at U12/U14. Blocking out wins it. Part 1 has no game (honest). |
| screening.7 technical | ok | p.347–349 Skills 1–2: eyes on defender and teammate, opposite the curl or step up; the slip (plant the top foot) against a cheating or hedging defender; the flare set up by faking the curl; the re-screen; the post-to-post screener turning back opposite the cutter; screening more than one player; screening the screener; the user's eyes on the defender, clearing for spacing, voice or signal; on-ball: slip two steps out on a hedge, pop or roll baseline on side screens, splitting a hedge low, the twist; the screener runs to set it. Faithful. |
| screening.7 game | ok (`null`) | Honest. 3 on 3 Dictated – Screen the Screener (MVP 3, 11) is the rejected kind; Slip Pass Drill (MVP 1, 2, 5) reads the defence without a score. |
| screening.8 technical | ok | p.350–353: one general method, kept intact, no scramble; Skill 1 (alert for the slip, warn, flat stance); Skill 2 (open toward the screener from the side, one step away); Skill 3 (blind screen: drop the baseline foot, pivot open, ball side, tag, drive the user into help, the screener's defender calls it loudly); Skill 4 (hedge: weak side takes the roller; side screen with baseline roll; baseline defenders open on a middle screen; same-position switches; post to post: switch under, stay over). Faithful. |
| screening.8 game | ok (`null`) | Honest. Nothing on the list isolates the blind screen or the five-player pick-and-roll rotation. |
| teamDefence.6 technical | ok | p.283–291 Skills 4–9, read in full: run and jump (help defender calls "switch", hands up against the high pass, head-down dribbler), the L trap, the four zones and when to use them, the baseline 2-3 look, man principles in a zone, all five moving on the pass, time and score (fouls to give, foul up three, under one second, man to zone late, press when behind), the four presses and the rules, inbounds defence, transition scramble. Faithful. |
| teamDefence.6 game | **change** | Main change 3. The half-court scrimmage (p.374–375, read: lose the ball five times, a score is not a lost possession, a defensive foul gives a point, an offensive foul is a lost possession) is the book's own scored game, and naming a zone for the whole possession is not the forced-then-live kind. Keep it for zones, and say it is the weakest pairing, as the doc does. For the scramble part, MVP 2 and 10's **Line Up Transition Defense Drill** (the defence starts 5 on 4 until a player sprints back; "the team with the set number of defensive stops first wins") is a game the transition scramble wins; worth naming in the note as the coach's option. |
| teamDefence.7–8 technical | ok | p.367–369: help the helper in three parts, taught 3 on 3 (top and wings, the top dropping to the opposite wing), the post as the helper with a perimeter rotation; moving on the pass's air time, communication; the 1-2-1-1 and its variations (rotate to a 2-2-1, stay with the inbounder, opposite defender on the inbounder, one and done, dropped to the half-court sideline or to half court), named so it can change quickly. Faithful. Add the Performance passing chapter's defensive half (p.337–341, denial) here; see "Readings". |
| teamDefence.7–8 game | ok (weak), for Luther | Shell Drill 5 On 5 – with Post (All-Star 6, 11; MVP 11): pass and cut, no screens, live after five passes, "post defense and how to help with a post player". No forced action, so it passes the U14 standard. But stops come from all team defence, and it is nearly team defence 4's game (Shell 4 on 4) with a post added. The All-Star 5 load "the offence can only score from a drive and kick out" would make help-the-helper rotations decide it; that load belongs to the 4-on-4 shell, so it would have to be labelled the coach's extension. Offer it to Luther; do not apply it silently. The 1-2-1-1 press: main change 2. |
| teamOffence.7–8 technical | ok | p.370–378 Skills 1–6: the secondary break scores more often, the ball centred, the rim line, one more pass; advantage/disadvantage at speed, two passes ahead; weak-side play; half- and full-court scrimmaging; the four competitive warm-ups with their goals; strategy. Faithful. |
| teamOffence.7–8 game | ok | Laker Drill (p.372–373; also p.290–291, read): 4 on 4, on any change of possession the player who gets the ball attacks the other way with three new players; made baskets not inbounded; "Keep score so there is a winner". Getting the ball to the middle and thinking two passes ahead wins it. |

## Readings (footwork 8, rebounding 8, and two unplaced chapters)

- **Footwork 8 = the Performance footwork chapter's defensive half (p.325–326) + the ball-handling chapter's
  defensive principles (p.319–320).**
  - The first half follows from footwork 7 (accepted at U14), and the ladder's single 5-to-8 entry names
    "defensive stance and 360-degree movement". Fair.
  - The second half is the drafter's addition. The content is real and fits (it is on-ball defensive footwork).
  - But it is inconsistent across ages. The Foundational and Advanced ball-handling chapters also end in
    "Defensive principles" (PDF 63 = printed 122–123; PDF 111 = printed 218–219), and no slot at any age cites
    them. Placing only the Performance set is a one-off. Either place all three (Foundational → team defence 3,
    Advanced → footwork 5, Performance → footwork 8) or keep footwork 8 to p.325–326. For Luther (doc question 4).
- **Rebounding 8 = designated areas (Offensive Skill 3) + Red-White block-outs (Defensive Skill 2).**
  - It follows the book's order, and rebounding 7 takes War, so the split is consistent. Fair.
  - The ladder entry names tipping, out of the area and assigned areas, not block-outs. So the part the ladder
    names gets no game, and the part it does not name gets Block 2. Acceptable as a reading, but then the
    designated areas need their technical work in Block 1 (main change 6).
- **Passing 8's unplaced denial half (p.337–341).** There is a precedent for placing it: U12 and U14 team defence 5
  cite "Advanced, Passing and Receiving — Defensive Principles, Skill 4: Post Denial". The Performance denial skills
  belong in team defence 7 to 8 the same way. Recommend that, rather than a ladder change.

## Reuse

All 177 keys exist and each is listed for the slot whose work it is. **Nothing to drop.**
- The U8-filed items are USA Basketball Introductory work, age-neutral (as the U14 review found).
- Four mini-guide exercises remain: `U8|routine|Basic passes: against the wall, then in two lines` (passing 1 to
  2) and `U10|routine|Passing and catching on the move`, `U10|routine|Pass into the run behind an obstacle`
  (passing 4). All three are plain passing forms, fine at 14–15, and consistent with the draft dropping only the
  mini guide's games and its young-children set-ups.
- The items new to this map (`Beating 2 Defenders`, `1 on 1 – Cones`, `Line Battles`, `Zig Zag Defensive Slides –
  with Dribbler`, `High Low Passing Drill`, `2 on 2 From High Low Flash`, `Slip Pass Drill`, `BIGS: Pick & Roll
  Reads-Rotation`, `Contested Shooting Game`, `Shell Drill 5 On 5 – with Post`, `2 on 1 Bunch Spacing Game`,
  `Shoot And Follow`) each match their slot; read in the library and in the plans.
- If main change 5 is taken, Free Throw Golf (MVP 2) is a new game to write (not in the library).

**For the library (not the draft's to fix):**
- `U16|smallGames|1st to 50` is tagged `teamOffence.1`; at U16 it is passing 3's game.
- `U10|compete|Shoot And Follow` has no `suits` or `rungs`.
- Still open from U14: `U10|routine|Half-court spacing and motion with screens` (screens in a U10-filed item) and
  `U12|compete|Pivot 1 on 1` tagged `footwork.6` but used for footwork 3.

## For Luther

1. **B phase 2 with two Block 2 targets** (ball handling 7 and screening 7 have no game). Accept as an exception?
2. **B's team rungs up to 7 to 8.** Allowed by the framework, and the book says level-four team defence adds little;
   but B and A then share every team rung. Keep, or stop B at 6?
3. **Shooting 8 part 2's game:** Free Throw Golf with its distraction load, for the free throw under pressure?
4. **Footwork 8:** add the ball-handling chapters' defensive principles at all three levels, at none, or (the draft)
   at the Performance level only?
5. **Passing 8's denial half:** into team defence 7 to 8, as the Advanced post denial went into team defence 5?
6. **Team defence 7 to 8's game:** the shell drill as it is, or with the drive-and-kick load as your extension?
7. **Team defence 6:** the half-court scrimmage for zones (the draft's weakest pairing), with presses and run and
   jump in the full-court scrimmage?
8. **The FIBA closely-guarded rule:** the book's "reset the five-second count" does not exist for a dribbler under
   FIBA; the A check drops it.
9. **Screening 8 introduced and tested in A's exit phase.** U14 A did the same with screening 6.
10. The doc's own questions 1, 3 and 6 stand as written.
