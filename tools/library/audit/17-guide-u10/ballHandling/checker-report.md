# Batch 17 · ballHandling — checker report

Checked 2 Dec 2026, independently of the writer. 26 new items (23 dribbling, 3 games), slots.json, and
the group's new glossary entries.

## Counts
| | accept | fix | reject |
|---|---|---|---|
| dribbling (23) | 22 | 1 | 0 |
| games (3) | 3 | 0 | 0 |

## Sources opened
- USA Basketball Youth Development Guidebook, 2nd ed. (`text/usab-ltad/`): PDF pages 55–63 (printed
  106–123, Foundational Ball Handling & Dribbling, Skills 1–5) and 105–110 (printed 206–217, Advanced
  Skills 1–4). The page rule (PDF n = printed 2n−4 / 2n−3) holds for every cited page. PDF 55 rendered:
  the Skill 1 text says "as illustrated in the below diagram", but no diagram is printed on 106–108 —
  the items' notDrawn / checkNote are right.
- DBB Minileitfaden 2022 (`text/dbb-mini2022/`): PDF pages 42, 94, 95 (= contents 40, 92, 93). Titles
  Dribbelkönig, Wildsaudribbeln, Wächterspiel confirmed.
- No diagrams in this group, so nothing to render. A temporary merge of both proposals into
  items/dribbling.json and items/games.json passed `gen.py --check` (550 items); both files restored
  from git HEAD.

## Problems found
- **Chinese adds a stance (1, fixed):** Around the body — "elongated stance" became 两脚前后拉开站立
  (feet staggered). Replaced in stepsZh[0] and howItRunsZh with 身体舒展站立.
- Everything else agrees with the book line by line: counts (two / three dribbles, 180°, 90° pivot,
  knee to knee), sides (right foot back, left foot pivot), the order of each progression (In-and-out's
  eight lines, kept as nine with the last split — said in checkNote), and the "coaches can" lines kept as
  variations. Where the book prints no points of emphasis (pendulum Drills 4–5, retreat-crossover) the
  items invent none. Line counts EN/ZH match on every item.
- Names: fair English names, no German left (German titles kept in sourcePage).
- Guide fields: rungs per slot, role technical/game, suits U10 (+U12 on the four Advanced items),
  status draft, no dose — all as the brief asks.

## Duplicates
Searched all items/*.json by name and by what they do. None. Closest: Jr. NBA Retreat Dribble Drill /
Spin Dribble Drill (U10), In & Out Overs Drill (U16), Rhythm Dribbling (U14, a free rhythm/tempo
exercise, not the USAB drill), FIBA Ball around the body (U6), Hot Ball (Taps) (U6), U8 Dribble Chaos
(two teams in the key with substitutes — Dribble king is everyone against everyone in a marked area).
Different sources and different drills; the USAB Foundational/Advanced ball-handling drills were not in
the library before.

## Series
Four new series, each in the book's own order: Stationary ball handling, no dribble (taps → figure 8,
Skill 2 minus eggbeater / front-to-back); Stationary dribbling (Skill 3, Drills 1–7); Dribbling on the
move (Skill 4 Drills 1–4, then Skill 5 Drills 1–3 — the book says Skill 5 comes after Skill 4 is
comfortable); Between the legs, standing (one dribble → two dribbles). No name clash with existing series.

## slots.json
- Every listed key exists (in these proposals). Games are the ones the rung map names: ballHandling.3 →
  Dribble king (Dribbelkönig, p.40), .4 → Gate guards (Wächterspiel, p.93), .5 → Wild boar dribble
  (Wildsaudribbeln, p.92).
- ballHandling.3: the rung map's list (triple threat with a partner; taps, around the body, around the
  knees, figure 8; wall, rhythm, figure-8 dribble, pendulum, behind the back) is covered exactly, in that
  order, which is the book's order — no ball → dribble. Twelve items is long for one slot but each is a
  separate book drill; the pendulum is three items because the book gives three drills.
- ballHandling.4: speed, crossover, retreat crossover, hesitation, then behind the back, between the legs,
  spin — exactly the rung map's order and the book's (Skill 4 then Skill 5). Human Cone Dribbling left out
  (not named) — correct.
- ballHandling.5: "stationary one-dribble and two-dribble work" read as Advanced Skill 2's Between the
  Legs: One Dribble / Two Dribbles — the only one/two-dribble drills in Advanced ball handling (checked
  pages 206–217), so the reading is sound; the items lead with the one-ball, one-hand learning the book
  asks for first and keep two balls as a variation. Then In-and-out, then Combination moves (the book's
  order, and combination needs the in-and-out). Sensible climb.

## Glossary (new entries from this group)
Valid JSON. Spot-checked Mini CN citations: 快速运球 (page-018 item 2), 节奏 (page-018), 8字型 around the
legs (page-027), 后退运球 (page-022) — all found. Issues, none blocking the items:
- **Two entries for "gate" with different Chinese:** this group's "gate (two cones a player must get
  through)" = 球门（标志桶门） and the footwork group's "gate (two cones to dribble through)" = 门. Pick one.
- **Wrong source notes:** "gate", "guard (gate guard)", "knock the ball out", "move up / move down" say
  "built for batch 17 (USA Basketball Foundational/Advanced ball handling)" — they come from the DBB games.
- **Redundant:** "trap (a team traps …)" and "three-second zone (the painted key)" restate existing
  entries (包夹; 3秒区) — harmless, could be dropped.
- Most new dribbling terms (钟摆运球, 犹豫运球, 对墙运球, 直臂拨球, 原位, 前门/后门, 组合运球动作) are
  marked unconfirmed — honest; none found in an opened official Chinese source by me either. 翻腕 for
  carrying is common usage, not the rulebook's wording.
- New terms agree with existing ones (体前变向, 胯下运球, 跳步急停, 后转身, 三威胁姿势, 手指指腹, 标志桶).
  Minor: the existing glossary has 8字形运球; the figure-8 dribble item uses 原地8字形运球 (consistent),
  the no-dribble one 8字绕球 (its own new entry).

## Not done
Nothing on paper; Chinese remains unreviewed (zhReviewed false on all items).
