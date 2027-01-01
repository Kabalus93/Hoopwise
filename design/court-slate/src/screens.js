// What the slate shows, drawn at the panel's own 1600 x 1200 pixels in 16
// greys. The page maps this canvas onto the 3D screen; render-screens.mjs
// saves the same screens for the Blender stills.
//
// Plays and drills are Hoopsidian's own data (data.js, from StarterPlays.json
// and ActivityLibrary.json), drawn by the rules of Shared/Plays/
// JournalPlayCourt.swift in ink instead of colour. The athletes are the
// fictional ones of the app's sample season.

import { horns, starPassing } from "./data.js";

export const W = 1600, H = 1200;
const INK = "#121212", MID = "#5e5e5e", SOFT = "#9a9a9a", HAIR = "#c4c4c4", PAPER = "#ffffff";
const SANS = '"Slate Sans", "Slate SC", sans-serif';
const RAIL = 196;

export const roster = [
  ["李浩然", "Lǐ Hào Rán"], ["陈雨彤", "Chén Yǔ Tóng"], ["王子航", "Wáng Zǐ Háng"], ["赵欣怡", "Zhào Xīn Yí"],
  ["刘俊熙", "Liú Jùn Xī"], ["杨思琪", "Yáng Sī Qí"], ["黄奕辰", "Huáng Yì Chén"], ["周沐阳", "Zhōu Mù Yáng"],
  ["吴可欣", "Wú Kě Xīn"], ["徐天佑", "Xú Tiān Yòu"], ["孙语萱", "Sūn Yǔ Xuān"], ["马成泽", "Mǎ Chéng Zé"],
];

const plan = [
  { time: "10:00", block: "Warm-up", en: "Hesitation dribble", zh: "犹豫运球" },
  { time: "10:08", block: "Warm-up", en: "Star Passing", zh: "星星传球", open: "drill" },
  { time: "10:16", block: "Skills", en: "Pass and Cut, 2 on 2", zh: "传切配合2对2" },
  { time: "10:30", block: "Play", en: "Horns", zh: "牛角战术", open: "play" },
  { time: "10:42", block: "Game", en: "One-basket game, 3 v 3", zh: "一个篮筐上的3对3" },
];

const freshBoard = () => [
  { n: 1, x: 7.5, y: 9.4 }, { n: 2, x: 13.2, y: 5.6 }, { n: 3, x: 1.8, y: 5.6 }, { n: 4, x: 5.05, y: 5.8 }, { n: 5, x: 9.95, y: 5.8 },
];

const canvas = (w = W, h = H) => Object.assign(document.createElement("canvas"), { width: w, height: h });

export class Slate {
  constructor({ calm = false } = {}) {
    this.out = canvas();                 // what the panel shows
    this.octx = this.out.getContext("2d");
    this.buf = canvas();                 // the next picture
    this.g = this.buf.getContext("2d", { willReadFrequently: true });
    this.calm = calm;
    this.screen = "today";
    this.marks = roster.map(() => 0);    // 0 none, 1 present, 2 excused
    this.step = 0;
    this.playing = 0;
    this.moment = null;                  // 0...1 of a step while it plays
    this.trail = [];
    this.board = freshBoard();
    this.strokes = { court: [], note: [] };
    this.toast = "";
    this.hits = [];
    this.partials = 0;
    this.onchange = () => {};
    this.onscreen = () => {};
    this.render();
    this.octx.drawImage(this.buf, 0, 0);
  }

  get portrait() { return this.screen === "roll"; }
  get present() { return this.marks.filter((m) => m === 1).length; }
  get inked() { return this.screen === "court" || this.screen === "note"; }

  // ---------------------------------------------------------------- panel

  go(screen) {
    if (screen === this.screen) return;
    this.stop();
    this.screen = screen;
    this.toast = "";
    this.refresh(true);
    this.onscreen(screen);
  }

