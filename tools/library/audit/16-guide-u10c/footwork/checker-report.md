# Checker report — 16-guide-u10c / footwork
4 entries: **3 accept, 1 fix, 0 reject** (2 existing, 2 new).

## Existing
- 1.2.3. Triple Threat — ballHandling.1 (triple threat): right (the game also dribbles, ballHandling.2 would fit too). Accept.
- Running, Pivoting, and Body Control — footwork.1 + footwork.2: right (pivot 180°, run to a jump stop at a spot). Accept.

## New (DBB p.41 / PDF page 43, one page, two exercises, four harder versions not tied to either)
- Near miss: text and notes agree; "stride stop or two-foot stop" comes from the page's learning goals. **Fix**: harder version 2 (partner tries to touch the other's ball; protect the ball and pivot) went to neither item and the note did not say it was dropped. It is a partner task, so it is added here. Split after the fix: Near miss 1, 2, 4; Change trees 3, 4.
- Change trees ("Bäumchen wechsel dich"): agrees. Accept. "Change trees" is a literal but fair English name (the game is the playground "puss in the corner"); no foreign name left.

## Series "Stops and pivots: first steps"
Near miss 1, Change trees 2, Running/pivoting 3: the DBB page order, then USAB Skill 3, which builds on Skills 1–2. Justified.

## How this was checked (whole batch 16-guide-u10c)
- EXISTING items: every field compared with `git show HEAD:tools/library/items/<type>.json`. In all 13 existing items the only changes are the new Guide fields (`rungs`, `role`, `suits`, `status`, sometimes `series`) and a sentence appended to `checkNote` (the old note is an exact prefix). No text field changed. Each rung was read against tools/guide/ladder.json and the U10 rung map (docs/guide/U10_PROGRAMS.md).
- NEW items: read against the cached pages myself (German translated by me). DBB page rule confirmed from the contents (page-003–007.txt) and the footers: contents p.N = PDF page N+2 = the printed footer. Every cited pairing is right (34→36, 35→37, 36→38, 37→39, 41→43, 45→47, 46→48, 59→61, 70→72, 77→79, 102→104). USAB: PDF page + 28 = printed page; all citations (p.43–45, 53–55, 58–59, 65–67) are right.
- Both source URLs open (HTTP 200, application/pdf; the DBB file is the same 14,102,894 bytes as the cache).
- Diagrams: none proposed. The DBB pages viewed (page-043, -048, -104 images) carry photographs only; the USAB pages are text. Every notDrawn reason is true. Nothing to render.
- Duplicates: all of tools/library/items/*.json searched by name and by what each item does.
- Chinese: line counts match in every item; zhReviewed stays false. Searched every Chinese field for 他/她: one real hit (dribbling, Seated and standing dribble: 他们); the other hits are 其他 ("other"), not pronouns.
- Glossary (eight new entries): two-foot stop 双脚急停, feeder 喂球人, start game 开场游戏, exercise ball 健身球, wall bars 肋木, shooter's pocket 投篮口袋 are fine and honestly marked unconfirmed. Doubts: springboard 踏板 — in Chinese PE the Sprungbrett is usually 踏跳板 / 跳板, and 踏板 also means a step or pedal; soft landing mat 软垫 is loose for a Weichbodenmatte (the thick crash mat, usually 海绵垫 / 大软垫). Neither changes a drill's meaning; flagged for Luther's Chinese review.
