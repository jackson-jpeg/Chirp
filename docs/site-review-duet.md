# Site review: chirpchirps.com vs the repo

Checked 2026-11-26 by Duet. Live site loaded in a browser at desktop and 500 px wide (home, a use-case
page, support, credits); repo read at `master` `5e27038` (`site/`, `site-deploy/`). The Nunito subset
size below was measured with `pyftsubset` on the committed font.

**Live vs repo:** they match. The live home, `/festivals/`, `/support/` and `/credits/` read word for
word as `site/` on master, and the footer line from the 2026-11-19 change is live. Nothing in the repo is
waiting to deploy. The `v2/*` branches carry no site changes. Every fix below is a change to `site/` or
`site-deploy/`, then `bash site-deploy/deploy.sh` on the VPS.

Fixes, best first. Each has what is wrong, where, and the exact change.

## 1. Every page downloads a 277 KB font that is never cached

- **What:** `fonts/fonts.css` loads the full variable `Nunito.ttf` (276,932 bytes, every script it
  covers). It is the heaviest thing on most pages, bigger than all four screenshots together. The
  nginx cache rule matches `css|js|png|jpg|ico|svg|woff2|webp` but not `ttf`, so it is refetched with
  no `expires` on every visit. A Latin subset as woff2 is 31 KB (measured), an 89% cut.
- **Where:** `site/fonts/fonts.css:4`, `site/fonts/Nunito.ttf`, `site-deploy/nginx.conf` (the
  `location ~* \.(css|js|...)$` block).
