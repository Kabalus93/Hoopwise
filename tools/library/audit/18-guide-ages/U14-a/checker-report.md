# Batch 18, U14 group a — checker report

2 Dec 2026. 23 entries, all new, filed U14, status draft, no dose, zhReviewed false, nothing drawn.

| | accept | fix | reject |
|---|---|---|---|
| passing (4) | 4 | 0 | 0 |
| rebounding (2) | 2 | 0 | 0 |
| games (1: War) | 1 | 0 | 0 |
| teamPlay (16) | 11 | 5 | 0 |
| **all (23)** | **18** | **5** | **0** |

No English step, point, count, side, page or omission is wrong against the book. The five fixes: two Chinese
terms, and three US-rule lines that now carry a short FIBA marker (the book's words kept).

## Sources opened
USA Basketball Youth Development Guidebook, 2nd ed. (`text/usab-ltad/`), page rule checked on every footer
(PDF n = printed 2n−4, 2n−3): PDF 30–31 (p.56–58, the stages), 84–86 (p.164–169), 96–98 (p.188–193), 100–103
(p.196–203), 150–156 (p.296–308), 165–168 (p.326–333), 172–176 (p.340–349). Every cited printed page is right.
FIBA / CBA Official Basketball Rules 2020 (`text/rules-cba-rules-2020/`): Art. 9.1, 10, 12, 17.3, 18.2, 43.2.
Nothing could not be opened. No cited page has a drill figure (the text carries no caption; p.165 and p.343 are
photographs) — notDrawn is right everywhere, so there was nothing to render; `tools/library/items/` untouched.

## Text against source — the points asked about
- **War (p.345–346).** All rules there and in order. The fouling sentence is QUOTED ("while being fouled"),
  with the points' "try to stop the shot" as the instruction — honest, not softened silently. Who leaves when
  "a new player will come into the drill" is not said, and the item does not invent it. "Play a made basket as
  a missed shot" is read as the coach's shot (the only reading that fits "play to 3 baskets"); 打到有人投进3球
  reads "to 3" as first player to three — fair. **For Luther:** teaching two players to foul the scorer at
  12–13 (the rung map reads it as contesting with limited contact; saying that in the item would no longer be
  the book).
- **Zone parts left out.** Press break (Skill 7): exactly the zone-press dribbling bullet, the passive 2-2-1
  bullet and the zone-press "corners" point are gone; every other bullet and point is present, in order,
  unchanged. Inbounds (Skill 8): exactly "plays for both man and zone" and the zone-overload point are gone;
  nothing else changed. Post double team: only "out of man or zone defense". Skill 5 (zone concepts) not written.
- **Screening 4 page correction (p.191–192).** Right: p.190 is Skill 4 Rotation Defense; Skill 5 starts on
  p.191 and its over-the-top bullet and all points are on p.192. The rung map's "p.190–191" is the error.
  Both "On-Ball" / "Ball Screens" headings that teach off-ball screens are renamed for what they teach, with
  the book's heading kept in sourcePage — right.
- **US rules.** The items should say what the book says, but this coach plays FIBA, and a line the coach reads
  should not leave a wrong rule unmarked when the difference is certain. Three lines were US-only:
  - Inbounds, "call time-out before the official gets to the four count": not flagged by the writer. FIBA
    Art. 18.2.4 — the time-out opportunity ends when the ball is at the thrower's disposal. **Fixed** (marker).
    The travelling line was already handled ("a violation (the book: a travelling call)" — FIBA 17.3.1).
  - Jump ball, "start of the game and each overtime": FIBA Art. 12 / 9.1 — only the first quarter; the writer
    flagged it in checkNote only, which the coach never sees. **Fixed** (marker in howItRuns).
  - Time and score, "a time-out after your team has scored": FIBA Art. 18.2.3 gives it to the non-scoring team
    only, and 18.2.8 expressly refuses the scoring team in the last 2:00 of Q4/OT — exactly the situation the
    item is about. The writer's FIBA claim is correct. **Fixed** (marker).
- **Deliberate fouls (Time and score).** Two lines teach fouling on purpose (three ahead; extending the game).
  The book's, kept as printed — **flag for Luther**. Also, "a non-shooting foul … only two free throws" assumes
  the team is in the penalty (FIBA: from the fifth team foul); the book does not say so, not changed.
- **suits.** Foundational screening items U14 only: right (book p.57, Learning to Train 8–12; nothing places
  it at 15–16). Advanced items U14 + U16: right (p.57–58, 12–15 and 14–17). Performance items U14 + U16: U16 is
  supported (14–17); U14 is the slot's own age by the rung map, not by the book (Performance = 14–17, a U14
  class is 12–13) — the checkNotes' "printed p.58: suits U14 and U16" slightly overstates the book. Not changed.

