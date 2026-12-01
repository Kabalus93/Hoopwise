# Batch 15: the rule options, writer report

56 entries: the 54 existing rule options plus 2 new ones. This batch checked accuracy only, as RULES.md asks: no steps, points, variations, diagrams or series, and `notDrawn` is "A rule, not a drill." on every entry.
**Existing items: 41 verified, 13 corrected, 0 unverifiable, 0 removed. New items: 2 (both verified).**
I validated the proposal in-process with gen.py's own `load()` and `validate()`, putting the proposal in place of the rules items in memory: "ok: 508 items". Nothing under items/ or Hoopwise/ was written. The temporary write into items/rules.json was refused by the permission check, so the check ran without touching the file.

## Sources opened
Downloads are in build/library-sources/pdf/rules/. Their text is in build/library-sources/text/rules-*.
- **FIBA Mini-Basketball Coaches Manual**, EN printed pp.33–34, and the official Chinese edition at the same pages (cached).
- **FIBA "Mini Basketball Dos and Don'ts"**, a one-page sheet: assets.fiba.basketball/…mini-basketball-dos-and-donts-eng.pdf. This is the document behind the old "FIBA Dos and Don'ts" cell.
- **NBA / USA Basketball "Youth Guidelines – Rules & Standards"**, the quickscores copy (9 pages). I read every table: equipment, game structure, game tactics, game play rules.
- **Basketball Ireland National Underage Rules** (updated 21 June 2025): U11, U12, U13, U14 and the notes.
- **DBB Spielregeln Minibasketball 2024**: all 5 pages. I rendered p.3 to read the penalty row.
- **Canada Basketball ADM**: printed pp.32, 37, 40–46. Printed page = PDF page − 4.
- **Basketball New Zealand Regulations Book 3** (5 March 2026): pp.10–11.
- **Basketball Ireland PPSC Handbook 2026–27**: p.2 summary table, rendered.
- **BASPO Basketball für Schulen**: cached text, pp.12–13.
- **Sina / China Sports Daily report** of 15 May 2026, saved in pdf/rules/web/.
- **Shaanxi notice and 竞赛规程**: saved HTML. This turned out to be the Shaanxi Provincial Education Department's official notice with the full 竞赛规程, republished on Sina. It is not a news report.
- **2018年中国小篮球联赛 U8组（四对四比赛）竞赛规程** (CBA): official PDF, hosted on the Shandong association's server (assets.sdba.com.cn).
- **CBA 小篮球规则 2017, Part 1**: I could only read it as a third-party repost on Sohu. I could not find the CBA original.
- **篮球规则 2020** (FIBA OBR 2020, bilingual, approved by the CBA): a third-party copy on ga.bytefly.cn. I used it for Art. 8.1 (4 × 10 min), Art. 29.2.6 (the 14 s reset) and the Chinese terms.

## Could not open or find
- The CBA's own 2026 documents: 《中国小篮球系列活动指导意见》 and the 2026 national finals 竞赛规程. The three China mini items (U8, U10, U12 quarter lengths) therefore rest on the China Sports Daily news report. The checkNote of each says so.
- The CBA's original 小篮球规则 (2017 / 2023). Only the Sohu repost could be opened.

## Existing items

