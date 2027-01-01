"""Cut the fonts to the characters the page and the slate's screens use.

    python3 cut-fonts.py <NotoSansSC[wght].ttf>

Needs fonttools and brotli, and node_modules for Archivo. Run it again after
adding Chinese text; the results in src/fonts/ are committed."""
import glob
import subprocess
import sys

text = "".join(open(f, encoding="utf-8").read() for f in glob.glob("src/*.js") + ["src/page.html"])
han = "".join(sorted({c for c in text if ord(c) > 0x2E7F or c == "→"}))
files = "node_modules/@fontsource-variable/archivo/files/"
subsets = [
    (files + "archivo-latin-standard-normal.woff2", "U+20-7E,U+A0-FF,U+2013,U+2014,U+2018-201D,U+2026,U+2212", None, "archivo.woff2"),
    (files + "archivo-latin-ext-standard-normal.woff2", None, "āēīōūǎěǐǒǔǖǘǚǜĀĒŌ", "archivo-pinyin.woff2"),
    (sys.argv[1], None, han, "noto-sc.woff2"),
]
for src, codes, chars, out in subsets:
    want = f"--unicodes={codes}" if codes else f"--text={chars}"
    subprocess.run([sys.executable, "-m", "fontTools.subset", src, want, "--flavor=woff2", f"--output-file=src/fonts/{out}", "--layout-features=*"], check=True)
