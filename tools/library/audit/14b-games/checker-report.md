# Batch 14b — games, U12–U16 — checker report

43 entries checked (all existing U12, U14, U16 game items; no new items).
**accept 29 · fix 14 · reject 0.** No field rejected; all three diagrams kept.

Every verdict was formed from the sources before the writer's report was read.

## Sources opened
- Jr. NBA plans (cached text, and the HTML for the order of sections): Starter 3, 4, 7, 8, 9, 10, 11;
  All-Star 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12; MVP 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12. Every plan a cell names
  was read for the drill; the "same text in" lists for 5 on 5 and 3 on 3 Continuous were confirmed by grep.
  Diagrams: All-Star 7 11-Person 1–4, MVP 9 Additive Transition 1, 3, 5; On the Block's slot is
  `diagram_placeholder.png` in the page HTML (confirmed).
- FIBA Mini manual EN p.47 (text + page image) and CN p.47 (PDF 49); CN p.34, p.36, p.44 for glossary spot checks.
- BASPO "Basketball für Schulen", German text, printed p.12 and p.13.
- Clemente 2020 full text (Methods, Table 2, Table 3, Results, Discussion). Conte 2017 (Abstract, 2.1–2.2, Results).
- Could not open: nothing.

## Problems by kind
**sourcePage names the wrong section of the plan (10)** — content right, label wrong; checked against the
section order in both the cached text and the HTML:
Full Court 2 on 2 and 2 on 2 Around the Cone (All-Star 9: Competing), Post 3 on 3 (Starter 8: Competing),
Around the World – Makes! (MVP 8: Competing), 25 Point Free Throw Game (MVP 5: Competing), 3 on 3 Kings Court
(All-Star 12: Team Concepts), 3 on 2 Trailer Game (All-Star 6: Competing), 11-Person Transition (All-Star 7/11:
Competing; MVP 5: Team Concepts), 5 on 1 Build Up (All-Star 8: Competing), Beating 2 Defenders (MVP 6:
Ball Handling). Fixed.

**`source` field contradicts the corrected page (2)** — 2 on 2 Slide Up (source still p.13; it is p.12) and
Game on One Basket (source still p.14; it is p.13). The writer corrected sourcePage but not the link line. Fixed.

**Research result overstated (1)** — Small-sided ladder: "1 on 1 gave the most … shots" is false for U14
(Table 3: 0.75 shots/min in 1 on 1 v 1.40 in 2 on 2; the 1 on 1 shot increase is reported for U16 only); steals
beat every format only in U14, and U16 lost balls were unclear. Rewritten (EN + ZH) to what the Results say. The
foul rule, courts, bouts, rest, balancing and spare balls are right. Conte 2017 (2 on 2 bouts) is stated exactly.

**Chinese (2)** — 4 on 4 alignments' howItRunsZh used 反跑 for back cuts (×3) against 背切 in its points and the
glossary (Mini CN p.47): replaced. Beating 2 Defenders' howItRunsZh said 半场线中点 where the source and its own
step say the centre of half court: made 半场中间. Line counts match everywhere; no 他/她 for a player (the hits are
其他; 他们 for the attacking three in Trailer Game is a group, allowed by WRITER.md).

## The corrections and open questions asked about
- 2 on 2 Slide Up: the added variation ("auch Spiele auf einen Korb möglich") is printed. Right.
- Game on One Basket: Bodenpass = bounce pass, the out-of-bounds-after-a-basket rule and the cutting tip are
  printed on p.13. Right.
- 3 on 3 No Dribble Game: "Defensive players cannot switch off-ball screens. If they do, the offense gets 1 point."
  is in All-Star 1. Right.
- 5 on 5: the entry follows the text ("until a team makes 3 shots") and cites Starter 3, whose heading is
  "games to 3", so nothing contradicts. Accepted.
- Partner Running Pass Drill: says only "a set number of passes, for example 8 in the first round"; it does not
  invent an 8-to-1 countdown. Accepted.
- 1 on 1 – Cones: says nothing about who gets the coach's ball; the notDrawn note says so. Accepted.

## Diagrams (rendered, compared with the figures, files restored to HEAD)
- 4 on 4 alignments (3 steps) v Mini p.47's three figures: every player measured on the figures within
  ~0.3 m; circled player holds the ball. Accepted.
- 11-Person Transition (4 steps) v All-Star 7 Diagrams 1–4: positions, sideline players, defenders, the
  dribble/cuts, pass 4→3 and shot, outlet pass to 11, the 3 on 2 back; upright full court turned correctly.
  Diagram 3 omits the greyed-out 3, 4, 5, 6 standing aside (the step text says where they go). Accepted.
- Additive Transition (3 steps) v MVP 9 Diagrams 1, 3, 5: positions within ~0.2 m, waiting lines behind both
  baselines, direction of each break. Team B renumbered 6–10 in step 2 (the app cannot draw two "1"s); the
  text says so. Accepted.

## Series
3 on 3 Dictated (U14) → Screen the Screener (U16) → Elbow Pass (U16): one game, the same rules, only the first
action changes. Level 1 rests on All-Star plans (a lower Jr. NBA level than MVP); levels 2 and 3 are the order the
two set starts appear in MVP Plans 3 and 11 — plan order, not a stated difficulty. Accepted; worth knowing that
2 → 3 has no stronger evidence than that.

## Glossary
17 new entries. Spot-checked: 低位三角阵型 / 高位三角阵型 and 无中锋 (CN p.47, PDF 49), 区域防守 (CN p.34/36),
违例 (CN p.34), 双人夹击 / 全场 defence (CN p.44, PDF 46, line-broken as "双人 / 夹击") — all as cited. The
"unconfirmed" entries are honestly marked.
