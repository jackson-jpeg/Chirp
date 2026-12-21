#!/usr/bin/env python3
"""Text contrast for ChirpChirps' theme (WCAG 2.x, 4.5:1 for body-size text).

Reads v2/App/Sources/Design/Theme.swift and checks each text color against
the backgrounds it is drawn on, in light and dark. Runs on the VPS (no Mac):
    python3 scripts/check_contrast.py
Exit 1 and one line per pair under 4.5:1.

The pairs come from the screens (2026-12-21): body text on the screen
background (morning) and on cards; the composer's placeholder in its field;
Find's yellow screen; the solid buttons; the selected tab's pill.
"""
import pathlib
import re
import sys

THEME = pathlib.Path(__file__).resolve().parent.parent / "v2/App/Sources/Design/Theme.swift"
MIN = 4.5

ON_SCREEN_AND_CARD = ["ink", "inkSecondary", "inkBody", "link", "signalText", "okText",
                      "lateText", "danger", "turnText"]
PAIRS = [(t, bg) for t in ON_SCREEN_AND_CARD for bg in ("morning", "card")] + [
    ("placeholder", "field"),
    ("ink", "field"),
    ("findInk", "findBackground"),
    ("findSecondary", "findBackground"),
    ("findOnButton", "findButton"),
    ("onSolid", "solid"),
    ("ink", "sunSoft"),
]


def colors(src: str) -> dict[str, tuple[str, str]]:
    c = {}
    for m in re.finditer(r"static let (\w+) = dyn\(0x([0-9A-Fa-f]{6}), 0x([0-9A-Fa-f]{6})\)", src):
        c[m[1]] = (m[2], m[3])
    for m in re.finditer(r"static let (\w+) = Color\.hex\(0x([0-9A-Fa-f]{6})\)", src):
        c[m[1]] = (m[2], m[2])
    return c


def luminance(hex6: str) -> float:
    rgb = [int(hex6[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    rgb = [v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4 for v in rgb]
    return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]


def ratio(a: str, b: str) -> float:
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def main() -> int:
    c = colors(THEME.read_text())
    bad = []
    for text, bg in PAIRS:
        for mode, i in (("light", 0), ("dark", 1)):
            if text not in c or bg not in c:
                bad.append(f"{text} on {bg}: not in Theme.swift")
                break
            r = ratio(c[text][i], c[bg][i])
            if r < MIN:
                bad.append(f"{text} on {bg} ({mode}): {r:.2f}:1, needs {MIN}:1")
    for line in bad:
        print(line)
    print(f"contrast: {len(PAIRS) * 2} pairs, {len(bad)} under {MIN}:1")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
