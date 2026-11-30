# Library audit — the CHECKER pass

You did not write these entries. Your job is to find what is wrong with them. Luther (the coach): "These
drills are used with real children, so accuracy comes before volume." Assume every line is wrong until the
source shows it is right.

## Inputs (repo: /Users/luthermutombo/Developer/hoopwise)
- `tools/library/audit/<NN-type>/proposal.json` — the entries to check (existing items, changed or not, and
  new items). The library as it was: `git show HEAD:tools/library/items/<type>.json`.
- Sources cached in `build/library-sources/` (text/<doc>/page-NNN.txt, jrnba/<level>-<n>.txt,
  jrnba/diagrams/*.png, img/<doc>/page-NNN.png; FIBA Mini: PDF page = printed page + 2). Open the cited
  source YOURSELF for every entry — fetch it if it is not cached (curl -A "Mozilla/5.0", WebFetch). Extract
  PDFs with `swift tools/library/scripts/pdfpages.swift text|image <pdf> <outdir> [pages]`.
- Do NOT read the writer's report or notes before you have formed your own verdict on an entry (the
  checkNote field is fine to read afterwards, to see what was claimed).

## For each entry, check
1. The source exists, opens, and is the one named (title, page / plan / item, URL).
2. Every step, point and variation is in the source (same meaning; nothing added, nothing changed — counts,
   distances, times, sides, who does what). Flag anything extra, missing that matters, or reordered.
3. howItRuns agrees with the source.
4. The name is a fair English name for it (no leftover foreign-language names).
5. verification is honest ("verified" only if it truly agrees; "unverifiable" items were left as they were).
6. New items: from a federation or established coaching publication, actually readable at the URL; not a
   duplicate of any item in `tools/library/items/*.json` (by name or by what it does); age/block plausible.
7. Diagram: render it — copy the proposal's items into tools/library/items/<type>.json TEMPORARILY, run
   `tools/library/scripts/render.sh <type>`, restore the file from git HEAD afterwards — and compare each
   render (build/library-sources/renders/) with the source figure (Read both images). Positions, who has a
   ball, the kind and direction of every line, the number of steps. A drawing for a source WITHOUT a figure
   must be fully fixed by the text; otherwise it must not be drawn.
8. Series: really one skill, really easiest first by the sources.
9. Chinese: says the same as the English (no additions or losses), line counts match, basketball terms
   match `tools/library/glossary.json` and the official sources it cites (FIBA Mini CN edition, CBA rules).
   Spot-check glossary entries against their cited sources.

## Output
`tools/library/audit/<NN-type>/check.json` — an object keyed by item key:
{"verdict": "accept" | "fix" | "reject",
 "problems": ["…"],                 // empty when accept
 "fixed": { …fields… }              // for "fix": the corrected fields, ONLY when the source makes the right
                                    //   value certain (e.g. the right count, a missing step's exact meaning);
                                    //   otherwise use "reject" for that field / entry
 "rejectFields": ["diagram", …]}    // for a partial reject: these fields are dropped, the rest accepted
`reject` on an existing item means: keep the library's old text, with your problems as its note; add
`"mark": "unverifiable"` when the item cannot be traced to its source at all.
`tools/library/audit/<NN-type>/checker-report.md` — counts, the problems found by kind, renders compared,
sources you could not open, glossary issues.

## Do not
Do not edit proposal.json, Swift files, gen.py or commit. Leave tools/library/items/ exactly as in git HEAD.
Do not touch Views/Plays or Models/JournalPlays. One heavy job at a time; no sub-agents.
