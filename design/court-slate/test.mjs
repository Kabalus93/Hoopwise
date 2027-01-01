// Uses the page the way a visitor would, by clicking the 3D model itself.
//
//   node test.mjs                 checks a wide window and a phone
//   node test.mjs video <folder>  also films the wide run, with a cursor
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";
import { chromium } from "playwright";

const dir = process.argv[2] === "video" ? process.argv[3] : null;
const browser = await chromium.launch({ channel: "chrome", args: ["--use-angle=gl", "--ignore-gpu-blocklist"] });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

const cursor = () => addEventListener("DOMContentLoaded", () => {
  const c = Object.assign(document.createElement("div"), { id: "cursor" });
  c.style.cssText = "position:fixed;left:0;top:0;z-index:99;width:22px;height:22px;margin:-11px;border-radius:50%;background:#e0562acc;border:2px solid #fff;pointer-events:none;transition:scale .12s";
  document.body.append(c);
  addEventListener("pointermove", (e) => { c.style.transform = `translate(${e.clientX}px,${e.clientY}px)`; }, true);
  addEventListener("pointerdown", () => { c.style.scale = ".6"; }, true);
  addEventListener("pointerup", () => { c.style.scale = "1"; }, true);
});

async function open(size, more = {}) {
  const context = await browser.newContext({ viewport: size, ...more });
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  page.on("console", (m) => m.type() === "error" && errors.push(m.text()));
  if (more.recordVideo) await page.addInitScript(cursor);
  await page.goto(pathToFileURL("court-slate.html").href);
  await page.waitForFunction(() => document.documentElement.classList.contains("ready"), null, { timeout: 60000 });
  const state = () => page.evaluate(() => { const s = courtSlate.slate; return { screen: s.screen, step: s.step, marks: [...s.marks], lines: s.strokes.court.length, playing: !!s.playing, board: s.board.map((p) => ({ ...p })) }; });
  const settled = () => page.waitForFunction(() => courtSlate.settled(), null, { timeout: 60000 });
  const at = (x, y) => page.evaluate(([x, y]) => courtSlate.at(x, y), [x, y]);
  const go = async (pose) => {
    await page.evaluate(([pose, phone]) => {
      const r = document.querySelector(`[data-pose=${pose}]`).getBoundingClientRect();
      scrollTo({ top: scrollY + r.top - (phone ? innerHeight * 0.56 : (innerHeight - r.height) / 2), behavior: "smooth" });
    }, [pose, size.width < 860]);
    await wait(1400);
    await settled();
  };
  return { context, page, errors, state, settled, at, go };
}

// Panel pixels of a few things, landscape. Roll call is upright, so its rows
// run along the panel's long side.
const row = (i) => [236 + i * 102 + 51, 1200 - 400];

{
  const size = { width: 1280, height: 720 };
  const t = await open(size, dir ? { recordVideo: { dir, size } } : {});
  const { page, state, settled, at, go } = t, m = page.mouse;
  const click = async (p, hold = 60) => { await m.move(p.x, p.y, { steps: 22 }); await wait(150); await m.down(); await wait(hold); await m.up(); await wait(500); };

  await settled();
  await click(await at(470, 518));                       // Take roll call
  assert.equal((await state()).screen, "roll");
  await settled();
  await click(await at(...row(0)));
  await click(await at(...row(1)));
  await click(await at(...row(3)), 650);
  assert.deepEqual((await state()).marks.slice(0, 4), [1, 1, 0, 2], "tap is present, hold is excused");
  await click(await at(...row(1)));
  assert.equal((await state()).marks[1], 0, "a second tap clears it");

  await go("roll");
  const all = page.getByRole("button", { name: "Mark the rest" });
  await all.hover(); await wait(300); await all.click();
  assert.ok((await state()).marks.every(Boolean));
  await wait(900);

  await go("play");
  await wait(600);
  await page.waitForFunction(() => courtSlate.slate.playing, null, { timeout: 9000 });
  await page.waitForFunction(() => !courtSlate.slate.playing, null, { timeout: 30000 });
  assert.equal((await state()).step, 2, "playback ends on the last step");
  await click(await page.evaluate(() => courtSlate.key("BtnBack")));
  await click(await page.evaluate(() => courtSlate.key("BtnBack")));
  assert.equal((await state()).step, 0);
  await click(await page.evaluate(() => courtSlate.key("BtnNext")));
  assert.equal((await state()).step, 1, "the keys on the grip turn the steps");
  await wait(800);

  await go("drill");
  assert.equal((await state()).screen, "drill");
  await wait(900);

  await go("board");
  await page.waitForFunction(() => courtSlate.slate.strokes.court.length === 2 && courtSlate.settled(), null, { timeout: 40000 });
  const from = await at(560, 640);
  await m.move(from.x, from.y, { steps: 20 }); await m.down();
  for (let i = 1; i <= 26; i++) { const p = await at(560 + i * 12, 640 - 330 * Math.sin((i / 26) * 1.5)); await m.move(p.x, p.y); await wait(22); }
  await m.up();
  assert.equal((await state()).lines, 3, "a drag on the court draws a line");
  const two = (await state()).board[1], spot = (p) => page.evaluate((p) => { const [x, y] = courtSlate.slate.pt(p); return courtSlate.at(x, y); }, p);
  const a = await spot(two), b = await spot({ x: 11.4, y: 8.6 });
  await m.move(a.x, a.y, { steps: 16 }); await m.down(); await m.move(b.x, b.y, { steps: 26 }); await m.up();
  assert.ok(Math.hypot((await state()).board[1].x - 11.4, (await state()).board[1].y - 8.6) < 0.4, "a player can be dragged");
  assert.equal((await state()).lines, 3);
  await wait(900);

  await go("carry");
  await m.move(900, 380, { steps: 12 }); await m.down(); await m.move(770, 360, { steps: 30 }); await m.move(910, 390, { steps: 30 }); await m.up();
  await settled(); await wait(500);

  await go("inside");
  assert.ok(await page.locator("#labels.on").count(), "the opened slate is labelled");
  await wait(1500);
  for (const id of ["size", "carries", "specs", "building"]) {
    await page.locator(`header a[href="#${id}"]`).hover(); await page.locator(`header a[href="#${id}"]`).click();
    await wait(1700);
  }
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), 0);
  assert.deepEqual(t.errors, []);
  const film = page.video();
  await t.context.close();
  console.log("wide window: passed", film ? await film.path() : "");
}

{
  const t = await open({ width: 390, height: 844 }, { hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
  const { page, state, settled, at, go } = t;
  await settled();
  const p = await at(470, 518);
  await page.touchscreen.tap(p.x, p.y);
  assert.equal((await state()).screen, "roll");
  for (const pose of ["roll", "play", "drill", "board", "carry", "inside"]) await go(pose);
  const wide = await page.evaluate(() => [...document.querySelectorAll("main *, footer *")].filter((e) => !e.closest("svg, #stage") && e.getBoundingClientRect().right > innerWidth + 1).length);
  assert.equal(wide, 0, "nothing runs off a phone's screen");
  assert.deepEqual(t.errors, []);
  await t.context.close();
  console.log("phone: passed");
}
await browser.close();