- **Change:**
  1. Add `site-deploy/subset-font.sh` (same shape as leftsaid's `site/tools/subset-fonts.sh`):
     ```sh
     #!/bin/bash
     # Subset Nunito to Latin woff2 for chirpchirps.com. RUNS ON THE VPS. Output is committed.
     set -euo pipefail
     cd "$(dirname "$0")/.."
     U="U+0020-007E,U+00A0-00FF,U+0131,U+0152-0153,U+02C6,U+02DA,U+02DC,U+2013-2014,U+2018-201A,U+201C-201E,U+2022,U+2026,U+2032-2033,U+2039-203A,U+20AC,U+2122,U+2190-2193,U+2212"
     pyftsubset site/fonts/Nunito.ttf --unicodes="$U" --flavor=woff2 --layout-features='kern,liga' \
       --output-file=site/fonts/nunito-latin.woff2
     ls -l site/fonts/nunito-latin.woff2
     ```
     Keep `Nunito.ttf` out of `site/` (move it to `assets/fonts/` so the subset can be remade), and keep
     `Nunito-OFL.txt` where it is (credits links to it).
  2. `site/fonts/fonts.css`: `src: url("/fonts/nunito-latin.woff2") format("woff2");` (keep
     `font-weight: 200 1000` and `font-display: swap`).
  3. Bump every `fonts.css?v=6` to `?v=7` (11 pages) and add, in each `<head>` before the stylesheets,
     `<link rel="preload" href="/fonts/nunito-latin.woff2" as="font" type="font/woff2" crossorigin>`.
  4. `nginx.conf` needs no change: its cache rule already covers `woff2`, so the new file gets the
     7 day cache the TTF never had.

## 2. The bot trap can eat real signups

- **What:** the hidden honeypot is `<input name="company">` with the label "Company". Browser and
  password-manager autofill fill "company"/organization fields even when `autocomplete="off"`, and the
  field is only moved off screen, not removed from the form. When it is filled, `signup_server.py:114`
  answers success and drops the address. So a real visitor with a saved company name sees "You are on
  the list" and is never emailed. This is the site's only conversion. The browser's accessibility
  snapshot also still lists the "Company" box.
- **Where:** the `.trap` div in `site/index.html:99`, `site/camping/index.html:51`,
  `site/cruises/index.html:51`, `site/festivals/index.html:51`, `site/ski-trips/index.html:51`;
  `site-deploy/signup/signup_server.py:114`.
- **Change:** use a name and label no autofill recognises, and make it non-focusable:
  ```html
  <div class="trap" aria-hidden="true"><label for="hp_bird">Leave this empty</label><input id="hp_bird" name="hp_bird" type="text" tabindex="-1" autocomplete="new-password" value=""></div>
  ```
  and in `signup_server.py:114`: `if (f.get("hp_bird") or "").strip():`. The pages and the server
  change in the same deploy, so the old `company` name can go. Update the comment at
  `signup_server.py:16` to name `hp_bird`.

## 3. A bad address on a use-case page sends people to the home page

- **What:** a mistyped address on `/festivals/` (or any of the four use-case pages) gets a 303 to
  `/?signup=invalid#notify`: the visitor lands on a different page, and only the home page has the
  script that shows the error. "Busy" works the same way.
- **Where:** `site-deploy/signup/signup_server.py:118` and `:120`.
- **Change:** send them back to the page they came from, from a fixed list:
  ```python
  BACK = {"/", "/ski-trips/", "/festivals/", "/cruises/", "/camping/"}
  def _back(self) -> str:
      ref = urllib.parse.urlsplit(self.headers.get("Referer") or "")
      path = ref.path if ref.netloc in ("chirpchirps.com", "") else "/"
      return path if path in BACK else "/"
  ```
  then `redirect=f"{self._back()}?signup=invalid#notify"` (and `busy`). Copy the small `?signup=`
  script from the end of `site/index.html` into the four use-case pages, just before `</body>`. The
  join page sends `no-referrer`, but it has no form, so nothing changes there.

## 4. "Nothing collected" sits right under an email form

- **What:** the closing band on five pages says "No account, no servers, nothing collected." The
  same pages collect an email address (the form at the top) and count visits with Umami. The privacy
  page is careful to say the app collects nothing and the website does; the band is not.
- **Where:** `site/index.html:225`, `site/camping/index.html:117`, `site/cruises/index.html:117`,
  `site/festivals/index.html:117`, `site/ski-trips/index.html:117`.
- **Change:** in all five:
  ```html
  <p class="lede">No account, no servers. The app collects nothing: your voice goes from phone to phone.</p>
  ```
  Add `nothing collected` to `site-deploy/check_site_claims.py`'s banned phrases so it cannot come
  back on a page with the form.

## 5. Credits and privacy describe whispers, which 2.0 does not have

- **What:** `site-deploy/deploy.sh` notes that 2.0 has no whisper ("core only: Find uses it, nobody can
  whisper"), and the store copy check bans the word. The credits page still lists "locked birdhouses,
  whispers and signatures", and the privacy page's bullet is titled "Locked birdhouses and whispers are
  sealed." A reader takes both as features.
- **Where:** `site/credits/index.html:53`, `site/privacy/index.html:45`.
- **Change:**
  - credits: `<li><strong>CryptoKit</strong>: locked birdhouses and signatures</li>`
  - privacy: title the bullet `<strong>Locked birdhouses are sealed.</strong>` and cut the sentence
    "A whisper is encrypted for its one recipient." Leave the date as is unless Jackson wants a new
    version for a wording-only change (it changes no practice). Put whispers back in both when a build
    ships them.

## 6. The release list paragraph says no IP is kept; the web server keeps it

- **What:** "Release list" says "we keep that address and the time you entered it, and nothing else:
  not your IP address". `signup_server.py` keeps no IP (true), but nginx's access log records the POST
  to `/api/signup` with the IP for 13 months, as the "Server logs" section says two paragraphs later.
  The two read as a contradiction.
- **Where:** `site/privacy/index.html:85`; `site-deploy/nginx.conf` (`location = /api/signup`).
- **Change:** pick one, preferably the code change, so the promise stays as written:
  - add `access_log off;` inside `location = /api/signup { ... }` in `nginx.conf` (rate limiting still
    works; it does not need the log). Then the paragraph is exactly true.
  - or, without the nginx change, append to the paragraph: "Like every page, the signup request
    appears in our server's access log (see Server logs)."

## 7. Every nav click costs a redirect, and four pages have no canonical or share tags

- **What:** pages live at `/support/`, `/privacy/`, `/terms/`, `/credits/` (the sitemap's URLs), but all
  72 internal links point at `/support` etc. nginx answers each with a 301 first (checked live:
  `/support` lands on `/support/`). Those four pages also have no `<link rel="canonical">` and no
  Open Graph or Twitter tags, so a shared support or privacy link shows no card.
- **Where:** every `href="/privacy"`, `href="/support"`, `href="/terms"`, `href="/credits"` in
  `site/**/*.html`; the `<head>` of `site/{support,privacy,terms,credits}/index.html`.
- **Change:**
  ```sh
  sed -i -E 's#href="/(privacy|support|terms|credits)"#href="/\1/"#g' site/*.html site/*/index.html
  ```
  and in each of the four heads, after the description (example for support):
  ```html
  <link rel="canonical" href="https://chirpchirps.com/support/">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="ChirpChirps">
  <meta property="og:url" content="https://chirpchirps.com/support/">
  <meta property="og:title" content="Support | ChirpChirps">
  <meta property="og:description" content="(same text as the page's meta description)">
  <meta property="og:image" content="https://chirpchirps.com/img/og.png">
  <meta name="twitter:card" content="summary_large_image">
  ```
  In `deploy.sh`'s copy checks, add a refusal for any `href="/(privacy|support|terms|credits)"` without
  the slash, and for a page in the sitemap with no canonical.

## 8. No release-day switch

- **What:** `deploy.sh` refuses any App Store link ("put the link back in the same change that ships
  it"), so on release day someone has to hand-edit the hero form, the four use-case forms, the join
  page's "No app yet?" card and the closing buttons, under time pressure. The app record exists
  (Apple ID 6761436901, `docs/xcode-cloud.md`).
- **Where:** `site-deploy/deploy.sh` (copy checks and live checks), `site/index.html`, the four
  use-case pages, `site/join/index.html`.
- **Change:** do what creasecracker.com does: `deploy.sh --released`.
  - Wrap each notify block in `<!-- store:soon -->...<!-- /store:soon -->` and add a sibling
    `<!-- store:live <a class="btn btn-primary" href="https://apps.apple.com/app/id6761436901">Get ChirpChirps on the App Store</a> -->`.
  - With `--released`, `deploy.sh` rsyncs to a temp copy, removes the `store:soon` blocks, uncomments
    the `store:live` ones, adds `<meta name="apple-itunes-app" content="app-id=6761436901">` to every
    public page, and flips its App Store refusal into a requirement.
  - Without the flag, nothing changes from today.
  - Sending the one release email and deleting the list stays a separate, manual step (Jackson's yes).

## 9. Two unused screenshot pairs are deployed

- **What:** `img/chat-light.webp`, `chat-dark.webp`, `catchup-light.webp`, `catchup-dark.webp`
  (136 KB) are not referenced by any page but are rsynced live.
- **Where:** `site/img/`.
- **Change:** `git rm site/img/chat-*.webp site/img/catchup-*.webp`, or show them on a page if they are
  meant to be there (a "Catch up" card would fit the festival page's "Before you go").

## 10. Heading order on support and credits

- **What:** `/support/` goes h1 to h3 ("Email us") to h2; `/credits/` puts two h3 cards before its
  first h2. Screen-reader heading navigation reads them out of order.
- **Where:** `site/support/index.html:36`, `site/credits/index.html` (the Nunito and Opus cards above
  `:47`).
- **Change:** support: `<h2>Email us</h2>` (restyle the card's heading in `brand.css` if it must look
  smaller: `.card h2 { font-size: 1.1rem; }`). Credits: add `<h2>Open source</h2>` above the Nunito
  card.

## 11. No structured data on the home page

- **What:** the home page has no JSON-LD, so search shows a plain result with no app or publisher.
- **Where:** `site/index.html` `<head>`.
- **Change:**
  ```html
  <script type="application/ld+json">{"@context":"https://schema.org","@type":"MobileApplication","name":"ChirpChirps","operatingSystem":"iOS","applicationCategory":"SocialNetworkingApplication","url":"https://chirpchirps.com/","image":"https://chirpchirps.com/img/og.png","publisher":{"@type":"Organization","name":"Unpossible Studio LLC","url":"https://unpossible.studio/"}}</script>
  ```
  Add `"offers":{"@type":"Offer","price":"0","priceCurrency":"USD"}` in the `--released` build only.

## Checked and left as is

- Layout at 500 px wide is clean, no sideways scroll; the hero scene and form read well.
- `www` redirects to the bare domain, `robots.txt` and `sitemap.xml` are served, and the sitemap lists
  every public page (the deploy holds it).
- The association file names `2MU4PC84GZ.com.jacksonmsanger.chirpchirp` with `/join/`. Release builds
  have no Associated Domains yet (`v2/App/Chirp-Release.entitlements`), so on TestFlight and the store
  the join page's "Open in ChirpChirps" button (the `chirpchirps://join#` scheme) is what opens the
  app. That works today; universal links are an app change, not a site one.
- The join page has no analytics and sends `no-referrer`, so invite keys after `#` stay on the phone.
- The privacy page discloses Umami, server logs, the release list, permissions and location; the
  emergency-services disclaimer is on the home and use-case pages.
- No em dashes on any page; no App Store links before release; footer names Unpossible Studio LLC.
- "12 metres" in the Find alt text is the app's own screenshot, so it stays as the app says it.
