# Batch 15 — the rule options (addendum to WRITER.md and CHECKER.md)

The 54 items in `tools/library/items/rules.json` (kind "rule") are NOT drills. They are game rules a coach
can choose for a game at that age (shown under the Game block, never planned). This batch is ACCURACY ONLY.
Everything in WRITER.md / CHECKER.md applies, with these differences:

- Folder: `tools/library/audit/15-rules/`.
- NO steps, points, variations, diagrams or series. Write `notDrawn`: "A rule, not a drill." for every item.
  No new items unless a cited federation document plainly contains a youth rule option the library lacks AND
  it is clearly useful; keep that to a handful at most (zero is fine).
- For each item check that `howItRuns` says what the source says: the numbers above all (minutes, periods,
  seconds, points, metres, ages), and whether the source makes it a RULE (a federation competition rule) or a
  RECOMMENDATION (the FIBA Mini manual's options). Say it as the source does; never present a suggestion as a
  federation rule, or one country's rule as universal. Name the federation in howItRuns when the rule is one
  body's (e.g. "Basketball Ireland's U12 rule: …").
- Fill `sourceTitle`, `sourcePage` (page / section / rule number as printed), `sourceUrl`.
- The age is Luther's sorting: keep it, but say in checkNote when the source's own age band differs
  (e.g. USA Basketball "ages 9–11" filed at U10).
- WEAK SOURCES:
  - "Sources and checks tab" and "As above" are cells of Luther's old document, not sources. Trace the
    rule to a real source if one of the other cited or obvious documents states it (and cite that);
    otherwise `unverifiable`, text unchanged.
  - Chinese news reports (Sina / China Sports Daily, a Shaanxi notice) about Chinese youth competitions:
    try first to find and open the OFFICIAL notice or rules they report (中国篮球协会 / 省篮协 / 教育厅 —
    e.g. 小篮球联赛 竞赛规程, 规则); cite it if you can open it. If only the news report can be opened,
    keep the item, cite the report honestly as a news report, and verify it against what the report says
    (verification "verified" only if the report states it; say in checkNote that the source is a news
    report, not the rule text).
  - The FIBA "Dos and Don'ts" cell: find the actual FIBA document; if it cannot be found, `unverifiable`.
- Known PDFs (download into build/library-sources/pdf/rules/, extract with pdfpages.swift):
  USA Basketball youth guidelines (quickscores link in the items), Basketball Ireland National Underage
  Rules, DBB Miniregeln 2024, Canada Basketball ADM, Basketball New Zealand Regulations Book 3, Basketball
  Ireland PPSC handbook 2026-27, BASPO Basketball at School (cached: pdf/baspo-school.pdf). FIBA Mini manual
  pp.33–34 are cached (text/mini-eng/page-035.txt, page-036.txt; Chinese text/mini-chn/).
- Chinese: `nameZh` and `howItRunsZh` only (rules have no lists); `fibaNameZh` stays (the Mini Chinese
  edition's own name for the rule — check it against text/mini-chn). Terms in glossary.json (8 秒, 24 秒,
  进攻时间, 区域联防, 包夹, 掷界外球, 罚球线, 节 …), neutral wording.
