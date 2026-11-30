# Batch 11 — guards — writer report

5 entries, all existing. **Verified 5 · corrected 0 · unverifiable 0 · removed 0.** No new drills. No diagrams.
One series proposed.

## Sources opened
- Jr. NBA plans (cached text + HTML): MVP 1, 4 and 7, the only plans that hold these drills — a grep of all 48 plans
  finds each name once. Each GUARDS: drill is the guards' half of a segment whose other half is a BIGS: drill
  (Batch 10): MVP 1 Shooting (with BIGS: Catch it High / Dribble. Bump. Balance. under Offense), MVP 4 Team Concepts
  (with BIGS: Defending Post Cross Screen / Pick & Roll Reads-Rotation), MVP 7 Team Concepts (with BIGS: Rebound,
  Sprint & Seal). Each item was kept to its own text.
- Figures: walked the three plans' HTML heading by heading. No GUARDS: drill has a figure; the images on these pages
  belong to other drills (Cone Dribbling, 3 on 0 2 on 1, Help the Helper, Using a Screen Shooting, Tag and Pursue,
  Zig-Zag, In and Out Around the Lane, 3 on 2 2 on 1, Line-Up Transition) or are the placeholder. Nothing downloaded.
- For possible new drills: all Jr. NBA plans grepped for ball screen, pick & roll, pull-up, change of pace,
  hesitation, retreat dribble, floater; FIBA Basketball for Young Players ch.8 (`text/fiba-yp7/`, printed p.269–281).

## Existing items

| item | verdict | what changed | source |
|---|---|---|---|
| GUARDS: Same Hand, Same Foot Finishes | verified | steps (5), key point (1); 出手手 → 投篮手 | MVP 1, Shooting |
| GUARDS: Rebound, Sprint & Shoot | verified | steps (6; the plan's "run wide, ready on the catch" kept as a step — the plan has no key points); 半场线 → 中线 | MVP 7, Team Concepts |
| GUARDS: Pick & Roll Situational Shooting | verified | steps (5), key point (1); English "(hedge)" out of the Chinese, 持球掩护 → 有球掩护 | MVP 1, Shooting |
| GUARDS: Pick & Roll Reads-On Ball | verified | steps (5; the plan's doubled "simulate a simulate a rescreen" read once); series level 1 | MVP 4, Team Concepts |
| GUARDS: Pick & Roll Reads – Second Defender | verified | steps (4); English "(hard hedge)" out of the Chinese; "用节奏定住教练" → "定住教练" (the plan says only "freeze the coach"); series level 2 | MVP 4, Team Concepts |

No howItRuns needed rewriting; the English agreed with each plan.

## New items
None. Considered and not added:
- Ball-screen use: already in teamPlay (Side Ball Screen Drill, Pick & Pop Shooting, Pocket Pass & Shoot, Hook Pass
  Drill, Using a Screen 2 on 1 Game).
- Pull-up / shot creation: 1 on 1 Create Space, Jab Attack Drill (shooting); the MVP plans name "Pull-Up" only in
  their skills checklists, with no drill.
- Floaters: Floater Series already exists.
- Change of speed: FIBA ch.8 p.274 describes a change-of-speed exercise, but for moving WITHOUT the ball (approaching
  the paint and reacting to get a pass), not guard play with the ball; it would belong to teamPlay if anywhere.

## Diagrams
None drawn: no GUARDS: drill has a figure in its plan, and none fixes positions in its text. Nothing rendered;
`items/guards.json` and `ActivityLibraryData.swift` untouched.

## Series
- **Pick-and-roll reads (guard)** (skills): 1 GUARDS: Pick & Roll Reads-On Ball → 2 GUARDS: Pick & Roll Reads –
  Second Defender. Both MVP Plan 4, in that order, same set-up (guard on the high wing, cone screener, coach as one
  defender). The order rests on the plan's order only. GUARDS: Pick & Roll Situational Shooting (MVP 1) is left out:
  it reads the same defender as level 2 with other options (hedge / drop / between), and coming from an earlier plan it
  does not fit after level 2.

## Chinese
All existing Chinese kept apart from the fixes above; stepsZh / pointsZh written; line counts match; no 他/她.
New glossary entries (12, all unconfirmed in an opened Chinese source unless noted): hedge 上前延误, hard hedge
强力延误, drop back / sit back 后撤 / 退守不上前, go over the screen 从掩护上方追防, go under the screen 从掩护下方绕过,
split 从两人中间切开, re-screen 再要一次掩护, freeze 定住, same hand same foot finish 同手同脚上篮, screener
掩护人, on-ball defender 持球防守人, designated shot 指定的投篮 (built from Mini CN p.22 指定的点).

## Could not open
Nothing: every cited plan opened.

## Questions for Luther
- Situational Shooting and Second Defender read the same defender (the screener's); keep both?
- The series rests on plan order alone — keep it or drop it.
- The GUARDS: prefix is kept, as asked.
