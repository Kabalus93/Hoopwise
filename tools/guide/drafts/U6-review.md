# U6 draft — independent review

2 Dec 2026. Reviewer: Claude (not the drafter). Read: BRIEF.md, TERMS.md, FRAMEWORK.md, U10_PROGRAMS.md,
HANDOFF.md ("Decisions already taken"), U8-review.md, ages.json (U6), the draft (U6_PROGRAMS.md, pathways
U6-C/B/A, slots/U6.json, U6-reuse.json). Pages opened: FIBA mini manual (EN) PDF 4, 5, 12–36, 41–43 (=
printed 2, 3, 10–34, 39–41) and (ZH) PDF 21, 24, 27, 33 for alignment; USA Basketball PDF 30, 34–38,
44–45, 49–54 (= printed 56–57, 64–76, 84–87, 94–105); DBB mini guide PDF 44 (Sternschritthasche) and 72
(Kastenball); Jr. NBA Rookie Plans 1, 3, 4, 5, 6, 7 (and a pivot search of all twelve). Library: every key
the slot map and U6-reuse.json name.

**`python3 tools/guide/gen.py --check` passes** ("ok: 6 age(s) of slots, 18 pathways"). `--report`: 17 of
19 U6 slots have technical work and a game in the library; ballHandling.1's game is "to write";
footwork.3's game is a GAP.

**Every library key exists** (all 90 in U6-reuse.json; every key in the slot map is in reuse.json).

**Overall:** sound, faithful to the U10 method, honest about where it bends. Nothing closed at U6 reaches
a rung, a technical text or a game (no screen, hand-off, double team, zone or shot clock; FIBA p.41's
trapping is excluded). Every FIBA page cited is right, and the English and Chinese editions align (PDF =
printed + 2 in both). The main change is selection rule 2: **Footwork 3 gets a game** — Jr. NBA Rookie
Plan 7's 5 Pass Knockout, scored the plan's own way (a pass off a pivot = 2 points). The rest is small: a
better ball handling 1 game that needs no new item and no dribble, one wrong page, one imprecise reading
of USA Basketball p.56, two technical items that need an "across the court / 2 on 1" limit, and points for
Luther about dribbling in U6 C.

---

## 1. Pathways

### U6 C — ok (one point for Luther)

Entry 1 / target 1 = level table (ages.json `C: [1, 1]`). Four phases; the bend (one stage stretched over
a season: stage 1's rungs over phases 1–2, harder games in 3, the across-court game in 4) is explained in
`note` and in the doc — the mirror of U10 C's bend, honestly stated. Phase 1: three targets; phase 2: two
new targets plus the phase 1 games again; phases 3 and 4: no new rung ("games again"). Below "three to five
targets" in 2–4, but that is U10 C phase 4's and U10 A/B phase 4's pattern and the level table leaves no
other rung to teach — acceptable. At most one new rung per area; routine carries the previous phase's
rungs; Block 3 forms are FIBA's U6 games (Hoop ball — modified game without baskets, p.31; Fisherman,
p.19; then 3 on 3 across the court, p.33/41) with one team rung each. Checks are observable for 4–5-year-
olds ("stops at once on a signal", "throws up to a target above them", "gets between a runner and the far
line").

For Luther (no change required): U6 C never teaches the dribble (stage 2), yet three of its games are
played dribbling: Fisherman (p.19, item 14: "the fish must dribble"), the across-court game, and — in the
draft — the hand-back relay's last player. FIBA lets this age dribble freely, one or two hands, stopping and
restarting (p.10, item 7), so it is sourced, and the doc says so. If Luther wants C's games ball-in-hand,
see the ball handling 1 change below (removes one of the three); Fisherman and the game stay dribbled as
printed.

### U6 B — ok

Entry 1 / target 2 = level table. Phase 1 secures stage 1 (4 targets), phase 2 introduces stage 2 (4),
phase 3 rebounding 1–2 plus the stage 2 games harder, phase 4 the across-court game — U8 C one age group
younger, as the note says; splitting by rung (BH 1 then BH 2) is cleaner than U8's split inside one slot.
Routine carries correctly; team rungs TO1 → TD1–2 → TO2 → TD1–2 stop at the target stage. Checks
observable.

Observation: phase 3's "keeps the stage 2 skills with a chaser or a defender in front" sits against USA
Basketball's Introductory overview ("teaching defense on the basketball is neither applicable nor
recommended", p.70; "defending the pass is neither applicable nor recommended", p.84), but FIBA's "Adding
defence" (p.30) supports contested play at this age and the draft keeps defenders as chasers. Fine.

### U6 A — change (Footwork 3 needs its game; see §2), otherwise ok

Entry 2 / target 3 = level table. Marked **HoopWise original structure** in `summary`, `note` and the doc
heading, with the reason (handoff decision) — requirement met. Structure = U8 B one age group younger:
phase 1 secures stage 2 (5 targets), phase 2 introduces stage 3 first halves + Footwork 3 (4), phase 3 the
second halves + Rebounding 3 (4), phase 4 the across-court game. One new rung per area per phase; routine
carries; team rungs TO2 → TO3 → TD3 → TD3 in the game.

Changes:
- **Phase 2 Footwork 3 target text:** replace "Footwork 3 (technical work only: the rung map has no game for
  it at U6)." with "Footwork 3." once the slot has its game (§2). Same in the doc's A table ("Footwork 3
  (technical work only — no game)") and remove "Footwork 3 has no game at this age (an honest gap in the
  rung map)." from the pathway `note`.
