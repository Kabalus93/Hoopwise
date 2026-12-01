# Checker report — 16-guide-u10c / shooting
3 entries: **3 accept, 0 fix, 0 reject** (1 existing, 2 new).

## Existing
- Form shooting progression — shooting.1 + shooting.2: right (Skills 2–4 = shooting to yourself / wall; Skill 5 = at a hoop). Accept.

## New
- Shooting form without a ball (B.E.E.F.) (USAB p.65–67, Skill 1): every element agrees (foot alignment by the arch, elbow "U" in line with toe and knee, eyes on one spot a few seconds after, elbow in front of the ear, four fingers down, cookie jar, freeze). Accept.
- Shooting course (DBB p.59/PDF 61, Wurfparcours): agrees. Accept. One ambiguity for the record: the page's second list is headed "Wurf auf" (floor, mat, box, bench, trampoline, springboard), which can read "throw onto"; the harder version "Wurf auf/von/mit kombinieren" and the surfaces themselves support the writer's "shoot from". Related to U6 Target throw (FIBA Mini) but a different source, age and format (a course, shooting from surfaces).

## Series "Shooting form"
B.E.E.F. 1, Form shooting progression 2 = USAB Skill 1, then Skills 2–5. Right.

## How this was checked (whole batch 16-guide-u10c)
- EXISTING items: every field compared with `git show HEAD:tools/library/items/<type>.json`. In all 13 existing items the only changes are the new Guide fields (`rungs`, `role`, `suits`, `status`, sometimes `series`) and a sentence appended to `checkNote` (the old note is an exact prefix). No text field changed. Each rung was read against tools/guide/ladder.json and the U10 rung map (docs/guide/U10_PROGRAMS.md).
- NEW items: read against the cached pages myself (German translated by me). DBB page rule confirmed from the contents (page-003–007.txt) and the footers: contents p.N = PDF page N+2 = the printed footer. Every cited pairing is right (34→36, 35→37, 36→38, 37→39, 41→43, 45→47, 46→48, 59→61, 70→72, 77→79, 102→104). USAB: PDF page + 28 = printed page; all citations (p.43–45, 53–55, 58–59, 65–67) are right.
- Both source URLs open (HTTP 200, application/pdf; the DBB file is the same 14,102,894 bytes as the cache).
- Diagrams: none proposed. The DBB pages viewed (page-043, -048, -104 images) carry photographs only; the USAB pages are text. Every notDrawn reason is true. Nothing to render.
- Duplicates: all of tools/library/items/*.json searched by name and by what each item does.
- Chinese: line counts match in every item; zhReviewed stays false. Searched every Chinese field for 他/她: one real hit (dribbling, Seated and standing dribble: 他们); the other hits are 其他 ("other"), not pronouns.
- Glossary (eight new entries): two-foot stop 双脚急停, feeder 喂球人, start game 开场游戏, exercise ball 健身球, wall bars 肋木, shooter's pocket 投篮口袋 are fine and honestly marked unconfirmed. Doubts: springboard 踏板 — in Chinese PE the Sprungbrett is usually 踏跳板 / 跳板, and 踏板 also means a step or pedal; soft landing mat 软垫 is loose for a Weichbodenmatte (the thick crash mat, usually 海绵垫 / 大软垫). Neither changes a drill's meaning; flagged for Luther's Chinese review.
