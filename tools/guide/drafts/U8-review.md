# U8 draft — independent review

2 Dec 2026. Reviewer: Claude (not the drafter). Read: BRIEF.md, TERMS.md, FRAMEWORK.md, U10_PROGRAMS.md,
the U8 draft (U8_PROGRAMS.md, pathways U8-C/B/A, slots/U8.json, U8-reuse.json), ages.json, Luther's
ACTIVITY_LIST_U8_U10.md. Pages opened: mini guide PDF 42, 44, 55, 57, 62, 63, 65, 66, 86, 95–97, 100,
103, 105–108; FIBA mini manual (EN) PDF 33, 40, 41 and (ZH) PDF 33, 41; USA Basketball PDF 96–98,
100–103; Jr. NBA Rookie Plans 6 and 10. Library items: every key the slot map names.

**`python3 tools/guide/gen.py --check` passes** ("ok: 3 age(s) of slots, 9 pathways"). `--report`: all
25 U8 slots have technical work and a game in the library.

**Overall:** the draft is sound and follows the U10 method closely. Nothing closed at U8 reaches a rung,
a game or a pathway. All three replacement games are real, at the cited pages, and the target skill wins
them. The changes below are small: one contradictory phase check (B 4), one wrong age in a gap note,
two wrong numbers in a pathway note, two reused items that should go (Cutthroat, Motion concepts), a
mis-placed FIBA citation, and three choices Luther should see because his own U8 list points elsewhere.

---

## 1. Pathways

### U8 C — ok, with two wording changes

Entry 1 / target 2 = level table. Four phases, purposes bent and the bend explained in `note` (one level
in a season, so half U10 C's pace) — faithful to the U10 method. At most one new rung per area per phase;
the routine carries the previous phase's rungs; Block 3 forms are 3 v 3 (Hoop ball three a side,
Team-Tordribbeln 2 v 2 / 3 v 3, 3-3+1, then 3 v 3 with no sideline passers — mini guide PDF 106, "2-2 oder
3-3. Es gibt keine zusätzlichen Passgeber"). Checks are observable and fit 5–7-year-olds.

Observations (no change required):
- Phases 3 and 4 have one new target (Rebounding 1–2) and none, plus "the stage 2 games again". Below the
  framework's "three to five targets", but this is exactly U10 C phase 4's pattern ("Rebounding 3. The
  stage 3 games again"), so it follows Luther's method. Rebounding waits until phase 3 because Nachsetzen
  needs shooting at a hoop, which arrives in phase 2 — defensible; say so in the doc.
- Phase 4's teaching point repeats Team defence 1–2 from phase 2. Allowed; Luther may prefer a different
  rung (U10 C phase 4 moved to Team defence 3, but C's team areas stop at 2 under the drafter's reading).
- Phase 4 borrows the `teamOffence.4` slot only for its game (`gameOnly`), although C's team areas stop at
  stage 2. Honest in the doc; acceptable while there is no "mini game" slot.

Changes:
- **Phase 3 check:** the purpose is "Stage 2 against a defender", but no check mentions a defender. Change
  "Keeps the stage 2 dribble, stop, pass and shot in the harder games." to "Keeps the stage 2 dribble,
  stop, pass and shot in the harder games, with a defender in front." (same in checksZh).
- None other.

### U8 B — change (phase 4 check and rule contradict each other)

Entry 2 / target 3 = level table. Phase 1 secures stage 2 in every individual area (5 targets), phase 2
introduces stage 3 (4 targets), phase 3 applies it against a defender (4 targets), phase 4 3 v 3 — the
template. The split of stage 3 across phases 2 and 3 mirrors U10 B's split of stage 4 and is explained in
`note`.

Change:
- **Phase 4.** The form plays Kontinuum "with equal numbers, 3 v 3", and the last check is "Uses a numbers
  advantage to score in the continuous game". With equal numbers there is no advantage (mini guide PDF 107:
  the base form is 3-1, the harder forms 3-2+1 and 3-3). The check is also a Team offence 3 check while
  the phase's team rung is Team defence 3. Replace the check with: "Gets between the attacker and the
  basket and stays there when the continuous game is played 3 v 3." Keep the rule. (The guide adds that
  the equal-numbers form is for advanced players — "erst bei fortgeschrittenen Spielern" — which a U8 B
  group at stage 3 can be; mention it in the doc.)
