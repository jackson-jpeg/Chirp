#!/usr/bin/env bash
# Deploy chirpchirps.com from this repo (run on the VPS, as root): bash site-deploy/deploy.sh
#
#   deploy.sh                      before release (today): the release-list forms, no App Store link
#   deploy.sh --released           release day, after Jackson releases 2.0: site-deploy/release.py
#                                  swaps every <!-- store:soon --> block for its <!-- store:live -->
#                                  App Store button (id 6761436901), adds the Smart App Banner
#                                  (apple-itunes-app) to every page and "offers" to the home JSON-LD,
#                                  and the App Store refusal becomes a requirement. Refuses until
#                                  the store page answers 200. Sending the one release email and
#                                  deleting the list stay separate (Jackson's yes).
#   deploy.sh [--released] --dry   rehearsal: builds and checks the staged site, shows how it differs
#                                  from what is live, and deploys nothing (no store page check).
#
# 1. Copy checks on site/: no em dash in any page, no App Store link outside a store:live
#    comment (nothing is on sale until 2.0 ships).
# 2. The release list signup (site-deploy/signup/): server, units, nginx rate limit zone.
# 3. nginx: site-deploy/nginx.conf replaces /etc/nginx/sites-available/chirpchirps; nginx -t,
#    and the old file goes back if the test fails. Reloaded under hub-lock prod-restart.
# 4. site/ to /root/chirpchirps-site (staged first for the mailing-address flag; rsync --delete; a tarball of the old tree is kept in
#    /root/chirpchirps-site-backups/, newest 5).
# 5. Live checks: the page, the signup answering, no App Store link served, and the
#    universal-links association file served as JSON naming the app.
set -euo pipefail
released=0; dry=0
for arg in "$@"; do
    case "$arg" in
        --released) released=1 ;;
        --dry) dry=1 ;;
        *) echo "usage: deploy.sh [--released] [--dry]" >&2; exit 2 ;;
    esac
done
mode=soon; [[ $released == 1 ]] && mode=released
store=https://apps.apple.com/app/id6761436901
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(dirname "$here")"
site="$repo/site"
live=/root/chirpchirps-site
conf=/etc/nginx/sites-available/chirpchirps

echo "▸ copy checks"
if grep -rln $'—' --include=*.html "$site"; then echo "REFUSED: em dash in the pages above" >&2; exit 1; fi
python3 -I "$here/release.py" --lint "$site" ||
    { echo "REFUSED: App Store links or store markers (above); links live only in <!-- store:live --> comments" >&2; exit 1; }
python3 -I "$here/release.py" --self-test ||
    { echo "REFUSED: the release switch's self-test failed (above)" >&2; exit 1; }
python3 -I "$here/usecases.py" --self-test ||
    { echo "REFUSED: a use-case page lost a release marker (above); fix site-deploy/usecases.py and rerun it" >&2; exit 1; }
if [[ $released == 1 && $dry == 0 ]]; then
    code=$(curl -s -o /dev/null -w '%{http_code}' "$store")
    [ "$code" = 200 ] || { echo "REFUSED --released: $store answers $code, not 200 (not on the store yet, or Apple is slow; retry in a few minutes)" >&2; exit 1; }
fi
# Every page folder (<name>/index.html) is in the sitemap, and robots.txt points at it.
# join/ is the exception: where invite links land, noindex, never in the sitemap.
for page in "$site"/*/index.html; do
    name="$(basename "$(dirname "$page")")"
    [[ "$name" == join ]] && { grep -q 'name="robots" content="noindex"' "$page" || { echo "REFUSED: /join/ must be noindex" >&2; exit 1; }; continue; }
    grep -q "<loc>https://chirpchirps.com/$name/</loc>" "$site/sitemap.xml" ||
        { echo "REFUSED: /$name/ is missing from site/sitemap.xml" >&2; exit 1; }
done
# Every page with the shared footer names the company that owns the site (Unpossible
# Studio LLC, live since 2026-11-18; Jackson, Inbox 2026-11-19).
for page in $(grep -rl '<footer class="foot">' --include=*.html "$site"); do
    grep -q '<small>&copy; 2026 Unpossible Studio LLC' "$page" ||
        { echo "REFUSED: $page footer lacks '(c) 2026 Unpossible Studio LLC'" >&2; exit 1; }
done
# Links go straight to the page folder (no 301 per click), and every sitemap page names
# its canonical URL (Duet's site review, 2026-11-26).
if grep -rlnE 'href="/(privacy|support|terms|credits)"' --include=*.html "$site"; then
    echo "REFUSED: link without the trailing slash in the pages above (use /privacy/ etc.)" >&2; exit 1
fi
for page in "$site"/index.html "$site"/*/index.html; do
    name="$(basename "$(dirname "$page")")"; [[ "$page" == "$site/index.html" ]] && name=""
    [[ "$name" == join ]] && continue
    grep -qF "<link rel=\"canonical\" href=\"https://chirpchirps.com/${name:+$name/}\">" "$page" ||
        { echo "REFUSED: $page has no canonical link" >&2; exit 1; }