  /** Put the next picture on the panel. A full refresh flashes and clears
   *  ghosts; a partial one is quick and leaves a faint trace of the last. */
  refresh(full = false) {
    clearTimeout(this.flash);
    const before = canvas();
    before.getContext("2d").drawImage(this.out, 0, 0);
    this.render();
    this.partials = full ? 0 : this.partials + 1;
    if (this.partials > 7) { full = true; this.partials = 0; }
    const o = this.octx;
    const settle = () => {
      o.globalCompositeOperation = "source-over"; o.globalAlpha = 1;
      o.drawImage(this.buf, 0, 0);
      this.onchange();
    };
    if (full && !this.calm) {
      o.globalCompositeOperation = "difference";
      o.fillStyle = "#b8b8b8"; o.fillRect(0, 0, W, H);
      this.onchange();
      this.flash = setTimeout(() => {
        o.globalCompositeOperation = "source-over"; o.drawImage(this.buf, 0, 0);
        o.globalCompositeOperation = "difference"; o.fillStyle = "#d0d0d0"; o.fillRect(0, 0, W, H);
        this.onchange();
        this.flash = setTimeout(settle, 150);
      }, 130);
    } else {
      settle();
      if (!full) {
        o.globalCompositeOperation = "multiply"; o.globalAlpha = 0.07;
        o.drawImage(before, 0, 0);
        o.globalCompositeOperation = "source-over"; o.globalAlpha = 1;
        this.onchange();
      }
    }
  }

  render() {
    const g = this.g;
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.globalAlpha = 1;
    g.fillStyle = PAPER; g.fillRect(0, 0, W, H);
    this.hits = [];
    // Upright pages are drawn 1200 x 1600 with their top at the spine.
    if (this.portrait) g.setTransform(0, -1, 1, 0, 0, H);
    this[`${this.screen}Page`]();
    if (this.toast) this.drawToast();
    g.setTransform(1, 0, 0, 1, 0, 0);
    const px = g.getImageData(0, 0, W, H), d = px.data;
    for (let i = 0; i < d.length; i += 4) d[i] = d[i + 1] = d[i + 2] = Math.round(d[i] / 17) * 17;
    g.putImageData(px, 0, 0);
  }

  // ---------------------------------------------------------------- touch

  /** Panel pixel (landscape) to the page's own coordinates. */
  local(x, y) { return this.portrait ? [H - y, x] : [x, y]; }

  hit(x, y) {
    const [px, py] = this.local(x, y);
    return this.hits.find((h) => px >= h.x && px <= h.x + h.w && py >= h.y && py <= h.y + h.h);
  }

  tap(x, y, held = false) {
    const h = this.hit(x, y);
    if (!h) return false;
    (held && h.hold ? h.hold : h.tap)();
    return true;
  }

  penDown(x, y) {
    if (!this.inked || x < RAIL + 10 || this.hit(x, y)) return false;
    if (this.screen === "court") {
      const at = this.toCourt(x, y);
      const p = this.board.find((b) => Math.hypot(b.x - at.x, b.y - at.y) < 0.75);
      if (p) { this.dragged = p; return true; }
    }
    this.stroke = [[x, y]];
    this.strokes[this.screen].push(this.stroke);
    return true;
  }

  penMove(x, y) {
    if (this.dragged) {
      const at = this.toCourt(x, y);
      this.dragged.x = Math.min(15, Math.max(0, at.x));
      this.dragged.y = Math.min(14, Math.max(0, at.y));
      this.render(); this.octx.drawImage(this.buf, 0, 0); this.onchange();
      return;
    }
    if (!this.stroke) return;
    const last = this.stroke[this.stroke.length - 1];
    if (Math.hypot(x - last[0], y - last[1]) < 5) return;
    this.stroke.push([x, y]);
    const o = this.octx;                 // straight onto the panel, no redraw
    o.strokeStyle = INK; o.lineWidth = 7; o.lineCap = "round";
    o.beginPath(); o.moveTo(...last); o.lineTo(x, y); o.stroke();
    this.onchange();
  }

  penUp() {
    if (this.stroke && this.stroke.length < 3) this.strokes[this.screen].pop();
    const drew = this.stroke || this.dragged;
    this.stroke = this.dragged = null;
    if (drew) { this.render(); this.octx.drawImage(this.buf, 0, 0); this.onchange(); }
  }

  // ---------------------------------------------------------------- actions

  mark(i, value) { this.marks[i] = this.marks[i] === value ? 0 : value; this.refresh(); }

  next() {
    this.stop();
    if (this.screen === "play") { if (this.step < horns.steps.length - 1) { this.step++; this.refresh(true); } return; }
    const order = ["today", "roll", "plan", "play", "drill", "court", "note"];
    this.go(order[Math.min(order.length - 1, order.indexOf(this.screen) + 1)]);
  }

