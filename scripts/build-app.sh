#!/bin/bash
# Makes Lucy.app in build, or in the folder given.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build-tools.sh
swift build -c release --arch arm64
PROGRAM="$(swift build -c release --arch arm64 --show-bin-path)/Lucy"

OUT="${1:-build}"

# Folders that sync with iCloud, such as the Desktop, add hidden labels that break signing.
WORK="$(mktemp -d /tmp/lucy-app.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Lucy.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/tools"
cp "$PROGRAM" "$APP/Contents/MacOS/Lucy"
cp packaging/Info.plist "$APP/Contents/Info.plist"
cp packaging/NOTICES.txt "$APP/Contents/Resources/"
cp -R packaging/licenses "$APP/Contents/Resources/licenses"
cp build/tools/{yt-dlp,yt-dlp.version,deno,ffmpeg} "$APP/Contents/Resources/tools/"

"$PROGRAM" --write-icon "$WORK/Lucy.iconset"
iconutil -c icns -o "$APP/Contents/Resources/Lucy.icns" "$WORK/Lucy.iconset"

# yt-dlp and deno keep the signatures they came with.
xattr -cr "$APP"
codesign --verify "$APP/Contents/Resources/tools/yt-dlp" "$APP/Contents/Resources/tools/deno"
codesign --force --sign - "$APP/Contents/Resources/tools/ffmpeg"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"

rm -rf "$OUT/Lucy.app"
ditto "$APP" "$OUT/Lucy.app"
echo "Made $OUT/Lucy.app ($(du -sh "$APP" | cut -f1))"
