#!/bin/bash
# Xcode Cloud, after the clone: install XcodeGen (pinned, the Mac's version) and
# generate v2/ChirpChirps.xcodeproj, which is not in git. Xcode Cloud finds this
# folder beside the project (v2/). Never runs locally. Modelled on LeftSaid's.
# v2/project.yml already signs automatically (what Xcode Cloud needs), so unlike
# LeftSaid nothing is rewritten.
set -euo pipefail
XCODEGEN_VERSION=2.45.3
cd "$CI_PRIMARY_REPOSITORY_PATH/v2"
tmp=$(mktemp -d)
curl -fsSL -o "$tmp/xcodegen.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip"
unzip -q "$tmp/xcodegen.zip" -d "$tmp"
XG="$tmp/xcodegen/bin/xcodegen"
"$XG" --version
"$XG" generate --quiet
# Xcode Cloud does not resolve packages for a generated project by itself: it
# wants Package.resolved in the workspace (run 5 failed without it). The copy in
# ci_scripts/ is the Mac's, pinned like project.yml (swift-opus exactly 0.0.2);
# refresh it whenever a package changes.
spm=ChirpChirps.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$spm"
cp ci_scripts/Package.resolved "$spm/Package.resolved"
ls ChirpChirps.xcodeproj/xcshareddata/xcschemes
