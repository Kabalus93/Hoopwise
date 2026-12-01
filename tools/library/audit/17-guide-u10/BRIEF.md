# Batch 17 — the Guide's U10 rung map (writer brief, read WITH ../WRITER.md)

2 Dec 2026. The HoopWise Guide (docs/guide/HANDOFF.md, tools/guide/) is a curriculum: a skill LADDER
(8 areas × 8 stages), per age a RUNG MAP (tools/guide/slots/U10.json) saying which technical work and which
game teach each rung ("passing.3" = passing at stage 3), and pathways (U10 C / B / A) whose phases name
rungs. A session shows the library items a slot NAMES; an empty slot shows empty, never a guess. 5 of the 32
U10 slots are filled (batch 16, tools/library/audit/16-guide-u10c/ — read its writer-report.md and one of
its proposal.json files to see the shape). This batch fills the rest, one GROUP of slots per writer.

Luther: "These drills are used with real children, so accuracy comes before volume." "Nothing in the Guide
is invented. Every drill comes from the handoff's source list."

## What WRITER.md says, and what is different here
Follow ../WRITER.md (sources, rules, Chinese, diagrams, rendering, glossary, do-nots) with these changes:
1. Your proposal holds ONLY the items you add or tag — not every item of the type.
2. Every item you add or tag gets the Guide fields: `rungs` (the rung ids it serves, from the slot),
   `role` ("technical" for the slot's technical work, "game" for its game), `suits` (Guide ages: "U10";
   add "U12" for Advanced-level (stage 5) work, "U8" only if it was already filed U8), `status`: "draft".
   NO `dose` (the sources give none; a dose is Luther's call).
3. New items are filed `age` "U10" (keep an existing item's age). Block: routine for practice drills
   (compete when the source scores it against a partner or a clock), smallGames / game for the games as
   batch 16 did. `type` = the folder's type.
4. A slot's technical work is usually several drills: write each drill the rung map names as its own item
   ONLY where the source describes it as a drill you can write up (steps from the source). Where several
   are levels of one skill, give them one `series` (easiest first, by the source's order). Do not split one
   source drill into several items, and do not merge two.
5. REUSE before you write: search every items/*.json for an item that already is this drill (by what it
   does, not only the name — the library has Jr. NBA, FIBA Mini, USA Basketball Part 2 items). If one
   exists and agrees with the source, TAG it (add the Guide fields, keep its text unless it is wrong) instead
   of writing a duplicate. Items already tagged for these rungs: see `python3 -c` over items/*.json for
   `rungs`, and the slot's "tagged" list in tools/guide/gen.py --report.

## Sources for this batch (cached)
- USA Basketball Youth Development Guidebook, SECOND EDITION (the whole book — the handoff's source list):
  `build/library-sources/pdf/usab-ltad/ltad.pdf`, text in `build/library-sources/text/usab-ltad/`.
  Two printed pages per PDF page: PDF page n holds printed pages 2n−4 and 2n−3 (PDF 55 = printed 106–107).
  Introductory level printed 63–104, FOUNDATIONAL 105–204, ADVANCED 205–308. Cite PRINTED pages, the level,
  the skill and drill as the book names them: "p.112–113, Foundational Level, Ball Handling & Dribbling,
  Skill 3, Drill 2: …". sourceTitle "USA Basketball Youth Development Guidebook, Second Edition";
  sourceUrl https://cloud.rampinteractive.com/visionbasketballacademy/files/LTAD%20USA%20Basketball.pdf
  Render pages to look at the figures: `swift tools/library/scripts/pdfpages.swift image
  build/library-sources/pdf/usab-ltad/ltad.pdf build/library-sources/img/usab-ltad <pdf pages>`.
  (The older `text/usab-guide-2` is the Part 2 extract earlier batches cited; for Introductory items you may
  cite either — say which.)
- DBB Minileitfaden 2022 (German federation mini guide): `build/library-sources/pdf/dbb-mini2022/`,
  text `build/library-sources/text/dbb-mini2022/`. The rung map cites the CONTENTS page; the PDF page is
  contents + 2 (batch 16 entries give both: "p.70 in the contents (page 72 of the PDF) — original title: …").
  Games are named in English in the rung map; keep the German title in sourcePage.

## Output (write only these)
- `tools/library/audit/17-guide-u10/<group>/<type>/proposal.json` — one folder per item type you touch.
- `tools/library/audit/17-guide-u10/<group>/slots.json` — per slot of your group:
  `{"<first rung id of the slot>": {"technical": [item keys, in the order a session should climb them],
  "game": "<item key>" | null, "note": "what is missing and why, or empty"}}`.
  Every key you list must be an existing item or one in your proposals.
- `tools/library/audit/17-guide-u10/<group>/writer-report.md` — as WRITER.md asks, plus per slot: what the
  rung map asks for, what you wrote/tagged, and what the source did not have.
- Extend `tools/library/glossary.json` (another writer may be extending it at the same time: re-read it
  right before you write, add your terms, keep everything already there, valid JSON).

## Do not
Everything in WRITER.md's "Do not", plus: do not edit tools/guide/, slots, or other groups' folders.
Do not write a game another group owns (each group's brief says which games are its own).