- Phase 3 (and A phase 2): see the Defence wins championships note in §2 — add the mini guide's U8
  contact rule to the slot.

### U8 A — ok, with one note fix and one wording fix

Entry 3 / target 4 = level table. Structure = U10 B moved down one age group, with U8's team rungs
(Team offence 3 → Team defence 3 → Team defence 4 + Rebounding 4 → Team offence 4) and 3 v 3 forms
(Kontinuum 3-3-3, 2 v 2, Transition-Kontinuum 3-3-3-3, 3-3(+2) then 3 v 3). Targets 5 / 4 / 3 / 0, one
new rung per area, routine carries the previous phase. Checks observable.

Changes:
- **Pathway `note`:** "The German federation introduces most stage 4 skills at 10 to 13" is wrong against
  FRAMEWORK.md's own table: crossover and either-hand lay-up at U10 second year (age 9), behind the back
  and between the legs at U12 first year (10), spin dribble and overhead pass at U12 second year (11),
  give and go at U10 second year (9). Write "at 9 to 11 (U10 second year to U12 second year)". The doc's
  "U10 (second year) to U12" is right.
- **Phase 3 game text:** "Rebounding 4 inside the continuous game" is ambiguous — the phase's game is
  Transition-Kontinuum, while the `rebounding.4` form resolves to its slot's game, Kontinuum (p.105). Write
  "Rebounding 4 as a teaching point inside Kontinuum 3-3-3" (as U10 B phase 3 does), so the coach knows
  Block 3 has two games.

---

## 2. Age rules and the three replacement games

Nothing closed reaches U8: no screen, hand-off, double team, zone or shot clock in a rung, a technical
text or a game. The two places where a source goes further are handled: Half-court spacing's five-player
option (wings screening) and FIBA p.41's post-entry screen are both excluded in the `teamOffence.4` gap;
USA Basketball's 4-on-4 rotation (PDF 97: "This may end up in a trap situation") is cut off by stopping at
3 on 3.

The replacements — all three **ok**:
- **Hoop ball** (FIBA mini manual p.31, PDF 33 EN and ZH): "a game for two small teams … you could play
  with 3-7 players per team". Teams score by passing to a teammate in a hoop, so getting open and moving
  the ball win it. Real, at the page, three a side allowed. (But see §6: Luther's own U8 list has two
  three-a-side precursor games from the mini guide, and he put Königsball on it.)
- **Defense Wins Championships!** (Jr. NBA Rookie Plan 6): 2 v 2 in a half court, coach as outlet; "The
  only way to score in this game is on defense" (steal or defensive rebound). The target skill wins it.
  **Change to the slot note:** add the mini guide's U8 rule (p.98, PDF 100: "ein nahezu körperloses Spiel
  … Schlagen des Balles aus den Händen oder Reißen … nicht erlaubt") — "Steals by interception only; no
  slapping or ripping the ball from hands (mini guide p.98)." The Jr. NBA page does not say this.
- **Rock, Paper, Scissors Game** (Jr. NBA Rookie Plan 10): the winner pivots and dribbles to the hoop for
  a lay-up with the loser chasing; a made lay-up scores. Real, at the plan. The lay-up wins the point, but
  rock-paper-scissors decides who shoots, and it pairs only the lay-up half of Shooting 4 — the doc says
  so. ok.

Shooting under pressure at U8 (for Luther, not a rule break): the mini guide's shooting chapter (6.3.1,
PDF 57) says minis' shooting games should put many shots first and time pressure last, or a quick shove
becomes the habit. Luther's own list files Bump and Touchball under "shooting under pressure" (U10) and
Around the world, Jackpot, Roulette and Nachsetzen under "shooting without pressure" (U8). See §6.

---

## 3. Slots, one by one

