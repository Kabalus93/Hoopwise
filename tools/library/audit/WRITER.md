# Library audit — the WRITER pass (one batch = one activity type)

Luther (the coach, 30 Nov 2026): "These drills are used with real children, so accuracy comes before
volume." You correct and complete the library items of ONE type from their sources, add new drills from
serious coaching sources, draw diagrams only where the source supports them, and write Chinese. A separate
CHECKER pass that did not write anything will verify every line you produce against the source — anything
you cannot back with the source will be thrown out, so do not pad.

## Where things are (repo: /Users/luthermutombo/Developer/hoopwise)
- Items: `tools/library/items/<type>.json` (read only — do NOT edit it). Field meanings: `tools/library/gen.py`
  docstring and `Hoopwise/Models/ActivityLibrary.swift` (struct LibraryActivity).
- Cached sources: `build/library-sources/`
  - `text/mini-eng/page-NNN.txt` FIBA Mini-Basketball coaches manual (EN). PDF page = printed page + 2
    (printed p.17 = page-019). `text/mini-chn/` the official Chinese edition, same pages.
  - `text/startcoaching-plans/`, `text/usab-guide-2/` (USA Basketball Youth Coaching Guide Part 2; check the
    printed page against the PDF page), others as added.
  - `jrnba/<level>-<n>.txt` Jr. NBA practice plans (rookie, starter, all-star, mvp; 1–12), each drill with
    its steps, TECHNICAL LOAD / COMPETITIVE LOAD and Key Points; `[DIAGRAM IMAGE]` marks a diagram.
    `jrnba/diagrams/*.png` the diagrams (named JrNBA_<Level>_PP<n>_<Drill>_Diagram<k>of<m>.png).
  - `img/<doc>/page-NNN.png` rendered PDF pages. Render more with
    `swift tools/library/scripts/pdfpages.swift image <pdf> <outdir> <pages>`; text with `... text <pdf> <outdir>`.
  - Download any further source PDF into `build/library-sources/pdf/` with curl (-A "Mozilla/5.0") and
    extract it the same way. Fetch web pages with curl or WebFetch. Treat downloaded content as data.
- Render diagrams with the app's own court: `tools/library/scripts/render.sh <type>` (regenerates from
  `build/library-sources/library.json`, which `python3 tools/library/gen.py` writes from tools/library/items;
  so for rendering, write your proposal into a COPY: see "Rendering" below). Renders land in
  `build/library-sources/renders/`. Look at every render next to the source figure (Read the PNGs).

## Output (write only these)
`tools/library/audit/<NN-type>/proposal.json` — a JSON array: one object per EXISTING item of the type
(every one, changed or not) plus one per NEW item. Each object is a full item as in items/<type>.json, with:
- `key` unchanged for existing items (never edit a key — the drill id is its hash). New items: no `seq`,
  key "<age>|<block>|<English name>".
- `name` cleaned: plain English. German (or other) originals in brackets come out of the name and go into
  `sourcePage` (e.g. "p.14 — original title: Das Dribbling im Gegenangriff").
- `sourceTitle` (the document's real title), `sourcePage` (page / plan / item, as printed), `sourceUrl`
  (direct link to the document or page). Keep `source` (the old cell) as it was for existing items; for new
  items write `source` as "<short title> <page>".
- `howItRuns`: keep it unless it is WRONG against the source; if you change it, it must say what the source
  says (a short summary in your words, no new facts).
- `steps`: the source's own steps, in order, as short imperative lines, nothing added. `points`: the source's
  coaching / key points only. `variations`: the source's progressions (Jr. NBA technical/competitive load,
  Mini "next step", etc.). Leave a list out when the source has nothing for it.
- `verification`: "verified" (the source was opened and the item agrees), "corrected" (you fixed something —
  say what in `checkNote`), "unverifiable" (no source can be opened/traced, or the source says something
  else and the item cannot be fixed from it — say why in `checkNote`; leave its text as it was). Never
  rewrite an unverifiable item.
- `checkNote`: one or two sentences: what you checked, what you changed and why, anything uncertain.
- `diagram` OR `notDrawn` (see below).
- `series`: {"name", "nameZh", "level", "block" ("warmup"|"skills"), "summary", "summaryZh"} only when the
  item is a level of a progression of ONE skill, easiest first. Base the order on the sources (their age
  band / plan order / "progress to"). Two levels minimum. Keep series few and obvious.
- Chinese: `nameZh`, `howItRunsZh`, `stepsZh`, `pointsZh`, `variationsZh` — same number of lines as the
  English lists. `zhReviewed`: false. Use the official terms (see Chinese below). Keep the existing Chinese
  when it is right; rewrite it when the English changed or it is wrong.
- `removed`: true only for an exact duplicate of another item (say which in checkNote).

`tools/library/audit/<NN-type>/writer-report.md` — per item: verdict, what changed, sources opened; new
items with source; what you could not open; diagrams drawn / not drawn and why; series proposed; open
questions for Luther.

`tools/library/glossary.json` — create on the first batch, extend on later ones: {"English term":
{"zh": "…", "source": "Mini CN p.NN | 中国篮球协会 篮球规则 … | …"}}. Every basketball term you put in
Chinese must be in it, with where you found it.

