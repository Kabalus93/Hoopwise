// Saves the slate's screens as 1600 x 1200 PNGs, for the Blender stills and
// for checking them by eye: node render-screens.mjs <folder>
import { mkdirSync, writeFileSync } from "node:fs";
import { build } from "esbuild";
import { chromium } from "playwright";
import { fontFaces } from "./fonts.mjs";

const out = process.argv[2] ?? "out";
mkdirSync(out, { recursive: true });
const { outputFiles } = await build({ entryPoints: ["src/screens.js"], bundle: true, format: "iife", globalName: "S", write: false });
const browser = await chromium.launch({ channel: "chrome" });
const page = await browser.newPage();
await page.setContent(`<style>${fontFaces()}</style><p style="font-family:'Slate Sans','Slate SC'">Aǐ中</p>`);
await page.addScriptTag({ content: outputFiles[0].text });
const shots = await page.evaluate(async () => {
  for (const f of document.fonts) await f.load();
  const s = new S.Slate({ calm: true });
  s.marks = [1, 1, 1, 0, 1, 1, 2, 1, 1, 0, 1, 1];
  const pics = {};
  const keep = (name) => { s.refresh(true); pics[name] = s.out.toDataURL(); };
  for (const n of ["today", "roll", "plan", "drill", "court", "note"]) { s.screen = n; keep(n); }
  s.screen = "play";
  for (const i of [0, 1, 2]) { s.step = i; keep(`play-${i + 1}`); }
  s.step = 1; s.moment = 1; s.trail = [0, 1 / 3, 2 / 3]; keep("play-trail");
  return pics;
});
for (const [name, url] of Object.entries(shots)) writeFileSync(`${out}/${name}.png`, Buffer.from(url.split(",")[1], "base64"));
await browser.close();
console.log(Object.keys(shots).join(" "));
