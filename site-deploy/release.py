#!/usr/bin/env python3
"""The release-day switch for chirpchirps.com (Duet's site review, fix 8).

Pages mark what changes on release day:
    <!-- store:soon -->...the release-list form, "Tell me when it is out"...<!-- /store:soon -->
    <!-- store:live <a ... href="https://apps.apple.com/app/id6761436901">...</a> -->

    python3 -I site-deploy/release.py --lint <site>          the source: markers balanced, every App
                                                              Store link inside a store:live comment
    python3 -I site-deploy/release.py <stage> soon            before release: drop the markers and the
                                                              store:live comments (what is live today)
    python3 -I site-deploy/release.py <stage> released        release day: drop the store:soon blocks,
                                                              uncomment store:live, add the Smart App
                                                              Banner to every page, "offers" to the home
                                                              JSON-LD, "On the App Store." in the meta
                                                              descriptions, the share picture without
                                                              "Coming to iPhone"; then require all of it
    python3 -I site-deploy/release.py --self-test             both modes on scratch copies of site/

<stage> is a scratch copy (deploy.sh's); site/ itself is never rewritten.
"""
import json, pathlib, re, shutil, sys, tempfile

APP_ID = "6761436901"
STORE = f"https://apps.apple.com/app/id{APP_ID}"
BANNER = f'<meta name="apple-itunes-app" content="app-id={APP_ID}">'
OFFERS = {"@type": "Offer", "price": "0", "priceCurrency": "USD"}
# Pages that carry the App Store button once released (the store:live blocks).
STORE_PAGES = ["index.html", "festivals/index.html", "ski-trips/index.html", "cruises/index.html",
               "camping/index.html", "join/index.html"]
SOON = re.compile(r"<!-- store:soon -->(.*?)<!-- /store:soon -->", re.S)
LIVE = re.compile(r"<!-- store:live (.*?) -->", re.S)
STORE_LINK = re.compile(r"(?:apps|itunes)\.apple\.com")
LD = re.compile(r'(<script type="application/ld\+json">)(.*?)(</script>)', re.S)
META_SOON = re.compile(r'(<meta [^>]*content="[^"]*?)Coming to iPhone\.')
# The share picture says "Coming to iPhone" before release; the same picture without it after.
SHARE_SOON, SHARE_RELEASED = "og-3.png", "og-2.png"
# Words that only make sense before release; none may survive a released stage. privacy/ is
# left out: it describes the release list, which is kept until the one release email is sent
# and the list deleted (a separate step, Jackson's yes); its wording changes then, with his okay.
WORDING_EXEMPT = {"privacy/index.html"}
PRE_RELEASE = [re.compile(p, re.I) for p in (r"coming to iphone", r"tell me when it is out",
               r'action="/api/signup"', r"when it is out", r"store:(soon|live)", r"og-3\.png")]


def pages(root):
    return sorted(pathlib.Path(root).rglob("*.html"))


def lint(site):
    problems = []
    for p in pages(site):
        s, rel = p.read_text(), p.relative_to(site)
        if s.count("<!-- store:soon -->") != s.count("<!-- /store:soon -->"):
            problems.append(f"{rel}: store:soon markers are not balanced")
        rest = LIVE.sub("", s)
        if STORE_LINK.search(rest):
            problems.append(f"{rel}: App Store link outside a <!-- store:live --> comment (nothing is on sale yet)")
        for m in LIVE.finditer(s):
            for link in re.findall(r'https://(?:apps|itunes)\.apple\.com[^"\s]*', m[1]):
                if link != STORE:
                    problems.append(f"{rel}: store:live links {link}, want {STORE}")
            if "--" in m[1]:
                problems.append(f"{rel}: '--' inside a store:live comment breaks the HTML comment")
    return problems