  back() {
    this.stop();
    if (this.screen === "play" && this.step > 0) { this.step--; this.refresh(true); return; }
    const order = ["today", "roll", "plan", "play", "drill", "court", "note"];
    this.go(order[Math.max(0, order.indexOf(this.screen) - 1)]);
  }

  stop() {
    clearTimeout(this.playing);
    const was = this.playing;
    this.playing = 0; this.moment = null; this.trail = [];
    return was;
  }

  /** Four pictures a step, each leaving the last one behind in grey. */
  play() {
    if (this.stop()) { this.refresh(); return; }
    if (this.step === horns.steps.length - 1) this.step = 0;
    const run = (k) => {
      if (k > 3) {
        if (this.step === horns.steps.length - 1) { this.playing = 0; this.refresh(); this.onchange(); return; }
        this.step++; this.moment = null; this.trail = [];
        this.refresh(true);
        this.playing = setTimeout(() => run(1), 1300);
        return;
      }
      if (this.moment !== null || k === 1) this.trail.push(this.moment ?? 0);
      this.moment = k / 3;
      this.refresh();
      this.playing = setTimeout(() => run(k + 1), k === 3 ? 900 : 480);
    };
    this.playing = 1;
    this.refresh();
    this.playing = setTimeout(() => run(1), 600);
  }

  // ---------------------------------------------------------------- drawing help

  text(s, x, y, size, { weight = 400, color = INK, align = "left" } = {}) {
    const g = this.g;
    g.font = `${weight} ${size}px ${SANS}`;
    g.fillStyle = color; g.textAlign = align; g.textBaseline = "alphabetic";
    g.fillText(s, x, y);
    return g.measureText(s).width;
  }

  wrap(s, x, y, width, size, lead, opts) {
    const g = this.g;
    g.font = `${opts?.weight ?? 400} ${size}px ${SANS}`;
    let line = "";
    for (const word of s.split(" ")) {
      const next = line ? `${line} ${word}` : word;
      if (g.measureText(next).width > width && line) { this.text(line, x, y, size, opts); y += lead; line = word; } else line = next;
      g.font = `${opts?.weight ?? 400} ${size}px ${SANS}`;
    }
    if (line) { this.text(line, x, y, size, opts); y += lead; }
    return y;
  }

  rule(x0, y, x1, color = HAIR, w = 2) { const g = this.g; g.fillStyle = color; g.fillRect(x0, y - w / 2, x1 - x0, w); }

  button(label, x, y, w, h, tap, filled = false, size = 36) {
    const g = this.g;
    g.beginPath(); g.roundRect(x, y, w, h, 14);
    g.fillStyle = filled ? INK : PAPER; g.fill();
    g.strokeStyle = INK; g.lineWidth = 3; g.stroke();
    this.text(label, x + w / 2, y + h / 2 + size * 0.35, size, { weight: 600, color: filled ? PAPER : INK, align: "center" });
    this.hits.push({ x, y, w, h, tap });
  }

  nav() {
    const items = [["today", "Today"], ["roll", "Roll call"], ["plan", "Plan"], ["court", "Court"], ["note", "Note"]];
    const here = { play: "plan", drill: "plan" }[this.screen] ?? this.screen;
    const g = this.g;
    if (this.portrait) {
      const w = H / items.length, y = 1482;
      this.rule(0, y, H, INK, 3);
      items.forEach(([id, label], i) => {
        if (id === here) { g.fillStyle = INK; g.fillRect(i * w, y, w, 118); }
        this.text(label, i * w + w / 2, y + 71, 36, { weight: 600, color: id === here ? PAPER : INK, align: "center" });
        this.hits.push({ x: i * w, y, w, h: 118, tap: () => this.go(id) });
      });
      return;
    }
    g.fillStyle = INK; g.fillRect(RAIL - 2, 0, 3, H);
    const h = H / items.length;
    items.forEach(([id, label], i) => {
      if (id === here) { g.fillStyle = INK; g.fillRect(0, i * h, RAIL, h); }
      this.text(label, RAIL / 2, i * h + h / 2 + 12, 36, { weight: 600, color: id === here ? PAPER : INK, align: "center" });
      if (i && id !== here && items[i - 1][0] !== here) this.rule(36, i * h, RAIL - 36);
      this.hits.push({ x: 0, y: i * h, w: RAIL, h, tap: () => this.go(id) });
    });
  }