| Slot | Verdict | Change / why |
|---|---|---|
| ballHandling.1–2 | ok | U10's, Luther's U8 list (p.34–37, Kastenball p.70). |
| ballHandling.3 | ok | Stationary work suits 6–7-year-olds at stage 3. The note's "there is no elimination in the basic game" is not in the text (PDF 42 gives no rule either way); write "the guide gives no elimination; play without it". |
| ballHandling.4 | ok | Wächterspiel is an individual game (PDF 95) on Luther's U8 list. |
| footwork.1 | ok | |
| footwork.2 | ok | |
| footwork.3 | ok | Sternschritthasche is a partner game (PDF 44). |
| footwork.4 | ok | |
| passing.1 | ok | |
| passing.2 | ok | |
| passing.3 | ok | Tigerball is 3 + 1 (PDF 55); the soft-ball note is the guide's own material list. |
| passing.4 | ok | Three-player weave, 2 on 1, 3 on 2 fit three a side; the gap note is honest. Doppelpass gives 3 to 5 a side (PDF 86). |
| shooting.1 | ok | |
| shooting.2 | ok (inherited issue) | The slot cites mini guide p.60, but its game item `U7|routine|Around the World` is the Start Coaching version (Plan #3, p.24). Same mismatch in U10's slot — for the library writers, not this draft. |
| shooting.3 | ok, Luther's call | Bump without elimination (PDF 63) is real; it is a time-pressure game (§2, §6). |
| shooting.4 | ok | "From age seven" is right: PDF 57, "Auch mit sieben Jahren kann man Kindern schon die Grundformen des Korblegers beibringen"; the box exercise is PDF 66. |
| rebounding.1–2 | ok | |
| rebounding.3 | ok, Luther's call | Touchball (PDF 65) is a race; fits Rebounding 3's "score after your rebound". |
| rebounding.4 | ok | Block 3 teaching point only, A only. |
| teamDefence.1–2 | ok | Team-Tordribbeln gives 2-2 (3-3) (PDF 96). |
| teamDefence.3 | **change** | Add the contact rule to the game note (§2). Technical items are 1 v 1 and wing denial — suit A/B at stage 3. |
| teamDefence.4 | ok | Gap note is honest: USA Basketball PDF 96 builds help side 2 v 2 → 3 v 3, and PDF 97 rotation "should start with two on two … Progressing to three on three … The four on four allows for the full rotation". Stopping at 3 on 3 is a real stage of the drill. Three on two with a trailer (PDF 98) is three a side. Transition-Kontinuum 3-3-3-3 (PDF 108) fits. |
| teamOffence.1 | **change** | FIBA p.39's alignments are not Team offence 1 work: they are listed for "pass and cut, back door cuts, driving from the wing, flash cuts, high/low post" — Team offence 4. Only the page's first sentence ("Young players … move closer to the ball instead of 'spacing' themselves") supports TO1. Rewrite the text's second sentence as "In 3 v 3, young players move toward the ball instead of spacing out (FIBA manual p.39)." and keep the source with ref "5.3 3x3: spacing". Move "the 3 v 3 alignments" to teamOffence.4 (and the doc's new-item list: alignments belong to Team offence 4, not 1). Game: see §6. |
| teamOffence.2 | ok | 3-3+1 is on Luther's U8 list (PDF 105). |
| teamOffence.3 | ok | Lane responsibilities' three-line stage (two wings + baseline) is a real stage of the drill (USA Basketball PDF 100: "The drill continues with three lines"); the gap is honest. Advantage opportunities is 2 v 1 / 3 v 2. Kontinuum 3-3-3 (PDF 107). |
| teamOffence.4 | **change** | (a) Gap note says "at **U10** use the exchanges only" — copied from U10. At U8 the five-player expansion is out entirely: write "Half-court spacing with basket cuts starts with three players (top and two wings) and expands to five, with the baseline players exchanging or the wings screening for them; at U8 stop at three — the screen is closed before U14." (USA Basketball PDF 101.) (b) Drop **Cutthroat** from libraryKeys: the book's drill is "teams of four" (PDF 102) — a four-a-side game at a 3 v 3 age, which the brief's rule 4 forbids reusing. If Luther wants it played three a side, that is an adaptation for him to approve, then a gap note. (c) Drop **Motion concepts**: the item is a skill description with no drill set-up, built on five-player sets ("a point guard, two wings and two baseline players", "five-out", PDF 103); the only U8-relevant line is "easier taught from a three on three situation", and the FIBA 3x3 page (p.38) the slot already cites is the actual U8 work. Leave the slot with "Half-court spacing with basket cuts" only until the FIBA 3x3 item is written. |

Every reused technical item was checked against its source page; none of the others builds past three a
side in a way the slot does not already stop.

---

## 4. Reuse keys

