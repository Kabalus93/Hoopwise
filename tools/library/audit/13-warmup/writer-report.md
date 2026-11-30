# Batch 13 — warmup — writer report

14 entries, all existing; no new items. **Verified 11 · corrected 3 · unverifiable 0 · removed 0.** Diagrams: none
(all 14 notDrawn, with reasons). Series: none. `gen.py --check` passed with the proposal in place; items/ and
ActivityLibraryData.swift restored (`git checkout HEAD -- …`).

## Sources opened
- Jr. NBA plans (cached text), every one of the 48 grepped for each name:
  Run to That Line — Rookie 2, Starter 1, Starter 8 (identical). March / High Knees / Quick Feet / Side Push —
  Rookie 2, Starter 8 (identical; Quick Feet and Side Push share one text). Line Hops — Starter 6, Starter 10
  (2 x 20 s), MVP 8 (1 x 20 s each), same four parts. Tuck Back Drill — Starter 3, Starter 7 (identical; listed under
  Building Skills, not Warm Up). Dynamic Warm-Up Part 4 — All-Star 1, 7, 11 (identical list and dosage); Part 5 —
  All-Star 2 only; Part 11 — MVP 3 only; Part 14 — MVP 12 only. Explosion Leaps — All-Star 9 (the only description).
  Follow the Leader Warm-Up — MVP 1 only. No Jr. NBA diagram exists for any of these.
  Each Dynamic Warm-Up item lists exactly its own part's six movements; nothing from another part.
- SHRed: the University of Calgary basketball page, all 23 linked exercise pages (saved in
  build/library-sources/pdf/shred/ex/), the two-page handout v3.0 (pdf/shred/handout.pdf; rendered in
  img/shred-handout/), and the Emery et al. 2022 JOSPT abstract via Crossref.
- FIFA 11+ Kids: Rössler et al. 2018 full text (Europe PMC, PMC5948238, CC BY) and its supplementary files (ESM 1 =
  the study manual, German, 37 pp.; ESM 2 short version) — pdf/fifa11kids/supp/; FIFA's English "FIFA 11+ for Kids
  Manual" (F-MARC 2016, 82 pp.) — FIFA's own link (assets.ngin.com) returned 403, so it was read from a third-party
  repost (tcomn.com) of the FIFA publication; and the one-page exercise poster (projectplay.org).

## Existing items

| item | verdict | what changed |
|---|---|---|
| Run to That Line (U8) | verified | steps (5), key point, technical + social loads |
| March, High Knees, Quick Feet (U8) | verified | 4 steps, 3 points from the plan's descriptions |
| FIFA 11+ Kids (U8) | **corrected** | level rule: each PLAYER moves up after several correct sessions (manual), levels may differ by exercise — the item said "when all players can do it" (that is the paper's trial instruction); added every session / at least twice a week and 15–20 min once learned (FAQ); "push-up" → press-ups, "side rolls" → sideways rolls; 7 steps = each exercise's level 1 with its dosage; 7 variations = levels 2–5 of each with dosage; 5 points |
| Line Hops (U10) | verified | 4 steps; MVP 8's 1 x 20 s noted |
| Tuck Back Drill (U10) | verified | 4 steps, key point |
| SHRed Injuries Basketball warm-up (U12) | **corrected** | the handout lists a plain "forward run" beside "forward run progressing speed" — 13 exercises, as the paper says; the item had 12. Reps/times from the handout added as 13 steps (replacing "reps and times are on the printed handout"); 4 points from the exercise pages |
| Dynamic Warm-Up Part 4 (U12) | verified | 6 movements as steps |
| Dynamic Warm-Up Part 5 (U12) | verified | 6 movements as steps |
| SHRed … (U14) | verified | same steps/points as U12 so the page stands alone; howItRuns kept |
| Explosion Leaps (U14) | verified | 3 steps, key point |
| SHRed … (U16) | verified | as U14 |
| Follow the Leader Warm-Up (U16) | **corrected** | "to half court and back" → "to half court or back" (as printed); steps, key point |
| Dynamic Warm-Up Part 11 (U16) | verified | 6 movements as steps |
| Dynamic Warm-Up Part 14 (U16) | verified | 6 movements as steps |

## The three SHRed items
Not true copies: U12 carries the full description; U14 and U16 say "As on the U12 tab…" (their Chinese differs by one
word — 时 / 前 — same meaning). Same programme placed at three ages on purpose, so none is marked removed. I gave
U14/U16 the U12 steps and points so each drill page is complete. Open question: "As on the U12 tab" reads oddly
inside the app's drill page — Luther may want the U12 howItRuns copied to them.

## Discrepancies inside the sources (recorded, not resolved)
- SHRed: handout "Single-leg balance with ball toss" vs web page "with squat pass" (same 4–6 per leg); exercise pages
  say "1–2 laps", handout "1–2 lengths"; the 3-D lunge exercise page is titled "4-D lunges"; L2 walking lunges are
  "knee lift" (handout) / "arm and knee lifts" (web).
- FIFA 11+ Kids: "around 15 minutes" (organisation section) vs "15–20 minutes once learned" (FAQ) — both stated;
  study manual says ages 7–12, the English manual 7–13; the English poster says 5–7 rolls per side, both manuals 5.
  Level 5 of the running game and levels 3–4 of the single-leg stance use the FEET (football dribbling and passing)
  — kept as written; a basketball coach would have to adapt them, which the source does not do.

## Diagrams
None. No Jr. NBA figure exists for these warm-ups; SHRed and FIFA show photos / a schematic of players on a line,
with no fixed positions.

## Series
None. The Dynamic Warm-Up parts are different routines, not levels of one skill; FIFA and SHRed levels live inside
their single items.

## New drills
None. The only gap candidates were the other Jr. NBA Dynamic Warm-Up parts (3, 6, 7, 8, 9, 10, 12, 13, and "with
Ball") — more lists of movement names with video only; not added (no clear value over the four already in).

## Chinese
Same line counts; neutral wording. 19 terms added to glossary.json; only 热身 found in an opened Chinese source (Mini CN);
the fitness terms (平板支撑, 弓步, 北欧腘绳肌练习, 交叉步 …) are marked unconfirmed — no FIFA or SHRed Chinese material
was opened.

## Could not open
- FIFA's own link to the English 11+ Kids manual (403); read via a repost of the same FIFA publication.
- Springer's article page (bot challenge); the same paper and supplements were read from Europe PMC.
- Emery 2022 full text not opened (abstract only — it backs the 11–18, quasi-experimental, 36 % / IRR 0.64 claims).
