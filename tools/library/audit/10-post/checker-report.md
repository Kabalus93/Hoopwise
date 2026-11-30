# Batch 10 — post — checker report

18 entries (15 existing, 3 new). **Accept 14 · fix 4 · reject 0.** Verdicts formed from the sources before the
writer's report was read.

## Sources opened
- Jr. NBA cached plans, every one cited: Starter 2, Starter 8, All-Star 6, All-Star 9, MVP 1, 3, 4, 5, 7, 9, 12.
  Each drill's text read line by line against its steps, points, variations and howItRuns.
- Jr. NBA figures: walked each plan's HTML heading by heading. None of the 15 Jr. NBA drills (14 existing + the new
  Drop Step Lay-Up Breakdown) has a figure — the `[DIAGRAM IMAGE]` markers after Post Pass & Screen and others are
  `diagram_placeholder.png`; the real images belong to other drills. The notDrawn notes are right.
- FIBA, Basketball for Young Players, ch.8 (cap7.pdf, kki.is link answers 200, 3,016,737 bytes, same as the cache).
  Printed page = PDF page + 264 confirmed (PDF page 30 is printed 294, page 34 is 298). Read printed p.290–304.
- Mini CN p.44 and p.47 (PDF 46, 49) and p.39 (PDF 41) for the glossary.

## Problems found, by kind
- **Point that contradicts the drill** — High Low Passing Drill: the points come from the plan's "Fundamentals of
  If Fronted Flash / of the High Low Pass", printed straight before the drill. Two of the three describe what the
  drill trains, and I judged taking them honest (the drill has no key points of its own, and the sourcePage says
  where they come from). The middle one ("read the defence to shoot, drive or make the high-low pass") does not fit
  this drill, in which the high post always throws the high-low pass; dropped.
- **Wording changed inside a "plan's words" bracket** — Drop Step Lay-Up Breakdown, step 6: "the next player" for
  the plan's "the 3rd player". Restored.
- **Half a rule** — Low-post catching technique, point 6: the book says shoot at once if the way to the basket is
  free, otherwise turn the head and look; the point kept only the second half. Rewritten.
- **Page range** — Low-post decision 3 on 3: point 2 is from p.297, outside the stated p.298–304. Widened.

Everything else agreed with its source: counts (three entries, five makes, 4-5-4, 2 dribbles, games to 4, +1/−1
with at most two / three a play, lose three/five points), sides, rotations and who does what. The split of the
3 on 3's variations into the book's two later stages (low post's decisions, perimeter players' decisions) follows
the book, which presents them as successive steps; the optional "coming back or not" points rule of the second
stage is not carried, which is acceptable (the book says "might").

## Renders compared
Proposal copied into items/post.json, `render.sh post` → 4 renders, read against the page images:
- Low-post decision 3 on 3, step 1 vs Diagram 27: passer above the extended FT line with the ball, pass down to 3
  below it, 3 into the post, defender beside the post on the basket side. Faithful.
- Step 2 vs Diagram 28: same passes, defender on the high side of the post. Faithful.
- Step 3 vs Diagram 29: post with the ball and the defender behind, 3's defender helping, 1 and its defender
  higher up, 3's solid curved cut to the baseline corner, the post's pass out. Faithful.
- Low post: work for a free passing lane vs Diagram 24: ball at the wing, pass to the baseline player, pass in to
  the post, defender on the post's high side. Faithful.
Positions measured on the figures (≈22.6 px/m) agree with the proposal's coordinates within ~0.2 m. The book uses
the old trapezoid key and 6.25 m arc, so some perimeter players fall just inside the modern arc; not a fault.
No diagram redrawn or rejected. items/post.json and ActivityLibraryData.swift restored from HEAD afterwards.

## New items
- Drop Step Lay-Up Breakdown Drill (U10 routine): readable in Starter Plan 2; no drop-step item in footwork.json or
  layups.json (or anywhere); U10 matches the other Starter items.
- Low-post catching technique (U16 routine) and Low post: work for a free passing lane (U16 compete): readable on
  p.294 with their technique on p.290–291. The passing-lane drill is NOT a duplicate of 2 on 1 Post Passing Game:
  there one passer, a defender who picks a fixed position, and the post makes a scoring move; here two passers move
  the ball and the post fights an active defender for the lane (the next-pass idea needs the second passer).

## Series
- Drop step: Breakdown (no basket, simulated shot, Starter) → 4-5-4 (at the basket, MVP). One skill, easiest first.
- High-low from the flash: the passing drill → live 2 on 2 from the same flash, both MVP Plan 5 in that order. OK.

## Chinese
Line counts match in every entry. No 他/她 for a player or coach; one 他们 (the defenders, plural) in the 3 on 3's
variation, which the brief allows. Meanings match the English. Glossary spot-checks: 禁区单打 (Mini CN p.44),
中锋球员 / 传球给中锋 / 背对篮筐 / 面向篮筐 / 高位 (p.47), 低位 (p.39) — all found as cited. The rest are marked
unconfirmed, honestly. 撤步 is used for both the offensive and the defensive drop step; the glossary says so.

## Could not open
Nothing.
