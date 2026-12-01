# Batch 15 — rule options: checker report

**56 entries (54 existing + 2 new): 40 accept, 16 fix, 0 reject.** Both new items accepted.

I formed a verdict on every entry from the sources before reading writer-report.md. I read the checkNotes afterwards. No diagrams, steps or series to check: all 56 have `notDrawn` "A rule, not a drill." and nothing else.

## Sources opened

I re-downloaded every `sourceUrl` with curl. All twelve returned 200 and the sizes match the cached copies. I read each one in the cache text and, where the layout mattered, as a page image.

- FIBA Mini-Basketball Coaches Manual, pp.33–34, English and Chinese editions. Every Mini number agrees (1–3 passes, 5 passes = 3 points, 10-point substitution, 5 fouls, 32 s from U14, zone not before U16, travel leniency at U10). All eight `fibaNameZh` match Mini CN p.34.
- FIBA "Mini Basketball Dos and Don'ts": the "Change Rules" box has both the dribble limit and the ball-into-the-key rule. **Note:** its "Don't Play Zone Defence" box says "until 14 years of age", while the Mini manual says until the U16 age group. The writer flags this in the zone items' checkNotes. The items quote the manual, which is correct.
- USA Basketball / NBA Youth Guidelines (quickscores copy):
  - Playing time 9–11, pressing 9–11 (the 25-point lead), and 12–14 (25).
  - Player-to-player defence only at 7–8 and 9–11.
  - No 3-point baskets at 7–8 and 9–11.
  - 30-second shot clock at 12–14 with a full reset on rebounds and any foul; 24/14 for grades 9–12.
  - Stealing from a dribbler not allowed at 7–8.
- Basketball Ireland National Underage Rules (21 June 2025):
  - U11: two different fives, no ball screens, no 3-point scores.
  - U12: rotation, pressing in the 4th quarter only, the 15-point lead, scoreboard gap 20, help defence and defensive 3 seconds.
  - U13/U14: at most three quarters, no double teams, pressing in all four quarters.
- DBB Miniregeln 2024, pp.2, 3 and 5 as page images:
  - "mindestens 2 Perioden spielen & 2 aussetzen".
  - Free-throw line 1 m forward at U10.
  - "Keine Blöcke / Handoffs" with the penalty row "Strafe: 1 Punkt und Ballbesitz (Einwurf an der Mittellinie)".
  - U12 performance league: 5 on 5, the time rules (3, 5, 8, 14/24), time-outs, with basket height and compulsory playing time unchanged.
- Canada Basketball ADM:
  - Printed p.32 (PDF 36): FUNdamental stage, the visible score and creative scoring.
  - Printed p.37 (PDF 41): Learn to Train, the visible score.
  - Printed p.46 (PDF 50): Train to Train phase 2, zone and presses only once the basic skills hold up.
- Basketball New Zealand Regulations Book 3, p.10 f.iii and f.v (Under 14: zone banned, 4 × 8 min) and p.11 g.i (Under 16: zone banned).
- Basketball Ireland PPSC Handbook 2026–27, printed p.2: U-16 is 4 × 8 min in both league and cup.
- BASPO "Basketball für Schulen", p.12, table row "Ab 12".
- 2018 China Mini-Basketball League U8 竞赛规程 (CBA; copy hosted by the Shandong association), 六（四）2: 3–4 steps and 1–2 double dribbles allowed; inside the restricted area the 《小篮球规则》 apply.
- 2026 Shaanxi junior-high 通知 + 竞赛规程 (Shaanxi Education Department), 九（一）2 and 5. This is the official text republished on Sina, not a news report, and it is labelled correctly.
- China Sports Daily report via Sina (15 May 2026): U8 and U10 play four 6-minute quarters; the U12 quarter goes up to 8 minutes. It is labelled as a news report in sourceTitle and checkNote, which is honest. The cached nfty.html (an attempt at the official CBA page) is a 404.
- CBA 小篮球规则 2017, Art. 7, read only in a Sohu repost ("人盯人防守是小篮球比赛中唯一的防守方式"). It is labelled as a third-party repost.
- 篮球规则 2020 (CBA bilingual edition): Art. 8.1 (4 × 10 min) and Art. 29.2.6 (14 s).

There were no sources I could not open.

## Problems found, by kind

**Federation not named (12 fixes).** RULES.md asks for the body to be named in howItRuns when a rule is one body's. The writer named it on some items (Two different fives, the DBB items, Groups A and B, 30-second clock) but not on others, so those read as universal. The source makes the name certain, so I fixed them rather than rejecting:

| Body | Items |
|---|---|
| USA Basketball / NBA, 9–11 | Equal time for three periods; Full-court defence in the last period only |
| USA Basketball + Basketball Ireland | All field goals count 2 |
| Basketball Ireland U12 | Every player plays a full quarter; Press in the 4th quarter only; Score gap capped; Help defence, defensive 3 seconds; No 3-point basket |
| Basketball Ireland U13/U14 | No double-teams; Everyone plays a full quarter |
| Basketball Ireland + Basketball New Zealand + Mini suggestion | U14 No zone |
| "Canada" → Canada Basketball | Keep score late in the stage |

**A suggestion or recommendation stated more strongly or more weakly than the source (3 fixes):**
- **U8 Outside shots count 2:** "FIBA adds" should be "the FIBA Mini manual adds". It is a manual suggestion, not a FIBA rule.
- **U8 No visible score:** the ADM says coaches *must* use creative scoring; the item said "suggests".
- **U12 Bring in 3 seconds and backcourt:** two problems.
  - "for the basic 3 on 3 school game" is not in the source. The table heads the whole play-forms section, and Easy-Basket is the game for ages 6–9.
  - The body was not named. It is a BASPO (Swiss Federal Office of Sport) school recommendation.

**Chinese (1 fix):** U6 Light whistle on travels used 暂停比赛 for "stop play". 暂停 is the time-out term, so the fix uses 停下比赛, as Mini CN and the U10 item do. No 他/她 anywhere. Line meanings match the English on the other entries.

**Numbers:** I found no wrong number in any entry.

## New items

- **U8 No stealing from the dribbler** is USA Basketball 7–8 Game Tactics, with the coaches' discretion from 9–11 correct. It is not a duplicate: "No grab" covers the ball held in the hands, not the dribble. Accept.
- **U10 No screens** comes from two sources, both readable, and is accepted:
  - DBB p.3 bans screens and hand-offs at U8–U12, with the 1 point + possession penalty from the "Strafe" row. "For the other team" is the obvious reading, and the checkNote says so.
  - Basketball Ireland U11 bans ball screens.

  It is not a duplicate. The only screen mention in items/*.json is a drill condition (U14 4 on 4 Shell to Rebound).

## Glossary spot-checks

These entries hold against their cited sources:
- 节 (CBA 8.1)
- 复位到14秒 (29.2.6)
- 掷球入界 (Art. 17)
- 决胜期
- 球回后场 (Art. 30)
- 8秒违例 and 罚球区 / 限制区 (Mini CN p.33–34 use 罚球区 for the keyway)
- 人盯人防守 (Sohu repost of CBA Art. 7)
- 夹击 (Mini CN “无夹击球队”)

紧逼, 防守3秒 and 手递手 are honestly marked "unconfirmed".

## Minor, accepted as they are

- No 8 second leaves out the "extend the time" option.
- Free-throw line 1 m closer leaves out "or as far forward as needed".
- Substitution options' 死球间歇 is a little narrower than "a break in play".

None changes a number or the rule.