- **Pathway `note` and the doc's "Why it is marked HoopWise original":** "USA Basketball places its
  Foundational level in the Fundamentals stage (about 6 to 9, p.56)" is imprecise. p.56–57 (PDF 30):
  Fundamentals (6–9) is "Found in Introductory & Foundational Levels"; Learning to Train (8–12) is "Found in
  Foundational Level". Write: "USA Basketball's Foundational level holds its Fundamentals (about 6 to 9)
  and Learning to Train (8 to 12) stages (p.56–57)". The conclusion (Foundational content is older than
  U6) still holds.

Observation: phase 3's Block 3 game (Defence wins championships, 2 v 2 in a half court) is not the
across-court format; U8 B and U10 C/B also use small-sided games in Block 3, so it follows the method.

---

## 2. Selection rule 2 — Footwork 3 in U6 A phase 2

**Decision: Footwork 3 stays a U6 A phase 2 target, paired with 5 Pass Knockout (Jr. NBA Rookie Plan 7).**

The drafter searched the FIBA manual and Rookie Plan 4 and found nothing won by the pivot. Rookie Plan 7
has it. Its "Footwork and Conditioning" section is the **Reverse Pivot Drill** followed directly by
**5 Pass Knockout**: teams of 3–6, the offence tries to complete 5 passes "using pivots and cuts. No
dribbling allowed"; the plan's DELOAD: "**Passes completed off a pivot are worth 2 points** and all other
passes are worth 1 point." In that scoring the pivot is what wins points, which is what rule 2 asks. It
suits 4–5-year-olds as far as any game for stage 3 does: small teams, no dribbling, keep-away — the kind
of game the FIBA manual itself recommends for young players ("keepings off", 3.5 item 3, p.16; "do not allow
dribbling", p.25) — and the FIBA manual says the ball carrier must protect the ball "by moving the ball or
pivoting" (p.30). A library item already exists: **`U8|game|5 Pass Knockout`** (its variations include the
2-point pivot deload).

New `footwork.3` game:
```
"game": {
  "name": "5 Pass Knockout, pivot scoring",
  "nameSource": "5 Pass Knockout (deload: passes off a pivot worth 2 points)",
  "source": "jrnba",
  "page": "Rookie Practice Plan 7",
  "libraryKey": "U8|game|5 Pass Knockout",
  "note": "3 v 3, no dribbling. A pass made off a pivot scores 2, any other pass 1 — the plan's own deload scoring — so pivoting front and reverse to open a passing lane is what wins. The plan lets defenders tap the ball; at U6 play FIBA's No grab rule (p.34): passes intercepted, never the ball taken from hands. Pivots without the ball's protection in mind are still 1-point passes."
}
```
Drop the `gap`; add `U8|game|5 Pass Knockout` to U6-reuse.json (`slot: footwork.3, role: game`). Update the
doc's rung map row ("**None — gap.**" → "5 Pass Knockout, pivot scoring (Jr. NBA Rookie 7)"), the Choices
entry, and the "Footwork 3 has no game" gap bullet.

If Luther judges a Rookie game too old for 4–5-year-olds (as he may for Rookie 6 too), the fallback is to
take Footwork 3 **out of U6 A's targets** altogether — not to keep it as a game-less Block 2 target, and not
to use Sternschritthasche (DBB p.42, not marked for very young children). Promotion depends on ball
handling, passing and shooting only, so A's exit is unaffected. (Hoop Ball, p.31, "provides an excellent
opportunity to practice stopping and pivoting" but is won by passing into the hoop; Coach Says Pivot,
Rookie 4, is won by listening; FIBA's Corner Passing, p.28 items 6–7, is a relay won by speed — none of
them qualifies.)

