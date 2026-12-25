#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
built="DerivedData/Build/Products/Release/AltTab.app"
installed="/Applications/AltTab.app"
staged="/Applications/.AltTab.app.new"
binary="$installed/Contents/MacOS/AltTab"
bundle_id="$(awk -F' = ' '/^PRODUCT_BUNDLE_IDENTIFIER/ {print $2}' config/local.xcconfig)"

xcodebuild \
  -project alt-tab-macos.xcodeproj \
  -scheme Release \
  -configuration Release \
  -derivedDataPath DerivedData \
  -quiet

codesign --verify --deep --strict "$built"
if [ "$(defaults read "$PWD/$built/Contents/Info" CFBundleIdentifier)" != "$bundle_id" ]; then
  echo "unexpected bundle id in $built" >&2
  exit 1
fi

rm -rf "$staged"
ditto "$built" "$staged"
codesign --verify --deep --strict "$staged"

if [ -d "$installed" ]; then
  mkdir -p DerivedData/backups
  backup="DerivedData/backups/AltTab-$(date +%Y%m%d-%H%M%S).zip"
  ditto -c -k --keepParent "$installed" "$backup"
  echo "backup: $PWD/$backup"
fi

if pgrep -f "^$binary" >/dev/null; then
  osascript -e "quit app id \"$bundle_id\""
  for _ in $(seq 50); do
    pgrep -f "^$binary" >/dev/null || break
    sleep 0.2
  done
  if pgrep -f "^$binary" >/dev/null; then
    rm -rf "$staged"
    echo "AltTab did not quit, nothing was replaced" >&2
    exit 1
  fi
fi

rm -rf "$installed"
mv "$staged" "$installed"
open "$installed"
echo "installed $(defaults read "$installed/Contents/Info" CFBundleShortVersionString)"
