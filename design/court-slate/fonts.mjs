import { readFileSync } from "node:fs";

const url = (f) => `url(data:font/woff2;base64,${readFileSync(`src/fonts/${f}`, "base64")}) format("woff2")`;

/** The three cut fonts as inline @font-face rules. */
export const fontFaces = () => `
@font-face{font-family:"Slate Sans";src:${url("archivo.woff2")};font-weight:100 900;font-stretch:62% 125%;font-display:block}
@font-face{font-family:"Slate Sans";src:${url("archivo-pinyin.woff2")};font-weight:100 900;font-stretch:62% 125%;font-display:block;unicode-range:U+100-24F}
@font-face{font-family:"Slate SC";src:${url("noto-sc.woff2")};font-weight:100 900;font-display:block}`;
