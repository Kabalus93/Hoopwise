# Checker report — 16-guide-u10c / layups
1 entry, existing: **1 accept**.
- Snatching the Basketball — rebounding.1 + rebounding.2 (the ladder's one entry for stages 1–2: jump, snatch with two hands, pull to the chin): right; role technical matches the rung map.

## How this was checked (whole batch 16-guide-u10c)
- EXISTING items: every field compared with `git show HEAD:tools/library/items/<type>.json`. In all 13 existing items the only changes are the new Guide fields (`rungs`, `role`, `suits`, `status`, sometimes `series`) and a sentence appended to `checkNote` (the old note is an exact prefix). No text field changed. Each rung was read against tools/guide/ladder.json and the U10 rung map (docs/guide/U10_PROGRAMS.md).
- NEW items: read against the cached pages myself (German translated by me). DBB page rule confirmed from the contents (page-003–007.txt) and the footers: contents p.N = PDF page N+2 = the printed footer. Every cited pairing is right (34→36, 35→37, 36→38, 37→39, 41→43, 45→47, 46→48, 59→61, 70→72, 77→79, 102→104). USAB: PDF page + 28 = printed page; all citations (p.43–45, 53–55, 58–59, 65–67) are right.
- Both source URLs open (HTTP 200, application/pdf; the DBB file is the same 14,102,894 bytes as the cache).
- Diagrams: none proposed. The DBB pages viewed (page-043, -048, -104 images) carry photographs only; the USAB pages are text. Every notDrawn reason is true. Nothing to render.
- Duplicates: all of tools/library/items/*.json searched by name and by what each item does.
- Chinese: line counts match in every item; zhReviewed stays false. Searched every Chinese field for 他/她: one real hit (dribbling, Seated and standing dribble: 他们); the other hits are 其他 ("other"), not pronouns.
- Glossary (eight new entries): two-foot stop 双脚急停, feeder 喂球人, start game 开场游戏, exercise ball 健身球, wall bars 肋木, shooter's pocket 投篮口袋 are fine and honestly marked unconfirmed. Doubts: springboard 踏板 — in Chinese PE the Sprungbrett is usually 踏跳板 / 跳板, and 踏板 also means a step or pedal; soft landing mat 软垫 is loose for a Weichbodenmatte (the thick crash mat, usually 海绵垫 / 大软垫). Neither changes a drill's meaning; flagged for Luther's Chinese review.