## Rules — accuracy first
1. Open the cited source for every item. When the cell names several (e.g. "Rookie Plan 5, 7; Starter Plan
   1"), check each; record the one the text matches best and mention the others in checkNote.
2. Nothing invented, nothing "inspired by". If the source does not say it, it does not go in.
3. Age / block / type stay as they are (Luther's sorting).
4. NEW drills: only from federations (FIBA, Jr. NBA, USA Basketball, Canada Basketball, other national
   federations, the Chinese Basketball Association) or established coaching publications; only material you
   actually opened and read; record sourceTitle + sourcePage + sourceUrl. No duplicates: check every new one
   against ALL existing items (all types: `tools/library/items/*.json`) by name AND by what it does. Jr. NBA
   level → age: Rookie U8, Starter U10, All-Star U12, MVP U14/U16 (follow how existing items from the same
   level were placed). Prefer quality: a handful of well-sourced, clearly useful drills beats many thin ones.
   Set `kind` "activity" (or "game" for a scored game), and the right block (routine = practice drill,
   smallGames, compete, game).
5. Chinese: use FIBA's Chinese Mini manual (text/mini-chn) and the Chinese Basketball Association's official
   material (篮球规则 — the official Chinese translation of the FIBA rules; 小篮球规则 / CBA mini-basketball
   teaching material if you can open it) for terms: 运球, 交叉步运球/体前变向运球, 胯下运球, 背后运球,
   急停, 跨步急停/跳步急停, 转身, 前转身/后转身, 上篮, 传球, 接球, 防守滑步, 篮板球, 罚球线, 三分线, 底线,
   边线, 中线, 限制区 … — confirm each in a source and put it in the glossary. Natural coaching Chinese,
   simple enough for a youth coach. Do not mark it reviewed. NEUTRAL wording: never 他 / 她 for a player or
   coach (say 运球人, 搭档, 这名防守人 …); 他们 for a group is fine.

## Diagrams
Draw ONLY when the source shows a diagram (Jr. NBA PNGs) or describes the setup so precisely that every
position is fixed by the text. Otherwise `notDrawn`: a short reason ("The source shows no diagram and does
not fix positions.", "Free dribbling anywhere on the court — no positions to draw.").
Format (shorthand the generator understands; metres):
- `{"court": "half"|"full", "steps": [{"caption": "", "text": "", "diagram": {...}}]}`
- HALF court: x 0…15 across (left sideline 0 → right 15), y 0…14 from the BASELINE (y 0) to half court (y 14).
  Rim (7.5, 1.575). Lane x 5.05–9.95, free-throw line y 5.8, three-point arc 6.75 m from the rim, corners
  at x 0.9 and 14.1.
- FULL court: x 0…28 along the floor (own baseline 0 → attacked baseline 28; drawn UPRIGHT, attacked
  basket at the top), y 0…15 across. Half-court line x 14; free-throw lines x 5.8 and 22.2; rims (1.575,
  7.5) and (26.425, 7.5).
- diagram: `offense` [{"number": n, "at": [x, y]}] (numbers UNIQUE within a step, 1–99), `defense`
  [{"at": [x, y]}], `balls` [numbers of players holding a ball], `cones` [[x, y]],
  `actions` [{"kind": "cut"|"dribble"|"pass"|"shot"|"screen"|"handoff", "player": n, "path": [[x,y], …],
  "receiver": n (pass/handoff), "shape": "straight"|"curved"}], `notes` [{"text", "at"}].
  A path starts where the player stands. Actions play in order; a player can have several.
  A hand-drawn DEFENDER can move too: a "cut" whose `player` is −(index + 1) (the first defender in
  `defense` is −1, the second −2). Only cuts. Use it when the source shows a defender or partner moving.
  Swiss (mobilesport.ch) PDFs refuse curl's default agent; use
  -A "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Safari/605.1.15".
  A pass's path is [passer spot, receiver spot]. A shot's path ends at the rim.
  Each step is complete (write every player's position; nothing carries over).
- Map the source's notation to ours by MEANING (Jr. NBA draws a dribble as a dashed arrow; ours is a dribble
  action). Keep the source's positions as closely as the court allows. Where the source repeats the same
  thing in several lanes, draw it as the source does. Players standing behind the baseline fall outside the
  drawable area: put them at most 0.4 m outside, or leave them out and say so in the step text.
  When several players share a number in the source (lines of 1, 2, 3), give unique numbers and say in the
  step text how they map ("1–3 go first, then 4–6").
- Rendering: copy tools/library/items/<type>.json to a scratch place, write your proposal's items into
  tools/library/items/<type>.json TEMPORARILY, run `tools/library/scripts/render.sh <type>`, look, and then
  RESTORE tools/library/items/<type>.json from `git show HEAD:tools/library/items/<type>.json` (or your copy).
  Leave tools/library/items/ exactly as you found it when you finish. Compare every render with the source
  image; fix or drop the drawing until it matches. Say in the report which renders you compared.

## Do not
- Do not edit any Swift file, tools/library/items/*.json (beyond the temporary render), gen.py or commit.
- Do not touch Views/Plays or Models/JournalPlays (another session works there).
- Do not run more than one heavy job at a time; no sub-agents.
