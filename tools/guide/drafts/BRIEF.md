# Drafting an age group's programs and rung map (brief)

2 Dec 2026. Luther agreed that the Guide's other age groups be DRAFTED: for each of U6, U8, U12, U14 and
U16, three programs (pathways C, B, A) and the age group's rung map, following the method of his U10
programs exactly, marked draft for his review. Repo: /Users/luthermutombo/Developer/hoopwise.

## Read first
1. docs/guide/TERMS.md — the words (rung, slot, pathway, phase, session, program …).
2. docs/guide/FRAMEWORK.md — the ladder, the age rules, the level table (each track's entry and target
   stage), the phase template, the SELECTION RULES (every rung enters a phase paired with one technical
   series and one game the target skill wins; nothing the age rules close), the German timing cross-check.
3. docs/guide/U10_PROGRAMS.md — Luther's pilot: how a phase row becomes sessions, the rung map's shape, the
   three programs, checks and gaps. YOUR AGE GROUP'S DRAFT FOLLOWS THIS METHOD AND SHAPE.
4. tools/guide/ages.json (your age's rules, tracks, closed tactics), ladder.json, checks.json,
   sources.json, slots/U10.json and pathways/U10-*.json (the data shape you write), docs/guide/HANDOFF.md
   (the source list and the decisions already taken), docs/guide/ACTIVITY_LIST_U8_U10.md (sourced U8/U10
   games and exercises with pages).
5. `python3 tools/guide/gen.py --check` validates everything you write (entry/target must equal the level
   table, phases 1–4, at most one new rung per area per phase, no closed rung, every rung a phase uses has a
   slot, every slot's technical work cites a source, every game cites a page or the slot says why it has
   none). It must pass before you finish. `--report` shows slots and what is filled.

## What you write (only these files)
- `tools/guide/pathways/<AGE>-C.json`, `-B.json`, `-A.json` — same shape as U10's, plus `"draft": true`.
  English text; `purposeZh` and `checksZh` in plain coaching Chinese (unreviewed — terms from
  tools/library/glossary.json); `summaryZh` too. Every phase: purpose, targets (rungs; `reading` where the
  framework's words took interpretation), routine (with `from`), game form (teamRungs, forms, rule where
  the form has one), checks (what the coach looks for at the phase's end, plain and observable).
- `tools/guide/slots/<AGE>.json` — `"draft": true`, a `note` saying it is a draft and what it rests on, one
  slot per rung (or rungs taught together) that any of the three pathways uses: technical `text` (what the
  sources teach at that rung for this age), `sources` (source ids from sources.json with `ref` — the USA
  Basketball level and skill, the page — and `page`), and `game` {name (English), nameSource (the source's
  own name), source, page, note} chosen from a source on the list that suits the age — or `"game": null`
  with a `gap` saying honestly why none fits. `libraryKeys` / `libraryKey`: ONLY existing library items
  (tools/library/items/*.json) that truly are that work and suit this age (see reuse below); otherwise leave
  them out — library writers fill them later.
- `docs/guide/<AGE>_PROGRAMS.md` — the draft written up like U10_PROGRAMS.md (how to read, rung map,
  the three programs, checks and gaps), headed "DRAFT — written by Claude on 2 Dec 2026 for Luther's
  review", and a section "Choices made for Luther to review": every game–rung pairing and every phase-order
  decision, with why, and anything uncertain.
- `tools/guide/drafts/<AGE>-reuse.json` — `{"<library key>": {"slot": "<rung id>", "role":
  "technical"|"game", "why": "…"}}` for every existing item your slots name, so its `suits` gets your age.

## Rules
1. **Nothing invented.** Rungs and stages come from the ladder and the level table. Technical work comes
   from the USA Basketball guidebook (second edition, cached: build/library-sources/text/usab-ltad/, PDF
   page n = printed pages 2n−4 and 2n−3; Introductory 63–104, Foundational 105–204, Advanced 205–308,
   Performance 309 onward). Games come from the handoff's source list: the DBB mini guide (U8–U12; text
   build/library-sources/text/dbb-mini2022/, PDF page = contents page + 2), the FIBA mini manual (U6/U8;
   text build/library-sources/text/mini-eng/ and mini-chn/, PDF page = printed + 2), Jr. NBA practice plans
   (build/library-sources/jrnba/<level>-<n>.txt; Rookie ≈ U8, Starter ≈ U10, All-Star ≈ U12, MVP ≈ U14/16),
   the DBB 2016 framework (fetch build/library-sources/pdf/ if not cached — URL in sources.json) for when a
   skill is introduced. Open every page you cite. Where a rung's work or game is not in any listed source,
   say so (a gap) — never fill it with something else.
2. **The age rules first.** Closed tactics (no screens before U14, no zone defence before U16, no double
   teams before U14) and the age group's game format (ages.json). gen.py enforces closed rungs; you also keep
   closed tactics out of the technical text and games you pick.
3. **Follow U10's method:** four phases of 20 sessions; phase purposes from the framework's template, bent
   where the track's stage span needs it (U10 C covers two stages; say so in the pathway `note`); 3–5 targets
   a phase, at most one new rung per area; the routine carries the previous phase's rungs; Block 3 game form
   in the age's format with one team rung as the teaching point; phase checks observable.
4. **Reuse what exists.** Where your age's rung is the same work as U10's slot (same stage, sources that
   suit the age), use the same technical text, sources and the same library keys — and list them in
   reuse.json. Do not reuse across ages whose rules differ (e.g. a 4 v 4 game at a 3 v 3 age).
5. **Draft markers** on every pathway and the slot map; the doc says draft at the top.
6. Do not edit Swift, tools/library/, other ages' files, sources.json, ladder.json, ages.json or checks.json
   (if one of those is wrong or missing something, say so in the doc). Do not commit. No sub-agents.

## Done means
gen.py --check passes; your report lists, per track, the four phases (purpose, targets), how many slots
the age needs, how many reuse existing items, how many need new library items (with the source pages for
each), and the gaps.