  drawToast() {
    const g = this.g, w = 760, x = RAIL + (W - RAIL - w) / 2;
    g.fillStyle = INK; g.beginPath(); g.roundRect(x, 34, w, 78, 16); g.fill();
    this.text(this.toast, x + w / 2, 85, 34, { weight: 600, color: PAPER, align: "center" });
  }

  // ---------------------------------------------------------------- pages

  todayPage() {
    this.nav();
    const x = 270, r = 1530;
    this.text("Saturday 2 January", x, 112, 38, { color: MID });
    this.text("9:52", r, 112, 38, { weight: 600, align: "right" });
    this.text("U10 Development", x - 4, 262, 112, { weight: 700 });
    this.text("10:00 to 11:00, Riverside Court", x, 336, 44);
    this.text(`${this.marks.filter(Boolean).length} of 12 marked`, x, 400, 44, { color: MID });
    this.button("Take roll call", x, 462, 400, 112, () => this.go("roll"), true, 42);
    this.button("Open the plan", x + 430, 462, 400, 112, () => this.go("plan"), false, 42);
    this.rule(x, 690, r, INK, 3);
    this.text("Later today", x, 762, 38, { weight: 600 });
    [["14:00", "陈雨彤", "Private lesson, 60 min"], ["17:00", "U12 Team practice", "90 min"]].forEach(([t, a, b], i) => {
      const y = 866 + i * 124;
      this.text(t, x, y, 50, { weight: 600 });
      this.text(a, x + 200, y, 50, { weight: 600 });
      this.text(b, r, y, 40, { color: MID, align: "right" });
      this.rule(x, y + 44, r);
    });
    this.text("Synced with the Mac at 8:10", x, 1128, 32, { color: MID });
  }

  rollPage() {
    this.nav();
    const x = 70, r = H - 70, g = this.g;
    this.text("U10 Development", x, 118, 62, { weight: 700 });
    this.text("Saturday 10:00", x, 178, 36, { color: MID });
    const n = this.text(" of 12", r, 150, 46, { color: MID, align: "right" });
    this.text(String(this.present), r - n - 6, 150, 110, { weight: 700, align: "right" });
    this.text("present", r, 196, 34, { color: MID, align: "right" });
    const started = this.marks.some(Boolean), top = 236, h = 102;
    roster.forEach(([zh, py], i) => {
      const y = top + i * h, m = this.marks[i];
      this.rule(x, y, r, i ? HAIR : INK, i ? 2 : 3);
      this.text(zh, x, y + 69, 56, { weight: 600 });
      this.text(py, x + 210, y + 66, 34, { color: MID });
      const bx = r - 252, by = y + 17, bw = 252, bh = 68;
      g.beginPath(); g.roundRect(bx, by, bw, bh, 12);
      if (m === 1) { g.fillStyle = INK; g.fill(); } else { g.strokeStyle = m ? INK : SOFT; g.lineWidth = m ? 4 : 2; g.stroke(); }
      const label = m === 1 ? "Present" : m === 2 ? "Excused" : started ? "Absent" : "";
      if (label) this.text(label, bx + bw / 2, by + 46, 34, { weight: m ? 600 : 400, color: m === 1 ? PAPER : m ? INK : MID, align: "center" });
      this.hits.push({ x: 0, y, w: H, h, tap: () => this.mark(i, m === 2 ? 2 : 1), hold: () => this.mark(i, 2) });
    });
  }

  planPage() {
    this.nav();
    const x = 270, r = 1530;
    this.text("Today’s plan", x, 130, 72, { weight: 700 });
    this.text("60 min", r, 126, 40, { color: MID, align: "right" });
    plan.forEach((p, i) => {
      const y = 196 + i * 190;
      this.rule(x, y, r, i ? HAIR : INK, i ? 2 : 3);
      this.text(p.time, x, y + 82, 44, { weight: 600 });
      this.text(p.block, x, y + 132, 32, { color: MID });
      this.text(p.en, x + 220, y + 86, 54, { weight: 600 });
      this.text(p.zh, x + 220, y + 140, 38, { color: MID });
      if (p.open) this.button("Show", r - 180, y + 50, 180, 90, () => this.go(p.open), false, 36);
    });
  }

