#!/bin/bash
# Builds DesktopPet.app into ./build. Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/DesktopPet.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/ModuleCache
echo "Compiling…"
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache -target "$(uname -m)-apple-macos13.0" \
  Sources/*.swift -o "$APP/Contents/MacOS/DesktopPet"
# Only for sheets on a black background: pet.json names a "cutout" file, made once with
# Apple Vision background removal and remade when pet.json changes. Flat-colour sheets
# (like the purple ones) are keyed out directly and need no cutout.
CUT=$(sed -n 's/^ *"cutout": *"\([^"]*\)".*/\1/p' Resources/pet.json | head -1)
if [ -n "$CUT" ] && { [ ! -f "Resources/$CUT" ] || [ Resources/pet.json -nt "Resources/$CUT" ]; }; then
  "$APP/Contents/MacOS/DesktopPet" --config Resources/pet.json --prepare-cutout | grep -E "Wrote|Error" || true
fi
cp Info.plist "$APP/Contents/Info.plist"
find Resources -maxdepth 1 -type f -exec cp {} "$APP/Contents/Resources/" \;
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
echo "Run it with:  open $APP"
