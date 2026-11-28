#!/usr/bin/env python3
"""Turns the iOS demo-mode captures (ios-app/scripts/capture-screenshots.sh) into the site's images.

    python3 packages/web/scripts/import-app-screens.py <captures-dir>

Writes JPEGs to packages/web/public/app/ (full screens at 660 px wide, analytics cards cropped from the
real dashboard and trend screens at 1000 px wide). Uses only macOS `sips`.
"""
import json
import subprocess
import sys
from pathlib import Path

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parent.parent / "public" / "app"
OUT.mkdir(parents=True, exist_ok=True)

SCREENS = {
    "home-clean": "home",
    "flow-c-dashboard": "dashboard",
    "flow-c-new-workout": "new-workout",
    "flow-d-ai-prompt": "ai-prompt",
    "flow-d-ai-progress": "ai-progress",
    "flow-d-ai-review": "ai-review",
    "flow-e-execution": "execution",
    "flow-f-lock-screen": "lock-screen",
}


def sips(*args):
    subprocess.run(["sips", *map(str, args)], check=True, capture_output=True)


def jpeg(src: Path, dest: Path, width: int):
    sips("-s", "format", "jpeg", "-s", "formatOptions", "82", "--resampleWidth", width, src, "--out", dest)


for name, out in SCREENS.items():
    jpeg(SRC / f"{name}.png", OUT / f"{out}.jpg", 660)

# Cards to crop, in points: (capture, frames.json key, top offset from the recorded element, height).
# The recorded elements are each card's title row; cards start ~16 pt above it.
frames = json.loads((SRC / "frames.json").read_text())
CARDS = {
    "records": ("analytics-records", "analytics-records", -26, 402),
    "recent": ("analytics-recent", "analytics-recent", -15, 222),
    # The trend card (headline, range filter, chart) plus the Best / Sessions / Start row.
    "trend": ("analytics-trend-all", "analytics-trend", -137, 466),
}
for out, (capture, key, top_offset, height) in CARDS.items():
    f = frames[key]
    scale = 1320 / f["screenWidth"]
    x, y = 14 * scale, (f["y"] + top_offset) * scale
    w, h = (f["screenWidth"] - 28) * scale, height * scale
    tmp = OUT / f".{out}.png"
    sips("-c", int(h), int(w), "--cropOffset", int(y), int(x), SRC / f"{capture}.png", "--out", tmp)
    jpeg(tmp, OUT / f"card-{out}.jpg", 1000)
    tmp.unlink()

for p in sorted(OUT.glob("*.jpg")):
    print(f"{p.name}: {p.stat().st_size // 1024} KB")
