# Batch 02 — passing — checker report

27 entries (24 existing, 3 new). **26 accept · 1 fix · 0 reject · 0 partial.**

Every entry's cited source was opened from the cache (FIBA Mini EN + CN pp.15, 16, 26; Jr. NBA Rookie 2, 3, 5, 7, 8, 9, 11, 12, Starter 4, 5, 6, 7, 11, 12, All-Star 3, 8, 9, MVP 1; USAB Part 2 p.59; J+S-Kids Lessons 3 and 6; BASPO Basketball für Schulen p.9). Steps, points, variations and howItRuns agree with them; counts, distances, times and roles were compared line by line. Chinese was read against the English for every entry.

## Problems by kind
- **Wording (1, fixed):** Dribble, Jump Stop & Pass Drill — howItRuns "The first player of each line hold the ball" → "The first players of the two lines hold the ball". Meaning unchanged.
- **Content errors:** none found.
- **Minor, left as notes (no change needed):**
  - Passes Against Dribbling cites two lessons but `sourceUrl` names only Lesson 3 (Lesson 6: https://www.mobilesport.ch/assets/lbwp-cdn/mobilesport/files/2012/06/Basketball_Lektion-6_d.pdf).
  - Open & Decide's list of identical plans leaves out Starter Plans 10 and 11.
  - Pepper Passing's howItRuns carries a Chinese name inline (unchanged from the old library).
  - 2 on 1 Shooting Game reads "two players at each elbow" as one per elbow — supported by "the two offensive players must stay stationary".
  - Pass It Down the Line: the plan's heading says 1 minute, its text 3 minutes; 3 is used and the checkNote says so.

## Renders compared (14 steps, rendered by me from the proposal; items/ restored afterwards)
- Pepper Passing (1) vs Mini p.26 item 6 figure (PDF p.28) — match.
- Star Passing (1) vs Mini p.26 item 8 figure — match (2→3→4→1→5→2).
- Keep Away Game (4) vs JrNBA_Rookie_PP9_KeepAwayGame 1–4 — match (figure turned a quarter turn consistently, not mirrored).
- Pressure Timing Bursts (3) vs JrNBA_AllStar_PP8_PressureTimingDrill 1–3 — match. **Claim confirmed:** those three images sit inside the Pressure Timing Bursts section of the All-Star Plan 9 page HTML and on no other plan page; the "PP8" in the filename is a filing slip on the NBA side.
- Pass It Down the Line Game (4) vs PassItDowntheLineGame 1–6 — match (1–2 and 3–4 combined; 5 lay-up; 6 outlet to the far player on the other sideline).
- Dribble, Jump Stop & Pass Drill (1) vs DribbleJumPStopAndPassDrill 1 of 2 — match.

## Chinese terms checked against the Chinese Mini manual (text/mini-chn)
- 双手头顶传球 — present, Mini CN p.14 item 17 (EN "two-handed overhead pass"). Confirmed.
- 假传球 — present, Mini CN p.9 (EN "pass fake"). Confirmed.
- 罚球区 — present as the keyway, Mini CN p.16 item 3 and p.17 item 9. Confirmed.
- 体前换手运球 — **NOT in the Chinese Mini manual** (only 换手, p.17). It comes from the batch-01 glossary entry, which is marked unconfirmed. The checkNote on Make the Connection does not claim a Mini source, so no error, but the term stays unconfirmed.
- Glossary spot checks of new entries: 底角 (p.18 caption), 侧翼 / 低位 (p.39), 拦截 (p.9, p.25), 切入 (p.37), 双手胸前传球 / 击地传球 (p.14) — all present as cited. Entries marked unconfirmed (肘区, 弧顶, 单手传球, 肩上传球, 低手传球, 2打1, 碰到球, 切出) are honestly labelled.

## New items
All three come from federation material that opens (Jr. NBA Rookie 9 and 11; J+S-Kids Lessons 3/6), are not duplicates of anything in items/*.json (checked by name and by what they do — closest are Drive & Kick Competition and the footwork pass-back relays, which are different drills), and sit at a plausible age (Jr. NBA Rookie and J+S 8–10 → U8).

## Series
Square passing: Square Passing (Mini item 11) → 2 Ball Square Passing (item 12). One skill, easiest first, as the manual builds item 12 on item 11. Accept.

## Could not open
Nothing. No official Chinese rules or CBA text was available to check terms against beyond the Mini CN manual.
