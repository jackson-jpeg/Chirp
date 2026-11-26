#!/bin/bash
# Subset Nunito to Latin woff2 for chirpchirps.com. RUNS ON THE VPS. Output is committed,
# so a deploy never needs Python.  bash site-deploy/subset-font.sh [path/to/pyftsubset]
set -euo pipefail
cd "$(dirname "$0")/.."
PYFT=${1:-pyftsubset}
U="U+0020-007E,U+00A0-00FF,U+0131,U+0152-0153,U+02C6,U+02DA,U+02DC,U+2013-2014,U+2018-201A,U+201C-201E,U+2022,U+2026,U+2032-2033,U+2039-203A,U+20AC,U+2122,U+2190-2193,U+2212"
"$PYFT" assets/fonts/Nunito.ttf --unicodes="$U" --flavor=woff2 --layout-features='kern,liga' \
  --output-file=site/fonts/nunito-latin.woff2
ls -l site/fonts/nunito-latin.woff2
