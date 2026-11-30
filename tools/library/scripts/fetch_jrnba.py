#!/usr/bin/env python3
"""Caches the Jr. NBA practice plans (Rookie, Starter, All-Star, MVP) as text
for the library audit: build/library-sources/jrnba/<level>-<n>.html / .txt,
plus the plan's PDF links (<level>-<n>.links). Run from the repo root."""
import os, re, html, subprocess, sys

OUT = os.path.join("build", "library-sources", "jrnba")
os.makedirs(OUT, exist_ok=True)
LEVELS = ["rookie", "starter", "all-star", "mvp"]


def fetch(url, path):
    if not os.path.exists(path) or os.path.getsize(path) < 1000:
        subprocess.run(["curl", "-sL", "-m", "60", "-A", "Mozilla/5.0", "-o", path, url], check=False)
    return open(path, encoding="utf-8", errors="replace").read() if os.path.exists(path) else ""


def text(s):
    s = re.sub(r"(?s)<(script|style|noscript)[^>]*>.*?</\1>", "", s)
    s = re.sub(r"(?i)<img[^>]*diagram[^>]*>", "\n[DIAGRAM IMAGE]\n", s)
    s = re.sub(r"<br\s*/?>|</p>|</li>|</h\d>|</div>", "\n", s)
    s = html.unescape(re.sub(r"<[^>]+>", "", s))
    s = re.sub(r"[ \t]+", " ", s)
    s = re.sub(r"\n\s*\n+", "\n", s)
    i = s.find("Practice Plan Full Instructions: Preview/Download")
    return s[i:] if i > 0 else s


for level in LEVELS:
    for n in range(1, 21):
        url = f"https://jr.nba.com/basketball-practice-plans/{level}/" + ("" if n == 1 else f"page/{n}/")
        page = fetch(url, os.path.join(OUT, f"{level}-{n}.html"))
        title = re.search(r"(Rookie|Starter|All-Star|MVP) Practice Plan (\d+)", page)
        if not title or int(title.group(2)) != n:
            os.remove(os.path.join(OUT, f"{level}-{n}.html"))
            print(f"{level}: {n - 1} plans")
            break
        open(os.path.join(OUT, f"{level}-{n}.txt"), "w").write(f"SOURCE: {url}\n" + text(page))
        links = sorted(set(re.findall(r'href="([^"]+\.pdf)"', page)))
        imgs = sorted(set(re.findall(r'(?:src|href)="([^"]+(?:diagram|Diagram)[^"]*)"', page)))
        open(os.path.join(OUT, f"{level}-{n}.links"), "w").write("\n".join(links + imgs))
