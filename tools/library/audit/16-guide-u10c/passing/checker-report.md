# Checker report — 16-guide-u10c / passing
5 entries: **5 accept, 0 fix, 0 reject** (1 existing, 4 new).

## Existing
- Stationary Wall Passing – Chest — passing.1: right. Accept.

## New
- Catch your own dribble (USAB p.58–59, Receiving Skill 1 Drill 1): agrees. Accept.
- Bounce pass and chest pass to a coach (USAB p.53–55, Passing Skill 1 Drills 1–2): agrees; points merge both drills' points faithfully. Accept.
- Basic passes: against the wall, then in two lines (DBB p.45/PDF 47): agrees in every step, variation and note. Accept. Note: it includes the overhead pass, which the ladder places at passing 3; the passing.1 + passing.2 tags still describe the item's main work.
- Feeding (DBB p.46/PDF 48, Ballfüttern): agrees. The page's harder versions were split sensibly: overtaking and "every player has a ball, two balls at once" belong to Balljagd (in Ballfüttern everyone already has a ball); changing the pass, refusing the catch and the pointer standing behind the feeder (Anspieler = Ballfüttern) are given here. Balljagd is rightly left out. Accept. Not a duplicate of Pepper Passing (FIBA Mini: one ball round a full circle, a race); related.

## Series "Passing and catching: first steps"
Catch own dribble 1, to a coach 2, wall 3, partner 4. Wall before partner is stated by both sources; the wall-catching drill builds on catching your own dribble (USAB p.59). Catching your own dribble before the first pass to a coach is a choice — USAB prints passing before receiving — but nothing in the sources contradicts it.

## How this was checked (whole batch 16-guide-u10c)
- EXISTING items: every field compared with `git show HEAD:tools/library/items/<type>.json`. In all 13 existing items the only changes are the new Guide fields (`rungs`, `role`, `suits`, `status`, sometimes `series`) and a sentence appended to `checkNote` (the old note is an exact prefix). No text field changed. Each rung was read against tools/guide/ladder.json and the U10 rung map (docs/guide/U10_PROGRAMS.md).
- NEW items: read against the cached pages myself (German translated by me). DBB page rule confirmed from the contents (page-003–007.txt) and the footers: contents p.N = PDF page N+2 = the printed footer. Every cited pairing is right (34→36, 35→37, 36→38, 37→39, 41→43, 45→47, 46→48, 59→61, 70→72, 77→79, 102→104). USAB: PDF page + 28 = printed page; all citations (p.43–45, 53–55, 58–59, 65–67) are right.
- Both source URLs open (HTTP 200, application/pdf; the DBB file is the same 14,102,894 bytes as the cache).
- Diagrams: none proposed. The DBB pages viewed (page-043, -048, -104 images) carry photographs only; the USAB pages are text. Every notDrawn reason is true. Nothing to render.
- Duplicates: all of tools/library/items/*.json searched by name and by what each item does.
- Chinese: line counts match in every item; zhReviewed stays false. Searched every Chinese field for 他/她: one real hit (dribbling, Seated and standing dribble: 他们); the other hits are 其他 ("other"), not pronouns.
- Glossary (eight new entries): two-foot stop 双脚急停, feeder 喂球人, start game 开场游戏, exercise ball 健身球, wall bars 肋木, shooter's pocket 投篮口袋 are fine and honestly marked unconfirmed. Doubts: springboard 踏板 — in Chinese PE the Sprungbrett is usually 踏跳板 / 跳板, and 踏板 also means a step or pedal; soft landing mat 软垫 is loose for a Weichbodenmatte (the thick crash mat, usually 海绵垫 / 大软垫). Neither changes a drill's meaning; flagged for Luther's Chinese review.
