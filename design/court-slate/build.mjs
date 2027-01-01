// Everything into one file that opens by double click: npm install && npm run build
//
//   src/page.html   the page       src/main.js     the 3D slate on it
//   src/screens.js  its screens    src/slate.glb   from model/build_slate.py
import { readFileSync, writeFileSync } from "node:fs";
import { build } from "esbuild";
import { fontFaces } from "./fonts.mjs";

const { outputFiles } = await build({
  entryPoints: ["src/main.js"], bundle: true, minify: true, format: "iife", target: "es2022",
  loader: { ".glb": "binary" }, legalComments: "none", write: false,
});
const script = outputFiles[0].text.replaceAll("</script", "<\\/script");
const image = (f) => `data:image/jpeg;base64,${readFileSync(`src/${f}`, "base64")}`;
const page = readFileSync("src/page.html", "utf8")
  .replace("/* fonts */", () => fontFaces())
  .replace(/\{\{(.+?\.jpg)\}\}/g, (_, f) => image(f))
  .replace("/* script */", () => script);
writeFileSync("court-slate.html", page);
console.log(`court-slate.html, ${(page.length / 1e6).toFixed(1)} MB`);
