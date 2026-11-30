# Batch 10 — post — writer report

18 entries: 15 existing + 3 new. **Verified 15 · corrected 0 · unverifiable 0 · removed 0** (existing), plus 3 new
(all verified from their source). Diagrams drawn: 2 items (4 steps, every render compared with its source figure).
Series proposed: 2.

## Sources opened
- Jr. NBA plans (cached text), every plan each item cites, and a grep of all 48 plans for every drill name: Starter 8,
  All-Star 6, All-Star 9, MVP 1, 3, 4, 5, 7, 9, 12; Starter 2 (new drill). Each drill appears in ONE plan only — the
  other hits are the Starter pages' skills checklists, which list "Post Pass & Screen", "Up & Under" and
  "Drop-Step Lay-Ups" by name only.
- Jr. NBA diagrams: none of the 14 drills has a figure. The plans' HTML was walked heading by heading: the images on
  those pages belong to other drills (Block to Block Shooting, Chase Layup, Help the Helper, 1 on 1 From Post Cross
  Screen …) or are the placeholder. Nothing was downloaded.
- FIBA, Basketball for Young Players (2000), the item's own link on kki.is — **opened**: downloaded to
  `build/library-sources/pdf/fiba-yp/cap7.pdf` (83 pages; the file is named "Capítulo 7" but holds chapter 8,
  "Coaching 15–18 Year Old Players", Buceta & Killik, printed p.265 ff.), text in `text/fiba-yp7/`, pages 26, 30, 34,
  35, 36, 38, 39 rendered to `img/fiba-yp7/`. Printed page = PDF page + 264. Read printed p.288–304 (Low Post Moves,
  its drills, and 8.3 Developing Tactical Decision-Making). The figures' player numbers render as unreadable boxes
  in the PDF; positions and arrows are legible.
- FIBA Mini manual EN + CN p.44 and p.47 (page-046, page-049) for the Chinese post terms.

## Existing items

| item | verdict | what changed | source checked |
|---|---|---|---|
| Post Pass & Screen Drill (U14) | verified | steps (7); the two competitive loads and the social load as variations (the item mentioned only the 3 on 3 load); Chinese: 低位卡位点 → 低位, no English in brackets | Starter 8 |
| 2 on 1 Post Passing Game (U14) | verified | steps; Chinese 绕后防守 → 站在身后防守 | All-Star 6 |
| 2 on 2 With a Post (U14) | verified | steps | All-Star 9 |
| BIGS: Catch it High, Keep it High (U16) | verified | steps, 2 key points | MVP 1 |
| BIGS: Dribble. Bump. Balance. (U16) | verified | steps, 3 key points; Chinese without 他 | MVP 1 |
| BIGS: Rebound, Sprint & Seal (U16) | verified | steps; 一传 → 出球传球, 封位卡住 | MVP 7 |
| BIGS: Defending Post Cross Screen (U16) | verified | steps | MVP 4 |
| BIGS: Pick & Roll Reads-Rotation (U16) | verified | steps; 补防 → 协防 | MVP 4 |
| Pass & Up & Under Drill (U16) | verified | steps, key point; the Chinese gloss of the move (fake then step to a lay-up) removed — the plan does not describe it | MVP 9 |
| 4-5-4 Drop Step Drill (U16) | verified | steps, key point; series level 2 | MVP 12 |
| Spin 5 Series (U16) | verified | steps (the five moves), key point; 抢拉（rip）→ 扫球 | MVP 3 |
| Post Pass Shooting Drill (U16) | verified | steps | MVP 12 |
| High Low Passing Drill (U16) | verified | steps; points = the plan's two "Fundamentals" entries printed directly before the drill (If Fronted Flash, The High Low Pass) — the drill has no key points of its own; series level 1 | MVP 5 |
| 2 on 2 From High Low Flash (U16) | verified | steps; series level 2 | MVP 5 |
| Low-post decision 3 on 3 (U16) | verified | source opened; steps (4), 4 points (criteria and the authors' comments), the two further stages as variations (low post's decisions; perimeter players' decisions — the item's "next step" merged them); diagram (3) from Diagrams 27–29 | FIBA ch.8 p.297–304 |