| item | verdict | what changed | source |
|---|---|---|---|
| U6 No grab | verified | — | Mini p.34 |
| U6 No double team | verified | nameZh 禁止包夹 → 禁止夹击 (Mini CN 夹击) | Mini p.34 |
| U6 Ring, net or backboard scores | verified | Chinese 篮筐 → 篮圈 | Mini p.33 |
| U6 Everyone plays | verified | Chinese adds 至少 | Mini p.33 |
| U6 Light whistle on travels | verified | 他 removed from the Chinese | Mini p.34 (written for U10; the item already said so) |
| U7 Pass before a shot | verified | — | Mini p.34 |
| U7 Points for a pass | verified | 限制区 → 罚球区 | Mini p.34 |
| U7 Inside counts more | verified | 限制区 → 罚球区 | Mini p.33 |
| U7 Limit dribbles | verified | traced to the FIBA Dos and Don'ts sheet | Dos and Don'ts, "Change Rules" |
| U7 Ball into the key first | verified | traced as above; 限制区 → 罚球区 | Dos and Don'ts |
| U7 No zone defence | **corrected** | each body now said as its source says: FIBA Mini *suggests* no zone until U16, USA Basketball guidelines require player-to-player only for ages 7–11, CBA 小篮球规则 2017 Art. 7 allows player-to-player only | Mini p.34; USAB; CBA mini rules (Sohu repost) |
| U7 Travel leeway | **corrected** | traced to the official 2018 U8 竞赛规程; inside the restricted area the referee applies the 《小篮球规则》 (the old text said "the normal rules"); 4 on 4 added | CBA 2018 U8 规程 六（四）2 |
| U8 Four 6-minute quarters | verified | — | news report (China Sports Daily via Sina) |
| U8 Outside shots count 2 | verified | — | Mini p.33 |
| U8 Five passes, three points | verified | — | Mini p.33 |
| U8 Free throws for non-scorers | verified | — | Mini p.34 |
| U8 Pass out after an offensive rebound | verified | 限制区 → 罚球区 | Mini p.34 |
| U8 Fouled shooter | verified | Chinese tidied | Mini p.34 |
| U8 Substitution options | **corrected** | "(U6 tab)" and the made-up framing "two ways to get every player into each half" removed; the third option (the referee stops play at any time) added | Mini p.33 |
| U8 10-point substitution | verified | — | Mini p.33 |
| U8 No foul-out | verified | — | Mini p.33 |
| U8 Play 2 periods, sit 2 | **corrected** | the federation is now named (DBB); numbers agree | DBB p.2 |
| U8 No visible score | verified | — | Canada ADM p.32 |
| U8 No throw-in | verified | fibaNameZh “无边线发球” added from Mini CN | Mini p.34 |
| U8 Don't guard the throw-in | verified | fibaNameZh “不防守发球” added | Mini p.34 |
| U10 Four 6-minute quarters | verified | — | news report |
| U10 Equal time for three periods | verified | 加时赛 → 决胜期 | USAB ages 9–11 |
| U10 Two different fives | **corrected** | the federation is now named (Basketball Ireland U11) | BI p.1 |
| U10 Full-court defence in the last period only | verified | Chinese: 决胜期, 中线 | USAB ages 9–11 |
| U10 All field goals count 2 | verified | — | USAB 7–8 / 9–11; BI U11, U12 |
| U10 Travel called lightly | verified | 违例运球 → 非法运球 | Mini p.34 |
| U10 Fast break and possession | verified | fibaNameZh “快攻和控球” added; 半场线 → 中线 | Mini p.34 |
| U10 No 8 second | verified | fibaNameZh “无8秒违例” added; 中线 | Mini p.34 |
| U10 Free-throw line 1 m closer | **corrected** | the federation is now named (DBB) | DBB p.2 |
| U10 Keep score late in the stage | verified | — | Canada ADM p.37 |
| U12 8-minute quarters | verified | — | news report (it does not give the number of quarters, and neither does the item) |
| U12 Every player plays a full quarter | verified | — | BI p.2 |
| U12 Press in the 4th quarter only | verified | — | BI p.2 |
| U12 Score gap capped | verified | — | BI p.2 |
| U12 Help defence, defensive 3 seconds | verified | 包夹 → 夹击 | BI p.2, p.5 notes |
| U12 No 3-point basket | verified | — | BI p.2 |
| U12 Bring in 3 seconds and backcourt step by step | **corrected** | page p.13 → **p.12** (the table); 回场 → 球回后场 | BASPO p.12 |
| U12 Performance-league U12 | **corrected** | the federation is now named (DBB); numbers agree | DBB p.5, p.2 |
| U14 Shot clock from the front court | verified | — | Mini p.34 |
| U14 30-second shot clock | **corrected** | the full 30 s reset (offensive and defensive rebound, any foul) added; "standard" → "guideline", as the document calls itself | USAB ages 12–14 |
| U14 No zone | verified | — | BI U14; BBNZ f.iii; Mini p.34 |
| U14 No double-teams | verified | nameZh / Chinese 包夹 → 夹击 | BI p.4 |
| U14 Press, but not when far ahead | verified | — | BI U14 (15); USAB 12–14 (25) |
| U14 Groups A and B | **corrected** | now says this is the Shaanxi region's 2026 rule (not shown for the whole league), with its numbers: 12 players, two 4-minute halves in quarters 1–2, the change at the first dead ball after 4:15 | Shaanxi 竞赛规程 九（一）5–6 |
| U14 Everyone plays a full quarter | verified | — | BI U13–U14 |
| U14 Four 8-minute quarters | **corrected** | "As above" traced to three sources; the China figure is the Shaanxi region's | USAB 12–14; BBNZ f.v; Shaanxi 九（一）2 |
| U16 24-second clock, 14 on a rebound | verified | — | USAB grades 9–12; FIBA OBR 2020 Art. 29.2.6 |
| U16 Zone allowed, or not | **corrected** | "FIBA allows zone from U16" presented a Mini-manual suggestion as a FIBA rule; now "the FIBA Mini manual suggests no zone until the U16 age group" | Mini p.34; BBNZ g.i; Canada ADM p.46 |
| U16 Four 8-minute quarters | **corrected** | the China figure is now said to be the Shaanxi region's; the FIBA 4 × 10 is from Art. 8.1 | PPSC p.2; Shaanxi; FIBA OBR Art. 8.1 |