  drillPage() {
    this.nav();
    this.court(226, 96, 760);
    const [s] = starPassing.diagram;
    this.diagram(s, {});
    const x = 1040, r = 1540;
    this.text(starPassing.en, x, 176, 66, { weight: 700 });
    this.text(starPassing.zh, x, 236, 42, { color: MID });
    let y = 320;
    starPassing.steps.forEach((t, i) => {
      this.text(String(i + 1), x, y, 38, { weight: 700 });
      y = this.wrap(t, x + 48, y, r - x - 48, 38, 50) + 22;
    });
    this.rule(x, y, r);
    this.text("Ball path", x, y + 62, 34, { weight: 600 });
    this.text("2, 3, 4, 1, 5, then back to 2", x, y + 112, 34, { color: MID });
    this.rule(226, 890, 986);
    this.text(starPassing.stepsZh[0], 236, 962, 36);
    this.text(starPassing.stepsZh[1], 236, 1022, 36);
    this.text(starPassing.stepsZh[2], 236, 1082, 36);
  }

  courtPage() {
    this.nav();
    this.court(330, 60, 1130);
    for (const p of this.board) this.player(p.n, p);
    this.ball({ x: this.board[0].x, y: this.board[0].y }, true);
    this.ink("court", true);
    this.button("Undo", 1440, 60, 130, 88, () => { this.strokes.court.pop(); this.refresh(); }, false, 34);
    this.button("Clear", 1440, 168, 130, 88, () => { this.strokes.court = []; this.board = freshBoard(); this.refresh(true); }, false, 34);
    this.button("Save", 1440, 276, 130, 88, () => {
      this.toast = "Saved. Goes to Hoopsidian at the next sync.";
      this.refresh();
      clearTimeout(this.toastTimer);
      this.toastTimer = setTimeout(() => { if (this.toast) { this.toast = ""; this.refresh(true); } }, 2600);
    }, true, 34);
  }

  notePage() {
    this.nav();
    const x = 270, r = 1530;
    this.text("U10 Development, 2 January", x, 112, 42, { weight: 600 });
    for (let y = 220; y < 1180; y += 96) this.rule(x, y, r);
    this.ink("note", false);
    this.button("Undo", r - 150, 52, 150, 84, () => { this.strokes.note.pop(); this.refresh(); }, false, 34);
  }

  playPage() {
    this.nav();
    const step = horns.steps[this.step], x = 1262, r = 1560;
    this.court(216, 74, 1024);
    this.diagram(step, { t: this.moment, trail: this.trail });
    this.text(horns.en, x, 150, 76, { weight: 700 });
    this.text(horns.zh, x, 208, 42, { color: MID });
    this.text(`Step ${this.step + 1} of ${horns.steps.length}`, x, 316, 34, { color: MID });
    this.text(step.caption, x, 372, 46, { weight: 600 });
    this.wrap(step.text, x, 436, r - x, 33, 45);
    this.button("Back", x, 1040, 92, 96, () => this.back(), false, 30);
    this.button(this.playing ? "Stop" : "Play", x + 103, 1040, 92, 96, () => this.play(), true, 30);
    this.button("Next", x + 206, 1040, 92, 96, () => this.next(), false, 30);
  }

  // ---------------------------------------------------------------- court

  /** FIBA half court, 15 x 14 m, 1.3 m of room around it. */
  court(x, y, width) {
    const g = this.g, s = width / 17.6;
    this.cs = { x: x + 1.3 * s, y: y + 1.3 * s, s };
    const P = (a, b) => [this.cs.x + a * s, this.cs.y + b * s];
    g.strokeStyle = MID; g.lineWidth = Math.max(2, 0.055 * s); g.lineJoin = "round"; g.setLineDash([]);
    g.strokeRect(...P(0, 0), 15 * s, 14 * s);
    g.strokeRect(...P(5.05, 0), 4.9 * s, 5.8 * s);
    g.beginPath(); g.arc(...P(7.5, 5.8), 1.8 * s, 0, Math.PI); g.stroke();
    const a = Math.atan2(2.99 - 1.575, 6.6);
    g.beginPath(); g.moveTo(...P(0.9, 0)); g.lineTo(...P(0.9, 2.99));
    g.arc(...P(7.5, 1.575), 6.75 * s, Math.PI - a, a, true); g.lineTo(...P(14.1, 0)); g.stroke();
    g.beginPath(); g.moveTo(...P(6.6, 1.2)); g.lineTo(...P(8.4, 1.2)); g.stroke();
    g.beginPath(); g.arc(...P(7.5, 1.575), 0.375 * s, 0, 7); g.stroke();
  }