Every existing item's text agreed with its source, so no howItRuns was rewritten. All existing Chinese was kept where
right; "低位卡位点" (卡位 is box out in the glossary) became 低位 throughout, and one 他 was removed.

## New items
1. **Drop Step Lay-Up Breakdown Drill** (U10 · routine) — Jr. NBA Starter Plan 2, Shooting. Partners at half court
   roll the ball, drop-step, one dribble, simulated shot. One sentence of the plan mentions "the 3rd player" in a
   pairs drill; it is kept as the plan's words in brackets, not interpreted. Series level 1 (drop step).
2. **Low-post catching technique** (U16 · routine) — FIBA ch.8 p.294 ("Goal: improve catching technique"): one post,
   two perimeter players each with a ball; points from the catching technique on p.290–292.
3. **Low post: work for a free passing lane** (U16 · compete) — FIBA ch.8 p.294 ("working to get a free passing
   lane", Diagram 24), next step = "playing under normal game conditions" (same page); points from p.290–291.
   Closest existing item: 2 on 1 Post Passing Game — there the defender takes a fixed position and the post scores;
   here the post works to get open against an active defender. Judge whether it is distinct enough.

Each was checked against all items in `items/*.json` by name and by what it does: no drop-step footwork, post
catching or post-sealing drill exists (post finishes such as Finishing Through Contact, Jump Through the Hips,
Reverse Pivot Series sit under layups; post entry games such as 3 on 3 Post Entry & Play, Digging in the Post,
1 on 1 From Post Cross Screen under defence; Post 3 on 3 Game under games). Not added: FIBA's "practise specific
moves" and "catch and play to score" (p.294) — the moves are prose without a drill of their own and overlap the
layups type; "deciding between passing and playing to score" is the low post stage of the existing 3 on 3.

## Diagrams
- Low-post decision 3 on 3 — 3 steps from the book's Diagrams 27, 28 (p.298) and 29 (p.300); renders compared with
  crops of the rendered pages: the passes from above the extended free-throw line to 3 and into the post, the
  defender behind / three-quarter in front, the post passing out to 3 moving towards the baseline. Positions
  approximate (small figures, old trapezoid key); numbers other than 3 are ours.
- Low post: work for a free passing lane — 1 step from Diagram 24 (p.294); render compared.
- Not drawn: the 14 Jr. NBA drills (no figure in their plans) and Low-post catching technique (no figure, no fixed
  positions).
- Render: proposal written into `items/post.json` temporarily, `render.sh post`, 4 renders read; then
  `git checkout HEAD -- tools/library/items/post.json Hoopwise/Models/ActivityLibraryData.swift` (git status clean
  apart from this folder and the glossary).

## Series
- **Drop step** (skills): 1 Drop Step Lay-Up Breakdown Drill (Starter) → 2 4-5-4 Drop Step Drill (MVP).
- **High-low from the flash** (skills): 1 High Low Passing Drill → 2 2 on 2 From High Low Flash (same plan, the
  passing drill then live play).

## Chinese
New glossary entries (16): post player / post (中锋 Mini CN p.47; 内线), post play (禁区单打, Mini CN p.44),
back to the basket / post up (背对篮筐, Mini CN p.47; 背身要位 unconfirmed), face the basket (面向篮筐, Mini CN p.47),
and unconfirmed: front the post 绕前防守, play behind the post 站在身后防守, three-quarter fronting 四分之三绕前,
seal 封位卡住, up and under 上下步, drop step (post) 撤步, high-low pass 高低位传球, lob pass 高吊传球, bump 顶开,
power dribble 强力运球, target hand 目标手, toss off the backboard 把球打板. No 他/她 for a player or coach.

## Could not open
Nothing: every cited source opened.

## Questions for Luther
- Names: the five "BIGS:" drills keep the prefix, as the "GUARDS:" drills kept theirs in earlier batches; the group
  already says "BIGS (position-specific)". Drop both prefixes in one go if you prefer clean names.
- Low post: work for a free passing lane vs 2 on 1 Post Passing Game — keep both?
- The FIBA material is written for 15–18 year olds; the two new FIBA drills are filed U16.