done
grep -q '^Sitemap: https://chirpchirps.com/sitemap.xml$' "$site/robots.txt" ||
    { echo "REFUSED: site/robots.txt does not name the sitemap" >&2; exit 1; }
python3 -I -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$site/sitemap.xml"
# Claims: the pages people read before they get the app say only what the 2.0 build
# does. Same list as the store copy (scripts/check_store_copy.py BANNED), plus Whisper
# (core only: Find uses it, nobody can whisper). privacy/, terms/ and credits/ describe
# the code and its data, so they are left out; join/ is where invite links land.
python3 -I "$here/check_site_claims.py" "$site" "$repo/scripts/check_store_copy.py" ||
    { echo "REFUSED: the site claims what the 2.0 build lacks (above)" >&2; exit 1; }
# Universal links: the association file is JSON and names the app v2/project.yml builds
# (team + bundle ID), with /join/ in it. A wrong ID fails silently on the phone.
aasa="$site/.well-known/apple-app-site-association"
app_id="$(sed -n 's/^ *DEVELOPMENT_TEAM: *//p' "$repo/v2/project.yml" | head -1).com.jacksonmsanger.chirpchirp"
grep -q 'PRODUCT_BUNDLE_IDENTIFIER: com.jacksonmsanger.chirpchirp$' "$repo/v2/project.yml" ||
    { echo "REFUSED: v2/project.yml's bundle ID changed; update the association file and this check" >&2; exit 1; }
python3 -I - "$aasa" "$app_id" <<'PY' || { echo "REFUSED: $aasa is wrong (above)" >&2; exit 1; }
import json, sys
d = json.load(open(sys.argv[1]))["applinks"]["details"]
ok = any(sys.argv[2] in x.get("appIDs", []) and any(c.get("/") == "/join/" for c in x.get("components", [])) for x in d)
sys.exit(0 if ok else f"no detail with appID {sys.argv[2]} and component /join/")
PY

echo "▸ stage ($mode)"
# The staged copy is what goes live: the release switch (site-deploy/release.py, soon or
# released) and the business mailing address (flag: site-deploy/mailing.json "live"), whose
# placeholders are stripped (off) or filled (on). site/ itself is never rewritten.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
chmod --reference="$site" "$stage"
rsync -a "$site/" "$stage/"
python3 -I "$here/release.py" "$stage" "$mode" ||
    { echo "REFUSED: the $mode stage is wrong (above)" >&2; exit 1; }
python3 -I "$here/mailing.py" "$stage"
python3 -I "$here/check_mailing.py"
if [[ $dry == 1 ]]; then
    echo "dry run ($mode): the staged site built and passed its checks; nothing deployed. Changed against live:"
    diff -rq "$live" "$stage" | sed 's/^/   /' || true
    exit 0
fi