def apply(stage, mode):
    for p in pages(stage):
        s = p.read_text()
        if mode == "soon":
            # A marker on a line of its own goes with its line; an inline one goes alone.
            s = re.sub(r"^[ \t]*<!-- /?store:soon -->\n", "", s, flags=re.M)
            s = re.sub(r"<!-- /?store:soon -->", "", s)
            s = re.sub(r"[ \t]*<!-- store:live .*? -->\n?", "", s, flags=re.S)
        else:
            s = re.sub(r"[ \t]*<!-- store:soon -->.*?<!-- /store:soon -->\n?", "", s, flags=re.S)
            s = re.sub(r"( *)<!-- store:live (.*?) -->", lambda m: m[1] + m[2], s, flags=re.S)
            s = s.replace(SHARE_SOON, SHARE_RELEASED)
            s = META_SOON.sub(lambda m: m[1] + "On the App Store.", s)
            if "<head>" in s and BANNER not in s:
                s, n = re.subn(r'(\n( *)<meta name="viewport"[^>]*>\n)', lambda m: m[1] + m[2] + BANNER + "\n", s, count=1)
                if not n:
                    sys.exit(f"{p.relative_to(stage)}: no viewport meta to put the Smart App Banner after")
            if p.relative_to(stage) == pathlib.Path("index.html"):
                def offers(m):
                    ld = json.loads(m[2])
                    ld["offers"] = OFFERS
                    return m[1] + json.dumps(ld, separators=(",", ":")) + m[3]
                s, n = LD.subn(offers, s, count=1)
                if not n:
                    sys.exit("index.html: no JSON-LD to add offers to")
        p.write_text(s)


def check(stage, mode):
    problems = []
    for p in pages(stage):
        s, rel = p.read_text(), p.relative_to(stage)
        if "store:soon" in s or "store:live" in s:
            problems.append(f"{rel}: a store marker is left")
        if mode == "soon":
            if STORE_LINK.search(s) or "apple-itunes-app" in s:
                problems.append(f"{rel}: App Store link or banner before release")
            continue
        for rx in PRE_RELEASE:
            if (str(rel) not in WORDING_EXEMPT or "og-3" in rx.pattern) and rx.search(s):
                problems.append(f"{rel}: pre-release text left: /{rx.pattern}/")
        if "<head>" in s and s.count(BANNER) != 1:
            problems.append(f"{rel}: Smart App Banner present {s.count(BANNER)} times, want 1")
    if mode == "released":
        for name in STORE_PAGES:
            if STORE not in (pathlib.Path(stage) / name).read_text():
                problems.append(f"{name}: no App Store link ({STORE})")
        m = LD.search((pathlib.Path(stage) / "index.html").read_text())
        if not m or json.loads(m[2]).get("offers") != OFFERS:
            problems.append("index.html: JSON-LD has no offers")
    return problems


def self_test():
    site = pathlib.Path(__file__).resolve().parent.parent / "site"
    problems = [f"lint: {x}" for x in lint(site)]
    with tempfile.TemporaryDirectory() as t:
        for mode in ("soon", "released"):
            out = pathlib.Path(t) / mode
            shutil.copytree(site, out)
            apply(out, mode)
            problems += [f"{mode}: {x}" for x in check(out, mode)]
        # The checks bite: a released stage with a form left in, and a soon stage with a store link.
        bad = pathlib.Path(t) / "released" / "camping/index.html"
        bad.write_text(bad.read_text().replace("</main>", '<form action="/api/signup"></form></main>'))
        if not check(pathlib.Path(t) / "released", "released"):
            problems.append("self-test: a released stage with a signup form passed")
        bad = pathlib.Path(t) / "soon" / "index.html"
        bad.write_text(bad.read_text().replace("</main>", f'<a href="{STORE}">x</a></main>'))
        if not check(pathlib.Path(t) / "soon", "soon"):
            problems.append("self-test: a soon stage with an App Store link passed")
    return problems


def main(argv):
    if argv[:1] == ["--self-test"]:
        problems = self_test()
    elif argv[:1] == ["--lint"] and len(argv) == 2:
        problems = lint(pathlib.Path(argv[1]))
    elif len(argv) == 2 and argv[1] in ("soon", "released"):
        apply(pathlib.Path(argv[0]), argv[1])
        problems = check(pathlib.Path(argv[0]), argv[1])
    else:
        sys.exit(__doc__)
    for x in problems:
        print(x, file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