  toCourt(x, y) { const c = this.cs; return { x: (x - c.x) / c.s, y: (y - c.y) / c.s }; }
  pt(p) { const c = this.cs; return [c.x + p.x * c.s, c.y + p.y * c.s]; }

  player(n, at, { tone = 1, dashed = false } = {}) {
    const g = this.g, s = this.cs.s, r = 0.58 * s, [x, y] = this.pt(at);
    g.beginPath(); g.arc(x, y, r, 0, 7);
    if (!dashed) { g.fillStyle = PAPER; g.fill(); }
    const color = tone === 1 ? INK : tone === 2 ? SOFT : HAIR;
    g.strokeStyle = color; g.lineWidth = dashed ? 3 : 5; g.setLineDash(dashed ? [8, 8] : []); g.stroke(); g.setLineDash([]);
    this.text(String(n), x, y + 0.25 * s, 0.7 * s, { weight: dashed ? 400 : 700, color: dashed ? MID : color, align: "center" });
  }

  ball(at, held) {
    const g = this.g, s = this.cs.s, [x, y] = this.pt(at), k = held ? 0.46 * s : 0;
    g.beginPath(); g.arc(x + k, y - k, 0.22 * s, 0, 7); g.fillStyle = INK; g.fill();
    g.strokeStyle = PAPER; g.lineWidth = 4; g.stroke();
  }

  diagram(d, { t = null, trail = [] }) {
    const g = this.g, moves = d.actions.filter((a) => a.kind !== "pass");
    const where = (time) => {
      const at = Object.fromEntries(d.offense.map((p) => [p.number, p.at]));
      for (const a of moves) at[a.player] = along(curve(a.path), ease(time));
      return at;
    };
    for (const a of d.actions) this.action(a, t === null ? INK : HAIR);
    for (const time of trail) {
      const at = where(time);
      for (const a of moves) this.player(a.player, at[a.player], { tone: 3 });
    }
    if (t === null) for (const a of moves) this.player(a.player, a.path[a.path.length - 1], { dashed: true });
    for (const x of d.defense ?? []) {
      const [cx, cy] = this.pt(x.at), k = 0.34 * this.cs.s;
      g.strokeStyle = INK; g.lineWidth = 9; g.lineCap = "round";
      g.beginPath(); g.moveTo(cx - k, cy - k); g.lineTo(cx + k, cy + k); g.moveTo(cx + k, cy - k); g.lineTo(cx - k, cy + k); g.stroke();
    }
    const now = where(t ?? 0);
    for (const p of d.offense) this.player(p.number, now[p.number]);
    for (const a of d.actions) if (a.kind === "screen") this.screenBar(a, t === null ? INK : SOFT);
    const pass = d.actions.find((a) => a.kind === "pass");
    if (pass && t > 0 && t < 1) this.ball(along(pass.path, ease(t)), false);
    else this.ball(now[pass && t === 1 ? pass.receiver : d.ball], true);
  }

  action(a, color) {
    const g = this.g, s = this.cs.s;
    let pts = curve(a.path).map((p) => this.pt(p));
    pts = trim(pts, 0.66 * s, a.kind === "screen" ? 0 : 0.7 * s);
    if (pts.length < 2) return;
    g.strokeStyle = g.fillStyle = color; g.lineWidth = 5.5; g.lineCap = g.lineJoin = "round";
    g.setLineDash(a.kind === "pass" ? [20, 16] : []);
    const line = a.kind === "dribble" ? wavy(pts, 0.17 * s, 0.62 * s) : pts;
    g.beginPath(); line.forEach((p, i) => (i ? g.lineTo(...p) : g.moveTo(...p))); g.stroke(); g.setLineDash([]);
    if (a.kind !== "screen") this.arrow(pts, 0.5 * s);
  }

  screenBar(a, color) {
    const g = this.g, pts = a.path.map((p) => this.pt(p)), e = pts[pts.length - 1], b = pts[pts.length - 2];
    const k = Math.atan2(e[1] - b[1], e[0] - b[0]) + Math.PI / 2, h = 0.5 * this.cs.s;
    g.strokeStyle = color; g.lineWidth = 9; g.lineCap = "round";
    g.beginPath(); g.moveTo(e[0] - h * Math.cos(k), e[1] - h * Math.sin(k)); g.lineTo(e[0] + h * Math.cos(k), e[1] + h * Math.sin(k)); g.stroke();
  }

