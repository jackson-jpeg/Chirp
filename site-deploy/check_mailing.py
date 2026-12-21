#!/usr/bin/env python3
"""The mailing address flag (site-deploy/mailing.json), both states, on scratch copies of site/.
Off: the street is in no staged file and no placeholder is left. On: the exact line is in every
footer (11 pages), the Contact lines of privacy, terms and support, and the index JSON-LD has
streetAddress and postalCode. Also: site/ itself never holds the street.  python3 site-deploy/check_mailing.py"""
import json, pathlib, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
SITE, MAIL = HERE.parent / "site", HERE / "mailing.py"
cfg = json.loads((HERE / "mailing.json").read_text())
LINE = f"{cfg['name']}, {cfg['street']}, {cfg['city']}, {cfg['region']} {cfg['postalCode']}"
problems = []

def stage(live, tmp):
    out = tmp / ("on" if live else "off")
    shutil.copytree(SITE, out)
    flag = tmp / f"flag-{live}.json"
    flag.write_text(json.dumps({**cfg, "live": live}))
    r = subprocess.run([sys.executable, "-I", str(MAIL), str(out), "--flag", str(flag)], capture_output=True, text=True)
    if r.returncode:
        problems.append(f"mailing.py ({'on' if live else 'off'}) failed: {r.stderr.strip()[-200:]}")
    return out

for p in SITE.rglob("*.html"):
    if cfg["street"] in p.read_text():
        problems.append(f"{p.relative_to(SITE)} holds the street in the source; only placeholders belong there")
with tempfile.TemporaryDirectory() as t:
    tmp = pathlib.Path(t)
    off, on = stage(False, tmp), stage(True, tmp)
    for p in off.rglob("*"):
        if p.is_file() and p.suffix in (".html", ".txt", ".xml", ".js", ".json", ".css"):
            s = p.read_text()
            if cfg["street"] in s or "mailing-" in s:
                problems.append(f"off: {p.relative_to(off)} shows the address or a placeholder")
    pages = {str(p.relative_to(on)): p.read_text() for p in on.rglob("*.html")}
    feet = [n for n, s in pages.items() if '<footer class="foot">' in s]
    if len(feet) != 11:
        problems.append(f"on: {len(feet)} pages have the footer, expected 11")
    for n in feet:
        if f"Unpossible Studio LLC</a><br>{LINE}</small>" not in pages[n]:
            problems.append(f"on: {n} footer lacks the address")
    for n in ("privacy/index.html", "terms/index.html", "support/index.html"):
        if f"By mail: {LINE}</p>" not in pages[n]:
            problems.append(f"on: {n} Contact lacks 'By mail: ...'")
    if '"streetAddress"' not in pages["index.html"] or '"postalCode"' not in pages["index.html"]:
        problems.append("on: index.html JSON-LD lacks streetAddress/postalCode")
for p in problems:
    print("MAILING:", p)
print(f"checked the mailing flag off and on ({len(problems)} problems)")
sys.exit(1 if problems else 0)