---

## 3. Slots, one by one

| Slot | Verdict | Change / why |
|---|---|---|
| ballHandling.1 | **change (recommended)** | Technical ok (USA p.64–67 skills 1–3; FIBA p.10 items 1–2, 5, 8; p.11 items 9–10, 22; Rookie 1). Game: the hand-back relay is real (FIBA p.25, 4.4 item 5, the sideways hand-back form), but it sits in the passing section, its last player dribbles to the front (stage 2, in U6 C which never teaches the dribble), and it needs a new library item. Rookie Plan 1's **Around The World Wraps, competitive load** — "Pair players up and challenge them to see who can complete 10 wraps first" — is won by exactly this rung's skill, has no dribble and is already in the library (`U6|routine|Hot Ball (Taps) and Around The World Wraps`, variation "Competitive load (wraps)"). Make it the game: name "Wraps race", nameSource "Around The World Wraps (competitive load)", source jrnba, page "Rookie Practice Plan 1", libraryKey that item. Keep the hand-back relay in the doc as a Block 1 small-game option. Then the doc's "New library item needed" list is empty. If Luther prefers a team game, the relay stays ok as drafted. |
| ballHandling.2 | ok | USA p.67–69 skills 4–5; FIBA p.10 item 7, p.11 item 26, p.12 items 10–11, p.17 items 8–9 — all as cited. Kastenball (DBB p.70, PDF 72): "Sehr gutes Spiel für sehr junge Kinder und absolute Anfänger" — the one justified DBB use. Description right (dribble one ball at a time into the other box; no knocking away or intercepting). |
| ballHandling.3 | ok, fix page | Technical = U10's. Touch game: the "most touches in a set time wins" rule is FIBA **p.13** (3.2 Coordination item 4, PDF 15), the dribbling version p.16 (3.4 Speed item 3, PDF 18). The slot's `page` says "16" only → **"13, 16"**. Pairing is a stretch (BH 3 is mostly stationary; the game is dribbling on the move while protecting the ball, closer to BH 3's "triple threat against a partner" only in spirit) — the doc already says so; acceptable in an original structure. |
| footwork.1 | ok | USA p.70–72; FIBA p.13 balance items 5, 8. Jump Stop Game (Rookie 1): base form is without a ball, the ball is the plan's technical load — the slot reads it right. |
| footwork.2 | ok | USA p.72–74 (footwork skill 3; defensive principles skills 1–2) ✓. 1-2-3 Stop (FIBA p.19, item 17) ✓ — each player has a ball and dribbles, fine in B phase 2 (dribble introduced the same phase) and A. Alternative worth naming in the doc: the **Statue Game** (FIBA p.17, item 6) — the coach names jump stop or stride stop and "players that use the wrong stop also lose a point", i.e. it is won by the jump stop this rung names. Either qualifies. |
| footwork.3 | **change** | Game = 5 Pass Knockout, pivot scoring (§2). Technical ok (USA Foundational; FIBA p.18 item 11 stop-and-face, front or reverse pivot, as cited). |
| passing.1 | ok | USA p.74–76, 80–82; FIBA p.14 items 21, 25; Rookie 3 (and 1) wall passing. Knock the coin = p.14 item 18 exactly. |
| passing.2 | ok | USA p.76–79, 82–83; FIBA p.25 item 2 (printed "Paris Passing": cut back, catch with a stop, pivot) ✓. Timed passing p.15 item 6, "Initially do without defence" ✓. |
| passing.3 | ok | Defender in the middle p.16 item 1 ✓; the barrier note (p.25) and No grab (p.34) ✓. |
| shooting.1 | ok | USA p.86–95 skills 1–4; FIBA p.21 ("best if targets are above the players … do not encourage the players to push up!") ✓. The source gives Target throw no winner; "hits counted" is the coach's scoring — say so in the note ("the manual gives no scoring; count hits"). |
| shooting.2 | ok | USA p.95–96 skill 5; FIBA p.21 "Keep them close" ✓. Every touch scores = p.21 items 2 and 6 (2 / 1 / ½ points, first to a set score) ✓; p.33 ring-net-backboard ✓. |
| shooting.3 | ok | Crocodile p.22 item 9 ✓. |
| rebounding.1–2 | ok | USA p.84 skill 1 ✓ ("this is not to be done at the Introductory Level … simply learning how to grab the basketball"); FIBA p.22 item 18 ✓. Self-Toss Rebound competitive load (Rookie 5) quoted correctly; the contact caution is right. |
| rebounding.3 | ok | 21 (p.22 item 10): the rebound caught before it bounces earns a second shot ✓. |
| teamDefence.1–2 | ok | USA p.96–98; FIBA p.30 ("At this age, the emphasis should simply be on maintaining position in front of their opponent") ✓. Fisherman p.19 item 14 ✓ (a tag game: staying in the fish's path is how a fisherman tags — acceptable, as the note says). |
| teamDefence.3 | ok, widen the gap note | FIBA p.41 "Turning or Channelling the dribbler" ✓. Defence wins championships (Rookie 6) quoted correctly, No grab ✓. Add to the technical `gap`: "Full-court defence against a zigzag dribbler is played across the court at U6 (FIBA p.33)." |
| teamOffence.1 | ok | USA p.98–101; FIBA p.39 ("Young players … will commonly move closer to the ball") ✓; p.12 items 1, 4 ✓. Hoop Ball p.31, "3-7 players per team" ✓. |
| teamOffence.2 | ok | USA p.100–103 skills 3–5 ✓; Munnsy Hoops p.31 (2-second limit, scorers keep the ball, "initially do not let them take the ball out of an opponent's hands") ✓. |
| teamOffence.3 | ok, widen the gap note | FIBA p.41 (pass ahead, wide lanes, 2x1) ✓; Fast Break and Possession p.34 ✓; trapping excluded ✓. Add to the `gap`: "Advantage opportunities in transition: at U6 its 2 on 1 and the 3 on 2 tandem only — not the runs to the high and low post, which assume five players." |

---

## 4. Reuse

All 90 keys exist and each is listed under the slot it serves. **Drop none**; add one:
- **Add** `U8|game|5 Pass Knockout` → footwork.3, game (§2).
- If the ballHandling.1 change is taken, add a note in U6-reuse.json's entry for
  `U6|routine|Hot Ball (Taps) and Around The World Wraps` that it now also serves as the slot's game (its
  competitive variation); library writers may want to split the wraps race into its own item.
- Keep, with the gap-note limits above: `U10|routine|Full-court defence against a zigzag dribbler` (across
  the court), `U10|compete|Advantage opportunities in transition` (2 on 1, 3 on 2 only). `U10|compete|Deny
  the ball on the wing` (V-, L- and seal cuts, then 1 v 1) is heavy for 4–5-year-olds but is Team defence
  3's own content and only U6 A reaches it — Luther's call, flagged below.

---

## 5. Doc fixes

- Rung map: Ball handling 3 page ("FIBA p.13 item 4, p.16 item 3" is right in the doc; the slot is wrong),
  Footwork 3 row (game), Ball handling 1 row if changed.
- "Pages opened": add Rookie Plan 3 (the slot cites its wall passing; the item says Rookie 1 is identical).
- "Checks and gaps": remove the Footwork 3 gap bullet; "New library item needed" becomes empty if the
  ball handling 1 change is taken.
- The p.56 reading (see U6 A above).

---

## 6. For Luther

1. **Footwork 3's game** (§2): 5 Pass Knockout with the plan's pivot scoring — or, if Rookie games are too old
   for 4–5, Footwork 3 leaves U6 A.
2. **Dribbling in U6 C.** The level table keeps C at stage 1 (no dribble), but Fisherman and the across-court
   game are dribbled as printed (FIBA allows free dribbling at this age, p.10). Accept, or ask for C's
   Block 3 games ball-in-hand (which would mean a level-table change, C 1–2, not a game change).
3. **Rookie plans at U6.** Defence wins championships (Rookie 6) and, if accepted, 5 Pass Knockout (Rookie 7)
   are written for about U8. Both are used only in U6 A (an original structure).
4. **Deny the ball on the wing** in Team defence 3's series — stage 3 content for 5-year-olds.
5. **Block 2 "taught explicitly" vs FIBA p.3** ("analytical teaching … should be avoided at all costs at this
   age") — the drafter raised it; it needs a rule from Luther for U6.
6. **ages.json U6** closes no hand-offs (U8–U12 do) and has no `gameFormatZh` — the drafter raised both; not
   changed by the draft (correctly — it may not edit ages.json).