  arrow(pts, l) {
    const g = this.g, e = pts[pts.length - 1];
    let b = pts[0];
    for (let i = pts.length - 2; i >= 0; i--) if (Math.hypot(e[0] - pts[i][0], e[1] - pts[i][1]) > l * 0.9) { b = pts[i]; break; }
    const k = Math.atan2(e[1] - b[1], e[0] - b[0]);
    g.beginPath(); g.moveTo(e[0] + 4 * Math.cos(k), e[1] + 4 * Math.sin(k));
    for (const d of [-0.42, 0.42]) g.lineTo(e[0] - l * Math.cos(k + d), e[1] - l * Math.sin(k + d));
    g.closePath(); g.fill();
  }

  ink(kind, arrows) {
    const g = this.g;
    g.strokeStyle = g.fillStyle = INK; g.lineWidth = 7; g.lineCap = g.lineJoin = "round";
    for (const s of this.strokes[kind]) {
      if (s.length < 2) continue;
      g.beginPath(); g.moveTo(...s[0]);
      for (let i = 1; i < s.length - 1; i++) g.quadraticCurveTo(...s[i], (s[i][0] + s[i + 1][0]) / 2, (s[i][1] + s[i + 1][1]) / 2);
      g.lineTo(...s[s.length - 1]); g.stroke();
      const len = s.slice(1).reduce((n, p, i) => n + Math.hypot(p[0] - s[i][0], p[1] - s[i][1]), 0);
      const gap = Math.hypot(s[0][0] - s[s.length - 1][0], s[0][1] - s[s.length - 1][1]);
      if (arrows && len > 110 && gap > 60) this.arrow(s, 34);
    }
  }
}

// ------------------------------------------------------------------ geometry

const ease = (t) => t * t * (3 - 2 * t);

/** Catmull-Rom through the drawn points, as the app draws a bent line. */
function curve(path) {
  if (path.length < 3) return path;
  const out = [], n = path.length;
  for (let i = 0; i < n - 1; i++) {
    const a = path[Math.max(0, i - 1)], b = path[i], c = path[i + 1], d = path[Math.min(n - 1, i + 2)];
    for (let k = 0; k < 14; k++) {
      const t = k / 14, f = (p, q, r, s) => 0.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t * t + (3 * q - p - 3 * r + s) * t ** 3);
      out.push({ x: f(a.x, b.x, c.x, d.x), y: f(a.y, b.y, c.y, d.y) });
    }
  }
  return [...out, path[n - 1]];
}

function along(path, f) {
  const len = path.slice(1).map((p, i) => Math.hypot(p.x - path[i].x, p.y - path[i].y));
  let left = f * len.reduce((a, b) => a + b, 0);
  for (let i = 0; i < len.length; i++) {
    if (left <= len[i]) { const k = len[i] ? left / len[i] : 1; return { x: path[i].x + (path[i + 1].x - path[i].x) * k, y: path[i].y + (path[i + 1].y - path[i].y) * k }; }
    left -= len[i];
  }
  return path[path.length - 1];
}

/** Every 3 px along a polyline, minus a gap at each end. */
function trim(pts, a, b) {
  const even = [];
  for (let i = 0; i < pts.length - 1; i++) {
    const d = Math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]), n = Math.max(1, Math.round(d / 3));
    for (let k = 0; k < n; k++) even.push([pts[i][0] + (pts[i + 1][0] - pts[i][0]) * k / n, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * k / n]);
  }
  even.push(pts[pts.length - 1]);
  const s = pts[0], e = pts[pts.length - 1];
  return even.filter((p) => Math.hypot(p[0] - s[0], p[1] - s[1]) >= a && Math.hypot(p[0] - e[0], p[1] - e[1]) >= b);
}

function wavy(pts, amp, wave) {
  let d = 0;
  const total = pts.length * 3;
  return pts.map((p, i) => {
    const q = pts[Math.min(pts.length - 1, i + 1)], o = pts[Math.max(0, i - 1)];
    const k = Math.atan2(q[1] - o[1], q[0] - o[0]) + Math.PI / 2;
    if (i) d += Math.hypot(p[0] - o[0], p[1] - o[1]);
    const off = total - d < wave * 0.9 ? 0 : amp * Math.sin((2 * Math.PI * d) / wave);
    return [p[0] + off * Math.cos(k), p[1] + off * Math.sin(k)];
  });
}