Notes on ages (also in the checkNotes):
- USA Basketball bands are 7–8, 9–11, 12–14 and grades 9–12.
- Basketball Ireland's U11 rules are filed at U10.
- Canada's stage bands: FUNdamentals 6–8 for girls and 6–9 for boys; Learn to Train 8–11 for girls and 9–12 for boys; Train to Train phase 2 13–15 for girls and 14–16 for boys.
- The 2018 China U8 league (born Sep 2009 – Aug 2011) is filed at U7.
- The junior high league (age 15 at most) is filed at U14.

## New items (2)
- **U8 · No stealing from the dribbler.** NBA / USA Basketball guidelines, Game Tactics for ages 7–8: "Stealing from a dribbler is not allowed throughout the competition"; coaches decide from 9–11. It is not a duplicate of "No grab", which bans grabbing the ball from a player's hands.
- **U10 · No screens.** DBB Miniregeln p.3 for U8, U10 and U12: "Keine Blöcke / Handoffs", with a penalty row ("Strafe") of 1 point and possession, throw-in at the centre line. Basketball Ireland U11: "No ball screens permitted". No existing item restricts screens. The sheet does not say in words that the point goes to the other team; that is how the penalty reads, and the checkNote says so.

Considered and not added: FIBA Mini "No 5 Second" (minor), and the USA Basketball "no backcourt timeline" for ages 7–8.

## Chinese
- `nameZh` and `howItRunsZh` only. Neutral wording throughout: the one 他 (U6 Light whistle) is gone.
- "Key" is 罚球区 throughout, as in the Mini CN keyway term and earlier batches. 限制区 stays only in Travel leeway, where the 2018 规程 itself says 限制区.
- A double team is 夹击 (Mini CN). 包夹 stays a trap.
- I added fibaNameZh to four items from Mini CN p.34: No throw-in, Don't guard the throw-in, Fast break and possession, No 8 second.
- The glossary gained 25 entries. The ones confirmed in the CBA-approved 篮球规则 2020 are 节, 决胜期, 进攻计时钟, 复位到14秒, 8秒/5秒违例, 掷球入界, 后场/前场, 中线, 限制区, 非法运球/两次运球, 带球走, 暂停, 替换, 队员5次犯规 and 球回后场. Mini CN and CBA mini-rules (repost) terms were added too. Still unconfirmed: 紧逼, 防守3秒 and 手递手. No existing entry was changed.

## Open questions for Luther
1. The FIBA sources disagree on zone. The Mini manual says no zone "until the U16 age group", while FIBA's Dos and Don'ts sheet says "until 14 years of age". Both are now quoted in the checkNotes. Which age should the library lead with?
2. The three 2026 China mini quarter lengths rest on a news report. If you have the CBA's 2026 指导意见 or the finals 竞赛规程, they can be cited instead.
3. The junior high items rest on the Shaanxi region's regulations. Do other regions, or the national league, use the same A/B split?