## Other findings
- Screener reacts: the "hands ready, most open" bullet is moved after the curl/flare bullets. Harmless.
- Filing: the three defensive screen items (over the top, switching, the window) sit in teamPlay under
  "Using screens"; the library's other screen-defence items are in defence / post. Luther's call; so is the
  new group label "Special situations".
- rules.json already holds "No double-teams" (Basketball Ireland, U14) while the Guide opens double teams at
  U14 (passing 7, Circle Trap) — a rule item a coach could apply against this slot. For Luther.
- Two items vs one for the double team (perimeter / post): fair as written — each part has its own text and
  points of emphasis.

## Duplicates
None, against all `tools/library/items/*.json` and `U16-a/*/proposal.json`. No library item cites p.164–169,
191–192, 297–308, 327–332 or 342–346 (nearest: U10 "Half-court spacing and motion with screens" p.296–297,
"Rotation defence" p.190, "Inbounding the basketball" p.101, "Movement for offensive rebounds" p.248).
Overlaps of idea, not duplicates (different skills of the book): Handling a trap vs U16-a "Relieving pressure
with the dribble" / "Splitting the double team on the dribble" (p.314–316); Team offensive rebounding vs U16-a
"Designated offensive rebounding areas" (p.344–345); Free-throw situations vs U16-a "Free throws under
pressure" (the shooter's mindset). War vs U16-a Red-White Rebounding (p.346): different drills.

## slots.json
- Every key exists: 23 in the proposals; Circle Trap 3 on 3 (games.json, tagged passing.7, suits U16 + U14),
  Using a Screen 2 on 1 Game and Using a Screen Shooting Game (teamPlay.json, tagged screening.3 / .4),
  5 on 5 Situational Play (games.json, tagged teamOffence.6). Rungs and roles on every item agree with the slot.
- **passing.7** — double team (perimeter, post), tendencies, no-look: what `slots/U14.json` and U14_PROGRAMS.md
  ask for (Skills 1–3, p.327–332), in the book's order. Game = the rung map's libraryKey. **Right.**
- **rebounding.7** — tipping, then out of your area (Skills 1–2, p.342–344); designated areas left to stage 8
  as the rung map reads it. Game = **War**, as the rung map names (no libraryKey yet; this proposal supplies
  it). The rung map's "rebounding in traffic" line is carried in War's howItRuns. **Right.**
- **screening.3** — setting, using, then the screen-away 2 on 2 / 3 on 3 progression (p.164–166, 201–202),
  including the rung map's "cross screen on the blocks". Game = libraryKey. **Right.**
- **screening.4** — the four cuts, the screener's reaction, over the top, switching, the window (p.166–169,
  191–192): what the rung map's text asks for, offence before defence, the team concept last. Game =
  libraryKey. **Right** (the slot's source page p.190–191 in tools/guide should become p.191–192 — not mine to
  edit).
- **teamOffence.6** — Skills 4 and 6–12 in the book's order, Skill 5 out: exactly the rung map's list. Book
  order is sensible; a coach might prefer trap and press break before free throws and jump balls, but nothing
  depends on it. Game = libraryKey. **Right.**

## Glossary (32 U14-a entries; valid JSON; additions only, interleaved with U16-a's)
- **dead ball 死球**: confirmable — the CBA rules use it (Art. 10, cached page-024 "球成死球"); the entry
  says the rules were not opened.
- **designated space on the free-throw lane = 罚球区两侧自己的位置**: the rules' term is **分位区**
  (Art. 43.2.4–43.2.5, page-065–066). Fixed in the item; the entry should say 分位区.
- **inside-out move = 内外假动作**: the book's move is a hard step to the baseline then in front (a V-cut),
  not a fake; something like 先外后内摆脱 would fit better. Not changed.
- Jump ball: the rules' word for the jumper's tap is 拍击 (Art. 12.2.4); the item's 不要拍打球 … 拨出去 is
  readable but differs. Not changed.
- Not an entry but fixed in an item: "deflect passes" 碰断传球 → 碰掉传球 (glossary deflection = 碰到球; the
  defence items say 碰掉).
- The rest (run-and-jump 换位夹击, split the double team, garden spot 花园位, stay home, clear out a side
  拉空一侧, no-look pass 不看人传球, high-low seal, tip the rebound 点拨, War, straight cut 直切, illegal screen,
  window 让出“窗口”, outside arm bar, mismatch 错位, press break 破紧逼, man / zone press, stack 叠站, box set,
  four-player stack, five-second count, staggered double screen 交错双掩护, non-shooting foul, crossover swim
  move, double-team block-out squeeze, trapping areas, ball on the back hip, low-side denial) are built,
  honestly marked unconfirmed, and consistent with the existing 紧逼, 夹击 / 包夹, 封位, 阻绝, 卡位, 外弹 / 顺下,
  外飘, 试探步, 决胜期, 暂停. The pre-existing "flare screen = 外弹掩护" still clashes with flare = 外飘 (not new).