All 122 keys in U8-reuse.json and all 126 slot-map references exist in tools/library/items/*.json, and
each is that slot's work. Every slot key is in reuse.json and vice versa. Four keys serve two slots
(Running, Pivoting, and Body Control: footwork.1 + .2; Basic passes: passing.1 + .2; Form shooting
progression: shooting.1 + .2; Continuous game, three teams: rebounding.4 + teamOffence.3); reuse.json's
shape holds one slot each, which only matters if anything reads that `slot` field — harmless for `suits`.

**Drop (from teamOffence.4's libraryKeys and from U8-reuse.json):**
- `U10|compete|Cutthroat` — teams of four.
- `U10|routine|Motion concepts` — five-player sets, no drill.

Keep with honest gap notes: `U10|routine|Half-court spacing with basket cuts` (three-player form exists),
`U10|routine|Lane responsibilities in transition` (three-line stage exists),
`U10|routine|Rotation defence: over and down` (3-on-3 stage exists).

---

## 5. U8 A's pace

The draft is **faithful to the level table** (Luther's): entry 3, target 4, and stage 4 taught in full —
speed dribble, crossover, retreat crossover, hesitation, then behind the back, between the legs, spin;
four-corner passing to the three-player weave and 3 on 2; lay-ups, shooting off a pass and off one
dribble, a free-throw routine. Nothing is quietly dropped to suit the age, and the pathway flags the pace
as the pilot's question. Against the German timing (FRAMEWORK.md's table) this asks 6–7-year-olds for
skills Germany introduces at 9 to 11 — two to four years earlier, more than the "about two age groups"
the framework says of the A column in general. The framework's answer (level table stays, watch A) holds;
only the note's ages need fixing (§1).

---

## 6. For Luther

1. **Team offence 1's game.** The draft replaces Königsball (teams of 4 to 7) with FIBA's Hoop ball. But
   Luther's own U8 list has Königsball as a U8 Block 3 game, the library item `U8|game|King ball` already
   suits U8, and the same list has two mini-guide precursor games that allow three a side: **Basketball-
   Rugby** (p.100, teams of 3 to 7) and **Reboundball** (p.99, teams of 3 to 7). Options: keep Hoop ball;
   keep Königsball as U10 does; or take Reboundball (it also keeps the basket in play — Hoop ball has none,
   which the doc notes). The draft did not consider the two mini-guide games.
2. **Shooting under pressure at U8.** Bump (Shooting 3) and Touchball (Rebounding 3) are time-pressure
   games; the mini guide (PDF 57) and Luther's U8 list put calm shooting first at this age. A same-source
   alternative for Shooting 3 is **Jackpot** (p.60, PDF 62: "Konzentriertes Werfen ohne Zeit-/
   Gegnerdruck"; makes win it) — it is on Luther's U8 list but has no library item yet. They reach only
   U8 B and A at stage 3, so keeping U10's games is defensible.
3. **Kontinuum, Transition-Kontinuum and 3-3(+2)** are on Luther's U10 list, not his U8 list. The mini
   guide's chapter 8 covers "U 8 bis U 12" and gives each a 3 v 3 form, so they are legal at U8; their
   harder forms are "for advanced players" (PDF 107, 108).
4. **Team areas tied to the track's target stage** (C ≤ 2, B ≤ 3, A ≤ 4) is the drafter's reading. The
   framework only limits team areas by the age rules; U10's programs happen to match the same reading.
5. **ages.json** has no `gameFormatZh` for U8 (the draft says so; not this review's file).
6. **Inherited from U10**: shooting.2's game cites the mini guide while its library item is Start
   Coaching's Around the World.

---

## Main changes wanted (summary)

1. U8 B phase 4: replace the check "Uses a numbers advantage to score in the continuous game" (the form is
   equal numbers, and it is a team offence check under a team defence rung).
2. slots/U8.json teamOffence.4: fix the "at U10" gap note; drop Cutthroat (teams of four) and Motion
   concepts (five-player sets, no drill) from libraryKeys and from U8-reuse.json.
3. slots/U8.json teamOffence.1: cite FIBA p.39 for the spacing sentence only; the alignments belong to
   Team offence 4 (and the doc's new-item list).
4. slots/U8.json teamDefence.3: add the mini guide's U8 contact rule (steals by interception only).
5. U8-A note: German ages are 9 to 11, not 10 to 13. A phase 3 text: name Kontinuum for Rebounding 4.
6. U8 C phase 3 check: mention the defender. ballHandling.3 note: drop the unsupported "no elimination"
   claim.
7. Doc: add the Luther items in §6 (Königsball/Reboundball/Basketball-Rugby; pressure shooting/Jackpot).