echo "▸ signup service"
s="$here/signup"
python3 -I -m py_compile "$s/signup_server.py"
install -d /srv/chirpchirps
install -d -m 755 /srv/chirpchirps/review   # App Review videos (scripts/review_video.sh), served at /review/
install -m 644 "$s/signup_server.py" /srv/chirpchirps/signup_server.py
install -m 755 "$s/signup_backup.sh" /srv/chirpchirps/signup_backup.sh
install -m 644 "$s/chirpchirps-signup.service" "$s/chirpchirps-backup.service" "$s/chirpchirps-backup.timer" /etc/systemd/system/
install -m 644 "$s/nginx-limits.conf" /etc/nginx/conf.d/chirpchirps-limits.conf
systemctl daemon-reload
systemctl enable --now chirpchirps-signup.service chirpchirps-backup.timer
systemctl restart chirpchirps-signup.service
for _ in 1 2 3 4 5 6 7 8 9 10; do curl -fsS http://127.0.0.1:3330/api/health >/dev/null 2>&1 && break; sleep 0.5; done
curl -fsS http://127.0.0.1:3330/api/health; echo

echo "▸ nginx"
old=$(mktemp)
cp -p "$conf" "$old"
install -m 644 "$here/nginx.conf" "$conf"
if ! nginx -t 2>&1 | grep -q 'test is successful'; then
    nginx -t || true
    cp -p "$old" "$conf"; rm -f "$old"
    echo "REFUSED: nginx -t failed; the old config is back" >&2; exit 1
fi
rm -f "$old"
hub-lock prod-restart --label "chirpchirps.com nginx reload" -- systemctl reload nginx

echo "▸ site"
install -d -m 700 /root/chirpchirps-site-backups
tar -czf "/root/chirpchirps-site-backups/site-$(date -u +%Y%m%dT%H%M%SZ).tar.gz" -C /root chirpchirps-site
ls -1t /root/chirpchirps-site-backups/site-*.tar.gz | tail -n +6 | while read -r f; do rm -f -- "$f"; done
rsync -a --delete "$stage/" "$live/"

echo "▸ live checks"
page=$(curl -fsS https://chirpchirps.com/)
if [[ $released == 1 ]]; then
    grep -qF "$store" <<<"$page" || { echo "FAIL: live page lacks the App Store button" >&2; exit 1; }
    grep -q 'name="apple-itunes-app"' <<<"$page" || { echo "FAIL: live page lacks the Smart App Banner" >&2; exit 1; }
    if grep -q 'Coming to iPhone' <<<"$page"; then echo "FAIL: live page still says Coming to iPhone" >&2; exit 1; fi
else
    grep -q 'Coming to iPhone' <<<"$page" || { echo "FAIL: live page lacks the new CTA" >&2; exit 1; }
    if grep -qE 'apps\.apple\.com' <<<"$page"; then echo "FAIL: live page still links the App Store" >&2; exit 1; fi
fi
grep -q 'Unpossible Studio LLC' <<<"$page" || { echo "FAIL: live page footer lacks Unpossible Studio LLC" >&2; exit 1; }
# A reload swaps nginx's workers in the background: give it a few seconds.
for _ in 1 2 3 4 5 6 7 8 9 10; do
    code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Accept: application/json' --data 'email=not-an-address' https://chirpchirps.com/api/signup)
    [ "$code" = 400 ] && break; sleep 1
done
[ "$code" = 400 ] || { echo "FAIL: signup answered $code to a bad address (want 400)" >&2; exit 1; }
curl -fsS -o /dev/null https://chirpchirps.com/thanks.html
www=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' https://www.chirpchirps.com/support/)
[ "$www" = "301 https://chirpchirps.com/support/" ] || { echo "FAIL: www answered '$www' (want a 301 to chirpchirps.com)" >&2; exit 1; }
curl -fsS https://chirpchirps.com/robots.txt | grep -q '^Sitemap: ' || { echo "FAIL: robots.txt not served" >&2; exit 1; }
curl -fsS https://chirpchirps.com/sitemap.xml | grep -q '<urlset' || { echo "FAIL: sitemap.xml not served" >&2; exit 1; }
ctype=$(curl -fsS -o /dev/null -w '%{http_code} %{content_type}' https://chirpchirps.com/.well-known/apple-app-site-association)
[ "$ctype" = "200 application/json" ] || { echo "FAIL: association file answered '$ctype' (want 200 application/json)" >&2; exit 1; }
curl -fsS https://chirpchirps.com/.well-known/apple-app-site-association | grep -qF "\"$app_id\"" ||
    { echo "FAIL: live association file lacks $app_id" >&2; exit 1; }
echo "deployed ($mode)"
